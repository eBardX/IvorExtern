// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing

struct GuidoExporterStemsTests {
}

// MARK: -

extension GuidoExporterStemsTests {
    @Test
    func write_oneVoice_leavesStemsAlone() throws {
        #expect(try !writeGuido(readABC("X:1\nT:T\nM:4/4\nL:1/4\nK:C\nc4|[CE]4|]\n")).contains("stems"))
    }

    // The second bar has two voices, and the first and third have one.
    @Test
    func write_sharedStaff_pointsStemsApart() throws {
        let abc = "X:1\nT:T\nM:4/4\nL:1/4\nK:C\nc4|[C-E]2[CG]2|c4|]\n"
        let gmn = try writeGuido(readABC(abc))

        #expect(gmn.matches(of: /\\stems(\w+)/).map { String($0.output.1) } == ["Up", "Auto", "Down"])
        #expect(try guidoNotes(gmn).map(\.duration) == onlyABCPart(abc).mergedNoteTable.map(\.duration))
    }

    // The directions come in the middle of ties, which must outlast them.
    @Test
    func write_tieIntoSharedBar_survivesTheStemDirection() throws {
        let abc = "X:1\nT:T\nM:4/4\nL:1/4\nK:C\ne4-|[C-e]2[Cf]2|c4|]\n"
        let gmn = try writeGuido(readABC(abc))

        #expect(gmn.contains("\\stemsUp"))
        #expect(try guidoNotes(gmn).map(\.duration) == onlyABCPart(abc).mergedNoteTable.map(\.duration))
    }
}
