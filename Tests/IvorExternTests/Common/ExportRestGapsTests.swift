// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import Testing

struct ExportRestGapsTests {
}

// MARK: -

extension ExportRestGapsTests {
    @Test
    func hidesRest_whereTheFirstVoiceSounds() throws {
        let gaps = try ExportRestGaps(noteTable: exportVoiceNotes("C4 4 4, C4 16 4"),
                                      firstNoteTable: exportVoiceNotes("C5 0 8, C5 20 4"))

        // Before its first note, the first voice sounds; between its notes, neither does; and after
        // its last, the first voice comes back in.
        #expect(gaps.hidesRest(at: .zero))
        #expect(!gaps.hidesRest(at: beat(3, 8)))
        #expect(!gaps.hidesRest(at: beat(1, 2)))
        #expect(!gaps.hidesRest(at: beat(3, 4)))
        #expect(gaps.hidesRest(at: beat(5, 4)))
        #expect(gaps.hidesRest(at: beat(5, 2)))
    }

    @Test
    func init_hidesNothing() {
        #expect(!ExportRestGaps().hidesRest(at: .zero))
    }
}
