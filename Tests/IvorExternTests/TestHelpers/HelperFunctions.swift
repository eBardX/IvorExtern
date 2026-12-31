// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorABC
import IvorDKM
@testable import IvorExtern
import IvorGMN
import IvorInstrument
import IvorMIDI
import IvorModel
import IvorMXL
import IvorSMF
import IvorSMPTE
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

// Parses `text` as a minimal ABC tune body (`X:1`/`K:C` header prepended)
// and returns the flattened symbol stream from its first body line. Shared
// by any test that needs realistic `ABCSymbol` values without hand-building
// the AST.
internal func abcSymbols(from text: String,
                         sourceLocation: SourceLocation = #_sourceLocation) throws -> [ABCSymbol] {
    let (tunebook, _) = try ABC.BaseParser().parse(Data("X:1\nK:C\n\(text)\n".utf8))
    let tune = try #require(tunebook.tunes.first,
                            sourceLocation: sourceLocation)

    return tune.body.flatMap { entry -> [ABCSymbol] in
        guard case let .symbols(symbols) = entry
        else { return [] }

        return symbols
    }
}

// Parses `musicXML` as an uncompressed MusicXML document and returns its
// score-partwise content. Shared by any test that needs a realistic
// `MusicXML.Score` (`MXLScorePartwise`) without hand-building the AST.
internal func parseMusicXMLScore(_ musicXML: String,
                                 sourceLocation: SourceLocation = #_sourceLocation) throws -> MusicXML.Score {
    let data = Data(musicXML.utf8)
    let document = try MusicXML.Parser().parse(data,
                                               compressed: false)

    guard case let .scorePartwise(score) = document.content
    else {
        Issue.record("Expected a score-partwise document",
                     sourceLocation: sourceLocation)

        throw MusicXML.Error.unsupportedScoreFormat("opus")
    }

    return score
}

internal func notes(in part: Part<ScoreTime, Pitch>,
                    sourceLocation: SourceLocation = #_sourceLocation) -> [(attack: ScoreTime, duration: ScoreDuration, pitch: Pitch)] {
    var notes: [(attack: ScoreTime, duration: ScoreDuration, pitch: Pitch)] = []

    for note in part.mergedNoteTable {
        #expect(note.startPitch == note.endPitch,
                sourceLocation: sourceLocation)

        notes.append((note.attack, note.duration, note.startPitch))
    }

    return notes
}

internal func absoluteScoreParts(of work: Work) -> [Part<ScoreTime, Frequency>]? {
    guard case let .absoluteScore(parts, _, _, _) = work.content.cases
    else { return nil }

    return parts
}

internal func keyboardScoreParts(of work: Work) -> [Part<ScoreTime, NoteNumber>]? {
    guard case let .keyboardScore(parts, _, _, _) = work.content.cases
    else { return nil }

    return parts
}

internal func keyboardWallParts(of work: Work) -> [Part<WallTime, NoteNumber>]? {
    guard case let .keyboardWall(parts, _) = work.content.cases
    else { return nil }

    return parts
}

internal func standardScoreParts(of work: Work) -> [Part<ScoreTime, Pitch>]? {
    guard case let .standardScore(parts, _, _, _) = work.content.cases
    else { return nil }

    return parts
}

// Wraps `parts` in a minimal standard-score `Work`, with an empty `TempoMap`.
// Shared by every exporter test that only cares about a single format's
// note-level output, not tempo.
internal func standardScoreWork(parts: [Part<ScoreTime, Pitch>]) -> Work {
    Work(name: "Test",
         content: .standardScore(parts, TempoMap(), MeterTable(), KeyTable()),
         instruments: testInstruments(),
         defaultInstrumentID: vanillaID)
}

// Looks a part up by name rather than by index, so an ABC round trip stays
// resilient to part ordering. Used only by ABC-importing tests — see
// `ABCRoundTripTests`'s file comment for why `ABC.Importer.Walker`'s
// implicit "voice 0" accumulator never surfaces as a spurious extra part
// here.
internal func namedStandardPart(_ work: Work,
                                _ name: String,
                                sourceLocation: SourceLocation = #_sourceLocation) throws -> Part<ScoreTime, Pitch> {
    try #require(standardScoreParts(of: work)?.first { $0.name == name },
                 sourceLocation: sourceLocation)
}

internal func channelExtras(_ channel: Int) -> Extras {
    Extras(elements: [Extra(name: Extra.midiChannel.name, values: [.int(channel)])])
}

internal func decorations(in tune: ABCTune) -> [ABCDecoration] {
    symbols(in: tune).compactMap { symbol -> ABCDecoration? in
        guard case let .decoration(decoration) = symbol
        else { return nil }

        return decoration
    }
}

internal func symbols(in tune: ABCTune) -> [ABCSymbol] {
    tune.body.flatMap { entry -> [ABCSymbol] in
        guard case let .symbols(symbols) = entry
        else { return [] }

        return symbols
    }
}

internal func flatten(_ symbols: [GMNSymbol]) -> [GMNSymbol] {
    var result: [GMNSymbol] = []

    for symbol in symbols {
        result.append(symbol)

        switch symbol {
        case let .chord(chord):
            for segment in chord.segments {
                result += flatten(segment.symbols)
            }

        case let .tag(tag):
            result += flatten(tag.body)

        default:
            break
        }
    }

    return result
}

internal func instruments(in score: Guido.Score) -> [GMNInstrument] {
    symbols(in: score).compactMap { symbol -> GMNInstrument? in
        guard case let .tag(.instrument(instrument)) = symbol
        else { return nil }

        return instrument
    }
}

internal func intensities(in score: Guido.Score) -> [GMNIntensity] {
    symbols(in: score).compactMap { symbol -> GMNIntensity? in
        guard case let .tag(.intensity(intensity)) = symbol
        else { return nil }

        return intensity
    }
}

internal func symbols(in score: Guido.Score) -> [GMNSymbol] {
    score.voices.flatMap { flatten($0.symbols) }
}

internal func dynamicsItems(in score: MusicXML.Score) -> [MXLDynamics.Item] {
    directions(in: score).flatMap { direction in
        direction.kind.compactMap { kind -> [MXLDynamics.Item]? in
            guard case let .dynamics(marks) = kind.content
            else { return nil }

            return marks.flatMap(\.items)
        }.flatMap { $0 }
    }
}

internal func directions(in score: MusicXML.Score) -> [MXLDirection] {
    items(in: score).compactMap { item -> MXLDirection? in
        guard case let .direction(direction) = item
        else { return nil }

        return direction
    }
}

internal func isChord(_ note: MXLNote) -> Bool {
    guard case let .regularNote(fullNote, _, _) = note.content
    else { return false }

    return fullNote.isChord
}

// A rest of `divisions` as a music item, written as a chord tone if `isChord`.
internal func mxlRestItem(divisions: Int,
                          isChord: Bool = false) -> MXLMusicItem {
    .note(MXLNote(content: .regularNote(fullNote: MXLFullNote(isChord: isChord, content: .rest(MXLRest())),
                                        duration: MXLPositiveDivisions(intValue: divisions).require(),
                                        tie: [])))
}

internal func items(in score: MusicXML.Score) -> [MXLMusicItem] {
    score.parts.flatMap { $0.measures.flatMap(\.items) }
}

internal func notes(in score: MusicXML.Score) -> [MXLNote] {
    items(in: score).compactMap { item -> MXLNote? in
        guard case let .note(note) = item
        else { return nil }

        return note
    }
}

internal func pitchedNotes(in score: MusicXML.Score) -> [MXLNote] {
    notes(in: score).filter { pitch($0) != nil }
}

internal func pitch(_ note: MXLNote) -> MusicXML.Pitch? {
    guard case let .regularNote(fullNote, _, _) = note.content,
          case let .pitch(pitch) = fullNote.content
    else { return nil }

    return pitch
}

internal func sounds(in score: MusicXML.Score) -> [MXLSound] {
    directions(in: score).compactMap(\.sound)
}

internal func ties(_ note: MXLNote) -> [MXLStartStop] {
    guard case let .regularNote(_, _, tie) = note.content
    else { return [] }

    return tie.map(\.kind)
}

internal func wedges(in score: MusicXML.Score) -> [MXLWedge] {
    directions(in: score).flatMap { direction in
        direction.kind.compactMap { kind -> MXLWedge? in
            guard case let .wedge(wedge) = kind.content
            else { return nil }

            return wedge
        }
    }
}

// Rebuilds a `Pitch`-keyed note table as a `NoteNumber`-keyed one, converting
// every start pitch via `noteNumber(for:)`. Ending pitch is dropped, matching
// `expectNoteTablesMatch`'s own "start pitch wins" convention.
internal func asNoteNumbers(_ noteTable: NoteTable<ScoreTime, Pitch>,
                            sourceLocation: SourceLocation = #_sourceLocation) throws -> NoteTable<ScoreTime, NoteNumber> {
    var entries: [(attack: ScoreTime, duration: ScoreDuration, pitch: Pitch)] = []

    for note in noteTable {
        entries.append((note.attack, note.duration, note.startPitch))
    }

    var result = NoteTable<ScoreTime, NoteNumber>()

    for entry in entries {
        try result.insert(attack: entry.attack,
                          duration: entry.duration,
                          pitch: noteNumber(for: entry.pitch, sourceLocation: sourceLocation))
    }

    return result
}

internal func accidentalOffset(_ accidental: Pitch.Accidental) -> Int {
    switch accidental {
    case .doubleFlat:
        -2

    case .doubleSharp:
        2

    case .flat:
        -1

    case .natural:
        0

    case .sharp:
        1
    }
}

internal func letterSemitone(_ letter: Pitch.Letter) -> Int {
    switch letter {
    case .a:
        9

    case .b:
        11

    case .c:
        0

    case .d:
        2

    case .e:
        4

    case .f:
        5

    case .g:
        7
    }
}

// Converts a `Pitch` to the `NoteNumber` MIDI represents it as, using the
// standard SPN convention (C4 = 60). No such conversion exists in the
// library itself — `Pitch` and `NoteNumber` are two of the five pitch
// notations `Work.content` can carry, and nothing but an exporter/importer
// pair ever needs to cross between them — so this is test-only glue for the
// one cross-format leg that also crosses a pitch-notation boundary.
internal func noteNumber(for pitch: Pitch,
                         sourceLocation: SourceLocation = #_sourceLocation) throws -> NoteNumber {
    let raw = (pitch.octave.intValue + 1) * 12 + letterSemitone(pitch.letter) + accidentalOffset(pitch.accidental)
    let uintRaw = try #require(UInt(exactly: raw), sourceLocation: sourceLocation)

    return try #require(NoteNumber(uintValue: uintRaw), sourceLocation: sourceLocation)
}

// Shared round-trip machinery for every format's exporter/importer pair.
// Generalizes the two hand-rolled round trips that predate this file
// (`MIDIFormatterTests.format_roundTrip_preservesNoteCount`,
// `JohnnySonicFormatterTests.format_roundTrip_preservesCommandCount`) so
// each new exporter gets an automated round-trip target for free.
//
// A format that is lossy by design does not fight these helpers — it just
// doesn't call the comparator for the piece it drops. `expectNoteTablesMatch`
// bakes in the one loss every format shares (a glissando's end pitch, per
// the "start pitch wins" rule), but a format-specific loss such as
// JohnnySonic's `/Tuning` context, or MIDI's release-velocity blend, is
// simply left unasserted by that format's own round-trip suite rather than
// forcing exact equality here.

// Compares two dynamic maps' (time, dynamic) entries, in order, reporting
// which index diverges rather than just failing.
internal func expectDynamicMapsMatch<TimeType: TimeProtocol>(_ recovered: DynamicMap<TimeType>,
                                                             _ original: DynamicMap<TimeType>,
                                                             sourceLocation: SourceLocation = #_sourceLocation) {
    let recoveredEntries = _entries(in: recovered)
    let originalEntries = _entries(in: original)

    #expect(recoveredEntries.count == originalEntries.count,
            "dynamic map entry count mismatch",
            sourceLocation: sourceLocation)

    for index in 0..<min(recoveredEntries.count, originalEntries.count) {
        #expect(recoveredEntries[index].0 == originalEntries[index].0,
                "dynamic map entry \(index) time mismatch",
                sourceLocation: sourceLocation)
        #expect(recoveredEntries[index].1 == originalEntries[index].1,
                "dynamic map entry \(index) dynamic mismatch",
                sourceLocation: sourceLocation)
    }
}

// Compares two instrument tables' (time, definition) entries, in order, each table's
// definitions read from its own work, reporting which index diverges rather than just failing.
internal func expectInstrumentTablesMatch<TimeType: TimeProtocol>(_ recovered: InstrumentTable<TimeType>,
                                                                  in recoveredWork: Work,
                                                                  _ original: InstrumentTable<TimeType>,
                                                                  in originalWork: Work,
                                                                  sourceLocation: SourceLocation = #_sourceLocation) {
    let recoveredEntries = recovered.map { ($0.time, instrument($0.instrumentID, in: recoveredWork)) }
    let originalEntries = original.map { ($0.time, instrument($0.instrumentID, in: originalWork)) }

    #expect(recoveredEntries.count == originalEntries.count,
            "instrument table entry count mismatch",
            sourceLocation: sourceLocation)

    for index in 0..<min(recoveredEntries.count, originalEntries.count) {
        #expect(recoveredEntries[index].0 == originalEntries[index].0,
                "instrument table entry \(index) time mismatch",
                sourceLocation: sourceLocation)
        #expect(recoveredEntries[index].1 == originalEntries[index].1,
                "instrument table entry \(index) instrument mismatch",
                sourceLocation: sourceLocation)
    }
}

