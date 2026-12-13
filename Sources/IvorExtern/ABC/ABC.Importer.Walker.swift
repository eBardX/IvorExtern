// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorInstrument
internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiNumbers

private import XestiTools

// Routes one tune's body into one `[Item]` stream per voice (ported from
// upstream's own voice-routing pass), builds each voice's repeat/parts
// replay order via `ABC.Importer.Plan`, and streams that order once,
// delegating duration/tuplet/broken-rhythm resolution to
// `ABC.Importer.Rhythm`, written- and sounding-pitch resolution to
// `ABC.Importer.PitchFolder` (a fixed `transpose=`/`octave=`/ottava fold —
// this importer has always walked an already playback-optimized result, so
// folding is baseline behavior, not new), and `m:` macro expansion to
// `ABC.Importer.MacroTable`.
//
// Ties and broken rhythm both need a look at the symbol *after* the one just
// built — a tie may or may not continue into the next matching note/chord;
// a `>`/`<` marker rescales the note/chord that already preceded it. Both
// are handled by deferring a just-built note/chord/rest in `Context`'s
// `pendingEvent` until the walker knows what follows, exactly the
// one-step-deferred-commit shape Guido's own tie handling uses —
// extended here to also gate `currentBeatTime`'s advance, since a
// broken-rhythm marker retroactively changes how long the pending event
// actually sounds. Bar lines and variant-ending markers are deliberately
// *not* flush triggers: upstream drops both from its event stream before its
// own tie-coalescing pass ever runs, so a tie legitimately spans a bar line
// or a non-matching ending's boundary. Every other item — a field, in
// particular — does flush, since those remain in upstream's stream through
// its coalescing pass and are only dropped afterward. The exception is an
// `M:` field, which is written just after a bar line, so a tie spans it as
// it spans the bar line (see `_apply(_:_:)`).
extension ABC.Importer {

    // MARK: Internal Nested Types

    internal struct Walker {

        // MARK: Internal Initializers

        internal init() {
        }

        // MARK: Internal Instance Properties

        internal let pitchFolder = PitchFolder()
        internal let rhythm = Rhythm()

        // MARK: Private Nested Types

        private struct Accumulator {

            // MARK: Fileprivate Instance Properties

            fileprivate var identity: ABC.Voice?
            fileprivate var items: [ABC.Importer.Item] = []
        }

        // Which way a hairpin decoration ramps. Not exposed beyond this file —
        // ABC has no typed AST payload for a hairpin the way Guido's
        // `GMNDynamicRamp` does, so this exists solely to drive `_shifted(_:direction:)`.
        private enum DynamicRampDirection {
            case crescendo
            case diminuendo
        }

        // MARK: Private Instance Properties

        private let macroTable = MacroTable()
    }
}

// MARK: -

extension ABC.Importer.Walker {

    // MARK: Internal Instance Methods

    // Each tone is tied on its own (see `ABC.Importer.Context.heldTies`). A
    // note or chord tied as a whole to a matching one has already merged
    // with it (see `_considerTie(_:_:)`), so this is what keeps a tie on one
    // tone of a chord (`[C-E] [CG]`), or one that a decoration or field
    // interrupts.
    internal func commitPending(_ context: inout ABC.Importer.Context) throws(ABC.Error) {
        guard let pending = context.pendingEvent
        else { return }

        let extras: Extras? = pending.extras.isEmpty ? nil : Extras(elements: pending.extras)
        let notes: [(note: ABC.Note, tie: ABCTie?)] = switch pending.event {
        case let .chord(chord):
            chord.notes.map { ($0, $0.tie ?? chord.tie) }

        case let .note(note):
            [(note, note.tie)]

        case .rest:
            []
        }

        var tones: [HeldTies.Tone] = []
        let pitches = try notes.map { note, _ throws(ABC.Error) in try convertToStandardPitch(note.pitch) }
        let lowest = pitches.min()

        for ((note, tie), pitch) in zip(notes, pitches) {
            let duration = try convertToBeatDuration(note.duration)

            tones.append(HeldTies.Tone(attack: pending.attack,
                                       duration: duration,
                                       extras: extras,
                                       isTied: tie != nil,
                                       ornamentation: pending.ornaments.ornamentation(isLowest: pitch == lowest,
                                                                                      duration: duration),
                                       pitch: pitch))
        }

        context.heldTies.commit(tones, into: &context.noteTable)

        let advance = try convertToBeatDuration(rhythm.advanceDuration(pending.event))

        //
        // A rest's fermata is a mark over the rest.
        //
        if case .rest = pending.event,
           pending.ornaments.fermata {
            Self.addFermataMark(at: pending.attack, span: advance, &context)
        }

        context.lastEvent = (pending.attack, advance)
        context.advance(advance)
        context.pendingEvent = nil
    }

