// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct ExportSpellerGroupTests {
}

// MARK: -

extension ExportSpellerGroupTests {
    // Each group fills the first quarter of its bar, or the first half.
    @Test(arguments: [("a plain triplet", "1/12 1/12 1/12", frac(1, 4), true, 0),
                      ("a note cut at the edge", "1/12 1/12 1/3", frac(1, 4), true, 1),
                      ("a rest cut at the edge, ending in plain time", "1/12 r11/12", frac(1, 4), true, 0),
                      ("a rest cut at the edge, ending outside it", "1/12 r1/4 1/6", frac(1, 4), true, 1),
                      ("a span that would be plain", "1/8 1/24 1/24 1/24", frac(1, 4), true, 1),
                      ("a sextuplet", "1/24 1/24 1/24 1/24 1/24 1/24", frac(1, 4), true, 0),
                      ("notes all too short for a beat", "1/48 1/48 1/48 1/48 1/48 1/48 1/48 1/48 1/48 1/48 1/48 1/48", frac(1, 4), true, 1),
                      ("a note too short across beats", "1/6 1/6 1/12 1/12", frac(1, 2), false, 1)])
    func cost_countsWhatLooksUnnatural(name: String,
                                       lengths: String,
                                       windowEnd: Number,
                                       isWithinBeat: Bool,
                                       expected: Int) throws {
        let group = try #require(ExportSpeller.Group(exportSpans(lengths)[...], in: (0, windowEnd), isWithinBeat: isWithinBeat))

        #expect(group.cost == expected)
    }

    @Test(arguments: [("plain notes", "1/8 1/8"),
                      ("too large a number", "1/68 1/17 1/4"),
                      ("numbers too large together", "1/28 1/84 1/4")])
    func init_notOneTuplet_isNil(name: String,
                                 lengths: String) throws {
        #expect(try ExportSpeller.Group(exportSpans(lengths)[...], in: (0, frac(1, 4)), isWithinBeat: true) == nil)
    }

    @Test
    func init_spans_areClippedToTheWindow() throws {
        let group = try #require(ExportSpeller.Group(exportSpans("1/12 1/12 1/3")[...], in: (0, frac(1, 4)), isWithinBeat: true))

        #expect(group.number == 3)
        #expect(group.spans.map(\.end) == [frac(1, 12), frac(1, 6), frac(1, 4)])
        #expect(group.window == (0, frac(1, 4)))
    }

    @Test
    func init_twoNoteTremolo_isNeverCut() throws {
        let tremolo = measuredTremolo(.e4)
        let whole = try exportSpans("1/12 1/12 1/12", ornament: tremolo)
        let cut = try exportSpans("1/12 1/12 1/3", ornament: tremolo)

        #expect(ExportSpeller.Group(whole[...], in: (0, frac(1, 4)), isWithinBeat: true) != nil)
        #expect(ExportSpeller.Group(cut[...], in: (0, frac(1, 4)), isWithinBeat: true) == nil)
    }

    @Test
    func values_areEachSpansNoteValues() throws {
        let group = try #require(ExportSpeller.Group(exportSpans("1/6 1/12")[...], in: (0, frac(1, 4)), isWithinBeat: true))

        #expect(group.values.map { $0.map(\.exponent) } == [[-2], [-3]])
        #expect(group.values.joined().allSatisfy { $0.dots == 0 && $0.tuplet == 3 })
    }
}