// Compares two note tables' (attack, duration, start pitch) triples, in
// order, reporting which index and which field diverges rather than just
// failing. Ending pitch is intentionally excluded — see the file comment.
internal func expectNoteTablesMatch<TimeType: TimeProtocol, PitchType: PitchProtocol>(_ recovered: NoteTable<TimeType, PitchType>,
                                                                                      _ original: NoteTable<TimeType, PitchType>,
                                                                                      sourceLocation: SourceLocation = #_sourceLocation) {
    let recoveredNotes = _notes(in: recovered)
    let originalNotes = _notes(in: original)

    #expect(recoveredNotes.count == originalNotes.count,
            "note count mismatch",
            sourceLocation: sourceLocation)

    for index in 0..<min(recoveredNotes.count, originalNotes.count) {
        #expect(recoveredNotes[index].attack == originalNotes[index].attack,
                "note \(index) attack mismatch",
                sourceLocation: sourceLocation)
        #expect(recoveredNotes[index].duration == originalNotes[index].duration,
                "note \(index) duration mismatch",
                sourceLocation: sourceLocation)
        #expect(recoveredNotes[index].pitch == originalNotes[index].pitch,
                "note \(index) pitch mismatch",
                sourceLocation: sourceLocation)
    }
}

// Compares two pan maps' (time, pan) entries, in order, reporting which
// index diverges rather than just failing.
internal func expectPanMapsMatch<TimeType: TimeProtocol>(_ recovered: PanMap<TimeType>,
                                                         _ original: PanMap<TimeType>,
                                                         sourceLocation: SourceLocation = #_sourceLocation) {
    let recoveredEntries = recovered.map { ($0.time, $0.pan) }
    let originalEntries = original.map { ($0.time, $0.pan) }

    #expect(recoveredEntries.count == originalEntries.count,
            "pan map entry count mismatch",
            sourceLocation: sourceLocation)

    for index in 0..<min(recoveredEntries.count, originalEntries.count) {
        #expect(recoveredEntries[index].0 == originalEntries[index].0,
                "pan map entry \(index) time mismatch",
                sourceLocation: sourceLocation)
        #expect(recoveredEntries[index].1 == originalEntries[index].1,
                "pan map entry \(index) pan mismatch",
                sourceLocation: sourceLocation)
    }
}

// Compares two tempo maps' (score time, tempo) entries, in order, reporting
// which index diverges rather than just failing.
internal func expectTempoMapsMatch(_ recovered: TempoMap,
                                   _ original: TempoMap,
                                   sourceLocation: SourceLocation = #_sourceLocation) {
    let recoveredEntries = recovered.map { ($0.scoreTime, $0.tempo) }
    let originalEntries = original.map { ($0.scoreTime, $0.tempo) }

    #expect(recoveredEntries.count == originalEntries.count,
            "tempo map entry count mismatch",
            sourceLocation: sourceLocation)

    for index in 0..<min(recoveredEntries.count, originalEntries.count) {
        #expect(recoveredEntries[index].0 == originalEntries[index].0,
                "tempo map entry \(index) score time mismatch",
                sourceLocation: sourceLocation)
        #expect(recoveredEntries[index].1 == originalEntries[index].1,
                "tempo map entry \(index) tempo mismatch",
                sourceLocation: sourceLocation)
    }
}

// Writes `work` through `exporter` as `fileFormat`, reads the resulting
// bytes back through the matching `importer`, and returns the recovered
// `Work`.
internal func roundTrip(_ work: Work,
                        exporter: some ExporterProtocol,
                        importer: some ImporterProtocol,
                        fileFormat: FileFormat,
                        sourceLocation: SourceLocation = #_sourceLocation) throws -> Work {
    let file = try exporter.write(works: [work], as: fileFormat, options: .default, warnings: WarningCollector())
    let works = try importer.read(from: file, as: fileFormat, options: .default, warnings: WarningCollector())

    return try #require(works.first,
                        "Expected a recovered work",
                        sourceLocation: sourceLocation)
}

private func _entries<TimeType: TimeProtocol>(in dynamicMap: DynamicMap<TimeType>) -> [(TimeType, Dynamic)] {
    var entries: [(TimeType, Dynamic)] = []

    for entry in dynamicMap {
        entries.append((entry.time, entry.dynamic))
    }

    return entries
}

private typealias Note<TimeType: TimeProtocol, PitchType: PitchProtocol> = (attack: TimeType, duration: TimeType.DurationType, pitch: PitchType)

private func _notes<TimeType: TimeProtocol, PitchType: PitchProtocol>(in noteTable: NoteTable<TimeType, PitchType>) -> [Note<TimeType, PitchType>] {
    var notes: [Note<TimeType, PitchType>] = []

    for note in noteTable {
        notes.append((note.attack, note.duration, note.startPitch))
    }

    return notes
}

internal func abcNoteExtras(_ abc: String) throws -> [Extras?] {
    let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
    let tune = try #require(tunebook.tunes.first)
    let results = try ABC.Importer.Walker().walk(tune, fileHeader: tunebook.fileHeader)
    var extras: [Extras?] = []

    for note in results[0].context.noteTable {
        extras.append(note.extras)
    }

    return extras
}

// A standard-pitch score note table, the kind the notation formats read and write.
internal typealias ScoreNotes = NoteTable<ScoreTime, Pitch>

internal typealias KeyNotes = NoteTable<ScoreTime, NoteNumber>

// The walked first voice of the first tune in `abc`: its context, with its note table and
// marks.
internal func abcContext(_ abc: String) throws -> ABC.Importer.Context {
    let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
    let tune = try #require(tunebook.tunes.first)

    return try ABC.Importer.Walker().walk(tune, fileHeader: tunebook.fileHeader)[0].context
}

// The notes of the first voice of the first tune in `abc`, in order.
internal func abcNotes(_ abc: String) throws -> [NoteTable<ScoreTime, Pitch>.Note] {
    try Array(abcContext(abc).noteTable)
}

internal func readABC(_ abc: String) throws -> Work {
    let works = try ABC.Importer().read(from: FileWrapper(regularFileWithContents: Data(abc.utf8)), as: .abc)

    return try #require(works.first)
}

internal func readABCWithWarnings(_ abc: String,
                                  options: ImportOptions = .default) throws -> (work: Work, warnings: [ExternWarning]) {
    let warnings = WarningCollector()
    let works = try ABC.Importer().read(from: FileWrapper(regularFileWithContents: Data(abc.utf8)),
                                        as: .abc,
                                        options: options,
                                        warnings: warnings)

    return try (#require(works.first), warnings.warnings)
}

internal func readMusicXMLWithWarnings(_ musicXML: String,
                                       options: ImportOptions = .default) throws -> (work: Work, warnings: [ExternWarning]) {
    let warnings = WarningCollector()
    let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)),
                                             as: .musicXML,
                                             options: options,
                                             warnings: warnings)

    return try (#require(works.first), warnings.warnings)
}

internal func sampleABCInfo() -> Work.Info {
    Work.Info(title: "Aubade",
              subtitles: ["Dawn Song"],
              alternateTitles: ["Morning Piece"],
              parentWorkTitle: "Collected Pieces",
              dedication: "To my teacher\nwith thanks",
              credits: [Credit(name: "J. Smith", role: .composer),
                        Credit(name: "A. Poet", role: .lyricist),
                        Credit(name: "T. Scribe", role: .transcriber)].compactMap(\.self),
              rights: [RightsNotice(text: "© 1998 Acme"),
                       RightsNotice(text: "© 2001 T. Scribe", scope: .transcription)].compactMap(\.self),
              remarks: [Remark(text: "Collected in 1904\nby a fiddler", label: "history"),
                        Remark(text: "From a fiddler", label: "source"),
                        Remark(text: "A plain remark"),
                        Remark(text: "Wistful", label: "mood")].compactMap(\.self))
}

internal func writeABC(_ work: Work) throws -> String {
    let file = try ABC.Exporter().write(works: [work], as: .abc)
    let data = try #require(file.regularFileContents)

    return try #require(String(data: data, encoding: .utf8))
}

// The text `format` writes for `work` with `options`.
internal func exportedText(_ format: ExportFileFormat,
                           _ work: Work,
                           options: ExportOptions = .default) throws -> String {
    let data = try #require(format.write(works: [work], options: options).file.regularFileContents)

    return try #require(String(data: data, encoding: .utf8))
}

internal func emptyWork(_ timeBasis: TimeBasis,
                        _ pitchNotation: PitchNotation) -> Work {
    Work(name: "Work",
         content: .empty(timeBasis: timeBasis,
                         pitchNotation: pitchNotation),
         instruments: testInstruments(),
         defaultInstrumentID: vanillaID)
}

internal func emptyPart(_ name: String) -> Part<ScoreTime, Pitch> {
    Part(name: name,
         noteTable: NoteTable(),
         dynamicMap: DynamicMap(),
         instrumentTable: InstrumentTable())
}

internal let chocolateID = instrumentID("Chocolate")

internal func isNoteMessage(_ message: MIDIChannelMessage) -> Bool {
    switch message {
    case .noteOff,
         .noteOn:
        true

    default:
        false
    }
}

internal func expressionValues(_ performance: WorkPerformance) -> [(time: WallTime, value: UInt)] {
    performance.events.compactMap { event in
        guard case let .controlChange(_, .expressionControllerMSB, value) = event.message
        else { return nil }

        return (event.time, value.uintValue)
    }
}

internal func messagesWithoutExpression(_ performance: WorkPerformance) -> [MIDIChannelMessage] {
    performance.events.map(\.message).filter {
        switch $0 {
        case .controlChange(_, .expressionControllerLSB, _),
             .controlChange(_, .expressionControllerMSB, _):
            false

        default:
            true
        }
    }
}

internal func noteOnVelocities(_ performance: WorkPerformance) -> [UInt] {
    performance.events.compactMap { event in
        guard case let .noteOn(_, _, velocity) = event.message
        else { return nil }

        return velocity.uintValue
    }
}

internal func panMessages(_ performance: WorkPerformance) -> [MIDIChannelMessage] {
    performance.events.map(\.message).filter {
        switch $0 {
        case .controlChange(_, .panLSB, _),
             .controlChange(_, .panMSB, _):
            true

        default:
            false
        }
    }
}

internal func patchAssignment(_ kind: Patch.Kind,
                              channel: Int? = nil) throws -> PatchTable.Assignment {
    let patch = try #require(Patch(kind))

    return try #require(PatchTable.Assignment(patch: patch,
                                              channel: channel))
}

// A performance of one two-note part playing an instrument table with these entries, so a
// test can see which sound each instrument plays: the realization's assignment, else its
// definition's default program, else the General MIDI program its name matches, else
// program 1.
internal func makeInstrumentPerformance(_ entries: [(WallTime, InstrumentID?)],
                                        defaultInstrumentID: InstrumentID = vanillaID,
                                        realization: Realization = Realization()) throws -> WorkPerformance {
    var instrumentTable = InstrumentTable<WallTime>()

    for (time, instrumentID) in entries {
        instrumentTable.insert(time: time, instrumentID: instrumentID)
    }

    let part = Part(name: "Part 1",
                    noteTable: wallNotes([(0, 1, 60), (1, 1, 62)]),
                    instrumentTable: instrumentTable)
    let work = Work(content: .keyboardWall([part], KeyTable()),
                    instruments: testInstruments(),
                    defaultInstrumentID: defaultInstrumentID)

    return try #require(WorkPerformance(work: work, realization: realization))
}

// The program of each Program Change a performance sends, in order.
internal func programNumbers(_ performance: WorkPerformance) -> [UInt] {
    performance.events.compactMap { event -> UInt? in
        guard case let .programChange(_, program) = event.message
        else { return nil }

        return program.uintValue
    }
}

// Each part is a list of notes as (attack, duration, key), in seconds.
//
internal func makeKeyboardWallParts(_ parts: [[(Double, Double, UInt)]]) -> [Part<WallTime, NoteNumber>] {
    parts.enumerated().map { offset, notes in
        var noteTable = NoteTable<WallTime, NoteNumber>()

        for (attack, duration, key) in notes {
            noteTable.insert(attack: makeWallTime(attack),
                             duration: makeWallDuration(duration),
                             pitch: makeNoteNumber(key))
        }

        return Part<WallTime, NoteNumber>(name: "Part \(offset + 1)",
                                          noteTable: noteTable)
    }
}

internal func makeKeyboardWallWork(_ parts: [[(Double, Double, UInt)]]) -> Work {
    Work(content: .keyboardWall(makeKeyboardWallParts(parts), KeyTable()),
         instruments: testInstruments(),
         defaultInstrumentID: vanillaID)
}

internal func makeNoteNumber(_ uintValue: UInt) -> NoteNumber {
    // swiftlint:disable:next force_unwrapping
    NoteNumber(uintValue: uintValue)!
}