    // Routes `tune`'s body into one voice per declared `V:` id (plus the
    // always-present implicit voice), each voice's own item stream prefixed
    // by `fileHeader` and `tune.header`'s own non-`V:` entries — the same
    // header-then-body event prefixing upstream performs for every voice,
    // folded here into ordinary item processing rather than a separate
    // seed-state pass, so a header `K:`/`M:`/`L:`/`Q:` field is resolved by
    // exactly the same code path as its mid-body counterpart.
    internal func walk(_ tune: ABCTune,
                       fileHeader: [ABCHeaderEntry]) throws(ABC.Error) -> [(identity: ABC.Voice?, context: ABC.Importer.Context)] {
        let accumulators = Self._routed(tune, fileHeader: fileHeader)
        var results: [(identity: ABC.Voice?, context: ABC.Importer.Context)] = []
        var nextArpeggioGroup: UInt = 1

        for accumulator in accumulators {
            let plan = ABC.Importer.Plan(items: accumulator.items)
            let context = try _walk(accumulator.items,
                                    plan.ranges(),
                                    voiceClef: accumulator.identity?.clef,
                                    firstArpeggioGroup: nextArpeggioGroup)

            nextArpeggioGroup = context.nextArpeggioGroup
            results.append((identity: accumulator.identity, context: context))
        }

        return results
    }

    // MARK: Private Type Properties

    // Off-scale-but-still-dynamic accent words MusicXML's own fixed-case
    // dynamics enumeration also names (`sf`, `sfz`, `fz`, `rf`, `rfz`, and
    // near-spellings) — these stay on the `dynamicMark` path in
    // `_handleDecoration(_:_:)` rather than routing to the Tier 1/catch-all
    // articulation vocabulary, since they genuinely are dynamics markings,
    // just not one of `Dynamic`'s ten named levels.
    private static let dynamicMarkWords: Set<String> = ["sf", "sfz", "sfzp", "sffz", "fz", "rf", "rfz", "ffz"]

    // The ten standard dynamic levels `convertToDynamic(_:)` recognizes, in
    // rising order, so a hairpin's one-step shift can locate its starting
    // level and move to its neighbor.
    private static let dynamicScale: [Dynamic] = [.pppp, .ppp, .pp, .p, .mp, .mf, .f, .ff, .fff, .ffff]

    // MARK: Private Type Methods

    // A hairpin's own two endpoints, since it carries only a direction and
    // no target level, are the level in effect when it opens and one step
    // further along `dynamicScale` in that direction — the same "just get
    // louder/softer from here" reading a performer gives a bare hairpin
    // with no `f`/`p` written at its point. An explicit dynamics decoration
    // written between the pair still lands its own, separate event at its
    // own beat, and `DynamicMap`'s linear interpolation threads straight
    // through it. `pending` is `nil` when a close arrives with no matching
    // open, and the endpoints collapse to nothing when a hairpin opens and
    // closes at the same beat — both are silently skipped, since there is no
    // span left to glide across.
    private static func _closeDynamicRamp(_ pending: (beatTime: BeatTime, dynamic: Dynamic)?,
                                          direction: DynamicRampDirection,
                                          endBeatTime: BeatTime,
                                          _ context: inout ABC.Importer.Context) {
        guard let pending,
              endBeatTime != pending.beatTime
        else { return }

        let endDynamic = _shifted(pending.dynamic, direction: direction)

        context.dynamicEvents.append(ABC.Importer.Context.DynamicEvent(beatTime: pending.beatTime,
                                                                       dynamic: pending.dynamic,
                                                                       kind: .rampBoundary))
        context.dynamicEvents.append(ABC.Importer.Context.DynamicEvent(beatTime: endBeatTime,
                                                                       dynamic: endDynamic,
                                                                       kind: .rampBoundary))

        context.lastDynamic = endDynamic
    }

