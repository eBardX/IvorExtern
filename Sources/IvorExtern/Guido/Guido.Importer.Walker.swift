// © 2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorGMN
internal import IvorModel
internal import IvorTiming

private import XestiTools

// One pass per voice over its `GMNSymbol`s, walking the note/chord/rest
// cases directly against the AST: duration resolution (sticky base,
// non-sticky dots) and pitch resolution (sticky octave, context-free
// accidental) inline, `$variable` reference splicing
// inline with a cycle guard (`_expandVariable`/`expandedSymbols`), and tied
// notes/chords coalesced into a single table entry via `Context`'s
// `pendingNote`/`tieArmed` slots rather than as a separate post-pass over an
// intermediate event stream. A `\grace` body becomes a grace figure, and the
// ornament, tremolo, roll and fermata tags shape the ornaments of the notes
// they cover (see `Guido.Importer.Walker+Ornaments`). Cue notes remain out
// of scope: they stay inert, contributing nothing beyond closing out
// whatever note/chord they interrupt. Every other bodied tag is a
// transparent wrapper: its body is walked as if the tag weren't there, so
// the notes it covers land in the table same as unwrapped ones.
//
// `$variable` expansion has no access to `GMNVariable`'s declaration-time
// symbol stash (an `internal` property of `IvorGMN`, invisible outside
// it), so it takes a different, arguably more faithful route: it
// re-lexes the variable's raw string body at each reference, prefixed by
// every other declared variable's own text so a nested `$variable`
// reference inside it still resolves — guidolib itself re-lexes a
// variable's raw text inline at each reference point, rather than
// resolving it once up front.
extension Guido.Importer {

    // MARK: Internal Nested Types

    internal struct Walker {

        // MARK: Internal Initializers

        internal init(variables: [GMNVariable.Name: GMNVariable]) {
            self.declarationsText = Self._declarationsText(variables)
            self.variables = variables
        }

        // MARK: Private Instance Properties

        private let declarationsText: String
        private let variables: [GMNVariable.Name: GMNVariable]
    }
}

// MARK: -

extension Guido.Importer.Walker {

    // MARK: Internal Type Methods

    // A bar line here: it starts a bar, if there's a meter, and carries any
    // fermata waiting for it.
    internal static func startBar(_ context: inout Guido.Importer.Context) {
        if let meter = context.meter {
            context.barlines.append((context.currentScoreTime, meter, nil))
        }

        placeAtBarLine(&context)
    }

    // MARK: Internal Instance Methods

    internal func expandedSymbols(_ name: GMNVariable.Name) -> [GMNSymbol] {
        guard case let .string(text)? = variables[name]?.value,
              let (score, _) = try? Guido.BaseParser().parse(Data("\(declarationsText) [ \(text) ]".utf8)),
              let voice = score.voices.first
        else { return [] }

        return voice.symbols
    }

    internal func walk(_ symbols: [GMNSymbol],
                       _ context: inout Guido.Importer.Context) throws(Guido.Error) {
        var inProgressVariableNames: Set<GMNVariable.Name> = []

        try _walk(symbols, &context, &inProgressVariableNames)
    }

    // Rolled chords are numbered from `firstArpeggioGroup`, so that each
    // voice's rolls stay apart from the others'. With a `plan`, the voice is
    // walked in its order, and otherwise as it's written.
    internal func walk(_ voice: Guido.Voice,
                       firstArpeggioGroup: UInt = 1,
                       plan: Guido.Importer.RepeatPlan? = nil) throws(Guido.Error) -> Guido.Importer.Context {
        var context = Guido.Importer.Context()

        context.nextArpeggioGroup = firstArpeggioGroup

        if let plan {
            try walk(repeatItems(voice), plan: plan, &context)
        } else {
            try walk(voice.symbols, &context)
        }

        Self.moveGraceAfterPending(&context)

        try context.flushPendingNote()

        context.heldTies.end(in: &context.noteTable)

        return context
    }

