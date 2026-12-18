// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

struct DynamicMapBuilderTests {
}

// MARK: -

extension DynamicMapBuilderTests {
    @Test(arguments: [(Dynamic.pppp, Dynamic.ppp),
                      (.ppp, .pp),
                      (.pp, .p),
                      (.p, .mf),
                      (.mp, .f),
                      (.mf, .ff),
                      (.f, .fff),
                      (.ff, .ffff),
                      (.fff, .ffff),
                      (.ffff, .ffff)])
    func dynamicMap_bareCrescendo_rampsAtLeast4dB(start: Dynamic,
                                                  end: Dynamic) {
        #expect(levels([mark(0, start), hairpin(.crescendo, 0, 1)]) == expected([(0, start), (1, end)]))
    }

    @Test(arguments: [(Dynamic.pppp, Dynamic.pppp),
                      (.ppp, .pppp),
                      (.pp, .ppp),
                      (.p, .pp),
                      (.mp, .pp),
                      (.mf, .p),
                      (.f, .mp),
                      (.ff, .mf),
                      (.fff, .f),
                      (.ffff, .f)])
    func dynamicMap_bareDiminuendo_rampsAtLeast4dB(start: Dynamic,
                                                   end: Dynamic) {
        #expect(levels([mark(0, start), hairpin(.diminuendo, 0, 1)]) == expected([(0, start), (1, end)]))
    }

    @Test
    func dynamicMap_bareHairpinFromALevelOffTheScale_stillRamps() throws {
        let level = try #require(Dynamic(numberValue: Number(numerator: 80, denominator: 127)))

        #expect(levels([mark(0, level), hairpin(.crescendo, 0, 1)]) == expected([(0, level), (1, .ff)]))
        #expect(levels([mark(0, level), hairpin(.diminuendo, 0, 1)]) == expected([(0, level), (1, .mp)]))
    }

    @Test
    func dynamicMap_bareHairpinFromBeyondTheScale_staysThere() throws {
        let faint = try #require(Dynamic(numberValue: Number(numerator: 1, denominator: 20)))
        let silence = try #require(Dynamic(numberValue: 0))

        #expect(levels([mark(0, faint), hairpin(.diminuendo, 0, 1)]) == expected([(0, faint), (1, faint)]))
        #expect(levels([mark(0, silence), hairpin(.diminuendo, 0, 1)]) == expected([(0, silence), (1, silence)]))
        #expect(levels([mark(0, silence), hairpin(.crescendo, 0, 1)]) == expected([(0, silence), (1, .pppp)]))
    }