    private static func _merged(_ existing: ABC.Voice?,
                                _ voice: ABC.Voice) -> ABC.Voice {
        guard let existing
        else { return voice }

        return ABC.Voice(id: voice.id,
                         clef: voice.clef ?? existing.clef,
                         properties: existing.properties.merging(voice.properties) { _, new in new }).require()
    }

    // Routes `tune`'s body into one accumulator per voice, mirroring
    // upstream's own voice router: the implicit voice always exists (index
    // 0), a `V:` field (header or inline) merges into that id's declared
    // identity and, in the body, switches which accumulator subsequent
    // items land in. A body `%%MIDI program` or `%%MIDI voice` directive
    // becomes an item, so that the walk can time it; every other directive
    // is dropped (the importer finds those itself, untimed).
    private static func _routed(_ tune: ABCTune,
                                fileHeader: [ABCHeaderEntry]) -> [Accumulator] {
        var accumulators: [Accumulator] = []
        var indexByID: [ABC.Voice.ID?: Int] = [:]
        var currentID: ABC.Voice.ID?

        func index(for id: ABC.Voice.ID?) -> Int {
            if let existing = indexByID[id] {
                return existing
            }

            let newIndex = accumulators.count

            accumulators.append(Accumulator())
            indexByID[id] = newIndex

            return newIndex
        }

        func applyVoiceField(_ voice: ABC.Voice,
                             activating: Bool) {
            let idx = index(for: voice.id)

            accumulators[idx].identity = _merged(accumulators[idx].identity, voice)

            if activating {
                currentID = voice.id
            }
        }

        _ = index(for: nil)

        // Every voice, not just the implicit one, sees the file and tune
        // header's own fields first — mirroring header content being
        // prefixed onto *every* voice's stream upstream — so a header
        // `L:`/`K:` seeds every voice's `Context` identically, including a
        // voice that isn't even declared until partway through the body.
        var headerItems: [ABC.Importer.Item] = []

        for entry in fileHeader + tune.header {
            guard case let .field(field) = entry
            else { continue }

            if case let .voice(voice) = field {
                applyVoiceField(voice, activating: false)
            } else {
                headerItems.append(.field(field))
            }
        }

        for entry in tune.body {
            switch entry {
            case let .directive(directive):
                accumulators[index(for: currentID)].items += isInstrumentDirective(directive) ? [.directive(directive)] : []

            case let .field(.voice(voice)):
                applyVoiceField(voice, activating: true)

            case let .field(field):
                accumulators[index(for: currentID)].items.append(.field(field))

            case let .symbols(symbols):
                for symbol in symbols {
                    switch symbol {
                    case let .inlineField(.voice(voice)):
                        applyVoiceField(voice, activating: true)

                    case let .inlineField(field):
                        accumulators[index(for: currentID)].items.append(.field(field))

                    default:
                        accumulators[index(for: currentID)].items.append(.symbol(symbol))
                    }
                }
            }
        }

        for index in accumulators.indices {
            accumulators[index].items.insert(contentsOf: headerItems, at: 0)
        }

        return accumulators
    }