// `Vanilla` from the start, with a note at 0, then `Chocolate` from 2, with a note at 3.
//
internal func makeTwoInstrumentPart() -> Part<WallTime, NoteNumber> {
    var instrumentTable = InstrumentTable<WallTime>()
    var noteTable = NoteTable<WallTime, NoteNumber>()

    instrumentTable.insert(time: .zero,
                           instrumentID: vanillaID)
    instrumentTable.insert(time: makeWallTime(2),
                           instrumentID: chocolateID)

    noteTable.insert(attack: .zero,
                     duration: makeWallDuration(1),
                     pitch: makeNoteNumber(60))
    noteTable.insert(attack: makeWallTime(3),
                     duration: makeWallDuration(1),
                     pitch: makeNoteNumber(62))

    return Part<WallTime, NoteNumber>(name: "Part 1",
                                      noteTable: noteTable,
                                      instrumentTable: instrumentTable)
}

internal func makeWallDuration(_ seconds: Double) -> WallDuration {
    // swiftlint:disable:next force_unwrapping
    WallDuration(uintValue: UInt((seconds * 1_000_000).rounded()))!
}

internal func makeWallTime(_ seconds: Double) -> WallTime {
    // swiftlint:disable:next force_unwrapping
    WallTime(uintValue: UInt((seconds * 1_000_000).rounded()))!
}

internal func readGuido(_ gmn: String) throws -> Work {
    try Guido.Importer().convert(Guido.Parser().parse(Data(gmn.utf8)))
}

internal func sampleGuidoInfo() -> Work.Info {
    Work.Info(title: "Aubade",
              subtitles: ["Dawn Song"],
              alternateTitles: ["Morning Piece"],
              parentWorkTitle: "Collected Pieces",
              dedication: "To my teacher",
              credits: [Credit(name: "J. Smith", role: .composer),
                        Credit(name: "A. Poet", role: .lyricist)].compactMap(\.self),
              rights: [RightsNotice(text: "© 1998 Acme\nLine two")].compactMap(\.self),
              remarks: [Remark(text: "Engraved by hand", label: "footer"),
                        Remark(text: "Theme", label: "label"),
                        Remark(text: "Dropped", label: "history")].compactMap(\.self))
}

internal func smpteOffsets(in sequence: MIDI.Sequence) -> [SMPTETime] {
    sequence.tracks[0].events.compactMap { event -> SMPTETime? in
        guard case let .meta(.zero, .smpteOffset(offset)) = event
        else { return nil }

        return offset
    }
}

internal func timeCodeExtras(_ frameRate: String,
                             _ ticksPerFrame: Int) -> Extras {
    Extras(elements: [Extra(name: Extra.midiTimeCode.name,
                            values: [.string(frameRate), .int(ticksPerFrame)])])
}

internal func unnamedPartNames(_ track: SMFTrack) throws -> [String] {
    let sequence = SMFSequence(format: .format1,
                               division: .metrical(SMFTickRate(480)),
                               tracks: [track])
    let work = try MIDI.Importer().convert(sequence)

    guard case let .keyboardScore(parts, _, _, _) = work.content.cases
    else { Issue.record("Expected keyboardScore content"); return [] }

    return parts.map(\.name)
}

internal func instrumentTableExtras(_ part: Part<WallTime, NoteNumber>,
                                    at wallTime: WallTime) -> Extras? {
    var result: Extras?

    for entry in part.instrumentTable {
        if result == nil, entry.time == wallTime {
            result = entry.extras
        }
    }

    return result
}

internal func tempoMapExtras(_ work: Work,
                             at scoreTime: ScoreTime) -> Extras? {
    work.tempoMap?.first { $0.scoreTime == scoreTime }?.extras
}

internal func timeCodeValues(_ extras: Extras?) -> [Extra.AssociatedValue]? {
    extras?.elements.first { $0.name == Extra.midiTimeCode.name }?.values
}

internal func sampleMIDIWork() -> Work {
    var noteTable = NoteTable<ScoreTime, NoteNumber>()
    var instrumentTable = InstrumentTable<ScoreTime>()

    noteTable.insert(attack: .zero, duration: ScoreDuration(1), pitch: NoteNumber(60))
    instrumentTable.insert(time: .zero,
                           instrumentID: instrumentID("Flauto 1", program: 74))

    let part = Part(name: "Melody",
                    noteTable: noteTable,
                    instrumentTable: instrumentTable)

    return Work(name: "Sketch",
                content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                info: Work.Info(title: "Aubade",
                                subtitles: ["Dawn Song"],
                                dedication: "To my teacher\nwith thanks",
                                credits: [Credit(name: "J. Smith", role: .composer)].compactMap(\.self),
                                rights: [RightsNotice(text: "© 1998 Acme"),
                                         RightsNotice(text: "℗ 1999 Acme")].compactMap(\.self),
                                remarks: [Remark(text: "Written at dawn", label: "history")].compactMap(\.self)),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}

// The wall time, in seconds, of every note attack in a keyboard score-time
// work's first part, in attack order.
internal func attackWallTimes(of work: Work) throws -> [Double] {
    let parts = try #require(keyboardScoreParts(of: work))
    let converter = try TimeConverter(tempoMap: #require(work.tempoMap))
    var wallTimes: [Double] = []

    for note in parts.first?.mergedNoteTable ?? NoteTable() {
        wallTimes.append(converter.wallTime(at: note.attack).doubleValue)
    }

    return wallTimes
}

// Each instrument event as "tick kind value": a control change (Bank Select, Channel
// Volume) as "cc", its controller number and value, an Instrument Name, or a Program
// Change; anything else is left out.
internal func instrumentEventSummary(_ events: [SMFEvent]) -> [String] {
    events.compactMap { event -> String? in
        switch event {
        case let .meta(time, .instrumentName(text)):
            "\(time.uintValue) name \(text.stringValue)"

        case let .midi(time, .controlChange(_, control, value)):
            "\(time.uintValue) cc \(control) \(value.uintValue)"

        case let .midi(time, .programChange(_, program)):
            "\(time.uintValue) program \(program.uintValue)"

        default:
            nil
        }
    }
}

internal func makeMIDINote(startTime: UInt,
                           duration: UInt) -> MIDI.Note {
    MIDI.Note(duration: duration,
              key: MIDI.NoteNumber(60),
              offVelocity: MIDI.KeyVelocity(64),
              onVelocity: MIDI.KeyVelocity(80),
              peakKeyPressure: nil,
              startTime: MIDI.EventTime(startTime))
}

internal func makeNoteTrack() -> SMFTrack {
    let key = MIDIData1Value(60)

    return SMFTrack(events: [.midi(SMFEventTime(100), .noteOn(MIDIChannel(1), key, MIDIData1Value(100))),
                             .midi(SMFEventTime(200), .noteOff(MIDIChannel(1), key, MIDIData1Value(64))),
                             .meta(SMFEventTime(200), .endOfTrack)])
}

internal func readMusicXML(header: String,
                           scorePart: String = "<part-name>Piano</part-name>") throws -> Work {
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
        \(header)
          <part-list>
            <score-part id="P1">\(scorePart)</score-part>
          </part-list>
          <part id="P1">
            <measure number="1">
              <attributes><divisions>1</divisions></attributes>
              <note>
                <pitch><step>C</step><octave>5</octave></pitch>
                <duration>1</duration>
                <type>quarter</type>
              </note>
            </measure>
          </part>
        </score-partwise>
        """
    let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)), as: .musicXML)

    return try #require(works.first)
}

internal func sampleMusicXMLWork() -> Work {
    var instrumentTable = InstrumentTable<ScoreTime>()

    instrumentTable.insert(time: .zero,
                           instrumentID: instrumentID("Flauto 1", shortName: "Fl. 1", program: 74))

    let part = Part<ScoreTime, Pitch>(name: "Flute",
                                      noteTable: NoteTable(),
                                      instrumentTable: instrumentTable)

    return Work(name: "Collected Pieces: Aubade",
                content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                info: Work.Info(title: "Aubade",
                                subtitles: ["Dawn Song"],
                                alternateTitles: ["Morning Piece"],
                                parentWorkTitle: "Collected Pieces",
                                dedication: "To my teacher",
                                credits: [Credit(name: "J. Smith", role: .composer),
                                          Credit(name: "A. Poet", role: .lyricist),
                                          Credit(name: "T. Scribe", role: .transcriber)].compactMap(\.self),
                                rights: [RightsNotice(text: "© 1998 Acme\nLine two", scope: .music)].compactMap(\.self),
                                remarks: [Remark(text: "From a fiddler", label: "source"),
                                          Remark(text: "A plain remark"),
                                          Remark(text: "Op. 2", label: "work number")].compactMap(\.self)),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}

// A dynamic map holding `entries` as (score time, dynamic), in order.
internal func makeDynamicMap(_ entries: [(Number, Dynamic)]) -> DynamicMap<ScoreTime> {
    var dynamicMap = DynamicMap<ScoreTime>()

    for (time, dynamic) in entries {
        dynamicMap.insert(time: ScoreTime(time),
                          dynamic: dynamic)
    }

    return dynamicMap
}

// The shapes of `dynamicMap`, each as one line of text, for comparing against
// a literal: `"mark 0 p"`, `"mark 4 p sfz"`, or `"ramp 4 p 8 f"`. A level that's only near the
// one named is `~p`, or `~` if it isn't named again.
internal func dynamicShapeSummary(_ dynamicMap: DynamicMap<ScoreTime>) -> [String] {
    func scoreTime(_ time: ScoreTime) -> String {
        [(ScoreTime(0), "0"), (ScoreTime(4), "4"), (ScoreTime(8), "8")].first { $0.0 == time }?.1 ?? "?"
    }

    func name(_ level: DynamicShape.Level) -> String {
        (level.isExact ? "" : "~") + (level.name ?? "")
    }

    return DynamicShape.shapes(of: dynamicMap).map {
        switch $0 {
        case let .mark(time, level, mark):
            "mark \(scoreTime(time)) \(name(level))" + (mark.map { " \($0)" } ?? "")

        case let .ramp(ramp):
            "ramp \(scoreTime(ramp.start)) \(ramp.startMark.map(name) ?? "-") \(scoreTime(ramp.end)) \(ramp.endMark.map(name) ?? "-")"
        }
    }
}

// Walks a one-part, one-measure score holding `items`, after an `<attributes>`
// setting one division per quarter note.
internal func walkMusicXMLMeasure(_ items: String) throws -> [MusicXML.Importer.Walker.WalkResult] {
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
          </part-list>
          <part id="P1">
            <measure number="1">
              <attributes><divisions>1</divisions></attributes>
              \(items)
            </measure>
          </part>
        </score-partwise>
        """

    return try MusicXML.Importer.Walker().walk(parseMusicXMLScore(musicXML),
                                               order: [0])
}

// The extras of a lone C4 walked with `notations` as its `<notations>` content.
internal func walkedExtras(notations: String,
                           sourceLocation: SourceLocation = #_sourceLocation) throws -> Extras? {
    let results = try walkMusicXMLMeasure("""
        <note>
          <pitch><step>C</step><octave>4</octave></pitch>
          <duration>1</duration>
          <notations>\(notations)</notations>
        </note>
        """)
    let voice = try #require(results.first?.part.voices.first,
                             sourceLocation: sourceLocation)

    return voice.noteTable.map(\.extras).first.flatMap(\.self)
}

// The ornamentation of a C4 carrying `notations`, once walked.
internal func walkedOrnamentation(notations: String,
                                  sourceLocation: SourceLocation = #_sourceLocation) throws -> NoteTable<ScoreTime, Pitch>.Ornamentation? {
    let results = try walkMusicXMLMeasure("""
        <note>
          <pitch><step>C</step><octave>4</octave></pitch>
          <duration>1</duration>
          <notations>\(notations)</notations>
        </note>
        """)
    let voice = try #require(results.first?.part.voices.first,
                             sourceLocation: sourceLocation)

    return voice.noteTable.first?.ornamentation
}

// A score of four measures: a C4 filling the first, under `time` (a `<time>`
// element, or nothing), then a `<multiple-rest>` of two empty measures, then
// another C4.
internal func multipleRestMusicXML(time: String) -> String {
    """
    <?xml version="1.0" encoding="UTF-8"?>
    <score-partwise version="4.0">
      <part-list>
        <score-part id="P1"><part-name>P</part-name></score-part>
      </part-list>
      <part id="P1">
        <measure number="1">
          <attributes>
            <divisions>1</divisions>
            \(time)
          </attributes>
          <note>
            <pitch><step>C</step><octave>4</octave></pitch>
            <duration>4</duration>
          </note>
        </measure>
        <measure number="2">
          <attributes>
            <measure-style><multiple-rest>2</multiple-rest></measure-style>
          </attributes>
        </measure>
        <measure number="3"/>
        <measure number="4">
          <note>
            <pitch><step>C</step><octave>4</octave></pitch>
            <duration>1</duration>
          </note>
        </measure>
      </part>
    </score-partwise>
    """
}

// The extras of a lone C4 carrying `extras` after a trip out through
// `MusicXML.Exporter` and back in through `MusicXML.Importer`.
internal func roundTripNoteExtras(_ extras: Extras,
                                  sourceLocation: SourceLocation = #_sourceLocation) throws -> Extras? {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    noteTable.insert(attack: .zero,
                     duration: ScoreDuration(1),
                     pitch: "C4",
                     extras: extras)

    let recovered = try roundTrip(standardScoreWork(parts: [Part(name: "P", noteTable: noteTable)]),
                                  exporter: MusicXML.Exporter(),
                                  importer: MusicXML.Importer(),
                                  fileFormat: .musicXML,
                                  sourceLocation: sourceLocation)
    let part = try #require(standardScoreParts(of: recovered)?.first,
                            sourceLocation: sourceLocation)

    return part.mergedNoteTable.map(\.extras).first.flatMap(\.self)
}