    @Test
    func dynamicMap_chainedHairpins_buildOnOneAnother() {
        #expect(levels([mark(0, .p),
                        hairpin(.crescendo, 0, 1),
                        hairpin(.crescendo, 1, 2),
                        hairpin(.diminuendo, 2, 3)]) == expected([(0, .p), (1, .mf), (2, .ff), (3, .mf)]))
        #expect(levels([mark(0, .mf),
                        hairpin(.crescendo, 0, 1),
                        mark(1, .f),
                        hairpin(.diminuendo, 1, 2)]) == expected([(0, .mf), (1, .f), (2, .mp)]))
    }

    @Test
    func dynamicMap_empty() {
        #expect(DynamicMapBuilder.dynamicMap(of: []).isEmpty)
    }

    @Test
    func dynamicMap_hairpinWithNoMarks_startsAtTheDefault() {
        #expect(levels([hairpin(.crescendo, 1, 2)]) == expected([(1, .mp), (2, .f)]))
    }

    @Test
    func dynamicMap_hairpinWrittenTwice_rampsOnce() {
        #expect(levels([mark(0, .p),
                        hairpin(.crescendo, 0, 1),
                        hairpin(.crescendo, 0, 1)]) == expected([(0, .p), (1, .mf)]))
    }

    @Test
    func dynamicMap_markAQuarterNoteAfterTheStop_isTheTarget() {
        let entries = levels([mark(0, .mf), hairpin(.crescendo, 0, 1), mark(Number(1.25), .f)])

        #expect(entries == expected([(0, .mf), (1, .f), (Number(1.25), .f)]))
    }

    // It belongs to the next hairpin.
    @Test
    func dynamicMap_markAfterTheNextHairpinStarts_isNotTheTarget() {
        let entries = levels([mark(0, .p),
                              hairpin(.crescendo, 0, 1),
                              hairpin(.crescendo, 1, Number(1.25)),
                              mark(Number(1.25), .ff)])

        #expect(entries == expected([(0, .p), (1, .mf), (Number(1.25), .ff)]))
    }

    @Test
    func dynamicMap_markAtTheStart_countsInEitherOrder() {
        let after = levels([mark(0, .f), hairpin(.crescendo, 1, 2), mark(1, .p), mark(2, .mp)])
        let before = levels([mark(0, .f), mark(1, .p), hairpin(.crescendo, 1, 2), mark(2, .mp)])

        #expect(after == before)
        #expect(after == expected([(0, .f), (1, .f), (1, .p), (2, .mp)]))
    }

    @Test
    func dynamicMap_markAtTheStop_isTheTargetInEitherOrder() {
        let after = levels([mark(0, .mf), hairpin(.crescendo, 0, 1), mark(1, .f)])
        let before = levels([mark(0, .mf), mark(1, .f), hairpin(.crescendo, 0, 1)])

        #expect(after == before)
        #expect(after == expected([(0, .mf), (1, .f)]))
    }

    @Test
    func dynamicMap_markInsideAHairpin_setsWhereTheRestStarts() {
        let entries = levels([mark(0, .p), hairpin(.crescendo, 0, 2), mark(1, .f)])

        #expect(entries == expected([(0, .p), (1, .p), (1, .f), (2, .fff)]))
    }

    @Test
    func dynamicMap_markInTheOppositeDirection_leavesTheHairpinBare() {
        let entries = levels([mark(0, .mf), hairpin(.crescendo, 0, 1), mark(1, .p)])

        #expect(entries == expected([(0, .mf), (1, .ff), (1, .p)]))
    }

    @Test
    func dynamicMap_markMoreThanAQuarterNoteAfterTheStop_leavesTheHairpinBare() {
        let entries = levels([mark(0, .mf), hairpin(.crescendo, 0, 1), mark(Number(1.5), .f)])

        #expect(entries == expected([(0, .mf), (1, .ff), (Number(1.5), .ff), (Number(1.5), .f)]))
    }

    @Test
    func dynamicMap_markOnAnotherStaff_isNeitherStartNorTarget() {
        let entries = levels([DynamicEvent(beatTime: .zero, kind: .mark(.p), staff: 1),
                              DynamicEvent(beatTime: .zero, kind: .hairpin(direction: .crescendo, end: BeatTime(1)), staff: 1),
                              DynamicEvent(beatTime: BeatTime(1), kind: .mark(.ff), staff: 2)])

        #expect(entries.prefix(2) == expected([(0, .p), (1, .mf)]).prefix(2))
    }

    @Test
    func dynamicMap_textAtTheStop_isNotTheTarget() {
        let entries = levels([mark(0, .p),
                              DynamicEvent(beatTime: BeatTime(1), kind: .text("sfz")),
                              hairpin(.crescendo, 0, 1)])

        #expect(entries == expected([(0, .p), (1, .mf), (1, .mf)]))
    }

    @Test
    func dynamicMap_zeroLengthHairpin_isIgnored() {
        #expect(levels([mark(0, .p), hairpin(.crescendo, 1, 1)]) == expected([(0, .p)]))
    }

    // MARK: Private Nested Types

    private struct Level: Equatable {
        fileprivate let time: BeatTime
        fileprivate let dynamic: Dynamic
    }

    // MARK: Private Instance Methods

    private func expected(_ levels: [(Number, Dynamic)]) -> [Level] {
        levels.map { Level(time: BeatTime($0.0), dynamic: $0.1) }
    }

    private func hairpin(_ direction: DynamicEvent.Direction,
                         _ start: Number,
                         _ end: Number) -> DynamicEvent {
        DynamicEvent(beatTime: BeatTime(start), kind: .hairpin(direction: direction, end: BeatTime(end)))
    }

    private func levels(_ events: [DynamicEvent]) -> [Level] {
        DynamicMapBuilder.dynamicMap(of: events).map { Level(time: $0.time, dynamic: $0.dynamic) }
    }

    private func mark(_ time: Number,
                      _ dynamic: Dynamic) -> DynamicEvent {
        DynamicEvent(beatTime: BeatTime(time), kind: .mark(dynamic))
    }
}
