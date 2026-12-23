// © 2026 John Gary Pusey (see LICENSE.md)

import IvorABC
@testable import IvorExtern
import IvorTiming
import IvorTuning
import Testing

struct ABCExporterWrittenPieceTests {
}

// MARK: -

extension ABCExporterWrittenPieceTests {
    @Test
    func duration_twoNoteTremolo_isEachHalf() throws {
        let pieces = try exportBarPieces("4/4", "1/2 1/2", ornament: measuredTremolo(.e4))
        let writtenPieces = ABC.Exporter.writtenPieces(pieces, directiveTimes: []) { _ in }

        #expect(writtenPieces.map(\.duration) == [dur(1, 4), dur(1, 4)])
        #expect(writtenPieces.map(\.slice.end) == [scoreTime(1, 2), scoreTime(1)])
    }

    @Test
    func tuplet_isOnItsFirstPieceAlone() throws {
        let pieces = try exportBarPieces("4/4", "1/12 1/12 1/12 3/4")
        let writtenPieces = ABC.Exporter.writtenPieces(pieces, directiveTimes: []) { _ in }

        #expect(writtenPieces.map { $0.tuplet?.noteCount } == [3, nil, nil, nil])
        #expect(writtenPieces.map { $0.length.map { "\($0.numerator)/\($0.denominator)" } } == ["1/2", "1/2", "1/2", "3/1"])
    }
}
