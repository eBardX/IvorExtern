// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorDKM
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

struct JohnnySonicExporterTests {
}

// MARK: -

extension JohnnySonicExporterTests {
    @Test
    func convert_absoluteScoreWork_empty() throws {
        let work = Work(name: "Test",
                        content: .absoluteScore([] as [Part<ScoreTime, Frequency>],
                                                TempoMap(),
                                                MeterTable(),
                                                KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        _ = try JohnnySonic.Exporter().convert(work)
    }

    @Test
    func convert_absoluteScoreWork_note_emitsPitchesNote() throws {
        var table = NoteTable<ScoreTime, Frequency>()

        try table.insert(attack: ScoreTime(0),
                         duration: ScoreDuration(1),
                         pitch: #require(Frequency(numberValue: Number(440.0))))

        let part = Part(name: "Tone", noteTable: table)
        let work = Work(name: "Test",
                        content: .absoluteScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try JohnnySonic.Exporter().convert(work)

        let notes = score.commands.compactMap { command -> DKMPitchesNote? in
            guard case let .pitchesNote(note) = command
            else { return nil }

            return note
        }

        #expect(notes.count == 1)
        #expect(notes[0].startPitch == -440.0)
    }

    @Test
    func convert_balance_scalesEachNotesVolumeUpTo10() throws {
        var quietNotes = NoteTable<ScoreTime, NoteNumber>()
        var loudNotes = NoteTable<ScoreTime, NoteNumber>()

        quietNotes.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))
        loudNotes.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(64))

        var part = Part(name: "Flute", strands: [Strand(noteTable: quietNotes, balance: -12)])
        var loud = Part(name: "Horn", strands: [Strand(noteTable: loudNotes, balance: 12)])

        part.dynamicMap.insert(time: ScoreTime(0), dynamic: .mf)
        loud.dynamicMap.insert(time: ScoreTime(0), dynamic: .ff)

        let work = Work(name: "Balance",
                        content: .keyboardScore([part, loud], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let volumes = try johnnySonicNotes(JohnnySonic.Exporter().convert(work)).map(\.volume)

        #expect(volumes.count == 2)
        #expect(volumes[0] == convertToJohnnySonicVolume(.mf) * balanceFactor(-12))
        #expect(volumes[1] == 10)
    }

    @Test
    func convert_dynamics_emittedOnNote() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        var dynamicMap = DynamicMap<ScoreTime>()

        try dynamicMap.insert(time: ScoreTime(0), dynamic: #require(Dynamic(numberValue: Number(0.5))))

        let part = Part(name: "Piano", noteTable: table, dynamicMap: dynamicMap)
        let work = Work(name: "Test",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try JohnnySonic.Exporter().convert(work)

        let notes = score.commands.compactMap { command -> DKMPitchesNote? in
            guard case let .pitchesNote(note) = command
            else { return nil }

            return note
        }

        #expect(notes.count == 1)
        #expect(notes[0].volume == 5.0)
    }

    @Test(arguments: [RenderingOptions.FermataMode.notRealized, .stretchedNotes, .tempoChanges])
    func convert_fermata_eachMode(_ mode: RenderingOptions.FermataMode) throws {
        let held = KeyNotes.Ornamentation(fermata: Fermata())
        let score = try exportJohnnySonicScore([(0, 60, held), (scoreTime(1, 4), 62, nil)], fermataMode: mode)
        let starts = johnnySonicNotes(score).map(\.startBeat)
        let tempos = johnnySonicTempoLines(score)

        switch mode {
        case .notRealized:
            #expect(starts == [0, 1])
            #expect(Set(tempos.map(\.startTempo)).count == 1)

        case .stretchedNotes:
            #expect(starts.count == 2)
            #expect(starts[1] > 1)
            #expect(Set(tempos.map(\.startTempo)).count == 1)

        case .tempoChanges:
            #expect(starts == [0, 1])
            #expect(Set(tempos.map(\.startTempo)).count > 1)
            #expect(tempos.allSatisfy { $0.startTempo == $0.endTempo })
        }
    }

    @Test
    func convert_grace_beforeANote_isWrittenAsANote() throws {
        let event = try #require(KeyNotes.GraceFigure.Event(pitches: [NoteNumber(62)]))
        let figure = try #require(KeyNotes.GraceFigure(events: [event]))
        let score = try exportJohnnySonicScore([(scoreTime(1, 4), 60, .init(graceBefore: figure))])

        #expect(johnnySonicNotes(score).count == 2)
        #expect(johnnySonicNotes(score).first?.startBeat == 1)
    }

    @Test
    func convert_instrument_emittedOnNote() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Flute"))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Test",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try JohnnySonic.Exporter().convert(work)

        let notes = score.commands.compactMap { command -> DKMPitchesNote? in
            guard case let .pitchesNote(note) = command
            else { return nil }

            return note
        }

        #expect(notes.count == 1)
        #expect(notes[0].instrument == "Flute")
    }

    @Test
    func convert_instrumentAndVolumeFollowEachNotesStrand() throws {
        let work = Work(name: "Strands",
                        content: .keyboardScore([ownStrandScorePart()], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let notes = try johnnySonicNotes(JohnnySonic.Exporter().convert(work))

        #expect(notes.map(\.instrument) == ["Vanilla", "Violin"])
        #expect(notes.map(\.volume) == [convertToJohnnySonicVolume(.f), convertToJohnnySonicVolume(.p)])
    }

    @Test
    func convert_keyboardScore_note_emitsPitchesNote() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: dur(1, 4), pitch: NoteNumber(60))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Test",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try JohnnySonic.Exporter().convert(work)

        let notes = score.commands.compactMap { command -> DKMPitchesNote? in
            guard case let .pitchesNote(note) = command
            else { return nil }

            return note
        }

        #expect(notes.count == 1)
        #expect(notes[0].startPitch == 60.0)
        #expect(notes[0].duration == 1.0)
    }

    @Test
    func convert_noteVelocity_winsOverDynamic() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0),
                     duration: ScoreDuration(1),
                     pitch: NoteNumber(60),
                     extras: Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(100)])]))

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0), dynamic: .pp)

        let part = Part(name: "Piano", noteTable: table, dynamicMap: dynamicMap)
        let work = Work(name: "Test",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try JohnnySonic.Exporter().convert(work)

        let notes = score.commands.compactMap { command -> DKMPitchesNote? in
            guard case let .pitchesNote(note) = command
            else { return nil }

            return note
        }

        #expect(notes.map(\.volume) == [Double(100) / 12.7])
    }

    @Test
    func convert_ornaments_areWrittenAsTheirNotes() throws {
        let event = try #require(KeyNotes.GraceFigure.Event(pitches: [NoteNumber(62)]))
        let after = try #require(KeyNotes.GraceFigure(events: [event]))
        let mordent = try #require(KeyNotes.Ornament(sign: .mordent, partner: .step(.below, written: nil)))
        let strokes = try #require(TremoloStrokes(uintValue: 2))
        let tremolo = try #require(KeyNotes.Ornament(sign: .tremolo(.measured(strokes)), partner: .repeat))
        let roll = KeyNotes.Ornamentation(arpeggio: KeyNotes.Arpeggio(group: 1))
        let cases: [(ornamentation: KeyNotes.Ornamentation, expected: Int)] = [(.init(graceAfter: after), 2),
                                                                               (.init(ornament: mordent), 3),
                                                                               (.init(ornament: tremolo), 4)]

        for (ornamentation, expected) in cases {
            #expect(try johnnySonicNotes(exportJohnnySonicScore([(0, 60, ornamentation)])).count == expected)
        }

        let rolled = try johnnySonicNotes(exportJohnnySonicScore([(0, 60, roll), (0, 64, roll)]))

        #expect(rolled.map(\.startBeat).count == 2)
        #expect(rolled[0].startBeat < rolled[1].startBeat)
    }

    @Test
    func convert_pan_emittedOnNote() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: Pan(horizontal: -45))

        let part = Part(name: "Piano", noteTable: table, panMap: panMap)
        let work = Work(name: "Test",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try JohnnySonic.Exporter().convert(work)

        let notes = score.commands.compactMap { command -> DKMPitchesNote? in
            guard case let .pitchesNote(note) = command
            else { return nil }

            return note
        }

        #expect(notes.count == 1)
        #expect(notes[0].location == -0.5)
    }

    @Test
    func convert_roundTrip_ownInstrumentStrand_comesBackAsTwoParts() throws {
        var upper = NoteTable<ScoreTime, NoteNumber>()
        var lower = NoteTable<ScoreTime, NoteNumber>()
        var piano = InstrumentTable<ScoreTime>()
        var violin = InstrumentTable<ScoreTime>()

        upper.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(72))
        lower.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(48))
        piano.insert(time: .zero, instrumentID: instrumentID("Piano"))
        violin.insert(time: .zero, instrumentID: instrumentID("Violin"))

        let part = Part(name: "Duo",
                        strands: [Strand(noteTable: upper), Strand(noteTable: lower, instrumentTable: violin)],
                        instrumentTable: piano)
        let work = Work(name: "Duo",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let recovered = try roundTrip(work, exporter: JohnnySonic.Exporter(), importer: JohnnySonic.Importer(), fileFormat: .dkm)
        let parts = try #require(keyboardScoreParts(of: recovered))

        #expect(parts.count == 2)
        #expect(Set(parts.flatMap { instrumentNames($0.instrumentTable, in: recovered) }) == ["Piano", "Violin"])
        #expect(Set(parts.flatMap { $0.mergedNoteTable.map(\.startPitch) }) == [NoteNumber(72), NoteNumber(48)])
    }

    @Test
    func convert_standardScoreWork_throws() {
        let work = Work(name: "Test",
                        content: .standardScore([] as [Part<ScoreTime, Pitch>],
                                                TempoMap(),
                                                MeterTable(),
                                                KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: (any Error).self) {
            try JohnnySonic.Exporter().convert(work)
        }
    }

    @Test
    func convert_tempoMap_trailingSegment_isEmitted() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0), tempo: Tempo(120))
        tempoMap.insert(scoreTime: scoreTime(1), tempo: Tempo(140))

        var table = NoteTable<ScoreTime, NoteNumber>()

        // Extend the work's scoreTimeRange past the last tempo entry so
        // there is a trailing segment to emit.
        table.insert(attack: scoreTime(2), duration: dur(1, 4), pitch: NoteNumber(60))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Test",
                        content: .keyboardScore([part], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try JohnnySonic.Exporter().convert(work)

        let tempoLines = score.commands.compactMap { command -> DKMTempoLine? in
            guard case let .tempoLine(line) = command
            else { return nil }

            return line
        }

        // One segment from beat 0 to 4, plus a trailing segment from
        // beat 4 through the end of the work — the fix under test.
        #expect(tempoLines.count == 2)

        let trailingSegment = try #require(tempoLines.last)

        #expect(trailingSegment.startBeat == 4.0)
        #expect(trailingSegment.startTempo == 140.0)
        #expect(trailingSegment.endTempo == 140.0)
    }

    @Test
    func convert_trill_isWrittenAsItsNotes() throws {
        let trill = try #require(KeyNotes.Ornament(sign: .trill, partner: .step(.above, written: nil)))
        let score = try exportJohnnySonicScore([(0, 60, .init(ornament: trill))])

        #expect(johnnySonicNotes(score).count > 2)
        #expect(Set(johnnySonicNotes(score).map(\.startPitch)).count == 2)
    }

    @Test
    func convert_unsupportedTimeBasis_throws() {
        let work = Work(name: "Test",
                        content: .keyboardWall([], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: (any Error).self) {
            try JohnnySonic.Exporter().convert(work)
        }
    }

    @Test
    func roundTrip_absoluteScoreNotes_preservesAttackDurationAndPitch() throws {
        var table = NoteTable<ScoreTime, Frequency>()

        try table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: #require(Frequency(numberValue: Number(220.0))))
        try table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: #require(Frequency(numberValue: Number(440.0))))

        let part = Part(name: "Tone", noteTable: table)
        let work = Work(name: "Notes",
                        content: .absoluteScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredPart = try #require(absoluteScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_dynamics_preservesEntries() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        var dynamicMap = DynamicMap<ScoreTime>()

        try dynamicMap.insert(time: ScoreTime(0), dynamic: #require(Dynamic(numberValue: Number(0.5))))

        let part = Part(name: "Piano", noteTable: table, dynamicMap: dynamicMap)
        let work = Work(name: "Dynamics",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredPart = try #require(keyboardScoreParts(of: recovered)?.first)

        expectDynamicMapsMatch(recoveredPart.dynamicMap, dynamicMap)
    }

    @Test(arguments: [(true, false, [64, 72]),
                      (true, true, [64, 72]),
                      (false, false, [60, 64])])
    func roundTrip_harmonic_isWrittenWhereAHarpSoundsIt(isHarp: Bool,
                                                        isLocked: Bool,
                                                        expected: [UInt]) throws {
        let standard = harpChordWork(harmonics: [.c4], isHarp: isHarp)
        var work = try #require(try standard.convert(timeBasis: .score, pitchNotation: .keyboard))

        work.isLocked = isLocked

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)

        #expect(try keyNumbers(recovered) == Set(expected.map { NoteNumber($0) }))
    }

    @Test
    func roundTrip_info_preservesWork() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        let info = Work.Info(title: "Aubade",
                             subtitles: ["Dawn Song"],
                             alternateTitles: ["Morning Piece"],
                             parentWorkTitle: "Collected Pieces",
                             dedication: "To my teacher\n\nwith thanks",
                             credits: [Credit(name: "J. Smith", role: .composer),
                                       Credit(name: "Anon.")].compactMap(\.self),
                             rights: [RightsNotice(text: "© 1998 Acme\nLine two", scope: .music)].compactMap(\.self),
                             remarks: [Remark(text: "A plain remark"),
                                       Remark(text: "First\n\nSecond", label: "history")].compactMap(\.self))
        let work = Work(name: "Sketch",
                        content: .keyboardScore([Part(name: "Piano", noteTable: table)], TempoMap(), MeterTable(), KeyTable()),
                        info: info,
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)

        #expect(recovered.name == "Sketch")
        #expect(recovered.info == info)
    }

    @Test
    func roundTrip_instrumentChanges_splitNotesIntoSeparateParts() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: NoteNumber(64))

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Piano"))
        instrumentTable.insert(time: ScoreTime(1), instrumentID: instrumentID("Flute"))

        let part = Part(name: "Lead", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Instruments",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredParts = try #require(keyboardScoreParts(of: recovered))

        // Every `/Pitches` line carries its own instrument name, and the
        // importer groups notes into parts *by instrument*
        // (`_pitchesNotes(byInstrumentIn:)`), not by the originating
        // `Part`. So a single part whose instrument changes mid-stream
        // round-trips as two parts, one per instrument — a genuine format
        // asymmetry, not a defect. Document it here rather than asserting
        // a same-part-layout round trip the format cannot provide.
        try #require(recoveredParts.count == 2)

        let pianoPart = try #require(recoveredParts.first { $0.name == "Piano" })
        let flutePart = try #require(recoveredParts.first { $0.name == "Flute" })

        #expect(pianoPart.mergedNoteTable.timeRange != nil)
        #expect(flutePart.mergedNoteTable.timeRange != nil)
    }

    @Test
    func roundTrip_keyboardScoreNotes_preservesAttackDurationAndPitch() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(2), pitch: NoteNumber(64))
        table.insert(attack: ScoreTime(3), duration: ScoreDuration(1), pitch: NoteNumber(67))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Notes",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredPart = try #require(keyboardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_multiPart_withDistinctInstruments_preservesEachPartsNotes() throws {
        var table1 = NoteTable<ScoreTime, NoteNumber>()

        table1.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        var instrumentTable1 = InstrumentTable<ScoreTime>()

        instrumentTable1.insert(time: ScoreTime(0), instrumentID: instrumentID("Piano"))

        var table2 = NoteTable<ScoreTime, NoteNumber>()

        table2.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: NoteNumber(67))

        var instrumentTable2 = InstrumentTable<ScoreTime>()

        instrumentTable2.insert(time: ScoreTime(0), instrumentID: instrumentID("Flute"))

        // Distinct instruments are load-bearing here: the importer groups
        // notes into parts by instrument (see
        // `roundTrip_instrumentChanges_splitNotesIntoSeparateParts`), so two
        // parts sharing the default instrument would collapse into one on
        // the way back in.
        let parts = [Part(name: "P1", noteTable: table1, instrumentTable: instrumentTable1),
                     Part(name: "P2", noteTable: table2, instrumentTable: instrumentTable2)]
        let work = Work(name: "MultiPart",
                        content: .keyboardScore(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredParts = try #require(keyboardScoreParts(of: recovered))

        try #require(recoveredParts.count == 2)

        let pianoPart = try #require(recoveredParts.first { $0.name == "Piano" })
        let flutePart = try #require(recoveredParts.first { $0.name == "Flute" })

        expectNoteTablesMatch(pianoPart.mergedNoteTable, table1)
        expectNoteTablesMatch(flutePart.mergedNoteTable, table2)
    }

    @Test
    func roundTrip_pan_preservesEntries() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: Pan(horizontal: -45))

        let part = Part(name: "Piano", noteTable: table, panMap: panMap)
        let work = Work(name: "Pan",
                        content: .keyboardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredPart = try #require(keyboardScoreParts(of: recovered)?.first)

        expectPanMapsMatch(recoveredPart.panMap, panMap)
    }

    @Test
    func roundTrip_tempo_preservesFlatValue() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0), tempo: Tempo(120))

        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Tempo",
                        content: .keyboardScore([part], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        // A ramp between two distinct tempos is intentionally not asserted
        // here: `DKMTempoLine` interpolates continuously between whole
        // beats, and the importer resamples that curve at its own
        // resolution rather than reproducing the exporter's exact anchor
        // points, so a flat tempo (start == end) is the one shape every
        // JohnnySonic round trip can be held to exactly.
        #expect(recoveredTempoMap[ScoreTime(0)] == Tempo(120))
        #expect(recoveredTempoMap[ScoreTime(1)] == Tempo(120))
    }

    // Ramp extras bypass the lossy resample-then-redetect reconstruction
    // `roundTrip_tempo_preservesFlatValue` is limited by: when present on a
    // `TempoMap` entry, the exporter writes the ramp's own anchor values
    // directly into `DKMTempoLine`, and the importer recovers them exactly
    // the same way — the whole point of these three keys.
    @Test
    func roundTrip_tempoRamp_preservesRampExtras() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0),
                        tempo: Tempo(120),
                        extras: Extras(elements: [Extra(name: Extra.rampStartTempo.name, values: [.double(120)]),
                                                  Extra(name: Extra.rampEndTempo.name, values: [.double(160)]),
                                                  Extra(name: Extra.rampDuration.name, values: [.double(4)])]))
        tempoMap.insert(scoreTime: ScoreTime(4), tempo: Tempo(160))

        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "TempoRamp",
                        content: .keyboardScore([part], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: JohnnySonic.Exporter(),
                                      importer: JohnnySonic.Importer(),
                                      fileFormat: .dkm)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        var foundStart: Double?
        var foundEnd: Double?
        var foundDuration: Double?

        for entry in recoveredTempoMap where entry.scoreTime == ScoreTime(0) {
            foundStart = doubleValue(entry.extras, .rampStartTempo)
            foundEnd = doubleValue(entry.extras, .rampEndTempo)
            foundDuration = doubleValue(entry.extras, .rampDuration)
        }

        #expect(foundStart == 120)
        #expect(foundEnd == 160)
        #expect(foundDuration == 4)
    }

    @Test
    func writableFileFormats_containsDKM() {
        #expect(JohnnySonic.Exporter().writableFileFormats.contains(.dkm))
    }

    @Test
    func write_emptyWorks_throwsNoWorksToExport() {
        #expect {
            try JohnnySonic.Exporter().write(works: [], as: .dkm)
        } throws: { error in
            guard let jsError = error as? JohnnySonic.Error
            else { return false }

            if case .noWorksToExport = jsError {
                return true
            }
            return false
        }
    }

    @Test
    func write_multipleWorks_throws() {
        let works = [Work(name: "A",
                          content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                          instruments: testInstruments(),
                          defaultInstrumentID: vanillaID),
                     Work(name: "B",
                          content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                          instruments: testInstruments(),
                          defaultInstrumentID: vanillaID)]

        #expect(throws: (any Error).self) {
            try JohnnySonic.Exporter().write(works: works, as: .dkm)
        }
    }

    @Test
    func write_singleKeyboardScoreWork_returnsRegularFile() throws {
        let work = Work(name: "Test",
                        content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let wrapper = try JohnnySonic.Exporter().write(works: [work],
                                                       as: .dkm)

        #expect(wrapper.isRegularFile)
        #expect(wrapper.regularFileContents?.isEmpty == false)
    }

    @Test
    func write_unsupportedFormat_throws() {
        let work = Work(name: "Test",
                        content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: (any Error).self) {
            try JohnnySonic.Exporter().write(works: [work],
                                             as: .abc)
        }
    }
}

// swiftlint:enable file_length