    // One step along `dynamicScale` in the given direction, clamped at
    // either end — a hairpin beyond `!ffff!` stays `!ffff!`, one beyond
    // `!pppp!` stays `!pppp!`, rather than producing no shift at all.
    private static func _shifted(_ dynamic: Dynamic,
                                 direction: DynamicRampDirection) -> Dynamic {
        guard let index = dynamicScale.firstIndex(of: dynamic)
        else { return dynamic }

        let shift = direction == .crescendo ? 1 : -1
        let clampedIndex = min(max(index + shift, 0), dynamicScale.count - 1)

        return dynamicScale[clampedIndex]
    }

    // MARK: Private Instance Methods

    // A bar starts here in the meter in force, if there is one (see
    // `_fieldBeatTime(_:)` for where).
    private func _addBarline(_ extras: Extras?,
                             _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        guard let meter = context.meter.flatMap(convertToMeter)
        else { return }

        try context.barlines.append((_fieldBeatTime(context), meter, extras))
    }

    // An `M:` or `K:` field is the one kind of field that doesn't flush
    // `pendingEvent`: it can be written between a note and its tied
    // continuation (after a bar line, or at a key change), and the note has
    // to stay pending to merge with it. An `M:` field starts a bar where it's
    // written (see `_addBarline(_:)`).
    private func _apply(_ field: ABCField,
                        _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        switch field {
        case let .key(keySignature):
            try context.applyKey(keySignature,
                                 clef: pitchFolder.clef(from: keySignature),
                                 at: _fieldBeatTime(context))

            return

        case let .meter(meter):
            context.meter = meter

            if !context.hasExplicitUnitNoteLength {
                context.unitNoteLength = rhythm.defaultUnitNoteLength(meter)
            }

            try _addBarline(convertToMeterExtras(meter), &context)

            return

        default:
            break
        }

        try commitPending(&context)

        switch field {
        case let .macro(macro):
            context.macros.append(macro)

        case let .tempo(tempo):
            if let converted = convertToTempo(tempo) {
                context.tempoEvents.append((beatTime: context.currentBeatTime,
                                            tempo: converted,
                                            text: tempo.text?.nilIfEmpty))
            }

        case let .unitNoteLength(length):
            context.unitNoteLength = (length.numerator, length.denominator)
            context.hasExplicitUnitNoteLength = true

        case let .userDefined(userSymbol):
            context.shorthands[userSymbol.shorthand] = userSymbol.definition

        default:
            break
        }
    }

    // The new event's attack time can only be known *after* any commit
    // below, since committing the still-pending event is what advances
    // `context.currentBeatTime` past it — computing the attack up front,
    // before knowing whether this event ties onto (rather than replaces)
    // the pending one, would stamp every non-tying event with whatever time
    // was current before its predecessor had even been timed.
    private func _considerTie(_ event: ABC.Event,
                              _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        if case .rest = event {
            Self.moveGraceAfterPending(&context)
        }

        if context.tieArmed,
           let pending = context.pendingEvent,
           let merged = rhythm.merged(pending.event, event) {
            var ornaments = pending.ornaments

            ornaments.absorb(context.stagedOrnaments)
            context.pendingEvent = ABC.Importer.PendingEvent(attack: pending.attack,
                                                             event: merged,
                                                             extras: pending.extras,
                                                             ornaments: ornaments)
        } else if let marks = context.pendingTwoNoteTremolo,
                  let pending = context.pendingEvent,
                  let joined = try Self.joinedTwoNoteTremolo(pending, event, marks: marks, staged: context.stagedOrnaments) {
            context.pendingEvent = joined
        } else {
            var ornaments = context.stagedOrnaments
            var carried = ABC.Importer.Ornaments()

            //
            // A rest takes no grace figure: one with no note before it waits for the next note.
            //
            if case .rest = event {
                carried.graceBefore = ornaments.graceBefore
                ornaments.graceBefore = nil
            }

            try commitPending(&context)
            context.pendingEvent = ABC.Importer.PendingEvent(attack: context.currentBeatTime,
                                                             event: event,
                                                             extras: context.pendingNoteExtras,
                                                             ornaments: ornaments)
            context.pendingNoteExtras = []
            context.stagedOrnaments = carried
            context.pendingTwoNoteTremolo = nil
            context.tieArmed = event.tie != nil

            return
        }

        context.pendingTwoNoteTremolo = nil
        context.stagedOrnaments = ABC.Importer.Ornaments()
        context.tieArmed = event.tie != nil
    }

