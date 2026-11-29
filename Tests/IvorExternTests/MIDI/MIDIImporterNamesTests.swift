// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMIDI
import Testing

struct MIDIImporterNamesTests {
}

// MARK: -

extension MIDIImporterNamesTests {
    @Test
    func groupNames_commonWords_nameThePart() {
        let names = MIDI.Importer.groupNames(["Piano RH", "Piano LH"])

        #expect(names.part == "Piano")
        #expect(names.strands == ["RH", "LH"])
    }

    @Test
    func groupNames_commonWordsWithTrailingPunctuation_dropIt() {
        let names = MIDI.Importer.groupNames(["Piano: RH", "Piano: LH"])

        #expect(names.part == "Piano")
        #expect(names.strands == ["RH", "LH"])
    }

    @Test
    func groupNames_empty() {
        let names = MIDI.Importer.groupNames([])

        #expect(names.part.isEmpty)
        #expect(names.strands.isEmpty)
    }

    @Test
    func groupNames_identicalNames_leaveTheStrandsUnnamed() {
        let names = MIDI.Importer.groupNames(["Drums", "Drums"])

        #expect(names.part == "Drums")
        #expect(names.strands == ["", ""])
    }

    @Test
    func groupNames_noCommonWords_partTakesTheFirstName() {
        let names = MIDI.Importer.groupNames(["Flute", "Oboe"])

        #expect(names.part == "Flute")
        #expect(names.strands == ["Flute", "Oboe"])
    }

    @Test
    func makeVoiceName_emptyTrackName_isUnnamed() {
        #expect(MIDI.Importer.makeVoiceName(trackName: "",
                                            channel: MIDIChannel(clamping: 1),
                                            isMultiChannel: true).isEmpty)
    }

    @Test
    func makeVoiceName_multiChannelTrack_addsTheChannel() {
        #expect(MIDI.Importer.makeVoiceName(trackName: "Strings",
                                            channel: MIDIChannel(clamping: 2),
                                            isMultiChannel: true) == "Strings, Channel 2")
    }

    @Test
    func makeVoiceName_nilTrackName_isUnnamed() {
        #expect(MIDI.Importer.makeVoiceName(trackName: nil,
                                            channel: MIDIChannel(clamping: 1),
                                            isMultiChannel: false).isEmpty)
    }

    @Test
    func makeVoiceName_singleChannelTrack_usesTheTrackName() {
        #expect(MIDI.Importer.makeVoiceName(trackName: "Strings",
                                            channel: MIDIChannel(clamping: 2),
                                            isMultiChannel: false) == "Strings")
    }
}
