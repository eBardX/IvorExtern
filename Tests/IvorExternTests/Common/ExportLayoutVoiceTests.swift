// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct ExportLayoutVoiceTests {
}

// MARK: -

extension ExportLayoutVoiceTests {
    @Test
    func init_storesValues() {
        let voice = ExportLayout.Voice(isFirstOfStrand: true,
                                       noteTable: quarterNotes([.c4, .d4]),
                                       number: 3,
                                       staff: 2,
                                       strandIndex: 1)

        #expect(voice.isFirstOfStrand)
        #expect(voice.noteTable.map(\.startPitch) == [.c4, .d4])
        #expect(voice.number == 3)
        #expect(voice.staff == 2)
        #expect(voice.strandIndex == 1)
    }
}
