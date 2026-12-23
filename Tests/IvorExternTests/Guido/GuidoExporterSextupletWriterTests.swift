// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import IvorTiming
import Testing

struct GuidoExporterSextupletWriterTests {
}

// MARK: -

extension GuidoExporterSextupletWriterTests {
    @Test
    func begin_rampEdgeInside_leavesTheTagsAlone() throws {
        let pieces = try exportBarPieces("2/4", "1/24 1/24 1/24 1/24 1/24 1/24 1/4")
        var writer = Guido.Exporter.SextupletWriter(rampEdges: [scoreTime(1, 8)])
        var symbols = [GMNSymbol.tag(.intensity(makeGuidoIntensity("p")))]

        writer.begin(at: 0, of: pieces, after: &symbols)

        let chunk = writer.chunk(of: pieces[0], symbols)

        #expect(symbols.count == 1)
        #expect(chunk?.symbols == symbols)
    }

    @Test
    func chunk_noSextuplet_isThePieceItself() throws {
        let pieces = try exportBarPieces("2/4", "1/12 1/12 1/12 1/4")
        var writer = Guido.Exporter.SextupletWriter(rampEdges: [])
        var symbols = [GMNSymbol.tag(.intensity(makeGuidoIntensity("p")))]

        writer.begin(at: 0, of: pieces, after: &symbols)

        let chunk = writer.chunk(of: pieces[0], symbols)

        #expect(chunk?.start == .zero)
        #expect(chunk?.symbols == symbols)
    }

    // The tags before it stay outside, and the ramp edges at its ends don't matter.
    @Test
    func chunk_sextuplet_isOneTagAfterItsLastPiece() throws {
        let pieces = try exportBarPieces("2/4", "1/24 1/24 1/24 1/24 1/24 1/24 1/4")
        let before = GMNSymbol.tag(.intensity(makeGuidoIntensity("p")))
        let rest = try #require(Guido.Exporter.makeRestSymbols(duration: dur(1, 24), isHidden: false).first)
        var writer = Guido.Exporter.SextupletWriter(rampEdges: [.zero, scoreTime(1, 4)])
        var symbols = [before]

        writer.begin(at: 0, of: pieces, after: &symbols)

        #expect(symbols.isEmpty)

        let chunks = pieces.map { writer.chunk(of: $0, [rest]) }

        #expect(chunks.map { $0?.start } == [nil, nil, nil, nil, nil, .zero, scoreTime(1, 4)])
        #expect(chunks[5]?.symbols == [before, .tag(.tuplet(makeGuidoSextuplet(Array(repeating: rest, count: 6))))])
        #expect(chunks[6]?.symbols == [rest])
    }

    // The tag holds the notes only, and is left out where a hairpin starts or ends inside it.
    @Test(arguments: [("(6:4:6c/d/e/f/g/a/ g2|", 1),
                      ("(3cde g2|", 0),
                      ("!<(!(6:4:6c/d/e/f/g/a/ !<)!g2|", 1),
                      ("(6:4:6c/d/!<(!e/f/g/a/ !<)!g2|", 0)])
    func write_sextuplet_isATuplet(notes: String,
                                   expected: Int) throws {
        let gmn = try writeGuido(readABC("X:1\nT:T\nM:2/4\nL:1/8\nK:C\n" + notes + "]\n"))
        let again = try guidoNotes(gmn)

        #expect(gmn.components(separatedBy: "\\tuplet").count - 1 == expected)
        #expect(again.count == (notes.contains("(6") ? 7 : 4))
    }
}