    // Where a field that leaves `pendingEvent` alone (see `_apply(_:_:)`)
    // takes effect. The note or chord still pending has already been
    // written, so that's where it ends, not `currentBeatTime` (which it
    // hasn't advanced yet).
    private func _fieldBeatTime(_ context: ABC.Importer.Context) throws(ABC.Error) -> BeatTime {
        guard let pending = context.pendingEvent
        else { return context.currentBeatTime }

        return try pending.attack + convertToBeatDuration(rhythm.advanceDuration(pending.event))
    }

    private func _handleChord(_ chord: ABCChord,
                              _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        let combinedScale = rhythm.multiplied(rhythm.consumedScale(&context),
                                              (chord.length.numerator, chord.length.denominator))
        var notes: [ABC.Note] = []

        for note in chord.notes {
            let writtenPitch = pitchFolder.resolvedWrittenPitch(note.pitch, &context)
            let foldedPitch = try soundingPitch(writtenPitch, context)
            let duration = ABC.Duration(written: note.length, unitNoteLength: context.unitNoteLength) * combinedScale

            notes.append(ABC.Note(duration: duration, pitch: foldedPitch, tie: note.tie))
        }

        try _considerTie(.chord(ABC.Chord(notes: notes, tie: chord.tie)), &context)
    }

    // A dynamics decoration (`!mf!`, `!ff!`, …) is an instant change, so it
    // gets `.step`. `!<(!`/`!<)!` (crescendo) and `!>(!`/`!>)!` (diminuendo)
    // hairpins pair by direction alone — ABC decorations carry no
    // identifier the way Guido's `\crescBegin:1`/`\crescEnd:1` do — so at
    // most one hairpin of each direction can be open at a time; opening a
    // second of the same direction before the first closes silently
    // replaces it. The alternate spelled-out names (`crescendo(`,
    // `diminuendo)`, …) are recognized case-insensitively alongside the
    // symbolic ones. Flushes `pendingEvent` first, like `_apply(_:_:)` does:
    // a *closing* hairpin marker is written right after the notes it covers,
    // so `context.currentBeatTime` has to reflect them — but they may still
    // be sitting in `pendingEvent`, undecided until the walk sees whether the
    // next item ties onto them, unless this flushes them itself. abcm2ps's
    // `!ped!` and `!ped-up!` become sustain-pedal entries rather than
    // articulations.
    private func _handleDecoration(_ decoration: ABCDecoration,
                                   _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        //
        // A two-note tremolo's mark sits between its notes, so the note before it stays pending
        // until the note after it joins it (see `_considerTie(_:_:)`).
        //
        if let marks = Self.twoNoteTremoloMarks(decoration.name) {
            context.pendingTwoNoteTremolo = marks

            return
        }

        try commitPending(&context)

        if Self.stageOrnament(decoration.name, &context) {
            return
        }

        if let dynamic = convertToDynamic(decoration.name) {
            context.dynamicEvents.append(ABC.Importer.Context.DynamicEvent(beatTime: context.currentBeatTime,
                                                                           dynamic: dynamic,
                                                                           kind: .step))

            context.lastDynamic = dynamic

            return
        }

        if let articulation = convertToArticulationExtra(decoration.name) {
            context.pendingNoteExtras.append(articulation)

            return
        }

        switch decoration.name.stringValue.lowercased() {
        case "<(",
             "crescendo(":
            context.pendingCrescendo = (beatTime: context.currentBeatTime, dynamic: context.lastDynamic)

        case "<)",
             "crescendo)":
            Self._closeDynamicRamp(context.pendingCrescendo,
                                   direction: .crescendo,
                                   endBeatTime: context.currentBeatTime,
                                   &context)

            context.pendingCrescendo = nil

        case ">(",
             "diminuendo(":
            context.pendingDiminuendo = (beatTime: context.currentBeatTime, dynamic: context.lastDynamic)

        case ">)",
             "diminuendo)":
            Self._closeDynamicRamp(context.pendingDiminuendo,
                                   direction: .diminuendo,
                                   endBeatTime: context.currentBeatTime,
                                   &context)

            context.pendingDiminuendo = nil

        // abcm2ps's damper-pedal marks (not in the ABC 2.1 standard): the
        // pedal goes down or up at the note they decorate.
        case "ped":
            context.sustainTable.insert(time: context.currentBeatTime,
                                        level: .down)

        case "ped-up":
            context.sustainTable.insert(time: context.currentBeatTime,
                                        level: .up)

        default:
            if Self.dynamicMarkWords.contains(decoration.name.stringValue.lowercased()) {
                context.dynamicEvents.append(ABC.Importer.Context.DynamicEvent(beatTime: context.currentBeatTime,
                                                                               dynamic: context.lastDynamic,
                                                                               kind: .step,
                                                                               mark: decoration.name.stringValue))
            } else {
                context.pendingNoteExtras.append(Extra(name: Extra.articulation.name,
                                                       values: [.string(decoration.name.stringValue)]))
            }
        }
    }

