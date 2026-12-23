// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

struct DynamicMapBuilderWordsTests {
}

// MARK: -

extension DynamicMapBuilderWordsTests {
    @Test
    func import_accentInTheMiddle_isOnTheWay() throws {
        let map = try musicXMLImportedPart(dynamicQuarters(["p cresc.", "", "sf", "", "f"])).dynamicMap

        #expect(map.count == 3)
        #expect(map[scoreTime(2, 4)] > .p)
        #expect(map[scoreTime(2, 4)] < .f)
        #expect(map[scoreTime(3, 4)] > map[scoreTime(2, 4)])
    }

    // In MusicXML, each a bar of four quarters of four divisions; levels by quarter.
    @Test(arguments: [("p cresc.", "", "f", "", [(0, Dynamic.p), (2, .f)]),
                      ("p cresc.", "", "p", "", [(0, .p), (2, .mf), (2, .p)]),
                      ("f dim.", "", "", "p", [(0, .f), (3, .p)])])
    func import_words_runToTheNextLevel(first: String,
                                        second: String,
                                        third: String,
                                        fourth: String,
                                        expected: [(Int, Dynamic)]) throws {
        let part = try musicXMLImportedPart(dynamicQuarters([first, second, third, fourth]))

        #expect(part.dynamicMap.map(\.time) == expected.map { scoreTime($0.0, 4) })
        #expect(part.dynamicMap.map(\.dynamic) == expected.map(\.1))
    }

    @Test
    func resolvingWords_atOnceOnTwoStaves_keepsBoth() {
        let events = [wordsEvent("cresc.", .crescendo, 0, staff: 1),
                      wordsEvent("cresc.", .crescendo, 0, staff: 2)]

        #expect(DynamicMapBuilder.resolvingWords(events).map(\.staff) == [1, 2])
    }

    @Test(arguments: [markEvent(2, .f),
                      hairpinEvent(.diminuendo, 2, 3),
                      wordsEvent("dim.", .diminuendo, 2)])
    func resolvingWords_beforeALevelHairpinOrWords_endsThere(next: DynamicEvent) {
        let resolved = DynamicMapBuilder.resolvingWords([wordsEvent("cresc.", .crescendo, 0), next])

        #expect(resolved.first?.kind == .hairpin(direction: .crescendo, end: scoreTime(2), words: "cresc."))
    }

    // A mark that names no level is passed over.
    @Test
    func resolvingWords_beforeATextMark_goesOn() {
        let text = DynamicEvent(scoreTime: scoreTime(1), kind: .text("sfz"))
        let resolved = DynamicMapBuilder.resolvingWords([wordsEvent("cresc.", .crescendo, 0), text, markEvent(3, .f)])

        #expect(resolved.first?.kind == .hairpin(direction: .crescendo, end: scoreTime(3), words: "cresc."))
        #expect(resolved.dropFirst() == [text, markEvent(3, .f)])
    }

    @Test
    func resolvingWords_inAHairpin_saysNothingMore() {
        let hairpin = hairpinEvent(.crescendo, 0, 1)
        let words = DynamicEvent(scoreTime: .zero, kind: .words("cresc.", direction: .crescendo))

        #expect(DynamicMapBuilder.resolvingWords([hairpin, words]) == [hairpin])
        #expect(DynamicMapBuilder.resolvingWords([words, words]).count == 1)
    }

    // A mark on another staff doesn't end it, but one on no staff in particular does.
    @Test
    func resolvingWords_marksOnStaves_endOnlyTheirOwn() {
        let resolved = DynamicMapBuilder.resolvingWords([wordsEvent("dim.", .diminuendo, 0, staff: 1),
                                                         DynamicEvent(scoreTime: scoreTime(1), kind: .mark(.p), staff: 2),
                                                         markEvent(2, .p)])

        #expect(resolved.first == DynamicEvent(scoreTime: .zero,
                                               kind: .hairpin(direction: .diminuendo, end: scoreTime(2), words: "dim."),
                                               staff: 1))
    }

    @Test
    func resolvingWords_nothingAfter_lastsAWholeNote() {
        let resolved = DynamicMapBuilder.resolvingWords([wordsEvent("cresc.", .crescendo, 2)])

        #expect(resolved.map(\.kind) == [.hairpin(direction: .crescendo, end: scoreTime(3), words: "cresc.")])
    }

    @Test
    func resolvingWords_noWords_changesNothing() {
        let events = [markEvent(0, .p), hairpinEvent(.crescendo, 0, 1)]

        #expect(DynamicMapBuilder.resolvingWords(events) == events)
    }
}
