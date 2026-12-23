// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorDKM
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct JohnnySonicImporterTests {
}

// MARK: -

extension JohnnySonicImporterTests {
    @Test
    func convert_absoluteScoreWork_stopsAtEnd() throws {
        let before = DKMPitchesNote(startBeat: 0,
                                    duration: 1,
                                    volume: 1,
                                    location: 0,
                                    startPitch: -440,
                                    endPitch: -440,
                                    instrument: "Piano")
        let after = DKMPitchesNote(startBeat: 4,
                                   duration: 1,
                                   volume: 1,
                                   location: 0,
                                   startPitch: -880,
                                   endPitch: -880,
                                   instrument: "Piano")
        let score = JohnnySonic.Score(commands: [.pitchesNote(before), .end, .pitchesNote(after)])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .absoluteScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected absoluteScore content"); return }

        var attacks: [ScoreTime] = []

        for note in parts[0].mergedNoteTable {
            attacks.append(note.attack)
        }

        #expect(attacks == [ScoreTime(0)])
    }

    @Test
    func convert_keyboardScoreWork_instrumentTableHasOneEntryPerNote() throws {
        let first = DKMPitchesNote(startBeat: 2,
                                   duration: 1,
                                   volume: 1,
                                   location: 0,
                                   startPitch: 60,
                                   endPitch: 60,
                                   instrument: "Piano")
        let second = DKMPitchesNote(startBeat: 5,
                                    duration: 1,
                                    volume: 1,
                                    location: 0,
                                    startPitch: 62,
                                    endPitch: 62,
                                    instrument: "Piano")
        let score = JohnnySonic.Score(commands: [.pitchesNote(first), .pitchesNote(second), .end])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .keyboardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        // Every `/Pitches` line has its own instrument, read off at its own
        // start beat — this reads it per note rather than assuming the
        // first note's instrument speaks for the whole part. The first
        // note's entry starts at zero, so the default instrument isn't in
        // effect for the leading rest.
        let instrumentTable = parts.first?.instrumentTable ?? InstrumentTable()

        #expect(instrumentTable.map(\.time) == [.zero, convertToScoreTime(5)])
        #expect(instrumentNames(instrumentTable, in: work) == ["Piano", "Piano"])
        #expect(work.instruments.count == 2)
    }

    @Test
    func convert_keyboardScoreWork_populatesInstrumentTable() throws {
        let note = DKMPitchesNote(startBeat: 0,
                                  duration: 1,
                                  volume: 1,
                                  location: 0,
                                  startPitch: 60,
                                  endPitch: 60,
                                  instrument: "Piano")
        let score = JohnnySonic.Score(commands: [.pitchesNote(note), .end])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .keyboardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        #expect(work.instrument(in: parts[0], at: .zero).name == "Piano")
        #expect(work.instrument(in: parts[0], at: .zero).origin?.catalogID == "piano")
        #expect(!work.instrument(in: parts[0], at: .zero).isEdited)
    }

    @Test
    func convert_keyboardScoreWork_stopsAtEnd() throws {
        let before = DKMPitchesNote(startBeat: 0,
                                    duration: 1,
                                    volume: 1,
                                    location: 0,
                                    startPitch: 60,
                                    endPitch: 60,
                                    instrument: "Piano")
        let after = DKMPitchesNote(startBeat: 4,
                                   duration: 1,
                                   volume: 1,
                                   location: 0,
                                   startPitch: 62,
                                   endPitch: 62,
                                   instrument: "Piano")
        let score = JohnnySonic.Score(commands: [.pitchesNote(before), .end, .pitchesNote(after)])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .keyboardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        var attacks: [ScoreTime] = []

        for note in parts[0].mergedNoteTable {
            attacks.append(note.attack)
        }

        #expect(attacks == [ScoreTime(0)])
    }

