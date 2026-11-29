// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct MusicXMLImporterStrandLayoutTests {
}

// MARK: -

extension MusicXMLImporterStrandLayoutTests {
    @Test
    func init_singleVoice_hasNoVoiceNumbers() {
        let layout = MusicXML.Importer.StrandLayout(staff: 1,
                                                    voiceNumbers: [:],
                                                    voices: [MusicXML.Voice(id: nil, noteTable: quarterNotes([.c4]))])

        #expect(layout.voiceNumbers.isEmpty)
        #expect(layout.voices.count == 1)
    }

    @Test
    func init_storesValues() {
        let layout = MusicXML.Importer.StrandLayout(staff: 2,
                                                    voiceNumbers: ["5": 1, "6": 2],
                                                    voices: [MusicXML.Voice(id: "5", noteTable: quarterNotes([.c3])),
                                                             MusicXML.Voice(id: "6", noteTable: quarterNotes([.e3]))])

        #expect(layout.staff == 2)
        #expect(layout.voiceNumbers == ["5": 1, "6": 2])
        #expect(layout.voices.map(\.id) == ["5", "6"])
    }
}
