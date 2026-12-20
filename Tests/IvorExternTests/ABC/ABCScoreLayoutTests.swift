// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct ABCScoreLayoutTests {
}

// MARK: -

extension ABCScoreLayoutTests {
    @Test
    func init_barLinesOnly_isNil() {
        #expect(ABC.ScoreLayout("| |") == nil)
    }

    @Test
    func init_empty_isNil() {
        #expect(ABC.ScoreLayout("") == nil)
    }

    @Test
    func init_parsesBracesBracketsParenthesesAndFloatingVoices() throws {
        let layout = try #require(ABC.ScoreLayout("[{RH | LH} (S A)] *B"))

        #expect(layout.items == [.bracket([.brace([.voice("RH", isFloating: false),
                                                   .voice("LH", isFloating: false)]),
                                           .staff(["S", "A"])]),
                                 .voice("B", isFloating: true)])
    }

    @Test
    func init_spacingIsOptional() throws {
        let layout = try #require(ABC.ScoreLayout("{RH|LH}(S A)"))

        #expect(layout.items == [.brace([.voice("RH", isFloating: false), .voice("LH", isFloating: false)]),
                                 .staff(["S", "A"])])
    }

    @Test
    func parts_braceInsideBracket_doesNotJoin() throws {
        let layout = try #require(ABC.ScoreLayout("[{A | B} | C]"))

        #expect(layout.parts(joinsBraces: true) == [[["A"]], [["B"]], [["C"]]])
    }

    @Test
    func parts_emptyBrace_makesNoPart() throws {
        let layout = try #require(ABC.ScoreLayout("{} A"))

        #expect(layout.parts(joinsBraces: true) == [[["A"]]])
    }

    @Test
    func parts_floatingVoice_joinsTheStaffBefore() throws {
        let layout = try #require(ABC.ScoreLayout("A *B C"))

        #expect(layout.parts(joinsBraces: true) == [[["A", "B"]], [["C"]]])
    }

    @Test
    func parts_floatingVoiceInABrace_joinsTheStaffBefore() throws {
        let layout = try #require(ABC.ScoreLayout("{A *B | C}"))

        #expect(layout.parts(joinsBraces: true) == [[["A", "B"], ["C"]]])
    }

    @Test
    func parts_groupsInsideABrace_areItsStaves() throws {
        let layout = try #require(ABC.ScoreLayout("{[A | B] {C} (D E)}"))

        #expect(layout.parts(joinsBraces: true) == [[["A"], ["B"], ["C"], ["D", "E"]]])
    }

    @Test
    func parts_parentheses_shareAStaff() throws {
        let layout = try #require(ABC.ScoreLayout("(S A) T"))

        #expect(layout.parts(joinsBraces: true) == [[["S", "A"]], [["T"]]])
    }

    @Test
    func parts_topLevelBrace_isOnePart() throws {
        let layout = try #require(ABC.ScoreLayout("{RH | LH} V"))

        #expect(layout.parts(joinsBraces: true) == [[["RH"], ["LH"]], [["V"]]])
    }

    @Test
    func parts_topLevelBrace_joinsBracesOff_isAPartPerVoice() throws {
        let layout = try #require(ABC.ScoreLayout("{RH | LH} V"))

        #expect(layout.parts(joinsBraces: false) == [[["RH"]], [["LH"]], [["V"]]])
    }
}