    @Test
    func convert_libraryInstruments_noteInstrumentMatches() throws {
        let note = DKMPitchesNote(startBeat: 0,
                                  duration: 1,
                                  volume: 1,
                                  location: 0,
                                  startPitch: 60,
                                  endPitch: 60,
                                  instrument: "Shawm")
        let score = JohnnySonic.Score(commands: [.pitchesNote(note), .end])
        let work = try JohnnySonic.Importer().convert(score, options: shawmLibraryOptions())
        let part = try #require(keyboardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).name == "Shawm")
        #expect(work.instrument(in: part, at: .zero).profile.family == .brass)
    }

    @Test
    func convert_nonContiguousTempoLines_holdsTempoAcrossGap() throws {
        let note = DKMPitchesNote(startBeat: 0,
                                  duration: 1,
                                  volume: 1,
                                  location: 0,
                                  startPitch: 60,
                                  endPitch: 60,
                                  instrument: "Piano")
        let first = DKMTempoLine(startBeat: 0, duration: 4, startTempo: 60, endTempo: 100)
        let second = DKMTempoLine(startBeat: 8, duration: 1, startTempo: 200, endTempo: 200)
        let score = JohnnySonic.Score(commands: [.pitchesNote(note), .tempoLine(first), .tempoLine(second), .end])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .keyboardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        //
        // `first` leaves its trailing (one-beat-past-the-ramp) sample —
        // 105 BPM, per the reference's own overshoot at that boundary — in
        // effect through the gap (beats 4–7), since nothing overwrites it
        // until `second` begins at beat 8.
        //
        #expect(tempoMap[scoreTime(3, 2)] == Tempo(105))
        #expect(tempoMap[ScoreTime(8)] == Tempo(200))
        #expect(tempoMap[ScoreTime(9)] == Tempo(200))
    }

    @Test
    func convert_noteVolume_keptOnNoteAsVelocity() throws {
        let note = DKMPitchesNote(startBeat: 0,
                                  duration: 1,
                                  volume: 5,
                                  location: 0,
                                  startPitch: 60,
                                  endPitch: 60,
                                  instrument: "Piano")
        let work = try JohnnySonic.Importer().convert(JohnnySonic.Score(commands: [.pitchesNote(note)]))

        guard case let .keyboardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        var noteVelocities: [Int?] = []
        var dynamicVelocities: [Int?] = []

        for note in parts[0].mergedNoteTable {
            noteVelocities.append(intValue(note.extras, .attackVelocity))
        }

        for entry in parts[0].dynamicMap {
            dynamicVelocities.append(intValue(entry.extras, .attackVelocity))
        }

        // 5 × 12.7 = 63.5, which rounds to 64.
        #expect(noteVelocities == [64])
        #expect(dynamicVelocities.allSatisfy { $0 == nil })
    }

    @Test
    func convert_noteVolumeAndLocation_areSteps() throws {
        let notes = [(0.0, 2.0, -0.5), (4.0, 8.0, 0.5)].map { beat, volume, location in
            JohnnySonic.Command.pitchesNote(DKMPitchesNote(startBeat: beat,
                                                           duration: 1,
                                                           volume: volume,
                                                           location: location,
                                                           startPitch: 60,
                                                           endPitch: 60,
                                                           instrument: "Piano"))
        }
        let work = try JohnnySonic.Importer().convert(JohnnySonic.Score(commands: notes))
        let part = try #require(keyboardScoreParts(of: work)?.first)

        #expect(part.dynamicMap.map(\.time) == [scoreTime(0), scoreTime(1), scoreTime(1)])
        #expect(part.dynamicMap[scoreTime(1, 2)] == part.dynamicMap[scoreTime(0)])
        #expect(part.dynamicMap[ScoreTime(4)] != part.dynamicMap[ScoreTime(0)])
        #expect(part.panMap.map(\.time) == [scoreTime(0), scoreTime(1), scoreTime(1)])
        #expect(part.panMap[scoreTime(1, 2)] == part.panMap[scoreTime(0)])
        #expect(part.panMap[ScoreTime(4)] != part.panMap[ScoreTime(0)])
    }