    // MARK: Private Type Methods

    // A fermata is ornamentation, not an extra (see `_handleTag`).
    private static func _articulationExtra(_ articulation: GMNArticulation) -> Extra? {
        switch articulation.kind {
        case .accent:
            .accent

        case .bow:
            switch articulation.type?.lowercased() {
            case "down":
                .downBow

            case "up":
                .upBow

            default:
                Extra(name: Extra.articulation.name,
                      values: [.string("bow")])
            }

        case .fermata:
            nil

        case .harmonic:
            .harmonic

        case .marcato:
            .marcato

        case .pizzicato:
            convertToPizzicatoExtra(articulation.type)

        case .staccato:
            .staccato

        case .tenuto:
            .tenuto
        }
    }

    // A ramp is recorded when it closes, with both its times known. A
    // zero-length ramp (an empty `.whole` body, or a `.begin`/`.end` pair with
    // nothing between) contributes nothing: there is nothing to ramp across.
    private static func _closeDynamicRamp(direction: GMNDynamicRamp.Direction,
                                          startScoreTime: ScoreTime,
                                          _ context: inout Guido.Importer.Context) {
        guard context.currentScoreTime > startScoreTime
        else { return }

        context.dynamicEvents.append(DynamicEvent(scoreTime: startScoreTime,
                                                  kind: .hairpin(direction: direction == .crescendo ? .crescendo : .diminuendo,
                                                                 end: context.currentScoreTime)))
    }

    private static func _closeTempoChange(_ change: GMNTempoChange,
                                          start: ScoreTime,
                                          _ context: inout Guido.Importer.Context) {
        let after = change.after.flatMap(convertToMetronome(text:))?.metronome

        context.tempoChanges.append(Guido.Importer.TempoChange(after: after.flatMap(convertToTempo),
                                                               direction: change.direction,
                                                               end: context.currentScoreTime,
                                                               start: start))
    }

    private static func _declarationsText(_ variables: [GMNVariable.Name: GMNVariable]) -> String {
        variables.values.map { _declarationText($0) }.joined(separator: " ")
    }

    private static func _declarationText(_ variable: GMNVariable) -> String {
        let value = switch variable.value {
        case let .floating(number):
            "\(number)"

        case let .integer(number):
            "\(number)"

        case let .string(text):
            "\"\(_escaped(text))\""
        }

        return "$\(variable.name.stringValue) = \(value);"
    }

    private static func _escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func _handleChord(_ chord: GMNChord,
                                     _ context: inout Guido.Importer.Context) throws(Guido.Error) {
        let attack = context.currentScoreTime
        let members = try resolveChordMembers(chord, &context)
        var notes = Guido.Chord(notes: members.map(\.note)).notes
        let ornaments = takeOrnaments(&notes, &context)

        if notes.contains(where: { $0.pitch.name != .empty }) {
            context.recordBeamedNote()
        }

        let maxDuration = notes.map { convertToScoreDuration($0.duration) }.max() ?? .zero

        try context.considerTie(notes,
                                tiedIndices: Set(members.indices.filter { members[$0].isTied }),
                                attack: attack,
                                ornaments: ornaments)

        context.advance(maxDuration)
    }

    private static func _handleIntensity(_ intensity: GMNIntensity,
                                         _ context: inout Guido.Importer.Context) {
        context.dynamicEvents.append(DynamicEvent(scoreTime: context.currentScoreTime,
                                                  kind: convertToDynamic(intensity.type).map { .mark($0) } ?? .text(intensity.type)))
    }

    private static func _handleNote(_ note: GMNNote,
                                    _ context: inout Guido.Importer.Context) throws(Guido.Error) {
        let attack = context.currentScoreTime
        var notes = try [resolveNote(note, &context)]
        let ornaments = takeOrnaments(&notes, &context)
        let duration = convertToScoreDuration(notes[0].duration)

        if notes[0].pitch.name != .empty {
            context.recordBeamedNote()
        }

        try context.considerTie(notes,
                                attack: attack,
                                ornaments: ornaments)

        context.advance(duration)
    }

