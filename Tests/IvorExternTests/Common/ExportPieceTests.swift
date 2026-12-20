// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import Testing
import XestiNumbers

struct ExportPieceTests {
}

// MARK: -

extension ExportPieceTests {
    @Test
    func beams_areEmptyUnlessItIsJoined() throws {
        let pieces = try exportBarPieces("2/4", "1/8 1/8 1/4")

        #expect(pieces.map(\.beams) == [[.begin], [.end], []])
        #expect(exportPiece(pieces[0].slice).beams.isEmpty)
    }

    @Test
    func isBarRest_hasNoNoteValue() throws {
        let pieces = try exportBarPieces("4/4", "r1")

        #expect(pieces.map(\.isBarRest) == [true])
        #expect(pieces.map(\.noteValue) == [nil])
    }

    @Test
    func noteValue_isItsSlicesLength() throws {
        let pieces = try exportBarPieces("4/4", "5/8 3/8")

        #expect(pieces.map { $0.noteValue?.duration } == pieces.map { $0.slice.end.numberValue - $0.slice.start.numberValue })
        #expect(pieces.allSatisfy { !$0.isBarRest && $0.tuplet == nil })
    }
}
