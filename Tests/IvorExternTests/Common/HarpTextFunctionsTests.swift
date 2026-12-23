// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct HarpTextFunctionsTests {
}

// MARK: -

extension HarpTextFunctionsTests {
    @Test
    func harpPedalChangeLines_oneFoot_isOneLine() throws {
        #expect(try harpPedalChangeLines(HarpPedals.Changes(parsing: "C♯ B♭")) == ["C♯ B♭"])
    }

    @Test
    func harpPedalChangeLines_rightFootOverLeft() throws {
        #expect(try harpPedalChangeLines(HarpPedals.Changes(parsing: "C♯ E♭ F♯")) == ["E♭ F♯", "C♯"])
    }

    @Test
    func makeHarpTextAnnotations_firstEntry_writesTheFullSetting() throws {
        let annotations = try makeHarpTextAnnotations(pedals: harpPedalTable(changes: [(.zero, "B♭ E♭")]),
                                                      muffles: HarpMuffleTable(),
                                                      keyTimes: [])

        #expect(annotations.map(\.time) == [.zero])
        #expect(annotations.map(\.lines) == [["D♮ C♮ B♭ | E♭ F♮ G♮ A♮"]])
    }

    @Test
    func makeHarpTextAnnotations_keyChange_writesTheFullSettingAgain() throws {
        let annotations = try makeHarpTextAnnotations(pedals: harpPedalTable(changes: [(.zero, ""), (scoreTime(1, 2), "F♯")]),
                                                      muffles: HarpMuffleTable(),
                                                      keyTimes: [.zero, scoreTime(1, 4)])

        #expect(annotations.map(\.time) == [.zero, scoreTime(1, 4), scoreTime(1, 2)])
        #expect(annotations.map(\.lines) == [["D♮ C♮ B♮ | E♮ F♮ G♮ A♮"],
                                             ["D♮ C♮ B♮ | E♮ F♮ G♮ A♮"],
                                             ["F♯"]])
    }

    @Test
    func makeHarpTextAnnotations_laterEntries_writeTheirChanges() throws {
        let annotations = try makeHarpTextAnnotations(pedals: harpPedalTable(changes: [(.zero, ""), (scoreTime(1, 2), "C♯ F♯")]),
                                                      muffles: HarpMuffleTable(),
                                                      keyTimes: [])

        #expect(annotations.map(\.lines).last == ["F♯", "C♯"])
    }

    @Test
    func makeHarpTextAnnotations_muffles_writeDampAndWhatTheyDamp() throws {
        var muffles = HarpMuffleTable<ScoreTime>()

        muffles.insert(time: scoreTime(1, 4), muffle: .all)
        muffles.insert(time: scoreTime(1, 2), muffle: .bassWire)
        try muffles.insert(time: scoreTime(3, 4), muffle: HarpMuffle(parsing: "C2–G2"))
        try muffles.insert(time: scoreTime(1), muffle: HarpMuffle(parsing: "A3 D3"))

        let annotations = makeHarpTextAnnotations(pedals: HarpPedalTable(),
                                                  muffles: muffles,
                                                  keyTimes: [.zero])

        #expect(annotations.map(\.lines) == [["damp all"], ["damp bass"], ["damp C2–G2"], ["damp D3 A3"]])
    }

    @Test
    func makeHarpTextAnnotations_oneTime_pedalsBeforeMuffles() throws {
        var muffles = HarpMuffleTable<ScoreTime>()

        muffles.insert(time: scoreTime(1, 2), muffle: .bassWire)

        let annotations = try makeHarpTextAnnotations(pedals: harpPedalTable(changes: [(.zero, ""), (scoreTime(1, 2), "F♯")]),
                                                      muffles: muffles,
                                                      keyTimes: [])

        #expect(annotations.map(\.lines) == [["D♮ C♮ B♮ | E♮ F♮ G♮ A♮"], ["F♯"], ["damp bass"]])
    }
}