    private static func _handleRest(_ rest: GMNRest,
                                    _ context: inout Guido.Importer.Context) throws(Guido.Error) {
        let resolved = try Guido.Rest(duration: resolveRestDuration(rest, &context))
        let duration = convertToScoreDuration(resolved.duration)

        placeBeforeRest(duration: duration, &context)

        try context.flushPendingNote()

        context.heldTies.end(in: &context.noteTable)

        context.lastEvent = (attack: context.currentScoreTime, duration: duration)
        context.tieArmed = false
        context.advance(duration)
    }

    // Records a `\accolade`, the first `\clef` on the staff in effect, or
    // a `\staff` change, which the importer lays the voices out by.
    private static func _recordLayout(_ tag: GMNTag,
                                      _ context: inout Guido.Importer.Context) {
        switch tag {
        case let .accolade(accolade):
            context.accolades.append(accolade)

        case let .clef(clef):
            let staff = context.staffChanges.last?.staff

            if context.clefs[staff] == nil {
                context.clefs[staff] = clef.type
            }

        case let .staff(staff):
            if case let .number(number) = staff.id {
                context.staffChanges.append((scoreTime: context.currentScoreTime, staff: number))
            }

        default:
            break
        }
    }

    // The gradual change of level that `text` asks for, if any.
    private static func _recordWords(_ text: String,
                                     _ context: inout Guido.Importer.Context) {
        guard let words = DynamicWords(text)
        else { return }

        if let level = words.level {
            context.dynamicEvents.append(DynamicEvent(scoreTime: context.currentScoreTime,
                                                      kind: .mark(level)))
        }

        context.dynamicEvents.append(DynamicEvent(scoreTime: context.currentScoreTime,
                                                  kind: .words(words.text, direction: words.direction)))
    }

    private static func _slurExtra(_ extra: Extra, ident: GMNTag.Ident?) -> Extra {
        guard let ident
        else { return extra }

        return Extra(name: extra.name, values: [.string("\(ident.uintValue)")])
    }

    // MARK: Private Instance Methods

    private func _expandVariable(_ name: GMNVariable.Name,
                                 _ context: inout Guido.Importer.Context,
                                 _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        guard !inProgressVariableNames.contains(name)
        else { throw Guido.Error.circularVariableReference(name) }

        inProgressVariableNames.insert(name)

        defer { inProgressVariableNames.remove(name) }

        try _walk(expandedSymbols(name), &context, &inProgressVariableNames)
    }

    // Joins the notes between `\beamBegin` and `\beamEnd`, or in the body of a `\beam`; or for
    // `\beamsOff` and the like, says whether notes outside them are written with flags.
    private func _handleBeams(_ tag: GMNTag,
                              _ context: inout Guido.Importer.Context,
                              _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        if case let .beamState(state) = tag {
            context.joinsNoBeams = state.kind == .off
        } else if tag.span != .end {
            context.openBeams.append((tag.ident, []))
        }

        try _walk(tag.body, &context, &inProgressVariableNames)

        if case .beam = tag, tag.span != .begin {
            context.endBeam(tag.ident)
        }
    }

    // `GMNDynamicRamp` carries a direction, not a level, so where a ramp
    // starts and ends is left to `DynamicMapBuilder`. An explicit `\intensity`
    // mark nested in the ramp's `.whole` body, or written between a
    // `.begin`/`.end` pair, is an event of its own.
    private func _handleDynamicRamp(_ ramp: GMNDynamicRamp,
                                    _ context: inout Guido.Importer.Context,
                                    _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        switch ramp.span {
        case .begin:
            context.pendingDynamicRamps[ramp.ident] = (scoreTime: context.currentScoreTime,
                                                       direction: ramp.direction)

        case .end:
            guard let pending = context.pendingDynamicRamps.removeValue(forKey: ramp.ident)
            else { return }

            Self._closeDynamicRamp(direction: pending.direction,
                                   startScoreTime: pending.scoreTime,
                                   &context)

        case .whole:
            let startScoreTime = context.currentScoreTime

            try _walk(ramp.body, &context, &inProgressVariableNames)

            Self._closeDynamicRamp(direction: ramp.direction,
                                   startScoreTime: startScoreTime,
                                   &context)
        }
    }

