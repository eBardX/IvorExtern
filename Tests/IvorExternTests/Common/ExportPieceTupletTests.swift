// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct ExportPieceTupletTests {
}

// MARK: -

extension ExportPieceTupletTests {
    @Test
    func equality() {
        let tuplet = ExportPiece.Tuplet(count: 3, index: 0, normalNumber: 2, number: 3)

        #expect(tuplet == ExportPiece.Tuplet(count: 3, index: 0, normalNumber: 2, number: 3))
        #expect(tuplet != ExportPiece.Tuplet(count: 3, index: 1, normalNumber: 2, number: 3))
    }

    @Test
    func isFirst_isLast_threePieces() {
        let tuplets = (0..<3).map { ExportPiece.Tuplet(count: 3, index: $0, normalNumber: 2, number: 3) }

        #expect(tuplets.map(\.isFirst) == [true, false, false])
        #expect(tuplets.map(\.isLast) == [false, false, true])
    }

    // Its count is of pieces, not of the tuplet's number: a triplet of a quarter and an eighth has two.
    @Test
    func isLast_fewerPiecesThanItsNumber() throws {
        let tuplets = try exportBarPieces("4/4", "1/6 1/12 3/4").compactMap(\.tuplet)

        #expect(tuplets == [ExportPiece.Tuplet(count: 2, index: 0, normalNumber: 2, number: 3),
                            ExportPiece.Tuplet(count: 2, index: 1, normalNumber: 2, number: 3)])
        #expect(tuplets.last?.isLast == true)
    }
}
