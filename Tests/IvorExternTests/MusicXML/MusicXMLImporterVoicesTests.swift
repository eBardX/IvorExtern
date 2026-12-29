// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct MusicXMLImporterVoicesTests {
}

// MARK: -

extension MusicXMLImporterVoicesTests {
    @Test
    func read_genericVoice_keepsTheFileLabelsAndProgram() throws {
        let work = try readMusicXMLVoices([("voice.vocals", "", ["C5", "G5"])], program: 53)
        let instrument = try #require(openingInstruments(of: work).first)

        #expect(instrument.name == "Voice")
        #expect(instrument.origin?.catalogID == "soprano")
        #expect(instrument.profile.defaultProgram?.program == 53)
        #expect(instrument.profile.soundID == InstrumentCatalog.Entry.soprano.profile.soundID)
        #expect(work.instruments.count == 2)
    }

    @Test
    func read_noVoiceFits_staysGeneric() throws {
        let work = try readMusicXMLVoices([("voice.vocals", "", ["C8", "D8", "C5"])])
        let instrument = try #require(openingInstruments(of: work).first)

        #expect(instrument.origin == nil)
        #expect(instrument.profile.soundID?.stringValue == "voice.vocals")
    }

    @Test
    func read_sharedDefinition_splitsByPart() throws {
        let work = try readMusicXMLVoices([("voice.vocals", "", ["C5", "G5"]),
                                           ("voice.vocals", "", ["E2", "C3"]),
                                           ("voice.vocals", "", ["D5", "A5"])])
        let parts = try #require(standardScoreParts(of: work))

        #expect(try openingInstruments(of: work).map { $0.origin?.catalogID?.stringValue } == ["soprano", "bass", "soprano"])
        #expect(parts[0].instrumentTable.instrumentIDs == parts[2].instrumentTable.instrumentIDs)
        #expect(work.instruments.count == 3)
    }

    @Test(arguments: [("voice.tenor", "tenor"),
                      ("voice.synth", nil)])
    func read_specificSound_isLeftAlone(soundID: String,
                                        expected: String?) throws {
        let work = try readMusicXMLVoices([(soundID, "", ["C5", "G5"])])

        #expect(try openingInstruments(of: work).map { $0.origin?.catalogID?.stringValue } == [expected])
    }

    @Test(arguments: ["musicxml", "abc"], [("voice.vocals", "tenor"), ("voice.synth", nil)])
    func roundTrip_octaveClef_keepsThePitch(tag: String,
                                            voice: (soundID: String, catalogID: String?)) throws {
        let clef = "<clef><sign>G</sign><line>2</line><clef-octave-change>-1</clef-octave-change></clef>"
        let work = try readMusicXMLVoices([(voice.soundID, clef, ["C4", "G4"])])
        let exportFormat = try #require(ExportFileFormat.exportFileFormat(for: tag))
        let importFormat = try #require(ImportFileFormat.importFileFormat(for: tag))
        let file = try exportFormat.write(works: [work]).file
        let data = try #require(file.regularFileContents)
        let text = try #require(String(data: data, encoding: .utf8))
        let back = try #require(importFormat.read(from: file).works.first)
        let part = try #require(standardScoreParts(of: back)?.first)

        #expect(try openingInstruments(of: work).first?.origin?.catalogID?.stringValue == voice.catalogID)
        #expect(!text.contains("transpose"))
        #expect(part.mergedNoteTable.map(\.startPitch) == [.c4, .g4])
    }

    @Test
    func voiceEntry_countsEveryLetter() throws {
        let entry = try MusicXML.Importer.voiceEntry(for: ["A3", "B4", "A5"].map { try Pitch(stringValue: $0) },
                                                     readsOctaveDown: false)

        #expect(entry?.catalogID.stringValue == "mezzo-soprano")
    }

    @Test(arguments: [(["C4", "C5", "C6"], false, "soprano"),
                      (["A3", "A4", "A5"], false, "mezzo-soprano"),
                      (["F3", "F4", "F5"], false, "alto"),
                      (["C3", "C4", "C5"], false, "tenor"),
                      (["A2", "G3", "G4"], false, "baritone"),
                      (["E2", "E3", "E4"], false, "bass"),
                      (["C4", "G4", "C5"], true, "tenor"),
                      (["C8", "C8", "C5"], false, nil),
                      (["C8", "C5"], false, nil),
                      ([], false, nil)] as [([String], Bool, String?)])
    func voiceEntry_isTheVoiceTheNotesFit(pitches: [String],
                                          readsOctaveDown: Bool,
                                          expected: String?) throws {
        let entry = try MusicXML.Importer.voiceEntry(for: pitches.map { try Pitch(stringValue: $0) },
                                                     readsOctaveDown: readsOctaveDown)

        #expect(entry?.catalogID.stringValue == expected)
    }
}
