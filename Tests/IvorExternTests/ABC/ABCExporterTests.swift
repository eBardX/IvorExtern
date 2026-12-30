// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorABC
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

// This exporter declares an explicit `V:` for every part except a lone,
// unnamed one (see `ABC.Exporter._needsVoiceFields(parts:)`) and switches
// into it before the first symbol, so a named/multi-part work never lands
// in `ABC.Importer.Walker._routed(_:fileHeader:)`'s implicit "voice 0"
// accumulator — `ABC.Importer._isEmptyImplicitVoice` drops it and every
// part below comes back exactly as written. Tests still look their part up
// by name rather than by index, matching `JohnnySonicRoundTripTests`
// routing around that format's own by-instrument part grouping — not
// working around anything here, just resilient to part order.
struct ABCExporterTests {
}

// MARK: -

extension ABCExporterTests {
    @Test
    func convert_articulationExtra_writesItsTextAsADecoration() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: .zero,
                     duration: ScoreDuration(1),
                     pitch: "C4",
                     extras: Extras(elements: [Extra(name: Extra.articulation.name, values: [.string("flick")])]))

        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [Part(name: "", noteTable: table)]))

        #expect(decorations(in: tune).contains { $0.name.stringValue == "flick" })
    }

    // A 4/4 bar of eighths is written in two fours by default, and in four pairs with the option.
    @Test
    func convert_beamsEighthsInPairs_breaksTheBeamsEachQuarter() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        for index in 0..<8 {
            table.insert(attack: scoreTime(index, 8), duration: dur(1, 8), pitch: "C5")
        }

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let fours = try ABC.Exporter().convert(work)
        let pairs = try ABC.Exporter().convert(work, options: ExportOptions(beamsEighthsInPairs: true))

        #expect(symbols(in: fours).count { $0 == .beamBreak } == 1)
        #expect(symbols(in: pairs).count { $0 == .beamBreak } == 3)
    }

    @Test
    func convert_chordGrouping_differingDurationsSplitAndTie() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        // Both written in one voice.
        let extras = Extras(elements: [Extra(name: Extra.exportVoice.name, values: [.int(1)])])

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4", extras: extras)
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "E4", extras: extras)

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let symbols = symbols(in: tune)
        let chords = symbols.compactMap { symbol -> ABCChord? in
            guard case let .chord(chord) = symbol
            else { return nil }

            return chord
        }
        let notes = symbols.compactMap { symbol -> ABCNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }

        // `[CE-] E`: only the E is tied, into a note of its own.
        let chord = try #require(chords.first)

        #expect(chords.count == 1)
        #expect(chord.tie == nil)
        #expect(chord.notes.map { $0.tie != nil } == [false, true])
        #expect(notes.count == 1)
        #expect(notes.first?.tie == nil)
    }

    @Test
    func convert_chordGrouping_sameStartAndDurationGroupIntoChord() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let symbols = symbols(in: tune)
        let chord = try #require(symbols.compactMap { symbol -> ABCChord? in
            guard case let .chord(chord) = symbol
            else { return nil }

            return chord
        }.first)

        #expect(chord.notes.count == 2)
    }

    @Test
    func convert_coincidentDynamicPair_emitsMark() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        try dynamicMap.insert(time: ScoreTime(0), dynamic: #require(Dynamic(numberValue: Number(0.5))))
        try dynamicMap.insert(time: ScoreTime(0), dynamic: #require(Dynamic(numberValue: Number(0.8))))

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let decorations = decorations(in: tune)

        #expect(decorations.contains { $0.name.stringValue == "ff" })
        #expect(!decorations.contains { $0.name.stringValue.hasPrefix("crescendo") })
    }

    @Test
    func convert_distinctTimeDynamicPair_emitsHairpin() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(3), pitch: "C4")
        table.insert(attack: ScoreTime(3), duration: ScoreDuration(1), pitch: "D4")

        var dynamicMap = DynamicMap<ScoreTime>()

        try dynamicMap.insert(time: ScoreTime(0), dynamic: #require(Dynamic(numberValue: Number(0.3))))
        try dynamicMap.insert(time: ScoreTime(3), dynamic: #require(Dynamic(numberValue: Number(0.8))))

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let decorations = decorations(in: tune)

        #expect(decorations.contains { $0.name.stringValue == "crescendo(" })
        #expect(decorations.contains { $0.name.stringValue == "crescendo)" })
    }

    @Test
    func convert_dynamicMarkExtra_emitsLiteralDecorationText() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0),
                          dynamic: .mp,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("sfz")])]))

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let decorations = decorations(in: tune)

        #expect(decorations.contains { $0.name.stringValue == "sfz" })
    }

    @Test
    func convert_emptyWork_producesHeaderOnlyTune() throws {
        let work = standardScoreWork(parts: [])
        let tune = try ABC.Exporter().convert(work)

        #expect(!tune.header.isEmpty)
        #expect(symbols(in: tune).isEmpty)
    }

    @Test
    func convert_fallbackPartName_omitsNameAndRoundTrips() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let parts = [Part(name: "Voice 1", noteTable: table), Part(name: "Bass", noteTable: table)]
        let file = try ABC.Exporter().write(works: [standardScoreWork(parts: parts)], as: .abc)
        let text = try #require(file.regularFileContents.flatMap { String(bytes: $0, encoding: .utf8) })
        let work = try #require(try ABC.Importer().read(from: file, as: .abc).first)

        #expect(!text.contains("Voice 1"))
        #expect(try #require(standardScoreParts(of: work)).map(\.name) == ["Voice 1", "Bass"])
    }

    @Test
    func convert_freeMeter_writesMeterNone() throws {
        let table = try meterTable(summary: ["0 free"])
        let text = try writeABC(meteredStandardWork(table, length: dur(3)))

        #expect(text.contains("M:none"))
    }

    @Test
    func convert_glissandoNote_exportsAtStartPitch() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), startPitch: "C4", endPitch: "G4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let note = try #require(symbols(in: tune).compactMap { symbol -> ABCNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }.first)

        #expect(note.pitch.letter == .c)
    }

    @Test
    func convert_instrumentTable_midiBankExtra_emitsProgramThenVoiceDirective() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0),
                               instrumentID: instrumentID("Church Organ", program: 20, bank: 8))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let values = tune.body.compactMap { entry -> String? in
            guard case let .directive(directive) = entry
            else { return nil }

            return directive.value
        }

        #expect(values == ["program 20", "voice instrument=20 bank=9"])
    }

    @Test
    func convert_instrumentTable_midiChannelExtra_emitsChannelToken() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0),
                               instrumentID: instrumentID("Acoustic Grand Piano"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable, extras: channelExtras(5))
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let directive = try #require(tune.body.compactMap { entry -> ABCDirective? in
            guard case let .directive(directive) = entry
            else { return nil }

            return directive
        }.first)

        #expect(directive.value == "program 5 1")
    }

    @Test
    func convert_instrumentTable_recognizedName_emitsMidiDirective() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Acoustic Grand Piano"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let directive = try #require(tune.body.compactMap { entry -> ABCDirective? in
            guard case let .directive(directive) = entry
            else { return nil }

            return directive
        }.first)

        #expect(directive.name.stringValue.lowercased() == "midi")
        #expect(directive.value == "program 1")
    }

    @Test
    func convert_instrumentTable_recognizedName_emitsProgramBaseOneInHeader() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Violin"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let values = tune.header.compactMap { entry -> String? in
            guard case let .directive(directive) = entry
            else { return nil }

            return directive.value
        }

        #expect(values == ["programbase 1"])
    }

    @Test
    func convert_instrumentTable_unrecognizedName_omitsDirective() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Kazoo Ensemble"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))

        #expect(!tune.body.contains { if case .directive = $0 { true } else { false } })
        #expect(!tune.header.contains { if case .directive = $0 { true } else { false } })
    }

    @Test
    func convert_instrumentTable_unrecognizedNameWithMidiChannelExtra_emitsStandaloneChannelDirective() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0),
                               instrumentID: instrumentID("Kazoo Ensemble"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable, extras: channelExtras(3))
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let directive = try #require(tune.body.compactMap { entry -> ABCDirective? in
            guard case let .directive(directive) = entry
            else { return nil }

            return directive
        }.first)

        #expect(directive.value == "channel 3")
    }

    @Test
    func convert_meterChange_writesAnInlineMeterField() throws {
        let table = try meterTable(summary: ["0 4/4", "1 3/4", "3/2 3/4"])
        let text = try writeABC(meteredStandardWork(table, length: dur(9, 4)))

        #expect(text.contains("M:4/4"))
        #expect(text.components(separatedBy: "[M:3/4]").count == 2)
    }

    @Test
    func convert_meterless_writesCommonTime() throws {
        let text = try writeABC(meteredStandardWork(MeterTable(), length: dur(2)))

        #expect(text.contains("M:4/4"))
    }

    // Once per meter written, whatever the number of voices, and only for several terms.
    @Test
    func convert_meterOfSeveralTerms_isMergedAndReported() throws {
        let table = try meterTable(summary: ["0 3/4+3/8", "9/4 3+2/8", "23/8 3/4+2/4"])
        let work = meteredStandardWork(table, length: dur(4))

        #expect(try abcExportWarnings(work) == [ExternWarning(kind: .mergedMeter, count: 2, workIndex: 0)])
    }

    @Test
    func convert_midiChannelExtraWithoutInstrumentTable_emitsStandaloneChannelDirective() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let part = Part(name: "", noteTable: table, extras: channelExtras(4))
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let directives = tune.body.compactMap { entry -> ABCDirective? in
            guard case let .directive(directive) = entry
            else { return nil }

            return directive
        }

        #expect(directives.map(\.value) == ["channel 4"])
    }

    @Test
    func convert_multiPart_emitsOneVoicePerPart() throws {
        var table1 = NoteTable<ScoreTime, Pitch>()

        table1.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var table2 = NoteTable<ScoreTime, Pitch>()

        table2.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "G4")

        let parts = [Part(name: "Lead", noteTable: table1), Part(name: "Bass", noteTable: table2)]
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: parts))
        let voiceIDs = tune.header.compactMap { entry -> ABCVoice.ID? in
            guard case let .field(.voice(voice)) = entry
            else { return nil }

            return voice.id
        }

        #expect(Set(voiceIDs).count == 2)
    }

    @Test
    func convert_noteCrossingBarline_splitsIntoTiedSegments() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(3), duration: ScoreDuration(2), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let notes = symbols(in: tune).compactMap { symbol -> ABCNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }

        #expect(notes.count == 2)
        #expect(notes[0].tie == .regular)
        #expect(notes[1].tie == nil)
    }

    @Test
    func convert_shortFinalMeasure_isRestFilled() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: dur(1, 4), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let symbols = symbols(in: tune)

        #expect(symbols.contains { if case .rest = $0 { true } else { false } })
    }

    @Test
    func convert_singleNote_emitsNoteSymbol() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let note = try #require(symbols(in: tune).compactMap { symbol -> ABCNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }.first)

        #expect(note.pitch.letter == .c)
        #expect(note.pitch.accidental == .omitted)      // in the key (K:C), so written bare
        #expect(note.pitch.octave.uintValue == 4)
    }

    @Test
    func convert_singlePartNamed_stillEmitsVoiceField() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "Piano", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let bodyHasVoiceField = tune.body.contains { if case .field(.voice) = $0 { true } else { false } }
        let headerHasVoiceField = tune.header.contains { if case .field(.voice) = $0 { true } else { false } }

        #expect(bodyHasVoiceField)
        #expect(headerHasVoiceField)
    }

    @Test
    func convert_singlePartUnnamed_omitsVoiceField() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let bodyHasVoiceField = tune.body.contains { if case .field(.voice) = $0 { true } else { false } }
        let headerHasVoiceField = tune.header.contains { if case .field(.voice) = $0 { true } else { false } }

        #expect(!bodyHasVoiceField)
        #expect(!headerHasVoiceField)
    }

    @Test
    func convert_stepAfterLeadingEntry_emitsMarksAndNoHairpin() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(4), pitch: "C4")
        table.insert(attack: ScoreTime(4), duration: ScoreDuration(4), pitch: "D4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0), dynamic: .p)
        dynamicMap.insert(time: ScoreTime(4), dynamic: .p)
        dynamicMap.insert(time: ScoreTime(4), dynamic: .f)

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let tune = try ABC.Exporter().convert(standardScoreWork(parts: [part]))
        let names = decorations(in: tune).map(\.name.stringValue)

        #expect(names.contains("p"))
        #expect(names.contains("f"))
        #expect(!names.contains { $0.hasPrefix("crescendo") || $0.hasPrefix("diminuendo") })
    }

    @Test
    func convert_tempoMap_emitsTempoField() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0), tempo: Tempo(144))

        let work = Work(name: "Test",
                        content: .standardScore([], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let tune = try ABC.Exporter().convert(work)
        let tempo = try #require(tune.header.compactMap { entry -> ABCTempo? in
            guard case let .field(.tempo(tempo)) = entry
            else { return nil }

            return tempo
        }.first)

        #expect(tempo.rate == 144)
    }

    @Test
    func convert_triplet_emitsOneTupletSymbol() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        let third = Number(numerator: 1, denominator: 3)

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(third), pitch: "C4")
        table.insert(attack: ScoreTime(third), duration: ScoreDuration(third), pitch: "D4")
        table.insert(attack: ScoreTime(Number(numerator: 2, denominator: 3)), duration: ScoreDuration(third), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let tuplets = symbols(in: tune).compactMap { symbol -> ABCTuplet? in
            guard case let .tuplet(tuplet) = symbol
            else { return nil }

            return tuplet
        }

        #expect(tuplets == [ABCTuplet(noteCount: 3, beatCount: 2, affectedCount: 3)])
    }

    @Test
    func convert_wallTimeContent_throwsUnsupportedTimeBasis() {
        let work = Work(name: "Test",
                        content: .standardWall([], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: ABC.Error.self) {
            try ABC.Exporter().convert(work)
        }
    }

    @Test
    func convert_wrongPitchNotation_throwsUnsupportedPitchNotation() {
        let work = Work(name: "Test",
                        content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: ABC.Error.self) {
            try ABC.Exporter().convert(work)
        }
    }

    @Test
    func export_bFlatClarinet_writesTransposeWrittenKeyAndPitch() throws {
        let text = try writeABC(transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4, .g4]))

        #expect(text.contains("V:V1 clef=treble transpose=-2 name=Winds"))
        #expect(text.contains("K:C major\nV:V1\n[K:D major]"))
        #expect(text.contains("DA"))
    }

    @Test
    func export_concertKeyNeedingTheEnharmonicMove() throws {
        let text = try writeABC(transposingWork([(0, .clarinetInBFlat)], keys: [(0, 5)], pitches: ["B4", "F#4"]))

        #expect(text.contains("[K:Db major]"))
        #expect(text.contains("dA"))
    }

    @Test
    func export_keyChange_writesWrittenKey() throws {
        let text = try writeABC(transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0), (1, 2)], pitches: [.c4, .c4, .c4, .c4, .d4]))

        #expect(text.contains("|[K:E major]E"))
    }

    @Test
    func export_midVoiceChange_writesInlineTranspose() throws {
        let text = try writeABC(transposingWork([(0, .violin), (1, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4, .c4, .c4, .c4, .c4]))

        #expect(text.contains("V:V1 clef=treble name=Winds\n"))
        #expect(text.contains("|[K:D major transpose=-2]"))
    }

    @Test
    func export_noKey_writesTheKeyCMajorWritesAs() throws {
        let text = try writeABC(transposingWork([(0, .clarinetInBFlat)], keys: [], pitches: [.c4]))

        #expect(text.contains("K:C major\nV:V1\n[K:D major]"))
    }

    @Test
    func export_nonTransposing_writesConcert() throws {
        let text = try writeABC(transposingWork([(0, .violin)], keys: [(0, 2)], pitches: [.d4]))

        #expect(!text.contains("transpose="))
        #expect(!text.contains("[K:"))
        #expect(text.contains("K:D major"))
    }

    @Test
    func export_returnToConcert_namesTheClef() throws {
        let text = try writeABC(transposingWork([(0, .clarinetInBFlat), (1, .violin)], keys: [(0, 0)], pitches: [.c4, .c4, .c4, .c4, .c4]))

        #expect(text.contains("|[K:C major clef=treble]"))
    }

    @Test
    func export_unnamedVoice_writesTransposeOnTheHeaderKey() throws {
        let text = try writeABC(transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4], partName: ""))

        #expect(!text.contains("V:"))
        #expect(text.contains("K:D major transpose=-2"))
    }

    @Test
    func export_unwritablePitch_throws() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4, "B9"])

        #expect {
            _ = try writeABC(work)
        } throws: { error in
            guard case let .convertFailure(cause) = error as? ABC.Error,
                  case .unrepresentablePitch = cause as? ABC.Error
            else { return false }

            return true
        }
    }

    @Test
    func roundTrip_articulationAndSlur_preservesFlags() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0),
                     duration: ScoreDuration(1),
                     pitch: "C4",
                     extras: Extras(elements: [Extra(name: Extra.accent.name, values: []),
                                               Extra(name: Extra.slurStart.name, values: [])]))
        table.insert(attack: ScoreTime(1),
                     duration: ScoreDuration(1),
                     pitch: "D4",
                     extras: Extras(elements: [Extra(name: Extra.slurEnd.name, values: [])]))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Articulation",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredPart = try namedStandardPart(recovered, "Piano")

        var flags: [(accent: Bool, slurStart: Bool, slurEnd: Bool)] = []

        for note in recoveredPart.mergedNoteTable {
            flags.append((hasFlag(note.extras, .accent), hasFlag(note.extras, .slurStart), hasFlag(note.extras, .slurEnd)))
        }

        #expect(flags.count == 2)
        #expect(flags[0].accent)
        #expect(flags[0].slurStart)
        #expect(flags[1].slurEnd)
    }

    @Test
    func roundTrip_chord_preservesSimultaneousNotes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "E4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "G4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Chord",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredPart = try namedStandardPart(recovered, "Piano")

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_clarinetThenViolin() throws {
        let work = try transposingWork([(0, .clarinetInBFlat), (1, .violin)], keys: [(0, 5)], pitches: ["B4", "F#4", "E4", "C#4", .d4])
        let file = try ABC.Exporter().write(works: [work], as: .abc)
        let back = try #require(try ABC.Importer().read(from: file, as: .abc).first)
        let part = try #require(standardScoreParts(of: back)?.first)

        #expect(keySummary(back.scoreKeyTable) == ["0 B major"])
        #expect(part.mergedNoteTable.map(\.startPitch) == ["B4", "F#4", "E4", "C#4", .d4])
        #expect(back.instrument(in: part, at: .zero).origin?.catalogID == "clarinet-in-b-flat")
        #expect(back.instrument(in: part, at: ScoreTime(1)).profile.transposition == nil)
    }

    @Test
    func roundTrip_eighthNotes_keepPlainLengths() throws {
        var table = NoteTable<ScoreTime, Pitch>()
        let half = Number(numerator: 1, denominator: 2)

        table.insert(attack: .zero, duration: ScoreDuration(half), pitch: "C4")
        table.insert(attack: ScoreTime(half), duration: ScoreDuration(half), pitch: "D4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let tune = try ABC.Exporter().convert(work)
        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        #expect(!symbols(in: tune).contains { if case .tuplet = $0 { true } else { false } })
        #expect(part.mergedNoteTable.map(\.attack) == [.zero, ScoreTime(half)])
        #expect(part.mergedNoteTable.map(\.duration) == [ScoreDuration(half), ScoreDuration(half)])
    }

    @Test
    func roundTrip_fluteThenViolin_keepsTheChange() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: "D4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Flute"))
        instrumentTable.insert(time: ScoreTime(1), instrumentID: instrumentID("Violin"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let file = try ABC.Exporter().write(works: [standardScoreWork(parts: [part])], as: .abc)
        let back = try #require(try ABC.Importer().read(from: file, as: .abc).first)
        let backPart = try #require(standardScoreParts(of: back)?.first)

        #expect(backPart.instrumentTable.map(\.time) == [ScoreTime(0), ScoreTime(1)])
        #expect(backPart.instrumentTable.map { instrument($0.instrumentID, in: back).name } == ["Flute", "Violin"])
    }

    @Test
    func roundTrip_hornKeepsItsCatalogEntry() throws {
        let work = try transposingWork([(0, .hornInF)], keys: [(0, -3)], pitches: [.c4, "Eb4"], partName: "Horn in F")
        let file = try ABC.Exporter().write(works: [work], as: .abc)
        let back = try #require(try ABC.Importer().read(from: file, as: .abc).first)
        let part = try #require(standardScoreParts(of: back)?.first)
        let instrument = back.instrument(in: part, at: .zero)

        #expect(instrument.origin?.catalogID == "horn-in-f")
        #expect(instrument.profile.transposition == InstrumentCatalog.Entry.hornInF.profile.transposition)
        #expect(part.mergedNoteTable.map(\.startPitch) == [.c4, "Eb4"])
    }

    @Test
    func roundTrip_info_preservesWhatABCCanHold() throws {
        let part = Part<ScoreTime, Pitch>(name: "Flute",
                                          noteTable: NoteTable())
        let work = Work(name: "Aubade",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        info: sampleABCInfo(),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let info = recovered.info

        #expect(info.title == "Aubade")
        #expect(info.alternateTitles == ["Dawn Song", "Morning Piece"])
        #expect(info.subtitles.isEmpty)
        #expect(info.parentWorkTitle == nil)
        #expect(info.dedication == "To my teacher with thanks")
        #expect(info.credits == [Credit(name: "J. Smith", role: .composer),
                                 Credit(name: "A. Poet (lyricist)", role: .composer),
                                 Credit(name: "T. Scribe", role: .transcriber)].compactMap(\.self))
        #expect(info.rights == [RightsNotice(text: "© 2001 T. Scribe", scope: .transcription)].compactMap(\.self))
        #expect(info.remarks == [Remark(text: "Collected in 1904 by a fiddler", label: "history"),
                                 Remark(text: "From a fiddler", label: "source"),
                                 Remark(text: "A plain remark"),
                                 Remark(text: "mood: Wistful", label: "notes")].compactMap(\.self))
    }

    @Test
    func roundTrip_instrumentTable_preservesRecognizedName() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Acoustic Grand Piano"))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Instrument",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredPart = try namedStandardPart(recovered, "Piano")

        #expect(instrumentNames(recoveredPart.instrumentTable, in: recovered).first == "Acoustic Grand Piano")
    }

    // ABC can't write a denominator that isn't a power of two: 6/12 is
    // written as 2/4, which has the same bar length, and 4/3, which has no
    // such stand-in, as `M:none` with its bar lines, so it comes back as
    // free bars of the same lengths.
    @Test(arguments: [(["0 6/12"], ["0 2/4"]),
                      (["0 3/6"], ["0 2/4"]),
                      (["0 4/3"], ["0 free", "4/3 free", "8/3 free"])])
    func roundTrip_irrationalMeter_isWrittenAsAStandIn(_ summary: [String],
                                                       _ expected: [String]) throws {
        let table = try meterTable(summary: summary)
        let recovered = try roundTrip(meteredStandardWork(table, length: dur(4)),
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        #expect(meterSummary(recovered.meterTable) == expected)
    }

    @Test(arguments: [("4/4", "common", "M:C\n"),
                      ("2/2", "cut", "M:C|")])
    func roundTrip_meterSymbol_isKept(_ plain: String,
                                      _ symbol: String,
                                      _ field: String) throws {
        let extras = Extras(elements: [Extra(name: Extra.meterSymbol.name,
                                             values: [.string(symbol)])])
        let table = try meterTable([(.zero, plain)], extras: extras)
        let work = meteredStandardWork(table, length: dur(2))
        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        #expect(try writeABC(work).contains(field))
        #expect(meterSummary(recovered.meterTable) == ["0 \(plain)"])
        #expect(recovered.meterTable?.first?.extras == extras)
    }

    @Test(arguments: [["0 6/8"],
                      ["0 2+2+3/8"],
                      ["0 5/8"],
                      ["0 4/4", "1 3/4"],
                      ["pickup 1/4", "0 3/4"],
                      ["pickup 1/4", "0 4/4", "1/4 3/4"],
                      ["0 4/4", "7/4 4/4"],
                      ["0 4/4", "1 3/4", "3/2 3/4"],
                      ["0 4/4", "1 free", "3 3/4"],
                      ["0 free"]])
    func roundTrip_meterTable_isKept(_ summary: [String]) throws {
        let table = try meterTable(summary: summary)
        let recovered = try roundTrip(meteredStandardWork(table, length: dur(4)),
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        #expect(meterSummary(recovered.meterTable) == summary)
    }

    @Test
    func roundTrip_midiBank_preservesEachPartsInstrumentAndBank() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var organMap = InstrumentTable<ScoreTime>()

        organMap.insert(time: ScoreTime(0),
                        instrumentID: instrumentID("Church Organ", program: 20, bank: 8))

        var fluteMap = InstrumentTable<ScoreTime>()

        fluteMap.insert(time: ScoreTime(0),
                        instrumentID: instrumentID("Flute", program: 74, bank: 0))

        let parts = [Part(name: "Organ", noteTable: table, instrumentTable: organMap),
                     Part(name: "Flute", noteTable: table, instrumentTable: fluteMap)]
        let work = Work(name: "Banks",
                        content: .standardScore(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        var found: [(String, Int?)] = []

        for name in ["Organ", "Flute"] {
            for entry in try namedStandardPart(recovered, name).instrumentTable {
                let definition = instrument(entry.instrumentID, in: recovered)

                found.append((definition.name, definition.profile.defaultProgram?.bank))
            }
        }

        #expect(found.map(\.0) == ["Church Organ", "Flute"])
        #expect(found.map(\.1) == [8, 0])
    }

    @Test
    func roundTrip_multiPart_preservesEachPartsInstrument() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var parts: [Part<ScoreTime, Pitch>] = []

        for name in ["Flute", "Bassoon"] {
            var instrumentTable = InstrumentTable<ScoreTime>()

            instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID(name))
            parts.append(Part(name: name, noteTable: table, instrumentTable: instrumentTable))
        }

        let work = Work(name: "Duet",
                        content: .standardScore(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        #expect(try recovered.instrument(in: namedStandardPart(recovered, "Flute"), at: .zero).name == "Flute")
        #expect(try recovered.instrument(in: namedStandardPart(recovered, "Bassoon"), at: .zero).name == "Bassoon")
    }

    @Test
    func roundTrip_multiPart_preservesEachPartsNotes() throws {
        var table1 = NoteTable<ScoreTime, Pitch>()

        table1.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var table2 = NoteTable<ScoreTime, Pitch>()

        table2.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "G3")

        let parts = [Part(name: "Lead", noteTable: table1), Part(name: "Bass", noteTable: table2)]
        let work = Work(name: "MultiPart",
                        content: .standardScore(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        try expectNoteTablesMatch(namedStandardPart(recovered, "Lead").mergedNoteTable, table1)
        try expectNoteTablesMatch(namedStandardPart(recovered, "Bass").mergedNoteTable, table2)
    }

    @Test
    func roundTrip_noKey() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [], pitches: [.c4, "Eb4"])
        let file = try ABC.Exporter().write(works: [work], as: .abc)
        let back = try #require(try ABC.Importer().read(from: file, as: .abc).first)
        let part = try #require(standardScoreParts(of: back)?.first)

        #expect(keySummary(back.scoreKeyTable) == ["0 C major"])
        #expect(part.mergedNoteTable.map(\.startPitch) == [.c4, "Eb4"])
    }

    @Test
    func roundTrip_noteCrossingBarline_preservesTotalDuration() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(3), duration: ScoreDuration(2), pitch: "C4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Tie",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredPart = try namedStandardPart(recovered, "Piano")

        // The tied halves recombine on import into a single note spanning
        // the original attack and duration — barring is a synthesized
        // export-side detail, not part of the model.
        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_notes_preservesAttackDurationAndPitch() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(2), pitch: "E4")
        table.insert(attack: ScoreTime(3), duration: ScoreDuration(1), pitch: "G4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Notes",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredPart = try namedStandardPart(recovered, "Piano")

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_notesAcrossShortBarsAndMeterChanges_keepTheirTimes() throws {
        let table = try meterTable(summary: ["pickup 1/4", "0 3/4", "5/4 4/4", "2 3/4"])
        let recovered = try roundTrip(meteredStandardWork(table, length: dur(5, 2)),
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let notes = try notes(in: #require(standardScoreParts(of: recovered)?.first))

        #expect(meterSummary(recovered.meterTable) == ["pickup 1/4", "0 3/4", "5/4 4/4", "2 3/4"])
        #expect(notes.map(\.attack) == [.zero])
        #expect(notes.map(\.duration) == [dur(5, 2)])
    }

    @Test
    func roundTrip_overlappingNotes_keepANoteUnderAHeldNote() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(part.mergedNoteTable, table)
    }

    @Test
    func roundTrip_overlappingNotes_keepTheirTimes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(part.mergedNoteTable, table)
    }

    @Test(arguments: OverlapCase.allCases)
    func roundTrip_overlappingNotes_splitAndTie(_ overlap: OverlapCase) throws {
        let work = try overlap.work()
        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        try expectNoteTablesMatch(namedStandardPart(recovered, "Piano").mergedNoteTable,
                                  namedStandardPart(work, "Piano").mergedNoteTable)
    }

    @Test
    func roundTrip_pedals() throws {
        let work = try readABC(Fixtures.pedalABC)
        let pedals = try pedalSummary(standardScoreParts(of: work))

        #expect(pedals == [.sustain: ["down @ 0", "up @ 2", "down @ 2", "up @ 3"]])

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)

        #expect(try pedalSummary(standardScoreParts(of: recovered)) == pedals)
    }

    @Test
    func roundTrip_singleUnnamedPart_staysUnnamed() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let part = Part(name: "", noteTable: table)
        let work = Work(name: "Untitled",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredPart = try namedStandardPart(recovered, "")

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_strandBalance_writesControlSeven() throws {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.e5]), extras: staffExtras(1)),
                                  Strand(noteTable: quarterNotes([.c3]), balance: -6, extras: staffExtras(2)),
                                  Strand(noteTable: quarterNotes([.c4]), balance: 12, extras: staffExtras(3))])
        let work = standardScoreWork(parts: [part])
        let tune = try ABC.Exporter().convert(work)
        let values = tune.body.compactMap { entry -> String? in
            guard case let .directive(directive) = entry
            else { return nil }

            return directive.value
        }
        let file = try ABC.Exporter().write(works: [work], as: .abc)
        let back = try #require(try ABC.Importer().read(from: file, as: .abc).first)

        #expect(values == ["control 7 71", "control 7 127"])
        #expect(standardScoreParts(of: back)?.map { $0.strands.map(\.balance) } == [[0, -6, 4]])
    }

    @Test
    func roundTrip_tempo_preservesFlatValue() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0), tempo: Tempo(96))

        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Tempo",
                        content: .standardScore([part], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        #expect(recoveredTempoMap[ScoreTime(0)] == Tempo(96))
    }

    @Test
    func roundTrip_tempoText_preservesLabel() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0),
                        tempo: Tempo(120),
                        extras: Extras(elements: [Extra(name: Extra.tempoText.name, values: [.string("Allegro")])]))

        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "TempoText",
                        content: .standardScore([part], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        var foundText: String?

        for entry in recoveredTempoMap where entry.scoreTime == ScoreTime(0) {
            foundText = stringValue(entry.extras, .tempoText)
        }

        #expect(foundText == "Allegro")
    }

    @Test
    func roundTrip_tripletNotes_preservesDurations() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(Number(numerator: 1, denominator: 3)), pitch: "C4")
        table.insert(attack: ScoreTime(Number(numerator: 1, denominator: 3)),
                     duration: ScoreDuration(Number(numerator: 1, denominator: 3)),
                     pitch: "D4")
        table.insert(attack: ScoreTime(Number(numerator: 2, denominator: 3)),
                     duration: ScoreDuration(Number(numerator: 1, denominator: 3)),
                     pitch: "E4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Triplet",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let recoveredPart = try namedStandardPart(recovered, "Piano")

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_tupletRest_keepsTheNextNoteInPlace() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: .zero, duration: ScoreDuration(Number(numerator: 1, denominator: 3)), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: "D4")

        let recovered = try roundTrip(standardScoreWork(parts: [Part(name: "", noteTable: table)]),
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        #expect(part.mergedNoteTable.map(\.attack) == [.zero, ScoreTime(1)])
    }

    @Test
    func roundTrip_tupletWithAnEvenDenominator_preservesDuration() throws {
        var table = NoteTable<ScoreTime, Pitch>()
        let sixth = Number(numerator: 1, denominator: 6)

        table.insert(attack: .zero, duration: ScoreDuration(sixth), pitch: "C4")

        let recovered = try roundTrip(standardScoreWork(parts: [Part(name: "", noteTable: table)]),
                                      exporter: ABC.Exporter(),
                                      importer: ABC.Importer(),
                                      fileFormat: .abc)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        #expect(part.mergedNoteTable.map(\.duration) == [ScoreDuration(sixth)])
    }

    @Test
    func roundTrip_upperMordent_keepsItsDirection() throws {
        let work = try readABC("""
            X:1
            T:Tune
            L:1/4
            K:C
            !uppermordent!C D
            """)
        let tune = try ABC.Exporter().convert(work)
        let names = decorations(in: tune).map { $0.name.stringValue.lowercased() }

        #expect(names.contains { $0 == "uppermordent" || $0 == "pralltriller" })
    }

    @Test
    func supportedOptions_isEighthBeaming() {
        #expect(ABC.Exporter().supportedOptions == [.beamsEighthsInPairs])
    }

    @Test
    func writableFileFormats_containsABC() {
        #expect(ABC.Exporter().writableFileFormats == [.abc])
    }

    @Test
    func write_changeBetweenNotes_landsOnTheNextNote() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: scoreTime(1, 8), level: .down)

        let abc = try abcExportedWithPedals([.sustain: sustain])

        #expect(abc.contains("C!ped!D"))
    }

    @Test
    func write_compoundTempoUnit_writesACompoundBeat() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: .zero, tempo: tempo("5/8=40"))

        let abc = try writeABC(Work(name: "Tune",
                                    content: .standardScore([emptyPart("")], tempoMap, MeterTable(), KeyTable()),
                                    instruments: testInstruments(),
                                    defaultInstrumentID: vanillaID))

        #expect(abc.contains("Q:1/4 3/8=40"))
    }

    @Test
    func write_dottedQuarterTempo_writesItsOwnUnit() throws {
        let work = try readABC("""
            X:1
            T:Tune
            L:1/8
            Q:3/8=67
            K:C
            C D E F
            """)

        #expect(try writeABC(work).contains("Q:3/8=67"))
    }

    @Test
    func write_editorCredit_writesEditedByField() throws {
        var info = Work.Info()

        info.credits = [Credit(name: "J. Editor", role: .editor)].compactMap(\.self)

        let text = try writeABC(Work(name: "Sketch",
                                     content: .standardScore([], TempoMap(), MeterTable(), KeyTable()),
                                     info: info,
                                     instruments: testInstruments(),
                                     defaultInstrumentID: vanillaID))

        #expect(text.split(separator: "\n").contains("Z:abc-edited-by J. Editor"))
    }

    @Test
    func write_emptyWorks_throwsNoWorksToExport() {
        #expect(throws: ABC.Error.self) {
            try ABC.Exporter().write(works: [], as: .abc)
        }
    }

    @Test
    func write_fractionalRate_roundsHalvesUp() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: .zero, tempo: tempo("3/8=133/2"))

        let abc = try writeABC(Work(name: "Tune",
                                    content: .standardScore([emptyPart("")], tempoMap, MeterTable(), KeyTable()),
                                    instruments: testInstruments(),
                                    defaultInstrumentID: vanillaID))

        #expect(abc.contains("Q:3/8=67"))
    }

    @Test
    func write_info_writesStringFields() throws {
        let text = try writeABC(Work(name: "Sketch",
                                     content: .standardScore([], TempoMap(), MeterTable(), KeyTable()),
                                     info: sampleABCInfo(),
                                     instruments: testInstruments(),
                                     defaultInstrumentID: vanillaID))
        let lines = text.split(separator: "\n").map(String.init)

        #expect(lines.prefix(5) == ["%abc-2.1", "X:1", "T:Aubade", "T:Dawn Song", "T:Morning Piece"])
        #expect(lines.contains("N:dedication: To my teacher with thanks"))
        #expect(lines.contains("C:J. Smith"))
        #expect(lines.contains("C:A. Poet (lyricist)"))
        #expect(lines.contains("Z:T. Scribe"))
        #expect(lines.contains("Z:abc-copyright © 2001 T. Scribe"))
        #expect(lines.contains("H:Collected in 1904 by a fiddler"))
        #expect(lines.contains("S:From a fiddler"))
        #expect(lines.contains("r:A plain remark"))
        #expect(lines.contains("N:mood: Wistful"))
        #expect(!text.contains("© 1998 Acme"))
        #expect(!text.contains("Collected Pieces"))
    }

    @Test(arguments: [(RemarkLabel.area, "A"),
                      (RemarkLabel.book, "B"),
                      (RemarkLabel.discography, "D"),
                      (RemarkLabel.fileURL, "F"),
                      (RemarkLabel.group, "G"),
                      (RemarkLabel.notes, "N"),
                      (RemarkLabel.origin, "O"),
                      (RemarkLabel.rhythm, "R")])
    func write_labeledRemark_writesItsOwnField(label: String, field: String) throws {
        var info = Work.Info()

        info.remarks = [Remark(text: "Some text", label: label)].compactMap(\.self)

        let text = try writeABC(Work(name: "Sketch",
                                     content: .standardScore([], TempoMap(), MeterTable(), KeyTable()),
                                     info: info,
                                     instruments: testInstruments(),
                                     defaultInstrumentID: vanillaID))

        #expect(text.split(separator: "\n").contains("\(field):Some text"[...]))
    }

    @Test
    func write_multipleWorks_succeeds() throws {
        let works = [standardScoreWork(parts: []), standardScoreWork(parts: [])]
        let file = try ABC.Exporter().write(works: works, as: .abc)

        #expect(file.regularFileContents != nil)
    }

    @Test
    func write_noTitle_writesWorkNameAsTitle() throws {
        let text = try writeABC(Work(name: "Sketch 3",
                                     content: .standardScore([], TempoMap(), MeterTable(), KeyTable()),
                                     instruments: testInstruments(),
                                     defaultInstrumentID: vanillaID))

        #expect(text.contains("T:Sketch 3\n"))
    }

    @Test
    func write_onlySustainIsWritten() throws {
        var table = PedalTable<ScoreTime>()

        table.insert(time: 0, level: .down)

        #expect(try !abcExportedWithPedals([.soft: table]).contains("ped"))
    }

    @Test
    func write_pedAndPedUp() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: .down)
        sustain.insert(time: scoreTime(1, 2), level: .up)

        let abc = try abcExportedWithPedals([.sustain: sustain])

        #expect(abc.contains("!ped!CD!ped-up!EF"))
    }

    @Test
    func write_repedal_writesPedUpThenPed() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: .down)
        sustain.insert(time: scoreTime(1, 4), level: .up)
        sustain.insert(time: scoreTime(1, 4), level: .down)

        #expect(try abcExportedWithPedals([.sustain: sustain]).contains("!ped-up!!ped!D"))
    }

    @Test
    func write_singleWork_succeeds() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let file = try ABC.Exporter().write(works: [work], as: .abc)

        #expect(file.regularFileContents != nil)
    }

    @Test
    func write_tripletTempoUnit_restatesInQuarterNotes() throws {
        var tempoMap = TempoMap()

        // A triplet quarter note (1/6) at 90 is a quarter note at 60.
        tempoMap.insert(scoreTime: .zero, tempo: tempo("1/6=90"))

        let abc = try writeABC(Work(name: "Tune",
                                    content: .standardScore([emptyPart("")], tempoMap, MeterTable(), KeyTable()),
                                    instruments: testInstruments(),
                                    defaultInstrumentID: vanillaID))

        #expect(abc.contains("Q:1/4=60"))
    }

    @Test
    func write_unsupportedFormat_throws() {
        #expect(throws: ABC.Error.self) {
            try ABC.Exporter().write(works: [standardScoreWork(parts: [])], as: .midi)
        }
    }
}

// swiftlint:enable file_length