    @Test
    func convert_tempoAfterEnd_isIgnored() throws {
        let note = DKMPitchesNote(startBeat: 0,
                                  duration: 1,
                                  volume: 1,
                                  location: 0,
                                  startPitch: 60,
                                  endPitch: 60,
                                  instrument: "Piano")
        let tempo = DKMTempoLine(startBeat: 4, duration: 4, startTempo: 120, endTempo: 120)
        let score = JohnnySonic.Score(commands: [.pitchesNote(note), .end, .tempoLine(tempo)])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .keyboardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        #expect(tempoMap.isEmpty)
    }

    @Test
    func convert_tempoLine_populatesTempoMap() throws {
        let note = DKMPitchesNote(startBeat: 0,
                                  duration: 1,
                                  volume: 1,
                                  location: 0,
                                  startPitch: 60,
                                  endPitch: 60,
                                  instrument: "Piano")
        let tempo = DKMTempoLine(startBeat: 0, duration: 4, startTempo: 120, endTempo: 120)
        let score = JohnnySonic.Score(commands: [.pitchesNote(note), .tempoLine(tempo), .end])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .keyboardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        #expect(!tempoMap.isEmpty)
    }

    @Test
    func convert_tempoLine_stepsPerBeat_ratherThanRampingContinuously() throws {
        let note = DKMPitchesNote(startBeat: 0,
                                  duration: 1,
                                  volume: 1,
                                  location: 0,
                                  startPitch: 60,
                                  endPitch: 60,
                                  instrument: "Piano")
        //
        // Beats 0–3 each hold a constant midpoint-sampled average BPM —
        // 65, 75, 85, 95 — matching the reference JohnnySonic player's
        // per-beat step behavior, not a value that continuously ramps from
        // 60 toward 100.
        //
        let ramp = DKMTempoLine(startBeat: 0, duration: 4, startTempo: 60, endTempo: 100)
        let score = JohnnySonic.Score(commands: [.pitchesNote(note), .tempoLine(ramp), .end])
        let work = try JohnnySonic.Importer().convert(score)

        guard case let .keyboardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected keyboardScore content"); return }

        #expect(tempoMap[convertToScoreTime(0.5)] == Tempo(65))
        #expect(tempoMap[scoreTime(1, 4)] == Tempo(75))
        #expect(tempoMap[convertToScoreTime(2.9)] == Tempo(85))
        #expect(tempoMap[scoreTime(3, 4)] == Tempo(95))
    }

    @Test
    func read_absoluteScoreWork_roundTrip() throws {
        var noteTable = NoteTable<ScoreTime, Frequency>()

        noteTable.insert(attack: ScoreTime(0),
                         duration: ScoreDuration(2),
                         pitch: Frequency(440))

        let part = Part(name: "", noteTable: noteTable)
        let work = Work(name: "",
                        content: .absoluteScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let written = try JohnnySonic.Exporter().write(works: [work],
                                                       as: .dkm)
        let read = try JohnnySonic.Importer().read(from: written,
                                                   as: .dkm)

        #expect(read.count == 1)

        if case let .absoluteScore(parts, _, _, _) = read[0].content.cases {
            #expect(parts.count == 1)
            #expect(!parts[0].mergedNoteTable.isEmpty)
        } else {
            Issue.record("Expected absoluteScore content")
        }
    }

    @Test
    func read_emptyData_returnsWork() throws {
        let wrapper = FileWrapper(regularFileWithContents: Data())
        let works = try JohnnySonic.Importer().read(from: wrapper,
                                                    as: .dkm)

        #expect(works.count == 1)
    }

    @Test
    func read_invalidUTF8Data_throws() {
        let wrapper = FileWrapper(regularFileWithContents: Data([0xff, 0xfe, 0x00]))

        #expect(throws: (any Error).self) {
            try JohnnySonic.Importer().read(from: wrapper,
                                            as: .dkm)
        }
    }