// A note at octave 1 for tests that build `GMNSymbol`s by hand. A `nil`
// `duration` writes none, so the note inherits the sticky one.
internal func makeGMNNote(name: GMNPitch.Name = .c,
                          accidental: GMNPitch.Accidental = .omitted,
                          duration: GMNDuration? = GMNDuration(numerator: 1, denominator: 4),
                          sourceLocation: SourceLocation = #_sourceLocation) throws -> GMNNote {
    let octave = try #require(GMNPitch.Octave(intValue: 1),
                              sourceLocation: sourceLocation)

    return GMNNote(pitch: GMNPitch(name: name, accidental: accidental, octave: octave),
                   duration: duration)
}

// Walks one voice of `symbols`, with no variables declared.
internal func walkGMN(_ symbols: [GMNSymbol]) throws -> Guido.Importer.Context {
    try Guido.Importer.Walker(variables: [:]).walk(Guido.Voice(symbols: symbols))
}

// A match of the transposing macro `Tn = replacement` against a C4.
internal func makeABCMacroMatch(replacement: String,
                                sourceLocation: SourceLocation = #_sourceLocation) throws -> ABC.Importer.MacroTable.Match {
    let macro = try #require(ABCMacro(target: "Tn", replacement: replacement),
                             sourceLocation: sourceLocation)
    let octave = try #require(ABCPitch.Octave(uintValue: 4),
                              sourceLocation: sourceLocation)
    let length = try #require(ABCLength(numerator: 1),
                              sourceLocation: sourceLocation)
    let note = ABCNote(pitch: ABCPitch(letter: .c, accidental: .natural, octave: octave),
                       length: length,
                       tie: nil)

    return ABC.Importer.MacroTable.Match(consumedCount: 1,
                                         macro: macro,
                                         matchedNote: note)
}

// The letters of the notes in the ABC tune body `text`, in the order
// `ABC.Importer.Plan` plays them.
internal func plannedLetters(_ text: String,
                             playsRepeats: Bool = true) throws -> String {
    let items = try abcSymbols(from: text).map { ABC.Importer.Item.symbol($0) }
    let ranges = try ABC.Importer.Plan(items: items).ranges(playsRepeats: playsRepeats)

    return ranges.flatMap { items[$0] }.compactMap { item -> String? in
        guard case let .symbol(.note(note)) = item
        else { return nil }

        return String(describing: note.pitch.letter).uppercased()
    }.joined()
}

// The play order of a one-part score whose measures hold `measures`.
internal func plannedOrder(_ measures: [String]) throws -> [Int] {
    let items = measures.enumerated().map { index, measure in
        "<measure number=\"\(index + 1)\">\(measure)</measure>"
    }
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
          </part-list>
          <part id="P1">\(items.joined())</part>
        </score-partwise>
        """

    return try MusicXML.Importer.Plan(parseMusicXMLScore(musicXML)).order
}

// One measure's `<ending>` of `number`, closed by a backward repeat.
internal func firstEnding(_ number: Int) -> String {
    """
    <barline location="left"><ending number="\(number)" type="start"/></barline>\
    <barline location="right"><ending number="\(number)" type="stop"/><repeat direction="backward"/></barline>
    """
}

// One measure's `<ending>` of `number`, with no repeat to close it.
internal func lastEnding(_ number: Int) -> String {
    """
    <barline location="left"><ending number="\(number)" type="start"/></barline>\
    <barline location="right"><ending number="\(number)" type="discontinue"/></barline>
    """
}

// A note of `duration` divisions on `step`, in octave 4, as MusicXML text.
internal func musicXMLNote(_ step: String,
                           duration: Int = 4) -> String {
    "<note><pitch><step>\(step)</step><octave>4</octave></pitch><duration>\(duration)</duration></note>"
}

// The notes a one-part score whose measures hold `measures` plays, in its
// `Plan`'s order, each as its step and beat: `"C@4"`.
internal func playedNotes(_ measures: [String]) throws -> [String] {
    let items = measures.enumerated().map { index, measure in
        "<measure number=\"\(index + 1)\">\(measure)</measure>"
    }
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
          </part-list>
          <part id="P1">\(items.joined())</part>
        </score-partwise>
        """
    let score = try parseMusicXMLScore(musicXML)
    let results = try MusicXML.Importer.Walker().walk(score,
                                                      order: MusicXML.Importer.Plan(score).order)

    return results.flatMap(\.part.voices).flatMap { voice in
        // Attacks are written in quarter notes.
        voice.noteTable.map { "\($0.startPitch.pitchClass.letter)".uppercased() + "@\(Int($0.attack.doubleValue * 4))" }
    }
}

// An `<attributes>` starting a `<measure-repeat>` of `length` measures.
internal func repeatStart(_ length: Int) -> String {
    #"<attributes><measure-style><measure-repeat type="start">\#(length)</measure-repeat></measure-style></attributes>"#
}

internal func abcPedalPart(_ body: String) throws -> Part<ScoreTime, Pitch> {
    let work = try readABC("""
        X:1
        T:Test
        M:4/4
        L:1/4
        K:C
        \(body)
        """)

    guard case let .standardScore(parts, _, _, _) = work.content.cases
    else { Issue.record("Expected standardScore content"); throw CancellationError() }

    return try #require(parts.first)
}

internal func guidoPedalPart(_ gmn: String) throws -> Part<ScoreTime, Pitch> {
    let work = try Guido.Importer().convert(Guido.Parser().parse(Data(gmn.utf8)))

    guard case let .standardScore(parts, _, _, _) = work.content.cases
    else { Issue.record("Expected standardScore content"); throw CancellationError() }

    return try #require(parts.first)
}

// Imports one channel-1 track with a note at tick 0 plus the given
// controller events (tick, controller, value) at 480 ticks per beat.
internal func midiImportedPedals(_ events: [(tick: UInt, controller: MIDIController, value: UInt)]) throws -> [Pedal: PedalTable<ScoreTime>] {
    let channel = MIDIChannel(1)
    let key = MIDIData1Value(60)
    var smfEvents: [SMFEvent] = [.midi(.zero, .noteOn(channel, key, MIDIData1Value(100)))]

    for event in events {
        smfEvents.append(.midi(SMFEventTime(event.tick),
                               .controlChange(channel, event.controller, MIDIData1Value(clamping: event.value))))
    }

    smfEvents.append(.midi(SMFEventTime(1_440), .noteOff(channel, key, MIDIData1Value(64))))
    smfEvents.append(.meta(SMFEventTime(1_440), .endOfTrack))

    let sequence = SMFSequence(format: .format1,
                               division: .metrical(SMFTickRate(480)),
                               tracks: [SMFTrack(events: smfEvents)])
    let work = try MIDI.Importer().convert(sequence)

    guard case let .keyboardScore(parts, _, _, _) = work.content.cases
    else { Issue.record("Expected keyboardScore content"); return [:] }

    return try #require(parts.first).pedals
}

// One part of quarter notes. Before note i come `marks[i]` (as a
// `<direction>` whose `<sound>` is `directionSounds[i]`, if any) and
// `sounds[i]` (as a bare `<sound>`).
internal func musicXMLImportedPedals(_ marks: [String],
                                     directionSounds: [String] = [],
                                     sounds: [String] = []) throws -> [Pedal: PedalTable<ScoreTime>] {
    let count = max(marks.count, directionSounds.count, sounds.count, 1)
    var body = ""

    for index in 0..<count {
        let mark = index < marks.count ? marks[index] : nil
        let directionSound = index < directionSounds.count ? directionSounds[index] : nil

        if let mark {
            body += "<direction><direction-type>\(mark)</direction-type>\(directionSound ?? "")</direction>\n"
        }

        if index < sounds.count {
            body += sounds[index] + "\n"
        }

        body += "<note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>\n"
    }

    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
          <part id="P1">
            <measure number="1">
              <attributes><divisions>1</divisions></attributes>
              \(body)
            </measure>
          </part>
        </score-partwise>
        """

    return try #require(musicXMLImportedParts(musicXML).first).pedals
}

internal func musicXMLImportedParts(_ musicXML: String) throws -> [Part<ScoreTime, Pitch>] {
    let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)),
                                             as: .musicXML)
    let work = try #require(works.first)

    guard case let .standardScore(parts, _, _, _) = work.content.cases
    else { Issue.record("Expected standardScore content"); return [] }

    return parts
}

// One part of quarter notes C D E F with the given pedals.
internal func abcExportedWithPedals(_ pedals: [Pedal: PedalTable<ScoreTime>]) throws -> String {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for (index, pitch) in [Pitch.c4, .d4, .e4, .f4].enumerated() {
        noteTable.insert(attack: scoreTime(index, 4), duration: dur(1, 4), pitch: pitch)
    }

    return try writeABC(standardScoreWork(parts: [Part(name: "Piano", noteTable: noteTable, pedals: pedals)]))
}

// The CC 64–68 events in the exported track of one keyboard part with a
// whole note from 0 to 1 and the given pedals, in file order.
internal func midiExportedPedalEvents(_ pedals: [Pedal: PedalTable<ScoreTime>]) throws -> [(tick: UInt, controller: MIDIController, value: UInt)] {
    var noteTable = NoteTable<ScoreTime, NoteNumber>()

    noteTable.insert(attack: 0, duration: 1, pitch: NoteNumber(60))

    let part = Part<ScoreTime, NoteNumber>(name: "Piano", noteTable: noteTable, pedals: pedals)
    let sequence = try MIDI.Exporter().convert(Work(name: "Test",
                                                    content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                                                    instruments: testInstruments(),
                                                    defaultInstrumentID: vanillaID))

    return sequence.tracks.flatMap(\.events).compactMap { event in
        guard case let .midi(eventTime, .controlChange(_, controller, value)) = event,
              convertToPedal(controller) != nil
        else { return nil }

        return (tick: eventTime.uintValue, controller: controller, value: value.uintValue)
    }
}

internal func guidoExportedPedalKinds(_ pedals: [Pedal: PedalTable<ScoreTime>]) throws -> [GMNPedal.Kind] {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    noteTable.insert(attack: 0, duration: 1, pitch: .c4)

    let part = Part<ScoreTime, Pitch>(name: "Piano", noteTable: noteTable, pedals: pedals)
    let score = try Guido.Exporter().convert(standardScoreWork(parts: [part]))

    return symbols(in: score).compactMap { symbol in
        guard case let .tag(.pedal(pedal)) = symbol
        else { return nil }

        return pedal.kind
    }
}

internal func musicXMLExportedPedalDirections(_ pedals: [Pedal: PedalTable<ScoreTime>]) throws -> [ExportedPedalDirection] {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    noteTable.insert(attack: 0, duration: 1, pitch: .c4)

    let part = Part<ScoreTime, Pitch>(name: "Piano", noteTable: noteTable, pedals: pedals)
    let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))

    return directions(in: score).compactMap { direction in
        let marks = direction.kind.compactMap { kind -> MXLPedal? in
            guard case let .pedal(pedal) = kind.content
            else { return nil }

            return pedal
        }
        let sound = direction.sound

        guard !marks.isEmpty || sound?.damperPedal != nil || sound?.softPedal != nil || sound?.sostenutoPedal != nil
        else { return nil }

        return ExportedPedalDirection(pedals: marks, sound: sound)
    }
}

internal func pedalMessages(_ performance: WorkPerformance) -> [MIDIChannelMessage] {
    performance.events.map(\.message).filter {
        guard case let .controlChange(_, controller, _) = $0
        else { return false }

        return (64...68).contains(controller.uintValue)
    }
}

// `levels` as (seconds, level).
internal func wallSustainTable(_ levels: [(Double, Pedal.Level)]) -> PedalTable<WallTime> {
    var table = PedalTable<WallTime>()

    for (seconds, level) in levels {
        table.insert(time: makeWallTime(seconds), level: level)
    }

    return table
}

// Each pedal's entries as "level @ time" (plain forms), of a work's only part,
// with times in quarter notes.
internal func pedalSummary(_ parts: [Part<ScoreTime, some PitchProtocol>]?) throws -> [Pedal: [String]] {
    let part = try #require(parts?.first)

    return part.pedals.mapValues { table in
        table.map { "\($0.level.plain) @ \(ScoreTime($0.time.numberValue * 4).plain)" }
    }
}

// A `<direction>` carrying the given `<pedal>` marks and, optionally, a
// `<sound>`.
internal func pedalDirection(_ marks: [MXLPedal],
                             sound: MXLSound? = nil) -> MXLDirection {
    MXLDirection(kind: marks.map { MXLDirection.Kind(content: .pedal($0)) },
                 sound: sound)
}

// A sustain table of the given (beat, level) entries, in order.
internal func scoreSustainTable(_ levels: [(ScoreTime, Pedal.Level)]) -> PedalTable<ScoreTime> {
    var table = PedalTable<ScoreTime>()

    for (time, level) in levels {
        table.insert(time: time, level: level)
    }

    return table
}

// The `<pedal>` marks in `direction`, in order.
internal func pedalMarks(_ direction: MXLDirection) -> [MXLPedal] {
    direction.kind.compactMap { kind in
        guard case let .pedal(pedal) = kind.content
        else { return nil }

        return pedal
    }
}

// A score time of `numerator`/`denominator` whole notes.
internal func scoreTime(_ numerator: Int,
                        _ denominator: Int = 1) -> ScoreTime {
    ScoreTime(frac(numerator, denominator))
}

// A score duration of `numerator`/`denominator` whole notes.
internal func dur(_ numerator: Int,
                  _ denominator: Int = 1) -> ScoreDuration {
    ScoreDuration(frac(numerator, denominator))
}

// A score duration of `value` whole notes, which must be valid.
internal func scoreDuration(_ value: Number) -> ScoreDuration {
    // swiftlint:disable:next force_unwrapping
    ScoreDuration(numberValue: value)!
}

// A score time of `value` whole notes, which must be valid.
internal func scoreTime(_ value: Number) -> ScoreTime {
    // swiftlint:disable:next force_unwrapping
    ScoreTime(numberValue: value)!
}

internal func frac(_ numerator: Int,
                   _ denominator: Int) -> Number {
    Number(numerator: numerator,
           denominator: denominator)
}

// The tempo of the one `<direction>` (holding `directionType` and `sound`) in
// a walked one-part, one-measure score, if any.
internal func walkedTempo(directionType: String,
                          sound: String) throws -> Tempo? {
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
          </part-list>
          <part id="P1">
            <measure number="1">
              <attributes><divisions>1</divisions></attributes>
              <direction>
                <direction-type>\(directionType)</direction-type>
                \(sound)
              </direction>
              <note>
                <pitch><step>C</step><octave>4</octave></pitch>
                <duration>1</duration>
              </note>
            </measure>
          </part>
        </score-partwise>
        """
    let results = try MusicXML.Importer.Walker().walk(parseMusicXMLScore(musicXML),
                                                      order: [0])

    return results.first?.tempoEvents.first?.tempo
}