    // An ornament, tremolo, roll or fermata tag: one with a body applies to
    // every note or chord in it, as does one opening a span (`\trillBegin`)
    // until its end; a bodiless one waits for the next note or chord, except
    // a fermata, which marks the last event (see
    // `placeBodilessFermata(_:_:)`).
    private func _handleOrnamentTag(_ tag: GMNTag,
                                    _ context: inout Guido.Importer.Context,
                                    _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        switch tag.span {
        case .begin:
            context.activeOrnamentTags.append(tag)

        case .end:
            Self.closeOrnamentSpan(tag, &context)

        case .whole where tag.body.isEmpty:
            if case let .articulation(fermata) = tag {
                Self.placeBodilessFermata(fermata, &context)
            } else {
                context.stagedOrnamentTags.append(tag)
            }

        case .whole:
            let depth = context.activeOrnamentTags.count

            context.activeOrnamentTags.append(tag)

            try _walk(tag.body, &context, &inProgressVariableNames)

            if context.activeOrnamentTags.count > depth {
                context.activeOrnamentTags.remove(at: depth)
            }
        }
    }

    // Not `static`, unlike its neighbors: a `\crescendo`/`\diminuendo` in
    // `.whole` span form owns its covered notes as its own tag body, which
    // has to be walked through the very same `_walk` (for `$variable`
    // splicing and cycle detection) that called this method in the first
    // place.
    private func _handleTag(_ tag: GMNTag,
                            _ context: inout Guido.Importer.Context,
                            _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        switch tag {
        case .accolade,
             .clef,
             .staff:
            Self._recordLayout(tag, &context)

            try _walk(tag.body, &context, &inProgressVariableNames)

        case .arpeggio,
             .tremolo:
            try _handleOrnamentTag(tag, &context, &inProgressVariableNames)

        // `\accent<...>{C}`-style tags scope their mark over a `body:` of
        // note symbols (guidolib's own template shape for every kind but
        // `\stacc` — see `convertToGuidoTag(_:body:)` on the export side),
        // so the tag's own body has to be walked right here rather than
        // just staging the flag and falling through to `default:`'s flush
        // — a real gap fixed after the export side first exposed it via a
        // round-trip crash: without this, a body-wrapped note was never
        // reached at all.
        case let .articulation(articulation) where articulation.kind == .fermata:
            try _handleOrnamentTag(tag, &context, &inProgressVariableNames)

        case let .articulation(articulation):
            if let extra = Self._articulationExtra(articulation) {
                context.pendingNoteExtras.append(extra)
            }

            try _walk(articulation.body, &context, &inProgressVariableNames)

        // A bar line, a meter (which starts a bar) and a key signature are
        // the only bodiless tags that leave the pending note and its tie
        // alone: the exporter writes them between the two halves of a note
        // tied across a bar line (or a key change), and the tie has to
        // survive them. A fermata on a bar line is a mark over the last
        // event before it.
        case .barLine:
            Self.startBar(&context)

        // Beams join notes without a break in any tie.
        case .beam,
             .beamState:
            try _handleBeams(tag, &context, &inProgressVariableNames)

        // A breath comes after the note or chord before it.
        case let .breathMark(breathMark):
            try _walk(breathMark.body, &context, &inProgressVariableNames)

            context.markBreath()

        // A cue note's body is an alternate, non-sounding passage, so it
        // stays inert. It ends any tie it interrupts.
        case .cue:
            try context.flushPendingNote()

            context.heldTies.end(in: &context.noteTable)

            context.tieArmed = false

        case let .dynamicRamp(ramp):
            try context.flushPendingNote()

            context.tieArmed = false

            try _handleDynamicRamp(ramp, &context, &inProgressVariableNames)

        case let .fingering(fingering):
            context.pendingNoteExtras.append(Extra(name: Extra.fingering.name, values: [.string(fingering.text)]))

            try _walk(fingering.body, &context, &inProgressVariableNames)

        // A grace figure takes no time of its own: its body becomes the
        // figure before the next note (see `stageGrace(_:_:_:)`). It breaks
        // a tie it interrupts, but leaves the pending note pending, so that a
        // figure before a rest can still follow it.
        case let .grace(grace):
            context.isPendingInTie = false
            context.pendingTiedIndices = []
            context.tieArmed = false

            try stageGrace(grace, &context, &inProgressVariableNames)

        case let .instrument(instrument):
            try context.flushPendingNote()

            context.tieArmed = false

            context.instrumentEvents.append((scoreTime: context.currentScoreTime,
                                             tag: instrument))

            if context.instrumentName == nil {
                context.instrumentName = instrument.instrumentName
            }

        case let .intensity(intensity):
            try context.flushPendingNote()

            context.tieArmed = false

            Self._handleIntensity(intensity, &context)

        case let .key(key):
            context.recordKey(key)

        case let .meter(meter):
            context.recordMeter(meter)

        case let .ornament(ornament) where ornament.kind == .turn:
            context.pendingNoteExtras.append(.turn)

            try _walk(ornament.body, &context, &inProgressVariableNames)

        case .ornament:
            try _handleOrnamentTag(tag, &context, &inProgressVariableNames)

        // Guido has only the damper pedal: `\pedalOn` and `\pedalOff` put it
        // down and let it up at the current beat. A body, if any, is walked
        // as for any other wrapping tag.
        case let .pedal(pedal):
            context.sustainTable.insert(time: context.currentScoreTime,
                                        level: pedal.kind == .on ? .down : .up)

            try _walk(pedal.body, &context, &inProgressVariableNames)

        // A repeat sign is a bar line too.
        case let .repeatMark(mark):
            try _walk(mark.body, &context, &inProgressVariableNames)

            Self.startBar(&context)

        case let .slur(slur) where slur.span == .begin:
            context.pendingNoteExtras.append(Self._slurExtra(.slurStart, ident: slur.ident))

        case let .slur(slur) where slur.span == .end:
            // The note this closes is still `pendingNote` (mirrors ABC's own
            // slur-end handling) — appended directly rather than staged for
            // the next note.
            if var pending = context.pendingNote {
                pending.extras.append(Self._slurExtra(.slurEnd, ident: slur.ident))
                context.pendingNote = pending
            }

        // The whole-tag `\slur<...>{...}` bracket form — as opposed to the
        // open-span `Begin`/`End` pair the two cases above handle — needs
        // no id: `body` alone unambiguously delimits the span, so the
        // first note walked from it is marked as the start and whichever
        // note is left pending once the whole body has been walked (the
        // last one) is marked as the end, the same "mutate the current
        // pending note" pattern the `.end`-span case above uses. Only
        // wired on import — `Guido.Exporter` always writes the open-span
        // ident form instead, so this direction is read-only, matching
        // how `dynamicMark`'s own MusicXML `otherDynamics`-vs-fixed-case
        // split reads a wider vocabulary than it writes.
        case let .slur(slur) where slur.span == .whole:
            context.pendingNoteExtras.append(.slurStart)

            try _walk(slur.body, &context, &inProgressVariableNames)

            if var pending = context.pendingNote {
                pending.extras.append(.slurEnd)
                context.pendingNote = pending
            }

        case let .tempo(tempo):
            try context.flushPendingNote()

            context.tieArmed = false

            if let event = convertToTempoEvent(tempo, at: context.currentScoreTime) {
                context.tempoEvents.append(event)
            }

            try _walk(tempo.body, &context, &inProgressVariableNames)

        case let .tempoChange(change):
            try _handleTempoChange(change, &context, &inProgressVariableNames)

        // Words for a gradual change of level, such as *cresc.*, start one
        // here; any other text says nothing the model holds.
        case let .text(text):
            Self._recordWords(text.text, &context)

            try _walkWrapper(tag, &context, &inProgressVariableNames)

        case let .tie(tie):
            try _handleTie(tie, &context, &inProgressVariableNames)

        // Every other bodied tag (`\tuplet`, `\lyrics`, `\harmony`,
        // and the rest) is a transparent wrapper around the notes it covers
        // — those notes are its whole reason for having a body — so its body
        // is walked exactly as if the wrapping tag were not there. A gap
        // fixed after a real score (Fauré's "Après un rêve", almost entirely
        // `\lyrics`- and `\beam`-wrapped) round-tripped through an import
        // with two of its three voices silently empty.
        default:
            try _walkWrapper(tag, &context, &inProgressVariableNames)
        }
    }

