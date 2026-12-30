// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorABC
internal import IvorInstrument
internal import IvorModel

private import IvorGeneralMIDI
private import IvorMIDI
private import IvorTiming
private import IvorTuning
private import XestiNumbers
private import XestiTools

extension ABC {

    // MARK: Internal Nested Types

    // Not a namespace: `ExporterProtocol`'s instance members live in the
    // following extension, invisible to this check from here.
    // swiftformat:disable:next enumNamespaces
    internal struct Exporter {
    }
}

// MARK: -

extension ABC.Exporter {

    // MARK: Internal Type Properties

    internal static let midiDirectiveName = ABCDirective.Name(stringValue: "MIDI").require()
    internal static let programKeyword    = "program"

    // MARK: Internal Instance Methods

    internal func convert(_ work: Work,
                          workIndex: Int? = nil,
                          options: ExportOptions = .default,
                          warnings: WarningCollector = WarningCollector()) throws(ABC.Error) -> ABCTune {
        do {
            return try Self._convert(work: work, options: options) { warnings.add($0, workIndex: workIndex) }
        } catch let error as any EnhancedError {
            throw ABC.Error.convertFailure(error)
        } catch {
            throw ABC.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Properties

    private static let scoreDirectiveName = ABCDirective.Name(stringValue: "score").require()

    // MARK: Private Type Methods

    private static func _boundaries(tones: [ExportTone],
                                    barTimes: Set<ScoreTime>,
                                    otherTimes: [ScoreTime],
                                    endTime: ScoreTime) -> [ScoreTime] {
        var boundaries: Set<ScoreTime> = [.zero, endTime]

        for barTime in barTimes {
            boundaries.insert(barTime)
        }

        for time in otherTimes where time < endTime {
            boundaries.insert(time)
        }

        for tone in tones {
            boundaries.insert(tone.attack)
            boundaries.insert(tone.end)
        }

        return boundaries.sorted()
    }

    private static func _convert(work: Work,
                                 options: ExportOptions,
                                 report: (ExternWarning.Kind) -> Void) throws(ABC.Error) -> ABCTune {
        guard case let .standardScore(unstatedParts, tempoMap, meterTable, keyTable) = work.content.cases
        else {
            guard work.pitchNotation == .standard
            else { throw ABC.Error.unsupportedPitchNotation(work.pitchNotation) }

            throw ABC.Error.unsupportedTimeBasis(work.timeBasis)
        }

        let parts = unstatedParts.map { markingPlayedLevels(of: ExportLayout.statingClefs(of: $0, in: work)) }

        let bars = exportBars(meterTable,
                              through: work.scoreTimeRange?.upperBound ?? .zero)
        let layouts = parts.map { ExportLayout(part: $0, in: work) }
        let voiceGroups = zip(layouts, parts).map { $0.voiceParts(of: $1) }
        let concertVoices = voiceGroups.flatMap(\.self)
        let layout = voiceLayout(parts: parts, in: work)
        let voices = try writtenVoices(concertVoices,
                                       clefs: layout.clefs,
                                       hidesRests: layouts.flatMap(\.voices).map(\.hidesRests),
                                       in: work,
                                       concertKeyTable: keyTable)
        let header = _makeHeader(work: work,
                                 voices: voices,
                                 voiceLayout: layout,
                                 tempoMap: tempoMap,
                                 firstBar: bars.first,
                                 keyTable: keyTable)
        let body = try _makeBody(voices: voices,
                                 clefs: layout.clefs,
                                 work: work,
                                 sharedRolls: RollKey.sharedRolls(inGroups: voiceGroups),
                                 bars: bars,
                                 concertKeyTable: keyTable,
                                 eighthsInPairs: options.beamsEighthsInPairs,
                                 report: report)

        for bar in bars where bar.isMeterWritten && bar.meter.terms.count > 1 {
            report(.mergedMeter)
        }

        for _ in parts.flatMap(NonArpeggioBracket.brackets) {
            report(.droppedNonArpeggiate)
        }

        guard let tune = ABCTune(header: header,
                                 body: body)
        else { throw ABC.Error.noWorksToExport }

        return tune
    }

    // Tier 1 flags convert through `convertToABCDecorationName(_:)`; the
    // `articulation` catch-all writes its own literal text back out
    // verbatim (the same free-text round trip its own import side reads).
    // `fingering` has no ABC representation to write to at all — per the
    // candidates doc's own finding, ABC has no native fingering decoration
    // — so a `fingering` extra is silently dropped on export, same as
    // today.
    private static func _decorationNames(_ elements: [Extra]) -> [ABCDecoration.Name] {
        elements.compactMap { element in
            if element.name == Extra.articulation.name,
               case let .string(text)? = element.values.first {
                return ABCDecoration.Name(stringValue: text)
            }

            return convertToABCDecorationName(element)
        }
    }

    // A dynamic map's shapes as decoration placements: a mark as a single
    // decoration, and a ramp as a `!crescendo(!`/`!crescendo)!` (or
    // diminuendo) hairpin pair spanning it, with the level at each end that
    // has one to write, since a hairpin alone carries none. A level that isn't
    // one of the ten standard ones gets the nearest one's name.
    private static func _dynamicAnnotations(_ dynamicMap: DynamicMap<ScoreTime>) -> [ScoreTime: [ABCDecoration.Name]] {
        var annotations: [ScoreTime: [ABCDecoration.Name]] = [:]

        func write(_ level: DynamicShape.Level?, at time: ScoreTime) {
            annotations[time, default: []] += [level?.name.flatMap { ABCDecoration.Name(stringValue: $0) }].compactMap(\.self)
        }

        for shape in DynamicShape.shapes(of: dynamicMap) {
            switch shape {
            case let .mark(time, level, mark):
                if let name = mark.flatMap({ ABCDecoration.Name(stringValue: $0) }) {
                    annotations[time, default: []].append(name)
                } else {
                    write(level, at: time)
                }

            case let .ramp(ramp):
                let name = ramp.direction == .crescendo ? "crescendo" : "diminuendo"

                write(ramp.startMark, at: ramp.start)
                annotations[ramp.start, default: []] += [ABCDecoration.Name(stringValue: name + "(")].compactMap(\.self)
                annotations[ramp.end, default: []] += [ABCDecoration.Name(stringValue: name + ")")].compactMap(\.self)
                write(ramp.endMark, at: ramp.end)
            }
        }

        return annotations
    }

    // The string fields after the title (see `ABC.Importer._makeInfo`
    // for the reverse mapping). Subtitles and alternate titles both
    // become later `T:` fields, ABC's only kind of secondary title
    // (§3.1.2); there is nothing to hold a parent work's title. ABC
    // has no dedication field either, so the dedication is an `N:`
    // field labeled as one (see `describeDedication(_:)`). A composer,
    // or a credit with no role, is a `C:` field, and a transcriber or
    // editor a `Z:` field; any other role is spelled out in a `C:`
    // field, which already holds free text such as "arr. J. Smith".
    // ABC's only rights field is `Z:abc-copyright`, which covers the
    // transcription (§3.1.10), so a notice with any other scope has
    // nowhere to go. A remark goes to the field its label names, to
    // `r:` when it has no label, and otherwise to `N:` with its label
    // spelled out. A field holds a single line, so line breaks become
    // spaces.
    private static func _infoFields(_ info: Work.Info) -> [ABCField] {
        var fields: [ABCField] = []

        func text(_ value: String) -> ABCText {
            ABCText(stringValue: singleLine(value)).require()
        }

        for title in info.subtitles + info.alternateTitles {
            fields.append(.tuneTitle(text(title)))
        }

        if let dedication = info.dedication {
            fields.append(.notes(text(describeDedication(dedication))))
        }

        for credit in info.credits {
            switch credit.role {
            case .composer,
                 nil:
                fields.append(.composer(text(credit.name)))

            case .editor:
                fields.append(.transcription(text("abc-edited-by " + credit.name)))

            case .transcriber:
                fields.append(.transcription(text(credit.name)))

            default:
                fields.append(.composer(text(describeCredit(credit))))
            }
        }

        for notice in info.rights where notice.scope == .transcription {
            fields.append(.transcription(text("abc-copyright " + notice.text)))
        }

        for remark in info.remarks {
            fields.append(_remarkField(remark, text(remark.text)))
        }

        return fields
    }

    // Decoration symbols (Tier 1 flags + the `articulation` catch-all) plus
    // a `(` slur-start marker, both written immediately before a note/
    // chord's own symbol(s), from the tones attacked there — never from a
    // tie-continuation.
    private static func _leadingArticulationSymbols(_ extrasList: [Extras?],
                                                    report: (ExternWarning.Kind) -> Void) -> [ABCSymbol] {
        let elements = chordWideElements(extrasList, report: report)
        var symbols: [ABCSymbol] = []

        for name in _decorationNames(elements) {
            if let decoration = ABCDecoration(name: name) {
                symbols.append(.decoration(decoration))
            }
        }

        if elements.contains(where: { $0.name == Extra.slurStart.name }) {
            symbols.append(.slur(.startRegular))
        }

        return symbols
    }

    //
    // A voice whose instrument transposes is written at written pitch, in its written keys,
    // with its transposition as `transpose=`: on its `V:` field and, where the written key
    // differs from the header's concert one, an inline `[K:…]` at the start of its body; or, for
    // a tune with no `V:` fields, on the header's `K:` (see `_makeHeader`). A later change of
    // transposition is an inline `[K:… transpose=…]`.
    //
    private static func _makeBody(voices: [WrittenVoice],
                                  clefs: [ABCClef?],
                                  work: Work,
                                  sharedRolls: [RollKey: Int],
                                  bars: [ExportBar],
                                  concertKeyTable: KeyTable<ScoreTime>,
                                  eighthsInPairs: Bool,
                                  report: (ExternWarning.Kind) -> Void) throws(ABC.Error) -> [ABCBodyEntry] {
        var body: [ABCBodyEntry] = []
        let needsVoiceFields = _needsVoiceFields(parts: voices.map(\.part))
        let concertFirstKey = concertKeyTable.first.flatMap { $0.time == .zero ? $0.key : nil }

        for (index, voice) in voices.enumerated() {
            if needsVoiceFields {
                body.append(.field(.voice(ABCVoice(id: voiceID(index: index)).require())))

                if convertToABCKeySignature(voice.firstKey) != convertToABCKeySignature(concertFirstKey) {
                    body.append(.symbols([.inlineField(.key(convertToABCKeySignature(voice.firstKey)))]))
                }
            }

            body += try _makePartBody(voice: voice,
                                      clefName: clefs[index]?.name,
                                      work: work,
                                      partIndex: index,
                                      bars: bars,
                                      sharedRolls: sharedRolls,
                                      eighthsInPairs: eighthsInPairs,
                                      report: report)
        }

        return body
    }

    // The `M:` field is the first bar's meter (see `exportBars(_:through:)`);
    // a later change is an inline field in the body. Likewise the `K:` field
    // is the key at time 0, or `K:C` if there's none (ABC requires
    // a `K:`), and a later one is an inline field in each voice.
    //
    // `parts` are the voices to write (see `ExportLayout.voiceParts(of:)`), and `voiceLayout`
    // each voice's clef (where its part has several voices, or a strand's hint gives one) and
    // the `%%score` that groups them, if any part has several.
    private static func _makeHeader(work: Work,
                                    voices: [WrittenVoice],
                                    voiceLayout: (clefs: [ABCClef?], score: String?),
                                    tempoMap: TempoMap,
                                    firstBar: ExportBar?,
                                    keyTable: KeyTable<ScoreTime>) -> [ABCHeaderEntry] {
        let parts = voices.map(\.part)
        var header: [ABCHeaderEntry] = [.field(.referenceNumber(ABCReferenceNumber(uintValue: 1).require())),
                                        .field(.tuneTitle(ABCText(stringValue: work.info.title ?? work.name).require()))]

        header += _infoFields(work.info).map { .field($0) }

        let timeSignature = firstBar.map { convertToABCTimeSignature($0.meter, $0.extras) } ?? .common

        header += [.field(.meter(timeSignature)),
                   .field(.unitNoteLength(ABCLength(numerator: 1,
                                                    denominator: 4).require()))]

        var tempoTextAtZero: String?

        for entry in tempoMap where entry.scoreTime == .zero {
            tempoTextAtZero = stringValue(entry.extras, .tempoText)
        }

        if let tempo = convertToABCTempo(tempoMap[.zero], text: tempoTextAtZero) {
            header.append(.field(.tempo(tempo)))
        }

        if let score = voiceLayout.score {
            header.append(.directive(ABCDirective(name: scoreDirectiveName, value: score)))
        }

        if _needsVoiceFields(parts: parts) {
            for index in parts.indices {
                header.append(.field(.voice(makeVoice(part: parts[index],
                                                      index: index,
                                                      count: parts.count,
                                                      clef: voiceLayout.clefs[index],
                                                      transpose: voices[index].firstTranspose))))
            }
        }

        let writesProgram = parts.contains { part in
            instrumentDirectives(part,
                                 work: work).contains { $0.1.value.hasPrefix(programKeyword + " ") }
        }

        if writesProgram {
            header.append(.directive(ABCDirective(name: midiDirectiveName, value: "programbase 1")))
        }

        let first = keyTable.first.flatMap { $0.time == .zero ? $0 : nil }

        if !_needsVoiceFields(parts: parts),
           let voice = voices.first,
           voice.firstTranspose != nil {
            header += convertToABCKeySignature(voice.firstKey, transpose: voice.firstTranspose).map { .field(.key($0)) }
        } else {
            header.append(.field(.key(convertToABCKeySignature(first?.key))))
        }

        return header
    }

    // Lays one part's notes onto the work's bars (see
    // `exportBars(_:through:)`): each piece (see `ExportSpeller`) is one
    // note, chord or rest; a note crossing a barline, or held across
    // another note's attack or release or a dynamic mark, splits into tied
    // pieces. Every bar sums to
    // its actual length, so a pickup or a short bar is written short. A bar whose meter is written (other than the
    // first, whose meter is the header's `M:`) starts with an inline `[M:…]`
    // field. See `writtenPieces(_:directiveTimes:report:)` for each
    // piece's length and tuplet marker, and `beamBreakTimes(_:barTimes:)` for
    // the spaces between beams. Only the sustain pedal is
    // written, as abcm2ps's `!ped!`/`!ped-up!` on the first note at or after
    // each change (see `pedalDecorations(_:)`). Harp pedals and muffles,
    // which ABC has no sign for, are written as text below the staff, one
    // annotation per line, on the first note or rest at or after their time
    // (see `harpAnnotationSymbols(_:through:index:)`).
    private static func _makePartBody(voice: WrittenVoice,
                                      clefName: ABCClef.Name?,
                                      work: Work,
                                      partIndex: Int,
                                      bars: [ExportBar],
                                      sharedRolls: [RollKey: Int],
                                      eighthsInPairs: Bool,
                                      report: (ExternWarning.Kind) -> Void) throws(ABC.Error) -> [ABCBodyEntry] {
        let part = voice.part
        let keyTable = voice.keyTable
        let transposes = voice.laterTransposes
        let tones = ExportTone.tones(of: part.mergedNoteTable)
        let annotations = _dynamicAnnotations(part.dynamicMap)
        let directives = instrumentDirectives(part, work: work)
        let pedalDecorations = pedalDecorations(part.pedals[.sustain])
        let harpAnnotations = harpAnnotations(part, keyTable: keyTable)
        let endTime = bars.last?.end ?? .zero
        let barTimes = Set(bars.dropFirst().map(\.start))
        let meterChanges = _meterChanges(bars)
        let slices = ExportSlice.slices(of: tones,
                                        at: _boundaries(tones: tones,
                                                        barTimes: barTimes,
                                                        otherTimes: keyTable.map(\.time) + transposes.keys + annotations.keys,
                                                        endTime: endTime))
        let fermataMarks = FermataMarkPlacements(part.markTable,
                                                 sliceStarts: Set(slices.map(\.start)),
                                                 barTimes: barTimes.union([endTime]),
                                                 report: report)
        var accidentals = AccidentalState(keyTable: keyTable,
                                          transposes: transposes,
                                          clefName: clefName)
        var entries: [ABCBodyEntry] = []
        var pending: [ABCSymbol] = []
        var carriedFigure: NoteTable<ScoreTime, Pitch>.GraceFigure?
        var directiveIndex = 0
        var harpIndex = 0
        var pedalIndex = 0

        func flush() {
            if pending.last == .beamBreak {
                pending.removeLast()
            }

            guard !pending.isEmpty
            else { return }

            entries.append(.symbols(pending))
            pending = []
        }

        let pieces = ExportSpeller.pieces(of: slices, in: bars, eighthsInPairs: eighthsInPairs)
        let beamBreakTimes = beamBreakTimes(pieces, barTimes: barTimes)
        let writtenPieces = writtenPieces(pieces,
                                          directiveTimes: directives.map(\.0),
                                          report: report)

        for writtenPiece in writtenPieces {
            let slice = writtenPiece.slice
            let start = slice.start

            pending += beamBreakTimes.contains(start) ? [.beamBreak] : []
            pending += meterChanges[start].map { [.inlineField(.meter($0))] } ?? []

            pending += accidentals.keyChangeSymbols(through: start)

            while directiveIndex < directives.count,
                  directives[directiveIndex].0 <= start {
                flush()
                entries.append(.directive(directives[directiveIndex].1))
                directiveIndex += 1
            }

            pending += (annotations[start] ?? []).compactMap { ABCDecoration(name: $0).map { .decoration($0) } }
            pending += harpAnnotationSymbols(harpAnnotations, through: start, index: &harpIndex)

            if !slice.tones.isEmpty {
                let attackedTones = slice.attackedTones
                let releasedTones = slice.releasedTones

                if !attackedTones.isEmpty {
                    pending += pedalSymbols(pedalDecorations, through: start, index: &pedalIndex)
                    pending += try graceSymbols(attackedTones,
                                                carried: carriedFigure,
                                                accidentals: &accidentals,
                                                report: report)
                    pending += ornamentSymbols(attackedTones,
                                               duration: writtenPiece.duration,
                                               hasFermataMark: fermataMarks.atStart[start] != nil,
                                               sharedRolls: sharedRolls,
                                               partIndex: partIndex,
                                               report: report)
                    pending += _leadingArticulationSymbols(attackedTones.map(\.extras), report: report)
                    carriedFigure = nil
                }

                pending += try _noteSymbols(writtenPiece,
                                            accidentals: &accidentals)

                pending += _trailingSlurEndSymbol(releasedTones.map(\.extras))

                //
                // ABC has no figure after a note: it graces the next note instead.
                //
                if let figure = releasedTones.lazy.compactMap(\.ornamentation?.graceAfter).first {
                    carriedFigure = figure
                    report(.movedFigureAfterNote)
                }
            } else {
                pending += _makeRestSymbols(writtenPiece,
                                            hasFermata: fermataMarks.atStart[start] != nil,
                                            isHidden: voice.hidesRests)
            }

            if fermataMarks.beforeBar[slice.end] != nil {
                pending.append(abcDecoration("fermata"))
            }

            if barTimes.contains(slice.end) {
                pending.append(.barLine(ABCBarLine(kind: .standard).require()))
                accidentals.startBar()
            }
        }

        pending.append(.barLine(ABCBarLine(kind: .end).require()))
        flush()

        return entries
    }

    // A rest never carries a tie, so it's just its tuplet marker, if it starts
    // a tuplet, and itself: an `x` if it's hidden. One with no length is left
    // out.
    private static func _makeRestSymbols(_ writtenPiece: WrittenPiece,
                                         hasFermata: Bool,
                                         isHidden: Bool) -> [ABCSymbol] {
        guard let length = writtenPiece.length
        else { return [] }

        return (hasFermata ? [abcDecoration("fermata")] : [])
            + (writtenPiece.tuplet.map { [.tuplet($0)] } ?? [])
            + [.rest(.regular(isHidden, length))]
    }

    // Each tone that continues past `slice` gets a tie of its own (`[C-E]`
    // ties only the C, §4.11); a chord whose every tone continues is also
    // tied as a whole (`[C-E-]-`). Each pitch is written relative to the key
    // signature and the bar's accidentals so far (see `AccidentalState`).
    private static func _makeSymbol(_ slice: ExportSlice,
                                    length: ABCLength,
                                    accidentals: inout AccidentalState) throws(ABC.Error) -> ABCSymbol {
        let noteLength = slice.tones.count == 1 ? length : ABCLength(numerator: 1).require()
        var notes: [ABCNote] = []

        for tone in slice.tones {
            try notes.append(ABCNote(pitch: accidentals.abcPitch(for: tone.pitch),
                                     length: noteLength,
                                     tie: slice.continues(tone) ? .regular : nil))
        }

        guard notes.count > 1
        else { return .note(notes[0]) }

        return .chord(ABCChord(notes: notes,
                               length: length,
                               tie: slice.isWhollyTied ? .regular : nil).require())
    }

    // The time signature of each bar after the first whose meter is written
    // (see `exportBars(_:through:)`), by the time it starts at.
    private static func _meterChanges(_ bars: [ExportBar]) -> [ScoreTime: ABCTimeSignature] {
        var meterChanges: [ScoreTime: ABCTimeSignature] = [:]

        for bar in bars.dropFirst() where bar.isMeterWritten {
            meterChanges[bar.start] = convertToABCTimeSignature(bar.meter, bar.extras)
        }

        return meterChanges
    }

    // A single, unnamed part is written as an implicit voice — no `V:`
    // field at all — matching how a real single-voice ABC tune is normally
    // written, and keeping that case round-trip-safe: an implicit voice
    // imports back as unnamed (see `ABCFunctions.determinePartName`), while
    // an explicit `V:` field's `id` becomes the imported name whenever it
    // has no name property of its own and isn't a bare voice number. A lone *named* part still needs its
    // `V:` field, since that's ABC's only place to record a part name.
    private static func _needsVoiceFields(parts: [Part<ScoreTime, Pitch>]) -> Bool {
        parts.count > 1 || parts.first.map { !$0.name.isEmpty } ?? false
    }

    // A note or chord, or a two-note tremolo written back as its two halves
    // (see `twoNoteTremoloSymbols(_:length:duration:accidentals:)`), after its
    // tuplet marker, if it starts a tuplet.
    private static func _noteSymbols(_ writtenPiece: WrittenPiece,
                                     accidentals: inout AccidentalState) throws(ABC.Error) -> [ABCSymbol] {
        guard let length = writtenPiece.length
        else { return [] }

        let slice = writtenPiece.slice
        let marker: [ABCSymbol] = writtenPiece.tuplet.map { [.tuplet($0)] } ?? []

        if slice.isTwoNoteTremolo {
            return try marker + twoNoteTremoloSymbols(slice,
                                                      length: length,
                                                      duration: writtenPiece.duration,
                                                      accidentals: &accidentals)
        }

        return try marker + [_makeSymbol(slice,
                                         length: length,
                                         accidentals: &accidentals)]
    }

    private static func _remarkField(_ remark: Remark,
                                     _ text: ABCText) -> ABCField {
        switch remark.label {
        case RemarkLabel.area:
            .area(text)

        case RemarkLabel.book:
            .book(text)

        case RemarkLabel.discography:
            .discography(text)

        case RemarkLabel.fileURL:
            .fileURL(text)

        case RemarkLabel.group:
            .group(text)

        case RemarkLabel.history:
            .history(text)

        case RemarkLabel.notes:
            .notes(text)

        case RemarkLabel.origin:
            .origin(text)

        case RemarkLabel.rhythm:
            .rhythm(text)

        case RemarkLabel.source:
            .source(text)

        case nil:
            .remark(text)

        default:
            .notes(ABCText(stringValue: singleLine(describeRemark(remark))).require())
        }
    }

    // A `)` slur-end marker, written immediately after a note/chord's own
    // symbol(s), from the tones released there.
    private static func _trailingSlurEndSymbol(_ extrasList: [Extras?]) -> [ABCSymbol] {
        _unionElements(extrasList).contains { $0.name == Extra.slurEnd.name } ? [.slur(.endRegular)] : []
    }

    // A chord's decoration/slur markers apply to the whole group in ABC's
    // own grammar (there's no per-note-within-a-chord decoration syntax),
    // so a chord's markers are the union across every member pitch's own
    // extras — a documented simplification for chords carrying different
    // per-note articulations, not a bug: a single-note event (the common
    // case) is unaffected.
    private static func _unionElements(_ extrasList: [Extras?]) -> [Extra] {
        extrasList.compactMap { $0?.elements }.flatMap { $0 }
    }
}

// MARK: - ExporterProtocol

extension ABC.Exporter: ExporterProtocol {

    // MARK: Internal Instance Properties

    internal var supportedOptions: Set<ExportOptions.Key> {
        [.beamsEighthsInPairs]
    }

    internal var writableFileFormats: [FileFormat] {
        [.abc]
    }

    // MARK: Internal Instance Methods

    // ABC is the one 1:N format — a tunebook holds many tunes — so, unlike
    // every other exporter in this module, `works` is never restricted to
    // exactly one.
    internal func write(works: [Work],
                        as fileFormat: FileFormat,
                        options: ExportOptions = .default,
                        warnings: WarningCollector = WarningCollector()) throws(ABC.Error) -> FileWrapper {
        switch fileFormat {
        case .abc:
            guard !works.isEmpty
            else { throw ABC.Error.noWorksToExport }

            let tunes = try works.enumerated().map { index, work throws(ABC.Error) in
                try convert(work, workIndex: index, options: options, warnings: warnings)
            }

            guard let tunebook = ABCTunebook(fileHeader: [],
                                             tunes: tunes)
            else { throw ABC.Error.noWorksToExport }

            let data = try ABC.Formatter().format(tunebook)

            return FileWrapper(regularFileWithContents: data)

        default:
            throw ABC.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension ABC.Exporter: Sendable {
}
