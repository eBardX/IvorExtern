// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct GuidoExporterSlursTests {
}

// MARK: -

extension GuidoExporterSlursTests {
    // A number used again while the slur is open is given another ident.
    @Test(arguments: [(#"[ \slurBegin:3 c/4 d \slurEnd:3 e ]"#, ["Begin:3", "End:3"]),
                      (#"[ \slurBegin:1 c/4 \slurBegin:2 d \slurEnd:1 e \slurEnd:2 ]"#, ["Begin:1", "Begin:2", "End:1", "End:2"]),
                      (#"[ \slurBegin:1 c/4 d \slurEnd:1 e ]"#, ["Begin:1", "End:1"]),
                      (#"[ \slur( c/4 d ) e ]"#, ["Begin:1", "End:1"])])
    func write_numberedSlurs_keepTheirNumbers(gmn: String,
                                              expected: [String]) throws {
        let text = try writeGuido(readGuido(gmn))

        #expect(text.matches(of: /\\slur(Begin:\d|End:\d)/).map { String($0.output.1) } == expected)
    }

    // ABC's slurs have no numbers. A note may end one and start the next, and a long one is tied.
    @Test(arguments: [("(cd) ef|", ["Begin:1", "End:1"]),
                      ("(c(de)f)|", ["Begin:1", "Begin:2", "End:2", "End:1"]),
                      ("(cd) (ef)|", ["Begin:1", "End:1", "Begin:1", "End:1"]),
                      ("(cd2)z|", ["Begin:1", "End:1"]),
                      ("(cd ef|", [])])
    func write_unnumberedSlurs_getIdents(notes: String,
                                         expected: [String]) throws {
        let gmn = try writeGuido(readABC("X:1\nT:T\nM:4/4\nL:1/4\nK:C\n" + notes + "]\n"))

        #expect(gmn.matches(of: /\\slur(Begin:\d|End:\d)/).map { String($0.output.1) } == expected)
    }
}