    // An `\accelerando` or `\ritardando` covers the notes in its body, or those
    // between its two halves. One that's never ended covers nothing.
    private func _handleTempoChange(_ change: GMNTempoChange,
                                    _ context: inout Guido.Importer.Context,
                                    _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        switch change.span {
        case .begin:
            context.pendingTempoChanges[change.ident] = (scoreTime: context.currentScoreTime,
                                                         tag: change)

        case .end:
            guard let pending = context.pendingTempoChanges.removeValue(forKey: change.ident)
            else { return }

            Self._closeTempoChange(pending.tag,
                                   start: pending.scoreTime,
                                   &context)

        case .whole:
            let start = context.currentScoreTime

            try _walk(change.body, &context, &inProgressVariableNames)

            Self._closeTempoChange(change,
                                   start: start,
                                   &context)
        }
    }

    // Ties each note between `\tieBegin` and `\tieEnd`, or in the body of a `\tie`, to the next.
    private func _handleTie(_ tie: GMNTie,
                            _ context: inout Guido.Importer.Context,
                            _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        if tie.span != .end {
            context.openTies.append(tie.ident)
        }

        try _walk(tie.body, &context, &inProgressVariableNames)

        if tie.span != .begin {
            context.endTie(tie.ident)
        }
    }

    // Every tag goes through `_handleTag`, which reads a `\slur` in both its
    // `.whole` bracket form and its open-span `Begin`/`End` form, and an
    // articulation, ornament, fingering or breath mark whether it wraps its
    // notes in a body or precedes the note it marks.
    private func _walk(_ symbols: [GMNSymbol],
                       _ context: inout Guido.Importer.Context,
                       _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        for symbol in symbols {
            switch symbol {
            case let .chord(chord):
                try Self._handleChord(chord, &context)

            case let .note(note):
                try Self._handleNote(note, &context)

            case let .rest(rest):
                try Self._handleRest(rest, &context)

            case .tablature:
                throw Guido.Error.unsupportedEvent(symbol)

            case let .tag(tag):
                try _handleTag(tag, &context, &inProgressVariableNames)

            case let .variable(name):
                try _expandVariable(name, &context, &inProgressVariableNames)
            }
        }
    }

    // A tag that means nothing by itself: the notes in its body, or, with
    // none, an end to any tie.
    private func _walkWrapper(_ tag: GMNTag,
                              _ context: inout Guido.Importer.Context,
                              _ inProgressVariableNames: inout Set<GMNVariable.Name>) throws(Guido.Error) {
        guard tag.body.isEmpty
        else { try _walk(tag.body, &context, &inProgressVariableNames); return }

        try context.flushPendingNote()

        context.tieArmed = false
    }
}
