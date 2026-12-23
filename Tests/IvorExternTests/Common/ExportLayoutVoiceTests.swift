// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct ExportLayoutVoiceTests {
}

// MARK: -

extension ExportLayoutVoiceTests {
    @Test
    func init_storesValues() {
        let voice = ExportLayout.Voice(hidesRests: false,
                                       isFirstOfStrand: true,
                                       noteTable: quarterNotes([.c4, .d4]),
                                       number: 3,
                                       staff: 2,
                                       strandIndex: 1)

        #expect(!voice.hidesRests)
        #expect(voice.isFirstOfStrand)
        #expect(voice.noteTable.map(\.startPitch) == [.c4, .d4])
        #expect(voice.number == 3)
        #expect(voice.staff == 2)
        #expect(voice.strandIndex == 1)
    }

    @Test
    func markTable_leavesOutMarksInHiddenRests() throws {
        var part = try Part(name: "P", noteTable: exportVoiceNotes("C5 0 32, C4 0 8"))

        for time in [scoreTime(0), scoreTime(1)] {
            part.markTable.insert(time: time, mark: .fermata(Fermata(), span: PositiveDuration(dur(1, 4)).require()))
        }

        let voices = ExportLayout(part: part, in: testWork()).voices

        #expect(voices.map { $0.markTable(of: part).map(\.time) } == [[scoreTime(0), scoreTime(1)], [scoreTime(0)]])
    }
}
