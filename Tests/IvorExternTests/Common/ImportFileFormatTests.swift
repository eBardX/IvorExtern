// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorExtern
import IvorInstrument
import IvorModel
import Testing
import XestiTools

struct ImportFileFormatTests {
}

// MARK: -

extension ImportFileFormatTests {
    @Test
    func canRead_matchingExtension() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))

        #expect(fmt.canRead(from: "abc"))
    }

    @Test
    func canRead_matchingMIMEType() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "audio/midi"))

        #expect(fmt.canRead(from: "audio/midi"))
    }

    @Test
    func canRead_nonMatchingExtension() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))

        #expect(!fmt.canRead(from: "xyz"))
    }

    @Test
    func displayName_notEmpty() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))

        #expect(!fmt.displayName.isEmpty)
    }

    @Test
    func filenameExtensions_notEmpty() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))

        #expect(!fmt.filenameExtensions.isEmpty)
    }

    @Test
    func importFileFormat_knownExtension() {
        #expect(ImportFileFormat.importFileFormat(for: "abc") != nil)
        #expect(ImportFileFormat.importFileFormat(for: "midi") != nil)
        #expect(ImportFileFormat.importFileFormat(for: "gmn") != nil)
        #expect(ImportFileFormat.importFileFormat(for: "musicxml") != nil)
    }

    @Test
    func importFileFormat_knownMIMEType() {
        #expect(ImportFileFormat.importFileFormat(for: "audio/midi") != nil)
        #expect(ImportFileFormat.importFileFormat(for: "text/vnd.abc") != nil)
        #expect(ImportFileFormat.importFileFormat(for: "application/vnd.recordare.musicxml+xml") != nil)
    }

    @Test
    func importFileFormat_unknownExtension() {
        #expect(ImportFileFormat.importFileFormat(for: "xyz") == nil)
        #expect(ImportFileFormat.importFileFormat(for: "") == nil)
    }

    @Test
    func mimeTypes_notEmpty() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "midi"))

        #expect(!fmt.mimeTypes.isEmpty)
    }

    @Test
    func pitchNotations_notEmpty() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))

        #expect(!fmt.pitchNotations.isEmpty)
    }

    @Test
    func preferredFilenameExtension_notNil() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "midi"))

        #expect(fmt.preferredFilenameExtension != nil)
    }

    @Test
    func preferredFilenameExtensions_notEmpty() {
        #expect(!ImportFileFormat.preferredFilenameExtensions.isEmpty)
    }

    @Test
    func preferredMIMEType_notNil() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "audio/midi"))

        #expect(fmt.preferredMIMEType != nil)
    }

    @Test
    func preferredMIMETypes_notEmpty() {
        #expect(!ImportFileFormat.preferredMIMETypes.isEmpty)
    }

    @Test(arguments: [("abc", """
                          X:1
                          T:One
                          K:C
                          %%MIDI program 71
                          CDE|

                          X:2
                          T:Two
                          K:C
                          %%MIDI program 71
                          EDC|
                          """),
                      ("gmn", #"{ [ \instr<"Clarinet"> c d e ] }"#),
                      ("musicxml", clarinetMusicXML())])
    func read_ambiguousInstrument_asksOnce_andTakesTheAnswer(tag: String,
                                                             text: String) throws {
        let format = try #require(ImportFileFormat.importFileFormat(for: tag))
        let library = try clarinetLibrary()
        let file = FileWrapper(regularFileWithContents: Data(text.utf8))
        let asked = try format.read(from: file, options: ImportOptions(libraryInstruments: library))
        let ambiguous = try #require(asked.ambiguousInstruments.first)

        #expect(asked.ambiguousInstruments.count == 1)
        #expect(ambiguous.candidates == library)
        #expect(asked.works.allSatisfy { !libraryIDs(in: $0).contains(library[0].libraryID) })

        let answered = try format.read(from: file,
                                       options: ImportOptions(libraryInstruments: library,
                                                              instrumentChoices: [ambiguous.lookup: library[0].libraryID]))

        #expect(!answered.works.isEmpty)
        #expect(answered.works.allSatisfy { libraryIDs(in: $0).contains(library[0].libraryID) })
    }

    @Test
    func read_ambiguousInstrument_statedTransposition_doesNotAsk() throws {
        let format = try #require(ImportFileFormat.importFileFormat(for: "musicxml"))
        let library = try clarinetLibrary()
        let text = clarinetMusicXML(transpose: "<transpose><diatonic>-2</diatonic><chromatic>-3</chromatic></transpose>")
        let result = try format.read(from: FileWrapper(regularFileWithContents: Data(text.utf8)),
                                     options: ImportOptions(libraryInstruments: library))

        #expect(result.ambiguousInstruments.isEmpty)
        #expect(try libraryIDs(in: #require(result.works.first)) == [library[0].libraryID])
    }

    @Test
    func read_channels_addARealizationNamedAfterTheFile() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))
        let file = FileWrapper(regularFileWithContents: Data("""
            X:1
            T:Duet
            L:1/4
            V:1
            V:2
            K:C
            V:1
            %%MIDI program 3 73
            c d e f|
            V:2
            C, D, E, F,|
            """.utf8))

        file.preferredFilename = "Duet.abc"

        let work = try #require(fmt.read(from: file).works.first)
        let realization = try #require(work.realizations.last)
        let partIDs = work.partIDs
        let firstPart = try #require(standardScoreParts(of: work)?.first)
        let flute = try #require(work.instrumentIDs(playedBy: firstPart).first)

        #expect(work.realizations.map(\.name) == [Work.defaultRealizationName, "Duet"])
        #expect(realization[partIDs[0]][instrumentID: flute]?.channel == 3)
        #expect(realization[partIDs[0]][instrumentID: flute]?.patch.kind == .generalMIDI1(program: 74))
        #expect(realization[partIDs[1]].isEmpty)
    }

    @Test
    func read_emptyStaff_isKept_unlessDropEmptyStavesAndVoices() throws {
        let musicXML = Fixtures.musicXMLScore(scoreParts: "<score-part id=\"P1\"><part-name>Piano</part-name></score-part>",
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions><staves>2</staves></attributes>\
            <note><pitch><step>E</step><octave>5</octave></pitch><duration>4</duration><voice>1</voice><type>whole</type><staff>1</staff></note>\
            <backup><duration>4</duration></backup>\
            <note><rest/><duration>4</duration><voice>5</voice><type>whole</type><staff>2</staff></note></measure></part>
            """)
        let format = try #require(ImportFileFormat.importFileFormat(for: "musicxml"))
        let file = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let keptWork = try #require(format.read(from: file).works.first)
        let droppedWork = try #require(format.read(from: file, options: ImportOptions(dropEmptyStavesAndVoices: true)).works.first)
        let kept = try #require(standardScoreParts(of: keptWork))
        let dropped = try #require(standardScoreParts(of: droppedWork))

        #expect(kept.first?.strands.count == 2)
        #expect(kept.first?.strands[1].noteTable.isEmpty == true)
        #expect(dropped.first?.strands.count == 1)
    }

    @Test
    func read_invalidFile_throwsReadFailure() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "midi"))
        let file = FileWrapper(regularFileWithContents: Data("not a MIDI file".utf8))

        let error = #expect(throws: ImportFileFormat.Error.self) {
            try fmt.read(from: file)
        }

        #expect(error?.message == "Unable to read works from file")
        #expect(error?.cause != nil)
    }

    @Test
    func read_noChannels_addNoRealization() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))
        let file = FileWrapper(regularFileWithContents: Data("X:1\nT:Tune\nK:C\n%%MIDI program 73\nCDE|\n".utf8))
        let work = try #require(fmt.read(from: file).works.first)

        #expect(work.realizations.count == 1)
    }

    @Test(arguments: ["abc", "dkm", "gmn", "midi", "musicxml"])
    func read_partNamedForSeveralPlayers_isASection(tag: String) throws {
        let exportFormat = try #require(ExportFileFormat.exportFileFormat(for: tag))
        let importFormat = try #require(ImportFileFormat.importFileFormat(for: tag))
        let file = try exportFormat.write(works: [namedPartsWork(["Violins", "Oboe"], for: tag)]).file
        let work = try #require(importFormat.read(from: file).works.first)

        #expect(playersByName(work) == ["Oboe": .one, "Violins": .section])
    }

    @Test
    func read_pedalSimplification_simplifiesEveryTable() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "midi"))
        let file = try FileWrapper(regularFileWithContents: Fixtures.pedalMIDI())
        let asReadWork = try #require(fmt.read(from: file).works.first)
        let snappedWork = try #require(fmt.read(from: file,
                                                options: ImportOptions(pedalSimplification: .snap)).works.first)
        let asRead = try #require(keyboardScoreParts(of: asReadWork)?.first)
        let snapped = try #require(keyboardScoreParts(of: snappedWork)?.first)
        let asReadSustain = try #require(asRead.pedals[.sustain])
        let snappedSustain = try #require(snapped.pedals[.sustain])

        #expect(snappedSustain.count < asReadSustain.count)
        #expect(snappedSustain.allSatisfy { $0.level == .down || $0.level == .up })
        #expect(Set(snapped.pedals.keys) == Set(asRead.pedals.keys))
    }

    @Test
    func read_validFile() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))
        let file = FileWrapper(regularFileWithContents: Data("X:1\nT:Tune\nK:C\nCDE|\n".utf8))

        let works = try fmt.read(from: file).works

        #expect(works.count == 1)
        #expect(works.first?.name == "Tune")
    }

    @Test
    func supportedFilenameExtensions_notEmpty() {
        #expect(!ImportFileFormat.supportedFilenameExtensions.isEmpty)
    }

    @Test
    func supportedMIMETypes_notEmpty() {
        #expect(!ImportFileFormat.supportedMIMETypes.isEmpty)
    }

    @Test
    func supportedOptions_abcAndGuido_joinBracedPartsByDefault() throws {
        for tag in ["abc", "gmn"] {
            let fmt = try #require(ImportFileFormat.importFileFormat(for: tag))

            #expect(fmt.supportedOptions.isSuperset(of: [.dropEmptyStavesAndVoices, .joinBracedParts, .pedalSimplification, .strandsFromVoices]))
            #expect(fmt.defaultValue(for: .joinBracedParts) == true)
            #expect(fmt.defaultValue(for: .strandsFromVoices) == false)
        }
    }

    @Test
    func supportedOptions_midi_joinTracksSharingChannelByDefault() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "midi"))

        #expect(fmt.supportedOptions == [.dropEmptyStavesAndVoices, .joinTracksSharingChannel, .pedalSimplification])
        #expect(fmt.defaultValue(for: .joinTracksSharingChannel) == true)
        #expect(fmt.defaultValue(for: .joinBracedParts) == nil)
    }

    @Test
    func supportedOptions_musicXML_strandOptions_defaultOff() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "musicxml"))

        #expect(fmt.supportedOptions == [.dropEmptyStavesAndVoices, .joinBracedParts, .pedalSimplification, .playsRepeats, .strandsFromVoices])
        #expect(fmt.defaultValue(for: .strandsFromVoices) == false)
        #expect(fmt.defaultValue(for: .joinBracedParts) == false)
        #expect(fmt.defaultValue(for: .dropEmptyStavesAndVoices) == false)
        #expect(fmt.defaultValue(for: .joinTracksSharingChannel) == nil)
        #expect(fmt.defaultValue(for: .pedalSimplification) == nil)
    }

    @Test
    func supportedOptions_pedalSimplification() throws {
        for tag in ["abc", "gmn", "midi", "musicxml"] {
            let fmt = try #require(ImportFileFormat.importFileFormat(for: tag))

            #expect(fmt.supportedOptions.contains(.pedalSimplification))
        }
    }

    @Test(arguments: [("abc", true), ("gmn", true), ("midi", nil), ("musicxml", true)] as [(String, Bool?)])
    func supportedOptions_playsRepeats(tag: String,
                                       defaultValue: Bool?) throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: tag))

        #expect(fmt.supportedOptions.contains(.playsRepeats) == (defaultValue != nil))
        #expect(fmt.defaultValue(for: .playsRepeats) == defaultValue)
    }

    @Test
    func supportedPitchNotations_notEmpty() {
        #expect(!ImportFileFormat.supportedPitchNotations.isEmpty)
    }

    @Test
    func supportedTimeBases_notEmpty() {
        #expect(!ImportFileFormat.supportedTimeBases.isEmpty)
    }

    @Test
    func timeBases_notEmpty() throws {
        let fmt = try #require(ImportFileFormat.importFileFormat(for: "abc"))

        #expect(!fmt.timeBases.isEmpty)
    }
}