// A meter from its plain form, such as `"2+2+3/8"` or `"free"`.
internal func exportBar(_ plainMeter: String,
                        start: ScoreTime,
                        length: ScoreDuration,
                        isMeterWritten: Bool = true,
                        isPickup: Bool = false) -> ExportBar {
    ExportBar(customPulse: nil,
              extras: nil,
              isMeterWritten: isMeterWritten,
              isPickup: isPickup,
              length: length,
              meter: meter(plainMeter),
              start: start)
}

internal func meter(_ plain: String) -> Meter {
    Meter(plain: plain).require()
}

// A meter table's entries as `"<score time> <meter>"`, in order, preceded by
// `"pickup <length>"` if it has a pickup: `["pickup 1/4", "0 3/4"]`.
internal func meterSummary(_ table: MeterTable?) -> [String] {
    guard let table
    else { return ["no table"] }

    let pickup = table.pickup.isZero ? [] : ["pickup \(simpleFraction(table.pickup.numberValue))"]

    return pickup + table.map { "\(simpleFraction($0.scoreTime.numberValue)) \($0.meter.plain)" }
}

// A meter table with an entry in each plain meter at each score time, and
// the given pickup.
internal func meterTable(_ entries: [(ScoreTime, String)],
                         pickup: ScoreDuration = .zero,
                         extras: Extras? = nil) throws -> MeterTable {
    var table = MeterTable()

    for (scoreTime, plain) in entries {
        try table.insert(scoreTime: scoreTime,
                         meter: meter(plain),
                         extras: extras)
    }

    try table.setPickup(pickup)

    return table
}

// A meter table from its summary (see `meterSummary(_:)`), such as
// `["pickup 1/4", "0 3/4", "5/2 6/8"]`.
internal func meterTable(summary: [String]) throws -> MeterTable {
    var entries: [(ScoreTime, String)] = []
    var pickup = ScoreDuration.zero

    for line in summary {
        let fields = line.split(separator: " ").map(String.init)

        if fields[0] == "pickup" {
            pickup = try #require(ScoreDuration(plain: fields[1]))
        } else {
            try entries.append((#require(ScoreTime(plain: fields[0])), fields[1]))
        }
    }

    return try meterTable(entries, pickup: pickup)
}

// A one-part keyboard-score-time work with the given meter table, whose music is
// one note `length` long, starting at 0.
internal func meteredKeyboardWork(_ meterTable: MeterTable,
                                  length: ScoreDuration) -> Work {
    var noteTable = NoteTable<ScoreTime, NoteNumber>()

    noteTable.insert(attack: .zero,
                     duration: length,
                     pitch: NoteNumber(60))

    return Work(name: "Metered",
                content: .keyboardScore([Part(name: "Piano", noteTable: noteTable)],
                                        TempoMap(),
                                        meterTable,
                                        KeyTable()),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}

// A one-part standard-score work with the given meter table, whose music is
// one note `length` long, starting at 0.
internal func meteredStandardWork(_ meterTable: MeterTable,
                                  length: ScoreDuration) -> Work {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    noteTable.insert(attack: .zero,
                     duration: length,
                     pitch: Pitch(stringLiteral: "C4"))

    return Work(name: "Metered",
                content: .standardScore([Part(name: "Piano", noteTable: noteTable)],
                                        TempoMap(),
                                        meterTable,
                                        KeyTable()),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}

// A rational number as a simple fraction (`3/2`), or a whole number (`2`).
internal func simpleFraction(_ value: Number) -> String {
    value.denominator == 1 ? "\(value.numerator)" : "\(value.numerator)/\(value.denominator)"
}

// A tempo from its plain form, such as `"3/8=90"` for ♩. = 90.
internal func tempo(_ plain: String) -> Tempo {
    Tempo(plain: plain).require()
}

// Each entry of a work's tempo map as its time in quarter notes, its tempo in
// quarter notes per minute, and its text, if any: `"2 90 a tempo"`.
internal func tempoSummary(_ work: Work) throws -> [String] {
    try #require(work.tempoMap).map { entry in
        let time = (entry.scoreTime - ScoreTime.zero).numberValue.doubleValue * 4
        let rate = entry.tempo.numberValue.doubleValue * 4

        return [time.formatted(.number.grouping(.never)),
                rate.formatted(.number.grouping(.never)),
                stringValue(entry.extras, .tempoText)].compactMap(\.self).joined(separator: " ")
    }
}

// A `meterSymbol` extra naming `name` (`common` or `cut`).
internal func meterSymbolExtras(_ name: String) -> Extras {
    Extras(elements: [Extra(name: Extra.meterSymbol.name,
                            values: [.string(name)])])
}

// Each bar as `"<start>+<length>"`, followed by its meter where the
// meter is written, and by `pickup` for a pickup bar.
internal func exportBarSummary(_ bars: [ExportBar]) -> [String] {
    bars.map { bar in
        var text = "\(simpleFraction(bar.start.numberValue))+\(simpleFraction(bar.length.numberValue))"

        if bar.isMeterWritten {
            text += " \(bar.meter.plain)"
        }

        if bar.isPickup {
            text += " pickup"
        }

        return text
    }
}

// An ABC time signature as the text of its `M:` field.
internal func abcTimeSignatureText(_ timeSignature: ABCTimeSignature) -> String {
    switch timeSignature {
    case .common:
        "C"

    case let .complex(additive):
        "(" + additive.numerators.map(String.init).joined(separator: "+") + ")/\(additive.denominator)"

    case .cut:
        "C|"

    case .empty:
        "none"

    case let .standard(standard):
        "\(standard.numerator)/\(standard.denominator)"
    }
}

// The `type` of every `\meter` tag in the score's first voice, in order.
internal func guidoExportedMeterTypes(_ score: Guido.Score) -> [String] {
    flatten(score.voices[0].symbols).compactMap {
        if case let .tag(.meter(meter)) = $0 { meter.type } else { nil }
    }
}

// The first track's time signatures and markers, at 480 ticks per
// quarter, as `"<tick> <meter>"` and `"<tick> <marker text>"`.
internal func midiExportedMeterEvents(_ summary: [String]) throws -> [String] {
    let work = try meteredKeyboardWork(meterTable(summary: summary), length: dur(4))
    let sequence = try MIDI.Exporter().convert(work)

    return sequence.tracks[0].events.compactMap { event in
        switch event {
        case let .meta(eventTime, .marker(text)):
            "\(eventTime.uintValue) \(text.stringValue)"

        case let .meta(eventTime, .timeSignature(timeSignature)):
            "\(eventTime.uintValue) \(timeSignature.numerator)/\(1 << timeSignature.denominator)"

        default:
            nil
        }
    }
}

// Imports a one-track file at 480 ticks per quarter with a time
// signature in each power-of-two meter at each tick, each with an
// optional marker at the same tick, and one note.
internal func midiImportedMeters(_ meters: [(tick: UInt, meter: String, marker: String?)]) throws -> Work {
    var events: [SMFEvent] = []

    for entry in meters {
        let timeMeter = meter(entry.meter)
        let term = try #require(timeMeter.terms.first)
        let timeSignature = try #require(SMFTimeSignature(numerator: term.numerators[0],
                                                          denominator: UInt(term.denominator.trailingZeroBitCount),
                                                          clocksPerClick: 24,
                                                          thirtySecondsPerQuarter: 8))

        events.append(.meta(SMFEventTime(entry.tick), .timeSignature(timeSignature)))

        if let marker = entry.marker {
            try events.append(.meta(SMFEventTime(entry.tick), .marker(#require(SMFText(stringValue: marker)))))
        }
    }

    events.append(.midi(.zero, .noteOn(MIDIChannel(1), MIDIData1Value(60), MIDIData1Value(100))))
    events.append(.midi(SMFEventTime(7_680), .noteOff(MIDIChannel(1), MIDIData1Value(60), MIDIData1Value(64))))
    events.append(.meta(SMFEventTime(7_680), .endOfTrack))

    return try MIDI.Importer().convert(SMFSequence(format: .format0,
                                                   division: .metrical(SMFTickRate(480)),
                                                   tracks: [SMFTrack(events: events)]))
}

// Each measure of the exported score's first part as its number,
// `implicit` if it's implicit, and the meter of any `<time>` it writes.
internal func musicXMLExportedMeasures(_ meterTable: MeterTable,
                                       length: ScoreDuration) throws -> [String] {
    let score = try MusicXML.Exporter().convert(meteredStandardWork(meterTable, length: length))

    return score.parts[0].measures.map { measure in
        var text = measure.number

        if measure.isImplicit {
            text += " implicit"
        }

        for case let .attributes(attributes) in measure.items {
            for time in attributes.time {
                text += " " + (convertToMeter(time)?.plain ?? "?")
            }
        }

        return text
    }
}

// A `<time>` of `beats` over `beatType`, with an optional `symbol`.
internal func musicXMLTime(_ beats: String,
                           _ beatType: String,
                           symbol: String? = nil) -> String {
    let symbolAttribute = symbol.map { " symbol=\"\($0)\"" } ?? ""

    return "<time\(symbolAttribute)><beats>\(beats)</beats><beat-type>\(beatType)</beat-type></time>"
}

// Reads a one-part score whose measures hold the given `<attributes>`
// content (after one division per quarter, in the first) and notes.
// A score with a part for each `<score-part>` body in `scoreParts`, each a quarter note C5.
internal func readMusicXMLScoreParts(_ scoreParts: [String]) throws -> Work {
    let partList = scoreParts.enumerated().map { index, scorePart in
        #"<score-part id="P\#(index + 1)">\#(scorePart)</score-part>"#
    }
    let parts = scoreParts.indices.map { index in
        #"<part id="P\#(index + 1)"><measure number="1"><attributes><divisions>1</divisions></attributes>"#
            + "<note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>"
            + "</measure></part>"
    }
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
        <part-list>\(partList.joined())</part-list>
        \(parts.joined(separator: "\n"))
        </score-partwise>
        """
    let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)), as: .musicXML)

    return try #require(works.first)
}

internal func readMusicXMLMeteredMeasures(_ measures: [(attributes: String, notes: String)],
                                          isFirstImplicit: Bool = false) throws -> Work {
    let items = measures.enumerated().map { index, measure in
        let number = isFirstImplicit ? index : index + 1
        let implicit = isFirstImplicit && index == 0 ? #" implicit="yes""# : ""
        let divisions = index == 0 ? "<divisions>1</divisions>" : ""

        let attributes = "<attributes>\(divisions)\(measure.attributes)</attributes>"

        return #"<measure number="\#(number)"\#(implicit)>\#(attributes)\#(measure.notes)</measure>"#
    }
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
          </part-list>
          <part id="P1">\(items.joined())</part>
        </score-partwise>
        """
    let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)),
                                             as: .musicXML)

    return try #require(works.first)
}

// A `<metronome>` mark as `"<beat unit><dots> = <per minute>"` (such as
// `"quarter. = 80"`), or `nil` for no mark or one in another form.
internal func metronomeText(_ metronome: MXLMetronome?) -> String? {
    guard let metronome,
          case let .beatUnit(beatUnit, _, .perMinute(perMinute)) = metronome.content
    else { return nil }

    return "\(beatUnit.beatUnit)" + String(repeating: ".", count: beatUnit.dot) + " = \(perMinute.value)"
}

internal func abcExportWarnings(_ work: Work) throws -> [ExternWarning] {
    let warnings = WarningCollector()

    _ = try ABC.Exporter().write(works: [work], as: .abc, warnings: warnings)

    return warnings.warnings
}

internal func firstPartOrnamentations(_ work: Work) throws -> [ScoreNotes.Ornamentation?] {
    try #require(standardScoreParts(of: work)?.first).mergedNoteTable.map(\.ornamentation)
}

internal func exportJohnnySonicScore(_ notes: [(attack: ScoreTime, key: UInt, ornamentation: KeyNotes.Ornamentation?)],
                                     fermataMode: RenderingOptions.FermataMode = .tempoChanges) throws -> JohnnySonic.Score {
    var noteTable = NoteTable<ScoreTime, NoteNumber>()

    for note in notes {
        try noteTable.insert(attack: note.attack,
                             duration: dur(1, 4),
                             pitch: NoteNumber(note.key),
                             ornamentation: note.ornamentation)
    }

    let part = Part(name: "P", noteTable: noteTable)
    let work = Work(name: "Rendered",
                    content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                    instruments: testInstruments(),
                    defaultInstrumentID: vanillaID)

    return try JohnnySonic.Exporter().convert(work, fermataMode: fermataMode)
}

internal func johnnySonicNotes(_ score: JohnnySonic.Score) -> [DKMPitchesNote] {
    score.commands.compactMap { command in
        guard case let .pitchesNote(note) = command
        else { return nil }

        return note
    }
    .sorted { $0.startBeat < $1.startBeat }
}

internal func johnnySonicTempoLines(_ score: JohnnySonic.Score) -> [DKMTempoLine] {
    score.commands.compactMap { command in
        guard case let .tempoLine(line) = command
        else { return nil }

        return line
    }
}

internal func exportMIDISequence(_ notes: [(attack: ScoreTime, key: UInt, ornamentation: KeyNotes.Ornamentation?)],
                                 fermataMode: RenderingOptions.FermataMode = .tempoChanges) throws -> MIDI.Sequence {
    var noteTable = NoteTable<ScoreTime, NoteNumber>()

    for note in notes {
        try noteTable.insert(attack: note.attack,
                             duration: dur(1, 4),
                             pitch: NoteNumber(note.key),
                             ornamentation: note.ornamentation)
    }

    let part = Part(name: "P", noteTable: noteTable)
    let work = Work(name: "Rendered",
                    content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                    instruments: testInstruments(),
                    defaultInstrumentID: vanillaID)

    return try MIDI.Exporter().convert(work, fermataMode: fermataMode)
}

internal func midiFermataMarkers(_ sequence: MIDI.Sequence) -> [MIDIFermataMarker] {
    sequence.tracks[0].events.compactMap { event in
        guard case let .meta(time, .marker(text)) = event,
              text.stringValue == "Fermata"
        else { return nil }

        return MIDIFermataMarker(tick: time.uintValue, text: text.stringValue)
    }
}

internal func midiNoteOns(_ sequence: MIDI.Sequence) -> [(tick: UInt, key: UInt)] {
    sequence.tracks.dropFirst().flatMap(\.events).compactMap { event -> (tick: UInt, key: UInt)? in
        guard case let .midi(time, .noteOn(_, key, _)) = event
        else { return nil }

        return (time.uintValue, key.uintValue)
    }
    .sorted { ($0.tick, $0.key) < ($1.tick, $1.key) }
}

internal func midiTempoTicks(_ sequence: MIDI.Sequence) -> [UInt] {
    sequence.tracks[0].events.compactMap { event in
        guard case let .meta(time, .tempo) = event
        else { return nil }

        return time.uintValue
    }
}

// The conductor track's key signature events, at 480 ticks per quarter,
// as `"<tick> <sf> <mi>"`.
internal func midiExportedKeyEvents(_ table: KeyTable<ScoreTime>) throws -> [String] {
    let sequence = try MIDI.Exporter().convert(keyedKeyboardWork(table))

    return midiKeySignatureSummary(sequence.tracks[0].events)
}

// Each key signature meta event among `events` as `"<tick> <sf> <mi>"`,
// with `sf` signed: `"0 -3 1"` is three flats, minor, at tick 0.
internal func midiKeySignatureSummary(_ events: [MIDI.Event]) -> [String] {
    events.compactMap { event in
        guard case let .meta(eventTime, .keySignature(keySignature)) = event,
              let bytes = keySignature.bytesValue
        else { return nil }

        return "\(eventTime.uintValue) \(Int8(bitPattern: bytes[0])) \(bytes[1])"
    }
}

internal func guidoExportWarnings(_ work: Work) throws -> [ExternWarning] {
    let warnings = WarningCollector()

    _ = try Guido.Exporter().write(works: [work], as: .gmn, warnings: warnings)

    return warnings.warnings
}

internal func writeGuido(_ work: Work) throws -> String {
    let file = try Guido.Exporter().write(works: [work], as: .gmn)
    let data = try #require(file.regularFileContents)

    return try #require(String(data: data, encoding: .utf8))
}

internal func guidoNotes(_ gmn: String) throws -> [ScoreNotes.Note] {
    try Array(guidoPart(gmn).mergedNoteTable)
}

internal func guidoPart(_ gmn: String) throws -> Part<ScoreTime, Pitch> {
    try #require(standardScoreParts(of: readGuido(gmn))?.first)
}

// C4 for a quarter, then D4 graced by D4, panning from left to right over the bar.
internal func renderedPerformance() throws -> WorkPerformance {
    let event = try #require(NoteTable<ScoreTime, NoteNumber>.GraceFigure.Event(pitches: [NoteNumber(62)]))
    let figure = try #require(NoteTable<ScoreTime, NoteNumber>.GraceFigure(events: [event]))
    var noteTable = NoteTable<ScoreTime, NoteNumber>()

    noteTable.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(60))
    try noteTable.insert(attack: scoreTime(1, 4),
                         duration: dur(1, 4),
                         pitch: NoteNumber(62),
                         ornamentation: .init(graceBefore: figure))

    var part = Part(name: "P", noteTable: noteTable)

    part.panMap.insert(time: .zero, pan: .left)
    part.panMap.insert(time: scoreTime(1, 1), pan: .right)

    let work = Work(name: "Graced",
                    content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                    instruments: testInstruments(),
                    defaultInstrumentID: vanillaID)
    let rendered = try work.rendered().work
    let wall = try #require(try rendered.convert(timeBasis: .wall, pitchNotation: .keyboard))

    return try #require(WorkPerformance(work: wall))
}