    private func _handleNote(_ note: ABCNote,
                             _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        let scale = rhythm.consumedScale(&context)
        let writtenPitch = pitchFolder.resolvedWrittenPitch(note.pitch, &context)
        let foldedPitch = try soundingPitch(writtenPitch, context)
        let duration = ABC.Duration(written: note.length, unitNoteLength: context.unitNoteLength) * scale

        try _considerTie(.note(ABC.Note(duration: duration, pitch: foldedPitch, tie: note.tie)), &context)
    }

    private func _handleRest(_ rest: ABCRest,
                             _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        let scale = rhythm.consumedScale(&context)
        let base: ABC.Duration = switch rest {
        case let .multiMeasure(_, measureCount):
            rhythm.measureDuration(context.meter) * (measureCount.uintValue, 1)

        case let .regular(_, length):
            ABC.Duration(written: length, unitNoteLength: context.unitNoteLength)
        }

        try _considerTie(.rest(ABC.Rest(duration: base * scale)), &context)
    }

    private func _process(_ item: ABC.Importer.Item,
                          _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        switch item {
        case let .directive(directive):
            try context.instrumentDirectives.append((beatTime: _fieldBeatTime(context), directive: directive))

        case let .field(field):
            try _apply(field, &context)

        case let .symbol(symbol):
            try _process(symbol, &context)
        }
    }

