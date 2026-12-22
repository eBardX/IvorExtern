// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing

struct GuidoExporterTieWriterTests {
}

// MARK: -

extension GuidoExporterTieWriterTests {
    // Each is written with these ties, in order, and reads back as the same notes.
    @Test(arguments: [("c4-|c4 z4|", ["Begin:1", "End:1"]),
                      ("c4-|c4-|c4 z4|", ["Begin:1", "Begin:2", "End:1", "End:2"]),
                      ("[ce]4-|[ce]4 z4|", ["Begin:1", "End:1"]),
                      ("[c-e]4|[cg]4 z4|", ["Begin:1", "End:1"]),
                      ("c4-|[c-g]4|c4 z4|", ["Begin:1", "Begin:2", "End:1", "End:2"]),
                      ("c4|c4 z4|", [])])
    func write_ties_areBetweenTwoTags(notes: String,
                                      expected: [String]) throws {
        let abc = "X:1\nT:T\nM:4/4\nL:1/4\nK:C\n" + notes + "]\n"
        let gmn = try writeGuido(readABC(abc))

        #expect(gmn.matches(of: /\\tie(Begin:\d|End:\d)/).map { String($0.output.1) }.sorted() == expected.sorted())
        #expect(try guidoNotes(gmn).map(\.duration) == onlyABCPart(abc).mergedNoteTable.map(\.duration))
    }
}