internal func exportTonePitches(_ tones: [ExportTone]) -> [Pitch] {
    tones.map(\.pitch)
}

// The slices of a part with these notes (attack, duration, pitch), in whole
// notes, at these boundaries.
internal func exportSlices(_ notes: [(Int, Int, Pitch)],
                           at boundaries: [Int]) -> [ExportSlice] {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for (attack, duration, pitch) in notes {
        noteTable.insert(attack: scoreTime(attack), duration: dur(duration), pitch: pitch)
    }

    return ExportSlice.slices(of: ExportTone.tones(of: noteTable),
                              at: boundaries.map { scoreTime($0) })
}

// A note as `heldTiesSummary(_:)` gives it.
internal func heldTiesEntry(_ pitch: Pitch,
                            _ attack: Int,
                            _ duration: Int) -> String {
    "\(pitch) \(scoreTime(attack).numberValue) \(dur(duration).numberValue)"
}

// Each note as `"<pitch> <attack> <duration>"`, in whole notes, sorted.
internal func heldTiesSummary(_ noteTable: NoteTable<ScoreTime, Pitch>) -> [String] {
    noteTable.map { "\($0.startPitch) \($0.attack.numberValue) \($0.duration.numberValue)" }.sorted()
}

// A one-whole-note tone at `attack`.
internal func heldTiesTone(_ attack: Int,
                           _ pitch: Pitch,
                           isTied: Bool = false) -> HeldTies.Tone {
    HeldTies.Tone(attack: scoreTime(attack),
                  duration: dur(1),
                  extras: nil,
                  isTied: isTied,
                  pitch: pitch)
}

internal func musicXMLExportWarnings(_ work: Work) throws -> [ExternWarning] {
    let warnings = WarningCollector()

    _ = try MusicXML.Exporter().write(works: [work], as: .musicXML, warnings: warnings)

    return warnings.warnings
}

internal func firstMarkTable(_ work: Work) throws -> [String] {
    try #require(standardScoreParts(of: work)?.first).markTable.map { "\($0.time) \($0.mark)" }
}

internal func musicXMLNoteItem(_ step: String,
                               _ octave: Int,
                               duration: Int = 4,
                               chord: Bool = false,
                               type: String? = nil,
                               extra: String = "",
                               notations: String = "") -> String {
    """
    <note>
      \(chord ? "<chord/>" : "")
      <pitch><step>\(step)</step><octave>\(octave)</octave></pitch>
      <duration>\(duration)</duration>
      <voice>1</voice>
      \(type.map { "<type>\($0)</type>" } ?? "")
      \(extra)
      \(notations.isEmpty ? "" : "<notations>\(notations)</notations>")
    </note>
    """
}

internal func readMusicXMLDocument(_ items: [String]) throws -> Work {
    try readMusicXMLText("""
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
          </part-list>
          <part id="P1">
            <measure number="1">
              <attributes><divisions>4</divisions></attributes>
              \(items.joined(separator: "\n"))
            </measure>
          </part>
        </score-partwise>
        """)
}

internal func readMusicXMLText(_ text: String) throws -> Work {
    try #require(MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(text.utf8)), as: .musicXML).first)
}

internal func writeMusicXML(_ work: Work) throws -> String {
    let file = try MusicXML.Exporter().write(works: [work], as: .musicXML)
    let data = try #require(file.regularFileContents)

    return try #require(String(data: data, encoding: .utf8))
}

// Each `<key>` the first exported part writes, as
// `"<measure>@<position> <fifths> <mode>"` for a traditional key or
// `"<measure>@<position> <accidentals>"` for a non-traditional one, where
// the position into the measure is in sixteenth notes.
internal func musicXMLExportedKeys(_ table: KeyTable<ScoreTime>) throws -> [String] {
    let score = try MusicXML.Exporter().convert(keyedStandardWork(table,
                                                                  pitches: Array(repeating: .c4, count: 8),
                                                                  meterTable: meterTable([(.zero, "4/4")])))
    var result: [String] = []

    for measure in score.parts[0].measures {
        var position = 0
        var divisions = 1

        for item in measure.items {
            switch item {
            case let .attributes(attributes):
                if let value = attributes.divisions?.intValue {
                    divisions = value
                }

                for key in attributes.key {
                    result.append("\(measure.number)@\(position * 4 / divisions) \(musicXMLKeyDescription(key))")
                }

            case let .note(note):
                if case let .regularNote(fullNote, duration, _) = note.content, !fullNote.isChord {
                    position += duration.intValue
                }

            default:
                continue
            }
        }
    }

    return result
}

internal func musicXMLKeyDescription(_ key: MXLKey) -> String {
    switch key.content {
    case let .nonTraditionalKey(groups):
        groups.map { "\($0.step)".uppercased() + ($0.alter < 0 ? "b" : "#") }.joined(separator: " ")

    case let .traditionalKey(traditional):
        ["\(traditional.fifths.intValue)", traditional.mode].compactMap(\.self).joined(separator: " ")
    }
}

internal func nontraditionalKeyXML(_ pairs: [(step: String, alter: String)]) -> String {
    "<key>" + pairs.map { "<key-step>\($0.step)</key-step><key-alter>\($0.alter)</key-alter>" }.joined() + "</key>"
}

internal func traditionalKeyXML(_ fifths: Int,
                                mode: String? = nil) -> String {
    "<key><fifths>\(fifths)</fifths>" + (mode.map { "<mode>\($0)</mode>" } ?? "") + "</key>"
}

internal func musicXMLDocument(_ measures: [[String]]) -> String {
    let body = measures.enumerated().map { index, items in
        """
        <measure number="\(index + 1)">
        \(index == 0 ? "<attributes><divisions>4</divisions></attributes>" : "")
        \(items.joined(separator: "\n"))
        </measure>
        """
    }.joined(separator: "\n")

    return """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
          </part-list>
          <part id="P1">
        \(body)
          </part>
        </score-partwise>
        """
}

internal func musicXMLImportedPart(_ items: [String]) throws -> Part<ScoreTime, Pitch> {
    try musicXMLImportedPart(measures: [items])
}

internal func musicXMLImportedPart(measures: [[String]]) throws -> Part<ScoreTime, Pitch> {
    try #require(musicXMLImportedParts(musicXMLDocument(measures)).first)
}

