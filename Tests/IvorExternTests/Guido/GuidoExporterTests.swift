// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

struct GuidoExporterTests {
}

// MARK: -

extension GuidoExporterTests {
    @Test
    func convert_arbitraryDuration_succeedsWithoutTupletReconstruction() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        // Unlike ABC, `GMNDuration` accepts any non-zero rational — an
        // 11th-note has no tuplet marker to reconstruct because it doesn't
        // need one.
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(Number(numerator: 1, denominator: 11)), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try Guido.Exporter().convert(work)
        let notes = symbols(in: score).compactMap { symbol -> GMNNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }

        #expect(!notes.isEmpty)
    }

    @Test
    func convert_chordGrouping_differingDurationsSplitAndTie() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        // Both written in one voice.
        let extras = Extras(elements: [Extra(name: Extra.exportVoice.name, values: [.int(1)])])

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4", extras: extras)
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "E4", extras: extras)

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try Guido.Exporter().convert(work)
        let symbols = symbols(in: score)
        let ties = symbols.compactMap { symbol -> String? in
            guard case let .tag(.tie(tie)) = symbol
            else { return nil }

            return "\(tie.span == .begin ? "begin" : "end"):\(tie.ident.map { "\($0.uintValue)" } ?? "-")"
        }

        // `{ c, \tieBegin:1 e } { e \tieEnd:1 }`: only the E is tied, into a
        // one-tone chord that can hold the closing tag.
        #expect(symbols.filter { if case .chord = $0 { true } else { false } }.count == 2)
        #expect(symbols.filter { if case .note = $0 { true } else { false } }.count == 3)
        #expect(ties == ["begin:1", "end:1"])
    }

    @Test
    func convert_chordGrouping_sameStartAndDurationGroupIntoChord() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try Guido.Exporter().convert(work)
        let chord = try #require(symbols(in: score).compactMap { symbol -> GMNChord? in
            guard case let .chord(chord) = symbol
            else { return nil }

            return chord
        }.first)

        #expect(chord.segments.count == 2)
    }

    @Test
    func convert_coincidentDynamicPair_emitsMark() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        try dynamicMap.insert(time: ScoreTime(0), dynamic: #require(Dynamic(numberValue: Number(0.5))))
        try dynamicMap.insert(time: ScoreTime(0), dynamic: #require(Dynamic(numberValue: Number(0.8))))

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try Guido.Exporter().convert(standardScoreWork(parts: [part]))
        let intensities = intensities(in: score)

        #expect(intensities.contains { $0.type == "ff" })
        #expect(!symbols(in: score).contains { if case .tag(.dynamicRamp) = $0 { true } else { false } })
    }

    @Test
    func convert_distinctTimeDynamicPair_emitsDynamicRamp() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(3), pitch: "C4")
        table.insert(attack: ScoreTime(3), duration: ScoreDuration(1), pitch: "D4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0), dynamic: .p)
        dynamicMap.insert(time: ScoreTime(3), dynamic: .f)

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try Guido.Exporter().convert(standardScoreWork(parts: [part]))
        let ramp = try #require(symbols(in: score).compactMap { symbol -> GMNDynamicRamp? in
            guard case let .tag(.dynamicRamp(ramp)) = symbol
            else { return nil }

            return ramp
        }.first)

        #expect(ramp.direction == .crescendo)

        // Both endpoints are also written as explicit `\intensity` marks
        // nested inside the ramp's own body, since a hairpin alone carries
        // no target level.
        let nestedIntensities = flatten(ramp.body).compactMap { symbol -> GMNIntensity? in
            guard case let .tag(.intensity(intensity)) = symbol
            else { return nil }

            return intensity
        }

        #expect(nestedIntensities.contains { $0.type == "p" })
        #expect(nestedIntensities.contains { $0.type == "f" })
    }

    @Test
    func convert_dynamicMarkExtra_emitsLiteralIntensityText() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0),
                          dynamic: .mp,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("sfz")])]))

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try Guido.Exporter().convert(standardScoreWork(parts: [part]))
        let intensities = intensities(in: score)

        #expect(intensities.contains { $0.type == "sfz" })
    }

    @Test
    func convert_emptyWork_producesNoVoices() throws {
        let work = standardScoreWork(parts: [])
        let score = try Guido.Exporter().convert(work)

        #expect(score.voices.isEmpty)
    }

    @Test
    func convert_fallbackPartName_roundTripsWithoutInstrument() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let parts = [Part(name: "Voice 1", noteTable: table), Part(name: "Bass", noteTable: table)]
        let score = try Guido.Exporter().convert(standardScoreWork(parts: parts))
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(imported, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(imported.map(\.name) == ["Voice 1", "Bass"])
        #expect(imported.first?.instrumentTable.isEmpty == true)
    }

    @Test
    func convert_glissandoNote_exportsAtStartPitch() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), startPitch: "C4", endPitch: "G4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try Guido.Exporter().convert(work)
        let note = try #require(symbols(in: score).compactMap { symbol -> GMNNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }.first)

        #expect(note.pitch.name == .c)
    }

    @Test
    func convert_instrumentTable_recognizedName_emitsMidiProgram() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Acoustic Grand Piano"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let score = try Guido.Exporter().convert(standardScoreWork(parts: [part]))
        let instrument = try #require(instruments(in: score).first { $0.instrumentName == "Acoustic Grand Piano" })

        #expect(instrument.midi == 0)
    }

    @Test
    func convert_instrumentTable_unrecognizedName_omitsMidiProgram() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Kazoo Ensemble"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let score = try Guido.Exporter().convert(standardScoreWork(parts: [part]))
        let instrument = try #require(instruments(in: score).first { $0.instrumentName == "Kazoo Ensemble" })

        #expect(instrument.midi == nil)
    }

    @Test
    func convert_meterChange_writesAMeterTagOnlyWhereTheMeterChanges() throws {
        let table = try meterTable(summary: ["0 4/4", "1 3/4", "3/2 3/4"])
        let score = try Guido.Exporter().convert(meteredStandardWork(table, length: dur(9, 4)))

        #expect(guidoExportedMeterTypes(score) == ["4/4", "3/4"])
    }

    @Test
    func convert_meterless_writesCommonTime() throws {
        let score = try Guido.Exporter().convert(meteredStandardWork(MeterTable(), length: dur(2)))

        #expect(guidoExportedMeterTypes(score) == ["4/4"])
    }

    @Test
    func convert_multiPart_emitsOneVoicePerPart() throws {
        var table1 = NoteTable<ScoreTime, Pitch>()

        table1.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var table2 = NoteTable<ScoreTime, Pitch>()

        table2.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "G4")

        let parts = [Part(name: "Lead", noteTable: table1), Part(name: "Bass", noteTable: table2)]
        let score = try Guido.Exporter().convert(standardScoreWork(parts: parts))

        #expect(score.voices.count == 2)
        #expect(determinePartName(score.voices[0]) == "Lead")
        #expect(determinePartName(score.voices[1]) == "Bass")
    }

    @Test
    func convert_noteCrossingBarline_splitsIntoTiedSegments() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(3), duration: ScoreDuration(2), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try Guido.Exporter().convert(work)
        let symbols = symbols(in: score)
        let notes = symbols.compactMap { symbol -> GMNNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }
        let ties = symbols.filter {
            guard case let .tag(.tie(tie)) = $0
            else { return false }

            return tie.span == .end
        }

        #expect(notes.count == 2)
        #expect(notes.allSatisfy { $0.pitch.name == .c })
        #expect(ties.count == 1)
    }

    @Test
    func convert_noteTiedAcrossBarline_writesTheBarline() throws {
        let table = try meterTable(summary: ["0 3/4"])
        let score = try Guido.Exporter().convert(meteredStandardWork(table, length: dur(3, 2)))
        let barLines = flatten(score.voices[0].symbols).filter {
            if case .tag(.barLine) = $0 { true } else { false }
        }

        #expect(barLines.count == 2)
    }

    @Test
    func convert_onlySustainIsWritten() throws {
        var table = PedalTable<ScoreTime>()

        table.insert(time: 0, level: .down)

        #expect(try guidoExportedPedalKinds([.soft: table, .sostenuto: table]).isEmpty)
    }

    @Test
    func convert_repedal_writesOffThenOn() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: .down)
        sustain.insert(time: scoreTime(1, 4), level: .up)
        sustain.insert(time: scoreTime(1, 4), level: .down)
        sustain.insert(time: scoreTime(1, 2), level: .up)

        #expect(try guidoExportedPedalKinds([.sustain: sustain]) == [.on, .off, .on, .off])
    }

    @Test
    func convert_shortFinalMeasure_isRestFilled() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: dur(1, 4), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try Guido.Exporter().convert(work)

        #expect(symbols(in: score).contains { if case .rest = $0 { true } else { false } })
    }

    @Test
    func convert_singleNote_emitsNoteSymbol() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try Guido.Exporter().convert(work)
        let note = try #require(symbols(in: score).compactMap { symbol -> GMNNote? in
            guard case let .note(note) = symbol
            else { return nil }

            return note
        }.first)

        #expect(note.pitch.name == .c)
        #expect(note.pitch.accidental == .omitted)
        #expect(note.pitch.octave?.intValue == 1)
    }

    @Test
    func convert_tempoMap_emitsTempoTag() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0), tempo: Tempo(144))

        // Guido has no header separate from its voices — unlike ABC's `Q:`
        // field, a `\tempo` tag has to live in a voice, so at least one part
        // (even an empty one) is required for the tempo to have anywhere to
        // attach.
        let work = Work(name: "Test",
                        content: .standardScore([Part(name: "", noteTable: NoteTable())], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try Guido.Exporter().convert(work)
        let tempo = try #require(symbols(in: score).compactMap { symbol -> GMNTempo? in
            guard case let .tag(.tempo(tempo)) = symbol
            else { return nil }

            return tempo
        }.first)

        #expect(try tempo.metronome == .rate(unit: #require(GMNTempo.Metronome.BeatUnit(1, 4)), beats: 144))
    }

    @Test
    func convert_threshold_partialLevelsCollapse() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: Pedal.Level(Number(numerator: 3, denominator: 4)))
        sustain.insert(time: scoreTime(1, 4), level: .down)
        sustain.insert(time: scoreTime(1, 2), level: Pedal.Level(Number(numerator: 1, denominator: 4)))

        #expect(try guidoExportedPedalKinds([.sustain: sustain]) == [.on, .off])
    }

    @Test
    func convert_wallTimeContent_throwsUnsupportedTimeBasis() {
        let work = Work(name: "Test",
                        content: .standardWall([], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: Guido.Error.self) {
            try Guido.Exporter().convert(work)
        }
    }

    @Test
    func convert_wrongPitchNotation_throwsUnsupportedPitchNotation() {
        let work = Work(name: "Test",
                        content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: Guido.Error.self) {
            try Guido.Exporter().convert(work)
        }
    }

    @Test
    func export_bFlatClarinet_writesTranspAndConcertPitch() throws {
        let text = try writeGuido(transposingWork([(0, .clarinetInBFlat)], keys: [], pitches: [.c4]))

        #expect(text.contains("\\instrument<\"Clarinet in B♭\",\"B&\",MIDI=71,color=\"0x00000000\"> c1*1/4"))
    }

    @Test(arguments: [(InstrumentCatalog.Entry.clarinetInA, "A"),
                      (InstrumentCatalog.Entry.hornInF, "F"),
                      (InstrumentCatalog.Entry.altoSaxophone, "E&")])
    func export_downwardWithinAnOctave_writesTransp(entry: InstrumentCatalog.Entry,
                                                    transp: String) throws {
        let text = try writeGuido(transposingWork([(0, entry)], keys: [], pitches: [.c4]))

        #expect(text.contains("\"\(entry.name)\",\"\(transp)\","))
    }

    @Test(arguments: [InstrumentCatalog.Entry.guitar, .piccolo, .violin])
    func export_noDownwardTransposition_writesNoTransp(entry: InstrumentCatalog.Entry) throws {
        let text = try writeGuido(transposingWork([(0, entry)], keys: [], pitches: [.c4]))

        #expect(text.contains("\\instrument<\"\(entry.name)\",MIDI="))
    }

    @Test(arguments: [(InstrumentCatalog.Entry.tenor, "g2-8"),
                      (InstrumentCatalog.Entry.viola, "c3")])
    func export_withoutHints_writesTheInstrumentsClef(entry: InstrumentCatalog.Entry,
                                                      clef: String) throws {
        let text = try writeGuido(transposingWork([(0, entry)], keys: [], pitches: [.c4]))

        #expect(text.contains("\\clef<\"\(clef)\">"))
    }

    @Test
    func roundTrip_articulationAndSlur_preservesFlags() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0),
                     duration: ScoreDuration(1),
                     pitch: "C4",
                     extras: Extras(elements: [Extra(name: Extra.accent.name, values: []),
                                               Extra(name: Extra.slurStart.name, values: [.string("1")])]))
        table.insert(attack: ScoreTime(1),
                     duration: ScoreDuration(1),
                     pitch: "D4",
                     extras: Extras(elements: [Extra(name: Extra.slurEnd.name, values: [.string("1")])]))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Articulation",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        var flags: [(accent: Bool, slurStart: String?, slurEnd: String?)] = []

        for note in recoveredPart.mergedNoteTable {
            flags.append((hasFlag(note.extras, .accent), stringValue(note.extras, .slurStart), stringValue(note.extras, .slurEnd)))
        }

        #expect(flags.count == 2)
        #expect(flags[0].accent)
        #expect(flags[0].slurStart == "1")
        #expect(flags[1].slurEnd == "1")
    }

    // A breath follows its note: at once, after a bar line or a slur's end, after
    // a rest, or after a chord.
    @Test(arguments: [#"[ c/4 \breathMark d ]"#,
                      #"[ \meter<"1/4"> c/4 | \breathMark d ]"#,
                      #"[ \slurBegin:1 c/8 c \slurEnd:1 \breathMark d/4 ]"#,
                      #"[ \dim(b/8 c) \intens<"p"> \breathMark d/4 ]"#,
                      #"[ c/4 _ \breathMark d ]"#,
                      #"[ { c/4, e } \breathMark d ]"#])
    func roundTrip_breathMark_staysAfterItsNote(_ gmn: String) throws {
        let back = try writeGuido(readGuido(gmn))

        for text in [gmn, back] {
            let notes = try guidoNotes(text)
            let last = try #require(notes.last)

            #expect(!hasFlag(last.extras, .breathMark))
            #expect(notes.filter { hasFlag($0.extras, .breathMark) }.map(\.attack).max() == notes.dropLast().map(\.attack).max())
        }

        #expect(back.components(separatedBy: "\\breathMark").count == 2)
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_clarinetInA() throws {
        let work = try transposingWork([(0, .clarinetInA)], keys: [], pitches: [.c4, "Eb4"])
        let file = try Guido.Exporter().write(works: [work], as: .gmn)
        let back = try #require(try Guido.Importer().read(from: file, as: .gmn).first)
        let part = try #require(standardScoreParts(of: back)?.first)

        #expect(back.instrument(in: part, at: .zero).origin?.catalogID == "clarinet-in-a")
        #expect(part.mergedNoteTable.map(\.startPitch) == [.c4, "Eb4"])
    }

    @Test
    func roundTrip_dottedQuarterTempo_writesTheSameTag() throws {
        let work = try readGuido(#"[ \tempo<"Andante", "3/8=67"> c ]"#)
        let file = try Guido.Exporter().write(works: [work], as: .gmn)
        let data = try #require(file.regularFileContents)
        let gmn = try #require(String(bytes: data, encoding: .utf8))

        #expect(gmn.contains("3/8=67"))
        #expect(try readGuido(gmn).tempoMap?[.zero] == tempo("3/8=67"))
    }

    @Test
    func roundTrip_info_preservesWhatGuidoCanHold() throws {
        let work = Work(name: "Aubade: Dawn Song: Morning Piece",
                        content: .standardScore([Part(name: "", noteTable: NoteTable())],
                                                TempoMap(),
                                                MeterTable(),
                                                KeyTable()),
                        info: sampleGuidoInfo(),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let recovered = try roundTrip(work,
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let info = recovered.info

        #expect(recovered.name == work.name)
        #expect(info.title == "Aubade")
        #expect(info.subtitles == ["Dawn Song", "Morning Piece"])
        #expect(info.alternateTitles.isEmpty)
        #expect(info.parentWorkTitle == nil)
        #expect(info.dedication == nil)
        #expect(info.credits == [Credit(name: "J. Smith", role: .composer),
                                 Credit(name: "A. Poet (lyricist)", role: .composer)].compactMap(\.self))
        #expect(info.rights == [RightsNotice(text: "© 1998 Acme Line two")].compactMap(\.self))
        #expect(info.remarks == [Remark(text: "Engraved by hand", label: "footer"),
                                 Remark(text: "Theme", label: "label")].compactMap(\.self))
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        #expect(instrumentNames(recoveredPart.instrumentTable, in: recovered).contains("Acoustic Grand Piano"))
    }

    // guidolib's default `\mordent` (`type="prall"`) is the upper mordent;
    // `type="inverted"` is the lower one, drawn with the vertical stroke.
    @Test
    func roundTrip_lowerMordent_keepsItsDirection() throws {
        let work = try readGuido(#"[ \mordent<type="inverted">( c1/4 ) d ]"#)
        let score = try Guido.Exporter().convert(work)
        let mordents = symbols(in: score).compactMap { symbol -> GMNOrnament? in
            guard case let .tag(.ornament(ornament)) = symbol,
                  ornament.kind == .mordent
            else { return nil }

            return ornament
        }

        #expect(mordents.count == 1)
        #expect(mordents.first?.type == "inverted")
    }

    @Test(arguments: [("4/4", "common", "C"),
                      ("2/2", "cut", "C/")])
    func roundTrip_meterSymbol_isKept(_ plain: String,
                                      _ symbol: String,
                                      _ type: String) throws {
        let extras = Extras(elements: [Extra(name: Extra.meterSymbol.name,
                                             values: [.string(symbol)])])
        let table = try meterTable([(.zero, plain)], extras: extras)
        let work = meteredStandardWork(table, length: dur(2))
        let recovered = try roundTrip(work,
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)

        #expect(try guidoExportedMeterTypes(Guido.Exporter().convert(work)) == [type])
        #expect(meterSummary(recovered.meterTable) == ["0 \(plain)"])
        #expect(recovered.meterTable?.first?.extras == extras)
    }

    @Test(arguments: [["0 6/8"],
                      ["0 3/4+3/8", "9/4 3+2/8+1/4"],
                      ["0 2+2+3/8"],
                      ["0 5/8"],
                      ["0 4/3"],
                      ["0 6/12"],
                      ["0 4/4", "1 4/3", "7/3 3/4"],
                      ["pickup 1/4", "0 3/4"],
                      ["pickup 1/4", "0 4/4", "1/4 3/4"],
                      ["0 4/4", "7/4 4/4"],
                      ["0 4/4", "1 3/4", "3/2 3/4"],
                      ["0 4/4", "1 free", "3 3/4"],
                      ["0 free"]])
    func roundTrip_meterTable_isKept(_ summary: [String]) throws {
        let table = try meterTable(summary: summary)
        let recovered = try roundTrip(meteredStandardWork(table, length: dur(4)),
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)

        #expect(meterSummary(recovered.meterTable) == summary)
    }

    // Each part's own `\instrument`-derived name is voice-scoped, so
    // multiple parts recover independently and in order — unlike
    // `ABCRoundTripTests`, there's no importer-side quirk to route around
    // here.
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredParts = try #require(standardScoreParts(of: recovered))

        #expect(recoveredParts.count == 2)

        let lead = try #require(recoveredParts.first { $0.name == "Lead" })
        let bass = try #require(recoveredParts.first { $0.name == "Bass" })

        expectNoteTablesMatch(lead.mergedNoteTable, table1)
        expectNoteTablesMatch(bass.mergedNoteTable, table2)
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_notesAcrossShortBarsAndMeterChanges_keepTheirTimes() throws {
        let table = try meterTable(summary: ["pickup 1/4", "0 3/4", "5/4 4/4", "2 3/4"])
        let recovered = try roundTrip(meteredStandardWork(table, length: dur(5, 2)),
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(part.mergedNoteTable, table)
    }

    @Test(arguments: OverlapCase.allCases)
    func roundTrip_overlappingNotes_splitAndTie(_ overlap: OverlapCase) throws {
        let work = try overlap.work()
        let recovered = try roundTrip(work,
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)

        try expectNoteTablesMatch(#require(standardScoreParts(of: recovered)?.first).mergedNoteTable,
                                  #require(standardScoreParts(of: work)?.first).mergedNoteTable)
    }

    @Test
    func roundTrip_pedals() throws {
        let work = try readGuido(Fixtures.pedalGuido)
        let pedals = try pedalSummary(standardScoreParts(of: work))

        #expect(pedals == [.sustain: ["down @ 0", "up @ 2", "down @ 2", "up @ 3"]])

        let recovered = try roundTrip(work,
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)

        #expect(try pedalSummary(standardScoreParts(of: recovered)) == pedals)
    }

    @Test
    func roundTrip_pizzicatoVariants_preservesTypes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0),
                     duration: ScoreDuration(1),
                     pitch: "C4",
                     extras: Extras(elements: [.pizzicato]))
        table.insert(attack: ScoreTime(1),
                     duration: ScoreDuration(1),
                     pitch: "D4",
                     extras: Extras(elements: [Extra(name: Extra.articulation.name, values: [.string("snapPizzicato")])]))
        table.insert(attack: ScoreTime(2),
                     duration: ScoreDuration(1),
                     pitch: "E4",
                     extras: Extras(elements: [Extra(name: Extra.articulation.name, values: [.string("bow")])]))

        let part = Part(name: "Violin", noteTable: table)
        let work = Work(name: "Pizzicato",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        var flags: [(pizzicato: Bool, articulation: String?)] = []

        for note in recoveredPart.mergedNoteTable {
            flags.append((hasFlag(note.extras, .pizzicato), stringValue(note.extras, .articulation)))
        }

        #expect(flags.count == 3)
        #expect(flags[0].pizzicato)
        #expect(flags[0].articulation == nil)
        #expect(!flags[1].pizzicato)
        #expect(flags[1].articulation == "snapPizzicato")
        #expect(flags[2].articulation == nil)   // Guido has no tag for a free-text articulation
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        var foundText: String?

        for entry in recoveredTempoMap where entry.scoreTime == ScoreTime(0) {
            foundText = stringValue(entry.extras, .tempoText)
        }

        #expect(foundText == "Allegro")
    }

    // A duration whose fraction of a whole note has no power-of-2
    // denominator has no plain ABC spelling, but `GMNDuration` accepts any
    // non-zero rational directly — no tuplet reconstruction is needed.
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
                                      exporter: Guido.Exporter(),
                                      importer: Guido.Importer(),
                                      fileFormat: .gmn)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func writableFileFormats_containsGMN() {
        #expect(Guido.Exporter().writableFileFormats == [.gmn])
    }

    @Test
    func write_emptyWorks_throwsNoWorksToExport() {
        #expect(throws: Guido.Error.self) {
            try Guido.Exporter().write(works: [], as: .gmn)
        }
    }

    @Test
    func write_info_writesLeadingTagsOfFirstVoice() throws {
        let score = try Guido.Exporter().convert(Work(name: "Sketch",
                                                      content: .standardScore([Part(name: "", noteTable: NoteTable())],
                                                                              TempoMap(),
                                                                              MeterTable(),
                                                                              KeyTable()),
                                                      info: sampleGuidoInfo(),
                                                      instruments: testInstruments(),
                                                      defaultInstrumentID: vanillaID))
        let tags = try #require(score.voices.first).symbols.compactMap { symbol -> String? in
            switch symbol {
            case let .tag(.titleBlock(block)):
                "\(block.kind):\(block.text)"

            case let .tag(.text(text)):
                "\(text.kind):\(text.text)"

            default:
                nil
            }
        }

        #expect(tags == ["title:Aubade",
                         "title:Dawn Song",
                         "title:Morning Piece",
                         "composer:J. Smith",
                         "composer:A. Poet (lyricist)",
                         "footer:© 1998 Acme Line two",
                         "footer:Engraved by hand",
                         "label:Theme"])
    }

    @Test
    func write_instrumentNameExtra_namesInstrumentTag() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Flauto 1"))

        let part = Part<ScoreTime, Pitch>(name: "", noteTable: NoteTable(), instrumentTable: instrumentTable)
        let score = try Guido.Exporter().convert(Work(name: "",
                                                      content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                                                      instruments: testInstruments(),
                                                      defaultInstrumentID: vanillaID))

        #expect(instruments(in: score).map(\.instrumentName) == ["Flauto 1"])
    }

    // The second voice is only there for the held C, so its rests aren't drawn.
    @Test
    func write_laterVoice_hidesItsRests() throws {
        let abc = "X:1\nT:T\nM:4/4\nL:1/4\nK:C\nc4|[C-E]2[CG]2|z2 c2|]\n"
        let gmn = try writeGuido(readABC(abc))

        #expect(gmn.matches(of: /empty\*1(?!\/)/).count == 2)
        #expect(gmn.matches(of: /_\*/).count == 1)
        #expect(try guidoNotes(gmn).map(\.duration) == onlyABCPart(abc).mergedNoteTable.map(\.duration))
        #expect(try guidoNotes(gmn).map(\.attack) == onlyABCPart(abc).mergedNoteTable.map(\.attack))
    }

    @Test
    func write_multipleWorks_throwsMultipleWorksNotSupported() {
        let works = [standardScoreWork(parts: []), standardScoreWork(parts: [])]

        #expect(throws: Guido.Error.self) {
            try Guido.Exporter().write(works: works, as: .gmn)
        }
    }

    // One name is beside each staff: the part's, or if it has none, its instrument's.
    @Test
    func write_names_showsOnePerStaff() throws {
        let named = try writeGuido(readABC("X:1\nT:T\nM:4/4\nL:1/4\nV:1 name=\"Solo\"\nK:C\n%%MIDI program 40\n[V:1] c4|[C-E]2[CG]2|]\n"))
        let unnamed = try writeGuido(readABC("X:1\nT:T\nM:4/4\nL:1/4\nK:C\n%%MIDI program 40\nc4|[C-E]2[CG]2|]\n"))

        #expect(named.matches(of: /autopos="on"/).count == 1)
        #expect(named.contains("\\instrument<\"Solo\",autopos=\"on\">"))
        #expect(unnamed.matches(of: /autopos="on"/).count == 1)
        #expect(unnamed.contains("autopos=\"on\",MIDI=40>"))
    }

    @Test
    func write_singleWork_succeeds() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let file = try Guido.Exporter().write(works: [work], as: .gmn)

        #expect(file.regularFileContents != nil)
    }

    @Test
    func write_unsupportedFormat_throws() {
        #expect(throws: Guido.Error.self) {
            try Guido.Exporter().write(works: [standardScoreWork(parts: [])], as: .midi)
        }
    }
}

// swiftlint:enable file_length