    // Every case here that can never reach the note table (attachments,
    // grace notes, beam-breaks, voice overlays, typesetting spacers) is a
    // deliberate no-op. A redefinable shorthand resolves through
    // `context.shorthands` to the decoration it stands for, then takes the
    // same path as that decoration written out longhand; one mapped to an
    // annotation, or not mapped at all, is dropped like any annotation. Bar lines and variant endings are
    // also no-ops for the note table but do carry state effects — see the
    // type-level comment on why neither flushes `pendingEvent`.
    private func _process(_ symbol: ABCSymbol,
                          _ context: inout ABC.Importer.Context) throws(ABC.Error) {
        switch symbol {
        case .annotation,
             .beamBreak,
             .chordSymbol,
             .inlineField,
             .spacer,
             .variantEnding:
            break

        case .barLine:
            try endOverlays(&context)

            context.barAccidentals = [:]

            try Self.attachToBarLine(&context, rhythm: rhythm)
            try _addBarline(nil, &context)

            context.barStart = try _fieldBeatTime(context)

        case let .brokenRhythm(marker):
            if let pending = context.pendingEvent {
                context.pendingEvent = ABC.Importer.PendingEvent(attack: pending.attack,
                                                                 event: rhythm.rescaled(pending.event,
                                                                                        by: rhythm.brokenRhythmFactor(marker, isLeft: true)),
                                                                 extras: pending.extras,
                                                                 ornaments: pending.ornaments)
            }

            context.pendingBrokenRhythmRight = rhythm.brokenRhythmFactor(marker, isLeft: false)

        case let .chord(chord):
            try _handleChord(chord, &context)

        case let .decoration(decoration):
            try _handleDecoration(decoration, &context)

        case let .graceNotes(graceNotes):
            //
            // A grace group between tied notes breaks the tie.
            //
            if context.tieArmed {
                try commitPending(&context)
                context.heldTies.end(in: &context.noteTable)
                context.tieArmed = false
            }

            try handleGraceNotes(graceNotes, &context)

        case let .note(note):
            try _handleNote(note, &context)

        case .overlay:
            try beginOverlay(&context)

        case let .rest(rest):
            try _handleRest(rest, &context)

        case .shorthand(.dot):
            context.pendingNoteExtras.append(.staccato)

        case let .shorthand(shorthand):
            if case let .decoration(decoration) = context.shorthands[shorthand] {
                try _handleDecoration(decoration, &context)
            }

        case .slur(.endDotted),
             .slur(.endRegular):
            // The note this slur ends is still sitting in `pendingEvent`
            // (a `)` is written immediately after it, and neither this case
            // nor its siblings flush) — appended directly to the
            // pending note's own extras, unlike `slurStart`/the shorthand/
            // decoration cases, which stage onto `pendingNoteExtras`
            // for the *next* note since their marker precedes it.
            if let pending = context.pendingEvent {
                context.pendingEvent = ABC.Importer.PendingEvent(attack: pending.attack,
                                                                 event: pending.event,
                                                                 extras: pending.extras + [.slurEnd],
                                                                 ornaments: pending.ornaments)
            }

        case .slur(.startDotted),
             .slur(.startRegular):
            context.pendingNoteExtras.append(.slurStart)

        case let .tuplet(tuplet):
            let resolved = rhythm.resolvedTuplet(tuplet, meter: context.meter)

            context.pendingTuplet = (resolved.beatCount, resolved.noteCount, resolved.affectedCount)
        }
    }

    // Streams `ranges` over `items` once, checking for an active macro
    // match at every symbol position before falling back to ordinary
    // resolution. A matched macro's expansion is fed through the same
    // per-symbol resolution (not re-checked for further macro matches, to
    // keep expansion single-pass), exactly as upstream's own body-symbol
    // walk does.
    private func _walk(_ items: [ABC.Importer.Item],
                       _ ranges: [Range<Int>],
                       voiceClef: ABCClef?,
                       firstArpeggioGroup: UInt) throws(ABC.Error) -> ABC.Importer.Context {
        var context = ABC.Importer.Context()

        context.activeClef = voiceClef
        context.recordTransposition(at: .zero)
        context.nextArpeggioGroup = firstArpeggioGroup

        for range in ranges {
            var index = range.lowerBound

            while index < range.upperBound {
                if case .symbol = items[index] {
                    var lookahead: [ABCSymbol] = []
                    var scan = index

                    while scan < range.upperBound, case let .symbol(symbol) = items[scan] {
                        lookahead.append(symbol)
                        scan += 1
                    }

                    if let match = macroTable.findMatch(lookahead, 0, context.macros) {
                        for expandedSymbol in try macroTable.expand(match) {
                            try _process(expandedSymbol, &context)
                        }

                        index += match.consumedCount
                        continue
                    }
                }

                try _process(items[index], &context)
                index += 1
            }
        }

        //
        // Decorations left at the very end belong to the last event, as before a bar line.
        //
        try endOverlays(&context)
        try Self.attachToBarLine(&context, rhythm: rhythm)
        try commitPending(&context)
        context.heldTies.end(in: &context.noteTable)

        for index in context.overlays.keys where index > 0 {
            if var overlay = context.overlays[index] {
                overlay.heldTies.end(in: &overlay.noteTable)
                context.overlays[index] = overlay
            }
        }

        return context
    }
}