// Two MusicXML parts of one measure each.
internal func musicXMLImportedTwoParts(eachInOnePart measures: [[String]]) throws -> [Part<ScoreTime, Pitch>] {
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>
            <score-part id="P1"><part-name>P</part-name></score-part>
            <score-part id="P2"><part-name>Q</part-name></score-part>
          </part-list>
          <part id="P1">
            <measure number="1"><attributes><divisions>4</divisions></attributes>\(measures[0].joined())</measure>
          </part>
          <part id="P2">
            <measure number="1"><attributes><divisions>4</divisions></attributes>\(measures[1].joined())</measure>
          </part>
        </score-partwise>
        """

    return try musicXMLImportedParts(musicXML)
}

internal func musicXMLImportWarnings(_ items: [String]) throws -> [ExternWarning] {
    let warnings = WarningCollector()

    _ = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXMLDocument([items]).utf8)),
                                     as: .musicXML,
                                     warnings: warnings)

    return warnings.warnings
}

internal func mxlGrace(_ step: String,
                       _ octave: Int = 4,
                       type: String? = nil,
                       dots: Int = 0,
                       chord: Bool = false,
                       tie: String? = nil,
                       attributes: String = "",
                       notations: String = "") -> String {
    """
    <note>
      <grace \(attributes)/>
      \(chord ? "<chord/>" : "")
      <pitch><step>\(step)</step><octave>\(octave)</octave></pitch>
      \(tie.map { #"<tie type="\#($0)"/>"# } ?? "")
      <voice>1</voice>
      \(type.map { "<type>\($0)</type>" } ?? "")
      \(String(repeating: "<dot/>", count: dots))
      \(notations.isEmpty ? "" : "<notations>\(notations)</notations>")
    </note>
    """
}

internal func mxlNote(_ step: String,
                      _ octave: Int,
                      _ duration: Int,
                      voice: Int = 1,
                      chord: Bool = false,
                      tie: String? = nil,
                      type: String? = nil,
                      extra: String = "",
                      notations: String = "") -> String {
    """
    <note>
      \(chord ? "<chord/>" : "")
      <pitch><step>\(step)</step><octave>\(octave)</octave></pitch>
      <duration>\(duration)</duration>
      \(tie.map { #"<tie type="\#($0)"/>"# } ?? "")
      <voice>\(voice)</voice>
      \(type.map { "<type>\($0)</type>" } ?? "")
      \(extra)
      \(notations.isEmpty ? "" : "<notations>\(notations)</notations>")
    </note>
    """
}

// A standard-pitch grace figure of one event, with `pitches` struck together.
internal func graceFigure(_ pitches: Pitch...) throws -> ScoreNotes.GraceFigure {
    let event = try #require(ScoreNotes.GraceFigure.Event(pitches: pitches))

    return try #require(ScoreNotes.GraceFigure(events: [event]))
}

// A MusicXML grace-run event with `pitches` struck together and the given
// `<grace>` timing.
internal func graceRunEvent(_ pitches: [Pitch],
                            length: PositiveDuration<ScoreDuration>? = nil,
                            makeTime: ScoreDuration? = nil,
                            stealTimeFollowing: MXLPercent? = nil,
                            stealTimePrevious: MXLPercent? = nil) -> MusicXML.Importer.GraceRun.Event {
    MusicXML.Importer.GraceRun.Event(length: length,
                                     makeTime: makeTime,
                                     pitches: pitches,
                                     stealTimeFollowing: stealTimeFollowing,
                                     stealTimePrevious: stealTimePrevious)
}

// The proportion `numerator`/`denominator`, which must be valid.
internal func proportion(_ numerator: Int,
                         _ denominator: Int) throws -> Proportion {
    try #require(Proportion(numberValue: Number(numerator: numerator, denominator: denominator)))
}

// The notes of the first voice of a one-measure MusicXML part, at one
// division per quarter note, holding `items`.
internal func walkedFirstVoiceNotes(_ items: String,
                                    sourceLocation: SourceLocation = #_sourceLocation) throws -> [ScoreNotes.Note] {
    let results = try walkMusicXMLMeasure(items)
    let voice = try #require(results.first?.part.voices.first,
                             sourceLocation: sourceLocation)

    return Array(voice.noteTable)
}

// A MusicXML ornament writer for `part`, as the exporter makes one for the
// first part of the first work, with every slice start a bar time.
internal func musicXMLOrnamentWriter(_ part: Part<ScoreTime, Pitch>,
                                     sliceStarts: Set<ScoreTime> = []) -> MusicXML.Exporter.OrnamentWriter {
    MusicXML.Exporter.OrnamentWriter(part: part,
                                     markTable: part.markTable,
                                     partIndex: 0,
                                     sharedRolls: [:],
                                     sliceStarts: sliceStarts,
                                     barTimes: sliceStarts,
                                     warnings: WarningCollector(),
                                     workIndex: 0)
}

// Each regular `<note>` among `items`, summarized.
internal func mxlNoteItems(_ items: [MXLMusicItem]) -> [ExportedMXLNote] {
    items.compactMap { item in
        guard case let .note(note) = item,
              case let .regularNote(fullNote, duration, tie) = note.content
        else { return nil }

        let step = switch fullNote.content {
        case let .pitch(pitch):
            "\(pitch.step)"

        case .rest:
            "rest"

        default:
            "other"
        }

        return ExportedMXLNote(duration: duration.intValue,
                               isChord: fullNote.isChord,
                               step: step,
                               ties: tie.map(\.kind))
    }
}

// The parts of the first work in `abc`, read by the ABC importer.
internal func abcParts(_ abc: String,
                       options: ImportOptions = .default) throws -> [Part<ScoreTime, Pitch>] {
    let works = try ABC.Importer().read(from: FileWrapper(regularFileWithContents: Data(abc.utf8)),
                                        as: .abc,
                                        options: options)
    let work = try #require(works.first)

    registerInstruments(of: work)

    return try #require(standardScoreParts(of: work))
}

// The one part of the first work in `abc`, requiring there be just one.
internal func onlyABCPart(_ abc: String) throws -> Part<ScoreTime, Pitch> {
    let parts = try abcParts(abc)

    try #require(parts.count == 1)

    return parts[0]
}

// The parts of the work in `gmn`, read by the Guido importer.
internal func guidoParts(_ gmn: String,
                         options: ImportOptions = .default) throws -> [Part<ScoreTime, Pitch>] {
    let work = try Guido.Importer().convert(Guido.Parser().parse(Data(gmn.utf8)), options: options)

    return try #require(standardScoreParts(of: work))
}

// The one part of the work in `gmn`, requiring there be just one.
internal func onlyGuidoPart(_ gmn: String) throws -> Part<ScoreTime, Pitch> {
    let parts = try guidoParts(gmn)

    try #require(parts.count == 1)

    return parts[0]
}

// The parts of `sequence`, read by the MIDI importer.
internal func midiParts(_ sequence: SMFSequence,
                        options: ImportOptions = .default) throws -> [Part<ScoreTime, NoteNumber>] {
    try #require(keyboardScoreParts(of: MIDI.Importer().convert(sequence, options: options)))
}

// A format 1 sequence of an empty conductor track, then `tracks`.
internal func midiSequence(_ tracks: [SMFTrack]) -> SMFSequence {
    SMFSequence(format: .format1,
                division: .metrical(SMFTickRate(480)),
                tracks: [SMFTrack(events: [.meta(.zero, .endOfTrack)])] + tracks)
}

// A channel volume (CC 7) change to `volume` on `channel` at `tick`.
internal func midiVolume(_ channel: MIDIChannel,
                         _ volume: UInt,
                         at tick: UInt = 0) -> SMFEvent {
    .midi(SMFEventTime(tick), .controlChange(channel, .channelVolumeMSB, MIDIData1Value(clamping: volume)))
}

// The strand balances of each part that `tracks` import as, with the warnings.
internal func midiVolumeBalances(_ tracks: [[SMFEvent]],
                                 options: ImportOptions = .default) throws -> (balances: [[Int]], warnings: [ExternWarning]) {
    let warnings = WarningCollector()
    let work = try MIDI.Importer().convert(midiVolumeSequence(tracks), options: options, warnings: warnings)
    let parts = try #require(keyboardScoreParts(of: work))

    return (parts.map { $0.strands.map(\.balance) }, warnings.warnings)
}

// A quarter note on `channel` at `tick`, for a track in `midiVolumeSequence(_:division:)`.
internal func midiVolumeNote(_ channel: MIDIChannel,
                             at tick: UInt = 0) -> [SMFEvent] {
    [.midi(SMFEventTime(tick), .noteOn(channel, MIDIData1Value(60), MIDIData1Value(80))),
     .midi(SMFEventTime(tick + 480), .noteOff(channel, MIDIData1Value(60), MIDIData1Value(64)))]
}

// A format 1 sequence of a track for each of `tracks`, whose events are put in
// time order and ended.
internal func midiVolumeSequence(_ tracks: [[SMFEvent]],
                                 division: SMFDivision = .metrical(SMFTickRate(480))) -> SMFSequence {
    SMFSequence(format: .format1,
                division: division,
                tracks: tracks.map { events in
                    let sorted = events.sorted { $0.eventTime < $1.eventTime }

                    return SMFTrack(events: sorted + [.meta(sorted.last?.eventTime ?? .zero, .endOfTrack)])
                })
}

// A track of one quarter note on `channel`, named `name` (unless empty), with the sustain
// pedal down over it if `sustain`.
internal func midiTrack(_ name: String,
                        channel: UInt,
                        key: UInt,
                        sustain: Bool = false) -> SMFTrack {
    let midiChannel = MIDIChannel(clamping: channel)
    var events: [SMFEvent] = []

    if let text = SMFText(stringValue: name), !name.isEmpty {
        events.append(.meta(.zero, .sequenceTrackName(text)))
    }

    if sustain {
        events.append(.midi(.zero, .controlChange(midiChannel, .sustain, MIDIData1Value(127))))
    }

    events.append(.midi(.zero, .noteOn(midiChannel, MIDIData1Value(clamping: key), MIDIData1Value(100))))
    events.append(.midi(SMFEventTime(480), .noteOff(midiChannel, MIDIData1Value(clamping: key), MIDIData1Value(64))))

    if sustain {
        events.append(.midi(SMFEventTime(480), .controlChange(midiChannel, .sustain, MIDIData1Value(0))))
    }

    events.append(.meta(SMFEventTime(480), .endOfTrack))

    return SMFTrack(events: events)
}

// The first `<attributes>` of the first measure of the first part of `score`.
internal func musicXMLFirstAttributes(_ score: MusicXML.Score) -> MXLAttributes? {
    score.parts.first?.measures.first?.items.lazy.compactMap { item -> MXLAttributes? in
        guard case let .attributes(attributes) = item
        else { return nil }

        return attributes
    }.first
}

// The parts of the first work in `musicXML`, read by the MusicXML importer.
internal func musicXMLParts(_ musicXML: String,
                            options: ImportOptions = .default) throws -> [Part<ScoreTime, Pitch>] {
    let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)),
                                             as: .musicXML,
                                             options: options)
    let work = try #require(works.first)

    registerInstruments(of: work)

    return try #require(standardScoreParts(of: work))
}

// The one part of the first work in `musicXML`, requiring there be just one.
internal func onlyMusicXMLPart(_ musicXML: String,
                               options: ImportOptions = .default) throws -> Part<ScoreTime, Pitch> {
    let parts = try musicXMLParts(musicXML, options: options)

    try #require(parts.count == 1)

    return parts[0]
}

// Two strands with no layout hints, one high and one low, on `instrument`.
internal func unhintedPart(instrument: String) -> Part<ScoreTime, Pitch> {
    var upper = NoteTable<ScoreTime, Pitch>()
    var lower = NoteTable<ScoreTime, Pitch>()
    var instrumentTable = InstrumentTable<ScoreTime>()

    upper.insert(attack: .zero, duration: dur(1), pitch: .e5)
    lower.insert(attack: .zero, duration: dur(1), pitch: .c3)
    instrumentTable.insert(time: .zero, instrumentID: instrumentID(instrument))

    return Part(name: "P",
                strands: [Strand(noteTable: upper), Strand(noteTable: lower)],
                instrumentTable: instrumentTable)
}

// A standard-score work of `part` alone, in 4/4.
internal func fourFourWork(_ part: Part<ScoreTime, Pitch>) -> Work {
    var meterTable = MeterTable()

    _ = try? meterTable.insert(scoreTime: .zero, meter: Meter(plain: "4/4").require())

    return Work(name: "Strands",
                content: .standardScore([part], TempoMap(), meterTable, KeyTable()),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}

// The channel `message` is on, or 0 if it is not a control change or a note message.
internal func channelNumber(_ message: MIDIChannelMessage) -> UInt {
    switch message {
    case let .controlChange(channel, _, _),
         let .noteOff(channel, _, _),
         let .noteOn(channel, _, _):
        channel.uintValue

    default:
        0
    }
}

// The expression (CC 11 MSB) values `performance` sends on `channel`, in order.
internal func channelExpressionValues(_ performance: WorkPerformance,
                                      on channel: UInt) -> [UInt] {
    performance.events.compactMap { event in
        guard case let .controlChange(eventChannel, .expressionControllerMSB, value) = event.message,
              eventChannel.uintValue == channel
        else { return nil }

        return value.uintValue
    }
}

// The channel of each note-on `performance` sends, in order.
internal func noteOnChannels(_ performance: WorkPerformance) -> [UInt] {
    performance.events.compactMap { event in
        guard case let .noteOn(channel, _, _) = event.message
        else { return nil }

        return channel.uintValue
    }
}

// A wall-time note table of `notes`, each as (attack, duration) in seconds and a key.
internal func wallNotes(_ notes: [(Double, Double, UInt)]) -> NoteTable<WallTime, NoteNumber> {
    var noteTable = NoteTable<WallTime, NoteNumber>()

    for (attack, duration, key) in notes {
        noteTable.insert(attack: makeWallTime(attack),
                         duration: makeWallDuration(duration),
                         pitch: makeNoteNumber(key))
    }

    return noteTable
}

// A wall-time strand named `name` of `notes` (see `wallNotes(_:)`), with its own instrument
// table on `instrumentID`.
internal func wallStrand(_ name: String,
                         _ notes: [(Double, Double, UInt)],
                         instrumentID: InstrumentID) -> Strand<WallTime, NoteNumber> {
    var instrumentTable = InstrumentTable<WallTime>()

    instrumentTable.insert(time: .zero, instrumentID: instrumentID)

    return Strand(name: name, noteTable: wallNotes(notes), instrumentTable: instrumentTable)
}

// A part at f on the vanilla instrument: its upper strand has a note at 0 and follows the
// part; its lower strand has a note at a quarter, with its own dynamic map at p and its own
// instrument table on a violin.
internal func ownStrandScorePart() -> Part<ScoreTime, NoteNumber> {
    var upper = NoteTable<ScoreTime, NoteNumber>()
    var lower = NoteTable<ScoreTime, NoteNumber>()
    var partDynamics = DynamicMap<ScoreTime>()
    var ownDynamics = DynamicMap<ScoreTime>()
    var ownInstruments = InstrumentTable<ScoreTime>()

    upper.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(72))
    lower.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: NoteNumber(48))
    partDynamics.insert(time: .zero, dynamic: .f)
    ownDynamics.insert(time: .zero, dynamic: .p)
    ownInstruments.insert(time: .zero, instrumentID: instrumentID("Violin"))

    return Part(name: "Piano",
                strands: [Strand(noteTable: upper),
                          Strand(noteTable: lower, instrumentTable: ownInstruments, dynamicMap: ownDynamics)],
                dynamicMap: partDynamics)
}

// The wall-time counterpart of `ownStrandScorePart()`, its lower strand's note at 1 second.
internal func ownStrandWallPart() -> Part<WallTime, NoteNumber> {
    var upper = NoteTable<WallTime, NoteNumber>()
    var lower = NoteTable<WallTime, NoteNumber>()
    var partDynamics = DynamicMap<WallTime>()
    var ownDynamics = DynamicMap<WallTime>()
    var ownInstruments = InstrumentTable<WallTime>()

    upper.insert(attack: .zero, duration: makeWallDuration(0.5), pitch: makeNoteNumber(72))
    lower.insert(attack: makeWallTime(1), duration: makeWallDuration(0.5), pitch: makeNoteNumber(48))
    partDynamics.insert(time: .zero, dynamic: .f)
    ownDynamics.insert(time: .zero, dynamic: .p)
    ownInstruments.insert(time: .zero, instrumentID: instrumentID("Violin"))

    return Part(name: "Piano",
                strands: [Strand(noteTable: upper),
                          Strand(noteTable: lower, instrumentTable: ownInstruments, dynamicMap: ownDynamics)],
                dynamicMap: partDynamics)
}

// A note table of `pitches` as quarter notes, one after another from 0, each with `extras`.
internal func quarterNotes(_ pitches: [Pitch],
                           extras: Extras? = nil) -> NoteTable<ScoreTime, Pitch> {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for (index, pitch) in pitches.enumerated() {
        noteTable.insert(attack: scoreTime(index, 4), duration: dur(1, 4), pitch: pitch, extras: extras)
    }

    return noteTable
}

// An `exportStaff` extra of `staff`, and an `exportClef` extra of `clef` if given.
internal func staffExtras(_ staff: Int,
                          clef: String? = nil) -> Extras {
    Extras(elements: [Extra(name: Extra.exportStaff.name, values: [.int(staff)])]
        + (clef.map { [Extra(name: Extra.exportClef.name, values: [.string($0)])] } ?? []))
}

// A keyboard-pitch note table of one quarter note on `key`, at 0.
internal func keyboardQuarter(_ key: UInt) -> NoteTable<ScoreTime, NoteNumber> {
    var noteTable = NoteTable<ScoreTime, NoteNumber>()

    noteTable.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(key))

    return noteTable
}

// A score-time instrument table of a violin, from 0.
internal func violinTable() -> InstrumentTable<ScoreTime> {
    var instrumentTable = InstrumentTable<ScoreTime>()

    instrumentTable.insert(time: .zero, instrumentID: instrumentID("Violin"))

    return instrumentTable
}

// A score-time dynamic map of `dynamic`, from 0.
internal func dynamicMap(_ dynamic: Dynamic) -> DynamicMap<ScoreTime> {
    var map = DynamicMap<ScoreTime>()

    map.insert(time: .zero, dynamic: dynamic)

    return map
}

// A part's instruments as `makeScorePart` gives them for a part that declares none.
internal func noPartInstruments() -> MusicXML.Exporter.PartInstruments {
    MusicXML.Exporter.PartInstruments(firstID: nil,
                                      midiInstruments: [:],
                                      strandTimelines: [])
}

// The `<score-instrument>` ids each strand of a part names, in order of time.
internal func timelineIDs(_ partInstruments: MusicXML.Exporter.PartInstruments) -> [[String]] {
    partInstruments.strandTimelines.map { $0.map(\.id) }
}

// The tempo map of `(quarter note, plain tempo)` pairs.
internal func quarterTempoMap(_ entries: [(Int, String)]) throws -> TempoMap {
    var tempoMap = TempoMap()

    for (quarters, plain) in entries {
        try tempoMap.insert(scoreTime: scoreTime(quarters, 4), tempo: #require(Tempo(plain: plain)))
    }

    return tempoMap
}

// The catalog entry each part's first instrument was copied from.
internal func openingCatalogIDs(of work: Work) throws -> [String?] {
    try #require(standardScoreParts(of: work)).map { part in
        part.instrumentTable.first?.instrumentID.flatMap { work.instruments[$0]?.origin?.catalogID?.stringValue }
    }
}

// A one-measure score of parts that declare no `<score-instrument>`, each
// given by the name elements of its `<score-part>`.
internal func readMusicXMLBareParts(_ names: [String],
                                    attributes: String = "") throws -> Work {
    let scoreParts = names.enumerated().map { index, names in
        "<score-part id=\"P\(index + 1)\">\(names)</score-part>"
    }
    let parts = names.indices.map { index in
        """
        <part id="P\(index + 1)"><measure number="1"><attributes><divisions>1</divisions>\(attributes)</attributes>\
        <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note>\
        </measure></part>
        """
    }

    return try readMusicXMLText(Fixtures.musicXMLScore(scoreParts: scoreParts.joined(),
                                                       parts: parts.joined()))
}

// Each part's instrument at the start of the music.
internal func openingInstruments(of work: Work) throws -> [Instrument] {
    try #require(standardScoreParts(of: work)).map { work.instrument(in: $0, at: .zero) }
}

// A one-measure score of parts with one instrument each, given by its
// sound ID, the part's `<clef>` and its half notes.
internal func readMusicXMLVoices(_ voices: [(soundID: String, clef: String, pitches: [String])],
                                 program: Int? = nil) throws -> Work {
    let scoreParts = voices.enumerated().map { index, voice in
        let id = "P\(index + 1)"
        let midi = program.map { "<midi-instrument id=\"\(id)-I1\"><midi-program>\($0)</midi-program></midi-instrument>" } ?? ""

        return """
        <score-part id="\(id)"><part-name>Voice</part-name><score-instrument id="\(id)-I1">\
        <instrument-name>Voice</instrument-name><instrument-sound>\(voice.soundID)</instrument-sound>\
        </score-instrument>\(midi)</score-part>
        """
    }
    let parts = voices.enumerated().map { index, voice in
        let notes = voice.pitches.map {
            "<note><pitch><step>\($0.prefix(1))</step><octave>\($0.suffix(1))</octave></pitch><duration>2</duration><type>half</type></note>"
        }

        return """
        <part id="P\(index + 1)"><measure number="1"><attributes><divisions>1</divisions>\(voice.clef)</attributes>\
        \(notes.joined())</measure></part>
        """
    }

    return try readMusicXMLText(Fixtures.musicXMLScore(scoreParts: scoreParts.joined(),
                                                       parts: parts.joined()))
}

// A one-part work of one note, C4, of `duration`, with `ornamentation`.
internal func ornamentedNoteWork(_ ornamentation: ScoreNotes.Ornamentation,
                                 duration: ScoreDuration = dur(1, 4)) throws -> Work {
    var part = Part<ScoreTime, Pitch>(name: "P")

    try part.strandNoteTable.insert(attack: .zero, duration: duration, pitch: .c4, ornamentation: ornamentation)

    return standardScoreWork(parts: [part])
}

// A quarter-note C4 then G4, with `figure` between them: after the first note or before the second.
internal func graceFigureWork(_ figure: ScoreNotes.GraceFigure,
                              isAfter: Bool = false) throws -> Work {
    var part = Part<ScoreTime, Pitch>(name: "P")

    try part.strandNoteTable.insert(attack: 0,
                                    duration: dur(1, 4),
                                    pitch: .c4,
                                    ornamentation: isAfter ? .init(graceAfter: figure) : nil)
    try part.strandNoteTable.insert(attack: scoreTime(1, 4),
                                    duration: dur(1, 4),
                                    pitch: .g4,
                                    ornamentation: isAfter ? nil : .init(graceBefore: figure))

    return standardScoreWork(parts: [part])
}

// When each note of the first part sounds, its ornaments played out, in whole notes.
internal func renderedAttacks(_ work: Work) throws -> [Double] {
    try #require(standardScoreParts(of: work.rendered().work)?.first).mergedNoteTable.map(\.attack.numberValue.doubleValue)
}

// An ABC `%%MIDI` directive with the value `value`.
internal func midiDirective(_ value: String) throws -> ABCDirective {
    try ABCDirective(name: #require(ABCDirective.Name(stringValue: "MIDI")), value: value)
}

// The letters of the notes in the first part that the tune `abc` imports as.
internal func abcNoteLetters(_ abc: String,
                             options: ImportOptions = .default) throws -> String {
    let (work, _) = try readABCWithWarnings(abc, options: options)

    return try #require(standardScoreParts(of: work)?.first).mergedNoteTable
        .map { String(describing: $0.startPitch.letter).uppercased() }
        .joined()
}

// A library with two clarinets, which a plain "Clarinet" matches equally well.
internal func clarinetLibrary() throws -> [Instrument.LibraryEntry] {
    func entry(_ libraryID: Instrument.LibraryID,
               _ name: String,
               _ transposition: String) throws -> Instrument.LibraryEntry {
        let profile = try Instrument.Profile(transposition: Instrument.Transposition(stringValue: transposition))

        return try Instrument.LibraryEntry(libraryID: libraryID,
                                           definition: #require(Instrument(name: name, profile: profile)))
    }

    return try [entry("clarinet-a", "Clarinet in A", "-m3"),
                entry("clarinet-d", "Clarinet in D", "+M2")]
}

// A MusicXML score of one part named "Clarinet", with this `<transpose>`, if any.
internal func clarinetMusicXML(transpose: String = "") -> String {
    Fixtures.musicXMLScore(scoreParts: #"<score-part id="P1"><part-name>Clarinet</part-name></score-part>"#,
                           parts: """
        <part id="P1"><measure number="1"><attributes><divisions>1</divisions>\(transpose)</attributes>\
        <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note>\
        </measure></part>
        """)
}

internal func libraryEntry(_ instrument: Instrument) -> Instrument.LibraryEntry {
    Instrument.LibraryEntry(libraryID: "library-1",
                            definition: instrument)
}

// The library entries that the instruments of `work` are copies of.
internal func libraryIDs(in work: Work) -> Set<Instrument.LibraryID> {
    Set(work.instruments.values.compactMap { $0.origin?.libraryID })
}

// Import options whose library is a lone shawm. It's brass, unlike the
// catalog's oboe, so that only a match to the library gives that family.
internal func shawmLibraryOptions() throws -> ImportOptions {
    let shawm = try #require(Instrument(name: "Shawm",
                                        shortName: "Shm.",
                                        profile: Instrument.Profile(family: .brass)))

    return ImportOptions(libraryInstruments: [libraryEntry(shawm)])
}

// A score instrument that `size` players play, or a section if it's `nil`.
internal func ensembleInstrument(_ size: Int?) -> MXLScoreInstrument {
    MXLScoreInstrument(id: "P1-I1",
                       name: "Clarinet",
                       virtualInstrumentData: MXLVirtualInstrumentData(content: .ensemble(size)))
}

// A part that plays the instrument it's named after.
internal func instrumentPart(_ name: String,
                             instruments: InstrumentCollector) -> Part<ScoreTime, Pitch> {
    var part = Part<ScoreTime, Pitch>(name: name)

    part.instrumentTable.insert(time: 0,
                                instrumentID: instruments.instrumentID(name: name))

    return part
}

// A work with a one-note part, and an instrument, for each name, in a pitch
// notation that the format with this tag can hold.
internal func namedPartsWork(_ names: [String],
                             for tag: String) throws -> Work {
    let instruments = InstrumentCollector()
    let parts = names.map { name in
        var part = instrumentPart(name, instruments: instruments)

        part.strandNoteTable.insert(attack: .zero, duration: .quarter, pitch: .c4)

        return part
    }
    let work = Work(name: "Test",
                    content: .standardScore(parts, TempoMap(), MeterTable(), KeyTable()),
                    instruments: instruments.instruments,
                    defaultInstrumentID: instruments.defaultInstrumentID)

    return ["dkm", "midi"].contains(tag)
        ? try #require(try work.convert(timeBasis: .score, pitchNotation: .keyboard))
        : work
}

// What an instrument known only by its name is matched by.
internal func nameLookup(_ name: String) -> InstrumentLookup {
    InstrumentLookup(names: [name], soundID: nil, transposition: nil, isChoral: false)
}

// The players of each part of a score, by the part's name.
internal func playersByName(_ work: Work) -> [String: Players] {
    let players = standardScoreParts(of: work)?.map { ($0.name, $0.players) }
        ?? keyboardScoreParts(of: work)?.map { ($0.name, $0.players) }
        ?? []

    return Dictionary(players) { first, _ in first }
}

// swiftlint:enable file_length
