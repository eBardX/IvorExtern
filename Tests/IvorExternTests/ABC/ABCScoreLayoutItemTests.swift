// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct ABCScoreLayoutItemTests {
}

// MARK: -

extension ABCScoreLayoutItemTests {
    @Test
    func equality() {
        #expect(ABC.ScoreLayout.Item.voice("A", isFloating: false) == .voice("A", isFloating: false))
    }

    @Test
    func inequality() {
        #expect(ABC.ScoreLayout.Item.voice("A", isFloating: false) != .voice("A", isFloating: true))
        #expect(ABC.ScoreLayout.Item.brace([]) != .bracket([]))
    }

    @Test
    func voiceIDs_nestedGroups_inOrder() {
        let item = ABC.ScoreLayout.Item.bracket([.brace([.voice("RH", isFloating: false),
                                                         .voice("LH", isFloating: false)]),
                                                 .staff(["S", "A"]),
                                                 .voice("B", isFloating: true)])

        #expect(item.voiceIDs == ["RH", "LH", "S", "A", "B"])
    }

    @Test
    func voiceIDs_staff() {
        #expect(ABC.ScoreLayout.Item.staff(["S", "A"]).voiceIDs == ["S", "A"])
    }

    @Test
    func voiceIDs_voice() {
        #expect(ABC.ScoreLayout.Item.voice("T", isFloating: false).voiceIDs == ["T"])
    }
}
