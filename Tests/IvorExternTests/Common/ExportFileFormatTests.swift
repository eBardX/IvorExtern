// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// Cross-format tests the per-format round-trip suites cannot cover on their
// own: import in one format, export in another, and confirm the model
// survives the trip. Per-format suites (`ABCRoundTripTests`,
// `GuidoRoundTripTests`, `MusicXMLRoundTripTests`, `MIDIRoundTripTests`,
// `JohnnySonicRoundTripTests`) already exercise each exporter/importer pair
// in isolation; this file chains two of those pairs together instead.
struct ExportFileFormatTests {
}

// MARK: -

extension ExportFileFormatTests {
    @Test
    func canWrite_matchingExtension() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "dkm"))

        #expect(fmt.canWrite(to: "dkm"))
    }

    @Test
    func canWrite_matchingMIMEType() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "audio/midi"))

        #expect(fmt.canWrite(to: "audio/midi"))
    }

    @Test
    func canWrite_nonMatchingExtension() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "dkm"))

        #expect(!fmt.canWrite(to: "xyz"))
    }

    @Test(arguments: ["abc", "dkm", "gmn", "midi", "musicxml", "mxl"])
    func canWrite_work_matchesTimeBasesAndPitchNotations(tag: String) throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: tag))

        for timeBasis in [TimeBasis.score, .wall] {
            for pitchNotation in [PitchNotation.absolute, .keyboard, .standard] {
                let expected = fmt.timeBases.contains(timeBasis) && fmt.pitchNotations.contains(pitchNotation)

                #expect(fmt.canWrite(emptyWork(timeBasis, pitchNotation)) == expected)
            }
        }
    }

    @Test
    func canWrite_work_midi() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "midi"))

        #expect(fmt.canWrite(emptyWork(.score, .keyboard)))
        #expect(fmt.canWrite(emptyWork(.wall, .keyboard)))
        #expect(!fmt.canWrite(emptyWork(.score, .standard)))
        #expect(!fmt.canWrite(emptyWork(.score, .absolute)))
    }

    @Test
    func crossFormat_abcToMusicXML_preservesNotes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(2), pitch: "E4")
        table.insert(attack: ScoreTime(3), duration: ScoreDuration(1), pitch: "G4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "CrossFormat",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let viaABC = try roundTrip(work,
                                   exporter: ABC.Exporter(),
                                   importer: ABC.Importer(),
                                   fileFormat: .abc)
        let abcPart = try namedStandardPart(viaABC, "Piano")
        let intermediate = Work(name: "CrossFormat",
                                content: .standardScore([abcPart], TempoMap(), MeterTable(), KeyTable()),
                                instruments: viaABC.instruments,
                                defaultInstrumentID: viaABC.defaultInstrumentID)

        let viaMusicXML = try roundTrip(intermediate,
                                        exporter: MusicXML.Exporter(),
                                        importer: MusicXML.Importer(),
                                        fileFormat: .musicXML)
        let musicXMLPart = try #require(standardScoreParts(of: viaMusicXML)?.first)

        expectNoteTablesMatch(musicXMLPart.mergedNoteTable, table)
    }

    @Test
    func crossFormat_fixedBarring_consistentAcrossABCGuidoAndMusicXML() throws {
        // A note starting mid-measure and crossing one bar boundary. All
        // three formats express this as tied segments on the shared 4/4
        // grid; each importer recombines the ties on the way back in, so
        // the recovered note tables should agree with each other as well
        // as with the original.
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(3), duration: ScoreDuration(4), pitch: "C4")
        table.insert(attack: ScoreTime(7), duration: ScoreDuration(1), pitch: "E4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Barring",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let viaABC = try roundTrip(work,
                                   exporter: ABC.Exporter(),
                                   importer: ABC.Importer(),
                                   fileFormat: .abc)
        let abcPart = try namedStandardPart(viaABC, "Piano")

        let viaGuido = try roundTrip(work,
                                     exporter: Guido.Exporter(),
                                     importer: Guido.Importer(),
                                     fileFormat: .gmn)
        let guidoPart = try #require(standardScoreParts(of: viaGuido)?.first)

        let viaMusicXML = try roundTrip(work,
                                        exporter: MusicXML.Exporter(),
                                        importer: MusicXML.Importer(),
                                        fileFormat: .musicXML)
        let musicXMLPart = try #require(standardScoreParts(of: viaMusicXML)?.first)

        expectNoteTablesMatch(abcPart.mergedNoteTable, table)
        expectNoteTablesMatch(guidoPart.mergedNoteTable, table)
        expectNoteTablesMatch(musicXMLPart.mergedNoteTable, table)
    }

    @Test
    func crossFormat_guidoToABC_preservesNotes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: "D4")
        table.insert(attack: ScoreTime(2), duration: ScoreDuration(2), pitch: "F4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "CrossFormat",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let viaGuido = try roundTrip(work,
                                     exporter: Guido.Exporter(),
                                     importer: Guido.Importer(),
                                     fileFormat: .gmn)
        let guidoPart = try #require(standardScoreParts(of: viaGuido)?.first)
        let intermediate = Work(name: "CrossFormat",
                                content: .standardScore([guidoPart], TempoMap(), MeterTable(), KeyTable()),
                                instruments: viaGuido.instruments,
                                defaultInstrumentID: viaGuido.defaultInstrumentID)

        let viaABC = try roundTrip(intermediate,
                                   exporter: ABC.Exporter(),
                                   importer: ABC.Importer(),
                                   fileFormat: .abc)
        let abcPart = try namedStandardPart(viaABC, "Piano")

        expectNoteTablesMatch(abcPart.mergedNoteTable, table)
    }

    // `midiProgram` is stored on the 1-128 convention regardless of source
    // format — this confirms ABC and Guido, whose program-number wire
    // conventions are both 0-based, agree on the same 1-based extra value after
    // import.
    @Test
    func crossFormat_midiProgram_consistentAcrossABCAndGuido() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Violin"))

        let part = Part(name: "Solo", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Program",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let viaABC = try roundTrip(work,
                                   exporter: ABC.Exporter(),
                                   importer: ABC.Importer(),
                                   fileFormat: .abc)
        let abcPart = try namedStandardPart(viaABC, "Solo")

        let viaGuido = try roundTrip(work,
                                     exporter: Guido.Exporter(),
                                     importer: Guido.Importer(),
                                     fileFormat: .gmn)
        let guidoPart = try #require(standardScoreParts(of: viaGuido)?.first)

        var abcProgram: Int?
        var guidoProgram: Int?

        for entry in abcPart.instrumentTable {
            abcProgram = instrument(entry.instrumentID, in: viaABC).profile.defaultProgram?.program
        }
        for entry in guidoPart.instrumentTable {
            guidoProgram = instrument(entry.instrumentID, in: viaGuido).profile.defaultProgram?.program
        }

        #expect(abcProgram != nil)
        #expect(abcProgram == guidoProgram)
    }

    // MusicXML's `<source>` and ABC's `S:` share the `source` remark label,
    // so a source note read from one is written to the other's own field.
    // A dedication passes through both formats' conventions for one.
    @Test
    func crossFormat_musicXMLToABC_preservesSharedInfo() throws {
        let info = Work.Info(title: "Aubade",
                             dedication: "To my teacher",
                             credits: [Credit(name: "J. Smith", role: .composer),
                                       Credit(name: "T. Scribe", role: .transcriber)].compactMap(\.self),
                             remarks: [Remark(text: "Manuscript", label: RemarkLabel.source)].compactMap(\.self))
        let work = Work(name: "Aubade",
                        content: .standardScore([Part(name: "Piano", noteTable: NoteTable())], TempoMap(), MeterTable(), KeyTable()),
                        info: info,
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let viaMusicXML = try roundTrip(work,
                                        exporter: MusicXML.Exporter(),
                                        importer: MusicXML.Importer(),
                                        fileFormat: .musicXML)
        let viaABC = try roundTrip(viaMusicXML,
                                   exporter: ABC.Exporter(),
                                   importer: ABC.Importer(),
                                   fileFormat: .abc)

        #expect(viaABC.info == info)
    }

    @Test
    func crossFormat_musicXMLToMIDI_preservesNotes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: "E4")
        table.insert(attack: ScoreTime(2), duration: ScoreDuration(2), pitch: "G4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "CrossFormat",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let viaMusicXML = try roundTrip(work,
                                        exporter: MusicXML.Exporter(),
                                        importer: MusicXML.Importer(),
                                        fileFormat: .musicXML)
        let musicXMLPart = try #require(standardScoreParts(of: viaMusicXML)?.first)

        // MIDI's exporter only accepts `.keyboardScore` content (pitches as
        // `NoteNumber`), unlike ABC/Guido/MusicXML's `.standardScore`
        // (pitches as `Pitch`) — this is the one leg of the sweep-up that
        // crosses a pitch-notation boundary, not just a format boundary, so
        // the intermediate part is rebuilt note-by-note via `noteNumber(for:)`.
        let midiTable = try asNoteNumbers(musicXMLPart.mergedNoteTable)
        let expectedTable = try asNoteNumbers(table)

        let intermediate = Work(name: "CrossFormat",
                                content: .keyboardScore([Part(name: "Piano", noteTable: midiTable)], TempoMap(), MeterTable(), KeyTable()),
                                instruments: testInstruments(),
                                defaultInstrumentID: vanillaID)

        let viaMIDI = try roundTrip(intermediate,
                                    exporter: MIDI.Exporter(),
                                    importer: MIDI.Importer(),
                                    fileFormat: .midi)
        let midiPart = try #require(keyboardScoreParts(of: viaMIDI)?.first)

        expectNoteTablesMatch(midiPart.mergedNoteTable, expectedTable)
    }

    @Test
    func displayName_notEmpty() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "dkm"))

        #expect(!fmt.displayName.isEmpty)
    }

    @Test
    func exportFileFormat_knownExtension() {
        #expect(ExportFileFormat.exportFileFormat(for: "abc") != nil)
        #expect(ExportFileFormat.exportFileFormat(for: "dkm") != nil)
        #expect(ExportFileFormat.exportFileFormat(for: "gmn") != nil)
        #expect(ExportFileFormat.exportFileFormat(for: "midi") != nil)
        #expect(ExportFileFormat.exportFileFormat(for: "mid") != nil)
        #expect(ExportFileFormat.exportFileFormat(for: "musicxml") != nil)
        #expect(ExportFileFormat.exportFileFormat(for: "mxl") != nil)
    }

    @Test
    func exportFileFormat_knownMIMEType() {
        #expect(ExportFileFormat.exportFileFormat(for: "audio/midi") != nil)
        #expect(ExportFileFormat.exportFileFormat(for: "audio/x-midi") != nil)
    }

    @Test
    func exportFileFormat_unknownExtension() {
        #expect(ExportFileFormat.exportFileFormat(for: "xyz") == nil)
        #expect(ExportFileFormat.exportFileFormat(for: "") == nil)
    }

    @Test
    func filenameExtensions_notEmpty() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "dkm"))

        #expect(!fmt.filenameExtensions.isEmpty)
    }

    @Test
    func mimeTypes_notEmpty() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "midi"))

        #expect(!fmt.mimeTypes.isEmpty)
    }

    @Test
    func preferredFilenameExtension_notNil() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "midi"))

        #expect(fmt.preferredFilenameExtension != nil)
    }

    @Test
    func preferredFilenameExtensions_notEmpty() {
        #expect(!ExportFileFormat.preferredFilenameExtensions.isEmpty)
    }

    @Test
    func preferredMIMEType_notNil() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "audio/midi"))

        #expect(fmt.preferredMIMEType != nil)
    }

    @Test
    func preferredMIMETypes_notEmpty() {
        #expect(!ExportFileFormat.preferredMIMETypes.isEmpty)
    }

    @Test
    func supportedFilenameExtensions_notEmpty() {
        #expect(!ExportFileFormat.supportedFilenameExtensions.isEmpty)
    }

    @Test
    func supportedMIMETypes_notEmpty() {
        #expect(!ExportFileFormat.supportedMIMETypes.isEmpty)
    }

    @Test
    func supportedOptions_byWhatEachFormatWrites() throws {
        let midi = try #require(ExportFileFormat.exportFileFormat(for: "midi"))
        let dkm = try #require(ExportFileFormat.exportFileFormat(for: "dkm"))
        let gmn = try #require(ExportFileFormat.exportFileFormat(for: "gmn"))

        #expect(midi.supportedOptions == [.fermataMode, .midiTicksPerQuarterNote, .midiTimeCode])
        #expect(dkm.supportedOptions == [.fermataMode])
        #expect(gmn.supportedOptions.isEmpty)

        // Guido readers beam notes themselves, so only these two write the beams Ivor works out.
        for tag in ["abc", "musicxml"] {
            let fmt = try #require(ExportFileFormat.exportFileFormat(for: tag))

            #expect(fmt.supportedOptions == [.beamsEighthsInPairs])
        }
    }

    @Test
    func supportedPitchNotations_notEmpty() {
        #expect(!ExportFileFormat.supportedPitchNotations.isEmpty)
    }

    @Test
    func supportedTimeBases_notEmpty() {
        #expect(!ExportFileFormat.supportedTimeBases.isEmpty)
    }

    // A 4/4 bar of eighths is written in two fours by default, and in four pairs with the option.
    @Test
    func write_beamsEighthsInPairs_joinsAQuarterAtATime() throws {
        let eighths = try exportVoiceNotes("C5 0 2, C5 2 2, C5 4 2, C5 6 2, C5 8 2, C5 10 2, C5 12 2, C5 14 2")
        let work = standardScoreWork(parts: [Part(name: "P", noteTable: eighths)])
        let pairs = ExportOptions(beamsEighthsInPairs: true)
        let abc = try #require(ExportFileFormat.exportFileFormat(for: "abc"))
        let musicXML = try #require(ExportFileFormat.exportFileFormat(for: "musicxml"))
        let beginBeam = "<beam number=\"1\">begin</beam>"

        #expect(try exportedText(abc, work).contains("c/c/c/c/ c/c/c/c/|]"))
        #expect(try exportedText(abc, work, options: pairs).contains("c/c/ c/c/ c/c/ c/c/|]"))
        #expect(try exportedText(musicXML, work).components(separatedBy: beginBeam).count - 1 == 2)
        #expect(try exportedText(musicXML, work, options: pairs).components(separatedBy: beginBeam).count - 1 == 4)
    }

    @Test
    func write_invalidMIDIOptions_throwsWriteFailure() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "midi"))
        let work = Work(name: "Test",
                        content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let error = #expect(throws: ExportFileFormat.Error.self) {
            try fmt.write(works: [work],
                          options: ExportOptions(midi: MIDIExportOptions(ticksPerQuarterNote: 0)))
        }

        #expect(error?.cause?.message == "Invalid SMF tick rate: 0 ticks per quarter note")
    }

    @Test
    func write_noWorks_throwsWriteFailure() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "abc"))

        let error = #expect(throws: ExportFileFormat.Error.self) {
            try fmt.write(works: [])
        }

        #expect(error?.message == "Unable to write works to file")
        #expect(error?.cause?.message == "No works to export")
    }

    @Test
    func write_reportsWarnings() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "abc"))
        let work = try readABC("X:1\nT:Tune\nL:1/4\nK:C\nC {D}z E|\n")
        let result = try fmt.write(works: [work, work])

        #expect(result.warnings == [ExternWarning(kind: .movedFigureAfterNote, count: 1, workIndex: 0),
                                    ExternWarning(kind: .movedFigureAfterNote, count: 1, workIndex: 1)])
    }

    @Test
    func write_validWork() throws {
        let fmt = try #require(ExportFileFormat.exportFileFormat(for: "abc"))
        let work = try readABC("X:1\nT:Tune\nK:C\nCDE|\n")

        let file = try fmt.write(works: [work]).file

        #expect(file.regularFileContents?.isEmpty == false)
    }
}
