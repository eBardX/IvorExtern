// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers
import XestiTools

struct DynamicShapeTests {
}

// MARK: -

extension DynamicShapeTests {
    @Test
    func shapes_betweenStandardLevels_nameTheNearest() throws {
        let nearlyP = try #require(Dynamic(plain: "0.42"))
        let nearlyF = try #require(Dynamic(plain: "0.72"))

        #expect(dynamicShapeSummary(makeDynamicMap([(0, nearlyP), (0, nearlyP)])) == ["mark 0 ~p"])
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p), (4, .p), (4, nearlyP)])) == ["mark 0 p", "mark 4 ~"])
        #expect(dynamicShapeSummary(makeDynamicMap([(0, nearlyP), (4, nearlyF)])) == ["ramp 0 ~p 4 ~f"])
    }

    // An importer found no mark there.
    @Test
    func shapes_betweenStandardLevelsWithAnEmptyMark_areNotMarked() throws {
        var dynamicMap = makeDynamicMap([(0, .p), (4, .p)])

        try dynamicMap.insert(time: ScoreTime(4),
                              dynamic: #require(Dynamic(plain: "0.72")),
                              extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("")])]))

        #expect(dynamicShapeSummary(dynamicMap) == ["mark 0 p"])
    }

    @Test
    func shapes_emptyMap_isEmpty() {
        #expect(dynamicShapeSummary(DynamicMap<ScoreTime>()).isEmpty)
    }

    @Test
    func shapes_flatRepeats_markOnlyTheFirst() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .mf), (4, .mf), (8, .mf)])) == ["mark 0 mf"])
    }

    @Test
    func shapes_levelMarkExtra_isDroppedOnceTheLevelIsANamedOne() {
        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: .zero,
                          dynamic: .f,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("p")])]))

        #expect(dynamicShapeSummary(dynamicMap) == ["mark 0 f"])
    }

    @Test
    func shapes_loneEntry_isMark() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p)])) == ["mark 0 p"])
    }

    @Test
    func shapes_markExtra_survivesFlatPair() {
        var dynamicMap = makeDynamicMap([(0, .p)])

        dynamicMap.insert(time: ScoreTime(4),
                          dynamic: .p,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("sfz")])]))
        dynamicMap.insert(time: ScoreTime(8),
                          dynamic: .p)

        #expect(dynamicShapeSummary(dynamicMap) == ["mark 0 p", "mark 4 p sfz"])
    }

    @Test
    func shapes_rampAfterARamp_isARamp() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p), (4, .f), (8, .p)])) == ["ramp 0 p 4 f", "ramp 4 - 8 p"])
    }

    @Test
    func shapes_rampAfterARampAndAStep_isARamp() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p), (4, .f), (4, .p), (8, .f)])) == ["ramp 0 p 4 f", "ramp 4 p 8 f"])
    }

    @Test
    func shapes_rampAfterAStep_isARamp() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .mf), (4, .mf), (4, .p), (8, .f)])) == ["mark 0 mf", "ramp 4 p 8 f"])
    }

    @Test
    func shapes_rampAfterLeadingEntry_staysRamp() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p), (0, .p), (4, .p), (8, .f)])) == ["mark 0 p", "ramp 4 - 8 f"])
    }

    // As a hairpin stops just short of the `f` it leads to. One that stops long before it doesn't
    // lead there, and says where it ends.
    @Test(arguments: [(Number(numerator: 17, denominator: 4), "ramp 0 p 4 -"),
                      (Number(5), "ramp 0 p 4 ~mf")])
    func shapes_rampBeforeANamedMarkExtra_leavesItsLevelToTheMark(markTime: Number,
                                                                  ramp: String) throws {
        let level = try #require(Dynamic(plain: "0.62"))
        var dynamicMap = makeDynamicMap([(0, .p), (4, level)])

        dynamicMap.insert(time: ScoreTime(markTime), dynamic: level)
        dynamicMap.insert(time: ScoreTime(markTime),
                          dynamic: level,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("f")])]))

        #expect(dynamicShapeSummary(dynamicMap).first == ramp)
    }

    @Test
    func shapes_rampFromAMarkExtra_keepsBoth() {
        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(4),
                          dynamic: .p,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("sfz")])]))
        dynamicMap.insert(time: ScoreTime(8),
                          dynamic: .f)

        #expect(dynamicShapeSummary(dynamicMap) == ["mark 4 p sfz", "ramp 4 p 8 f"])
    }

    // As a hairpin starts from a `p` that the file plays nearer to `mp`.
    @Test
    func shapes_rampFromANamedMarkExtra_writesItsLevelOnce() throws {
        let level = try #require(Dynamic(plain: "0.47"))
        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(4),
                          dynamic: level,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("p")])]))
        dynamicMap.insert(time: ScoreTime(8),
                          dynamic: .f)

        #expect(dynamicShapeSummary(dynamicMap) == ["mark 4 ~mp p", "ramp 4 - 8 f"])
    }

    // As a hairpin leads to an `f` that the file plays at a level of its own.
    @Test
    func shapes_rampToAMarkExtra_writesItsLevelOnce() throws {
        let level = try #require(Dynamic(plain: "0.69"))
        var dynamicMap = makeDynamicMap([(0, .p), (4, level)])

        dynamicMap.insert(time: ScoreTime(4),
                          dynamic: level,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("f")])]))

        #expect(dynamicShapeSummary(dynamicMap) == ["ramp 0 p 4 -", "mark 4 ~f f"])
    }

    @Test
    func shapes_stepAfterARamp_isMark() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p), (4, .f), (4, .p)])) == ["ramp 0 p 4 f", "mark 4 p"])
    }

    @Test
    func shapes_stepAfterLeadingEntry_isMark() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p), (4, .p), (4, .f)])) == ["mark 0 p", "mark 4 f"])
    }

    @Test
    func shapes_stepOfSeveralEntries_isOneMarkAtTheLastLevel() {
        #expect(dynamicShapeSummary(makeDynamicMap([(0, .p), (4, .p), (4, .mf), (4, .f), (8, .f)])) == ["mark 0 p", "mark 4 f"])
    }
}