    @Test
    func read_keyboardScoreWork_roundTrip() throws {
        var noteTable = NoteTable<ScoreTime, NoteNumber>()

        noteTable.insert(attack: ScoreTime(0),
                         duration: ScoreDuration(2),
                         pitch: NoteNumber(60))

        let part = Part(name: "", noteTable: noteTable)
        let work = Work(name: "Round Trip",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let written = try JohnnySonic.Exporter().write(works: [work],
                                                       as: .dkm)
        let read = try JohnnySonic.Importer().read(from: written,
                                                   as: .dkm)

        #expect(read.count == 1)
        #expect(read[0].name == "Round Trip")

        if case let .keyboardScore(parts, _, _, _) = read[0].content.cases {
            #expect(parts.count == 1)
            #expect(!parts[0].mergedNoteTable.isEmpty)
        } else {
            Issue.record("Expected keyboardScore content")
        }
    }

    @Test
    func read_keyboardScoreWork_roundTrip_preservesDynamic() throws {
        var noteTable = NoteTable<ScoreTime, NoteNumber>()

        noteTable.insert(attack: ScoreTime(0),
                         duration: ScoreDuration(1),
                         pitch: NoteNumber(60))

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0),
                          dynamic: .mp)

        let part = Part(name: "", noteTable: noteTable, dynamicMap: dynamicMap)
        let work = Work(name: "",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let written = try JohnnySonic.Exporter().write(works: [work],
                                                       as: .dkm)
        let read = try JohnnySonic.Importer().read(from: written,
                                                   as: .dkm)

        if case let .keyboardScore(parts, _, _, _) = read[0].content.cases {
            #expect(parts[0].dynamicMap[ScoreTime(0)] == .mp)
        } else {
            Issue.record("Expected keyboardScore content")
        }
    }

    @Test
    func read_keyboardScoreWork_roundTrip_preservesPan() throws {
        var noteTable = NoteTable<ScoreTime, NoteNumber>()

        noteTable.insert(attack: ScoreTime(0),
                         duration: ScoreDuration(1),
                         pitch: NoteNumber(60))

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: Pan(horizontal: 45))

        let part = Part(name: "",
                        noteTable: noteTable,
                        panMap: panMap)
        let work = Work(name: "",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let written = try JohnnySonic.Exporter().write(works: [work],
                                                       as: .dkm)
        let read = try JohnnySonic.Importer().read(from: written,
                                                   as: .dkm)

        if case let .keyboardScore(parts, _, _, _) = read[0].content.cases {
            #expect(parts[0].panMap[ScoreTime(0)] == Pan(horizontal: 45))
        } else {
            Issue.record("Expected keyboardScore content")
        }
    }

    @Test
    func read_unsupportedFormat_throws() {
        let wrapper = FileWrapper(regularFileWithContents: Data())

        #expect(throws: (any Error).self) {
            try JohnnySonic.Importer().read(from: wrapper,
                                            as: .abc)
        }
    }

    @Test
    func read_withTempoMap_preservesTempo() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0),
                        tempo: Tempo(120))
        tempoMap.insert(scoreTime: ScoreTime(8),
                        tempo: Tempo(120))

        let work = Work(name: "",
                        content: .keyboardScore([], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let written = try JohnnySonic.Exporter().write(works: [work],
                                                       as: .dkm)
        let read = try JohnnySonic.Importer().read(from: written,
                                                   as: .dkm)

        #expect(read.count == 1)

        if case let .keyboardScore(_, readTempoMap, _, _) = read[0].content.cases {
            #expect(!readTempoMap.isEmpty)
        } else {
            Issue.record("Expected keyboardScore content")
        }
    }

    @Test
    func readableFileFormats_containsDKM() {
        #expect(JohnnySonic.Importer().readableFileFormats.contains(.dkm))
    }
}
