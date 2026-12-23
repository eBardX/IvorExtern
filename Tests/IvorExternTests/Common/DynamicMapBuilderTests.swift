// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

// Building dynamic maps from marks and hairpins, and the same music, with the same marks and
// hairpins, read from each of the formats that writes hairpins without levels.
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
        #expect(builtDynamicLevels([markEvent(0, start), hairpinEvent(.crescendo, 0, 1)]) == dynamicLevels([(0, start), (1, end)]))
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
        #expect(builtDynamicLevels([markEvent(0, start), hairpinEvent(.diminuendo, 0, 1)]) == dynamicLevels([(0, start), (1, end)]))
    }

    @Test
    func dynamicMap_bareHairpinFromALevelOffTheScale_stillRamps() throws {
        let level = try #require(Dynamic(numberValue: Number(numerator: 80, denominator: 127)))

        #expect(builtDynamicLevels([markEvent(0, level), hairpinEvent(.crescendo, 0, 1)]) == dynamicLevels([(0, level), (1, .ff)]))
        #expect(builtDynamicLevels([markEvent(0, level), hairpinEvent(.diminuendo, 0, 1)]) == dynamicLevels([(0, level), (1, .mp)]))
    }

    @Test
    func dynamicMap_bareHairpinFromBeyondTheScale_staysThere() throws {
        let faint = try #require(Dynamic(numberValue: Number(numerator: 1, denominator: 20)))
        let silence = try #require(Dynamic(numberValue: 0))

        #expect(builtDynamicLevels([markEvent(0, faint), hairpinEvent(.diminuendo, 0, 1)]) == dynamicLevels([(0, faint), (1, faint)]))
        #expect(builtDynamicLevels([markEvent(0, silence), hairpinEvent(.diminuendo, 0, 1)]) == dynamicLevels([(0, silence), (1, silence)]))
        #expect(builtDynamicLevels([markEvent(0, silence), hairpinEvent(.crescendo, 0, 1)]) == dynamicLevels([(0, silence), (1, .pppp)]))
    }

    @Test
    func dynamicMap_chainedHairpins_buildOnOneAnother() {
        #expect(builtDynamicLevels([markEvent(0, .p),
                                    hairpinEvent(.crescendo, 0, 1),
                                    hairpinEvent(.crescendo, 1, 2),
                                    hairpinEvent(.diminuendo, 2, 3)]) == dynamicLevels([(0, .p), (1, .mf), (2, .ff), (3, .mf)]))
        #expect(builtDynamicLevels([markEvent(0, .mf),
                                    hairpinEvent(.crescendo, 0, 1),
                                    markEvent(1, .f),
                                    hairpinEvent(.diminuendo, 1, 2)]) == dynamicLevels([(0, .mf), (1, .f), (2, .mp)]))
    }

    @Test
    func dynamicMap_empty() {
        #expect(DynamicMapBuilder.dynamicMap(of: []).isEmpty)
    }

    @Test
    func dynamicMap_hairpinOnAStaffAtAnotherLevel_stepsToItFirst() {
        let entries = builtDynamicLevels([DynamicEvent(scoreTime: .zero, kind: .mark(.p), staff: 1),
                                          DynamicEvent(scoreTime: ScoreTime(1), kind: .mark(.f), staff: 2),
                                          DynamicEvent(scoreTime: ScoreTime(2), kind: .hairpin(direction: .crescendo, end: ScoreTime(3)), staff: 1)])

        #expect(entries == dynamicLevels([(0, .p), (1, .p), (1, .f), (2, .f), (2, .p), (3, .mf)]))
    }

    @Test
    func dynamicMap_hairpinWithNoMarks_startsAtTheDefault() {
        #expect(builtDynamicLevels([hairpinEvent(.crescendo, 1, 2)]) == dynamicLevels([(1, .mp), (2, .f)]))
    }

    @Test
    func dynamicMap_hairpinWrittenTwice_rampsOnce() {
        #expect(builtDynamicLevels([markEvent(0, .p),
                                    hairpinEvent(.crescendo, 0, 1),
                                    hairpinEvent(.crescendo, 0, 1)]) == dynamicLevels([(0, .p), (1, .mf)]))
    }

    // It belongs to the next hairpin.
    @Test
    func dynamicMap_markAfterTheNextHairpinStarts_isNotTheTarget() {
        let entries = builtDynamicLevels([markEvent(0, .p),
                                          hairpinEvent(.crescendo, 0, 1),
                                          hairpinEvent(.crescendo, 1, Number(1.25)),
                                          markEvent(Number(1.25), .ff)])

        #expect(entries == dynamicLevels([(0, .p), (1, .mf), (Number(1.25), .ff)]))
    }

    @Test
    func dynamicMap_markAQuarterNoteAfterTheStop_isTheTarget() {
        let entries = builtDynamicLevels([markEvent(0, .mf), hairpinEvent(.crescendo, 0, 1), markEvent(Number(1.25), .f)])

        #expect(entries == dynamicLevels([(0, .mf), (1, .f), (Number(1.25), .f)]))
    }

    @Test
    func dynamicMap_markAtTheStart_countsInEitherOrder() {
        let after = builtDynamicLevels([markEvent(0, .f), hairpinEvent(.crescendo, 1, 2), markEvent(1, .p), markEvent(2, .mp)])
        let before = builtDynamicLevels([markEvent(0, .f), markEvent(1, .p), hairpinEvent(.crescendo, 1, 2), markEvent(2, .mp)])

        #expect(after == before)
        #expect(after == dynamicLevels([(0, .f), (1, .f), (1, .p), (2, .mp)]))
    }

    @Test
    func dynamicMap_markAtTheStop_isTheTargetInEitherOrder() {
        let after = builtDynamicLevels([markEvent(0, .mf), hairpinEvent(.crescendo, 0, 1), markEvent(1, .f)])
        let before = builtDynamicLevels([markEvent(0, .mf), markEvent(1, .f), hairpinEvent(.crescendo, 0, 1)])

        #expect(after == before)
        #expect(after == dynamicLevels([(0, .mf), (1, .f)]))
    }

    @Test
    func dynamicMap_markInsideAHairpin_setsWhereTheRestStarts() {
        let entries = builtDynamicLevels([markEvent(0, .p), hairpinEvent(.crescendo, 0, 2), markEvent(1, .f)])

        #expect(entries == dynamicLevels([(0, .p), (1, .p), (1, .f), (2, .fff)]))
    }

    @Test
    func dynamicMap_markInTheOppositeDirection_leavesTheHairpinBare() {
        let entries = builtDynamicLevels([markEvent(0, .mf), hairpinEvent(.crescendo, 0, 1), markEvent(1, .p)])

        #expect(entries == dynamicLevels([(0, .mf), (1, .ff), (1, .p)]))
    }

    @Test
    func dynamicMap_markMoreThanAQuarterNoteAfterTheStop_leavesTheHairpinBare() {
        let entries = builtDynamicLevels([markEvent(0, .mf), hairpinEvent(.crescendo, 0, 1), markEvent(Number(1.5), .f)])

        #expect(entries == dynamicLevels([(0, .mf), (1, .ff), (Number(1.5), .ff), (Number(1.5), .f)]))
    }

    @Test
    func dynamicMap_markOnAnotherStaff_isNeitherStartNorTarget() {
        let entries = builtDynamicLevels([DynamicEvent(scoreTime: .zero, kind: .mark(.p), staff: 1),
                                          DynamicEvent(scoreTime: .zero, kind: .hairpin(direction: .crescendo, end: ScoreTime(1)), staff: 1),
                                          DynamicEvent(scoreTime: ScoreTime(1), kind: .mark(.ff), staff: 2)])

        #expect(entries.prefix(2) == dynamicLevels([(0, .p), (1, .mf)]).prefix(2))
    }

    @Test
    func dynamicMap_markWithText_keepsTheLevelAndTheText() throws {
        let level = try #require(Dynamic(numberValue: Number(numerator: 38, denominator: 100)))
        let dynamicMap = DynamicMapBuilder.dynamicMap(of: [markEvent(0, .f),
                                                           DynamicEvent(scoreTime: ScoreTime(1), kind: .mark(level, text: "p"))])

        #expect(dynamicMap.map(\.dynamic) == [.f, .f, level])
        #expect(dynamicMap.map { stringValue($0.extras, .dynamicMark) } == [nil, nil, "p"])
    }

    @Test
    func dynamicMap_markWithTextTwiceAtOnce_endsWithTheText() throws {
        let level = try #require(Dynamic(numberValue: Number(numerator: 69, denominator: 100)))
        let event = DynamicEvent(scoreTime: ScoreTime(1), kind: .mark(level, text: "f"))
        let dynamicMap = DynamicMapBuilder.dynamicMap(of: [markEvent(0, .p), event, event])

        #expect(dynamicMap.map(\.dynamic) == [.p, .p, level])
        #expect(dynamicMap.last.flatMap { stringValue($0.extras, .dynamicMark) } == "f")
    }

    @Test
    func dynamicMap_textAtTheStop_isNotTheTarget() {
        let entries = builtDynamicLevels([markEvent(0, .p),
                                          DynamicEvent(scoreTime: ScoreTime(1), kind: .text("sfz")),
                                          hairpinEvent(.crescendo, 0, 1)])

        #expect(entries == dynamicLevels([(0, .p), (1, .mf), (1, .mf)]))
    }

    @Test
    func dynamicMap_zeroLengthHairpin_isIgnored() {
        #expect(builtDynamicLevels([markEvent(0, .p), hairpinEvent(.crescendo, 1, 1)]) == dynamicLevels([(0, .p)]))
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_bareHairpin_rampsToTheNextLevelAtLeast4dBAway(_ format: HairpinFormat) throws {
        #expect(try hairpinLevels(format, [.mark("p"), .open, .note, .note, .close, .note]) == ["0 p", "2 mf"])
        #expect(try hairpinLevels(format, [.mark("fff"), .open, .note, .note, .close, .note]) == ["0 fff", "2 ffff"])
        #expect(try hairpinLevels(format, [.mark("ffff"), .open, .note, .note, .close, .note]) == ["0 ffff", "2 ffff"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_chainedHairpins_buildOnOneAnother(_ format: HairpinFormat) throws {
        let items: [HairpinItem] = [.mark("p"), .open, .note, .close, .open, .note, .close, .note]

        #expect(try hairpinLevels(format, items) == ["0 p", "1 mf", "2 ff"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_markAfterTheStop_isTheTarget(_ format: HairpinFormat) throws {
        #expect(try hairpinLevels(format, [.mark("mf"), .open, .note, .note, .close, .mark("ff"), .note]) == ["0 mf", "2 ff"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_markAQuarterNoteAfterTheStop_isReachedAtTheStop(_ format: HairpinFormat) throws {
        let items: [HairpinItem] = [.mark("mf"), .open, .note, .close, .note, .mark("f"), .note]

        #expect(try hairpinLevels(format, items) == ["0 mf", "1 f", "2 f"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_markBeforeTheStop_isTheTarget(_ format: HairpinFormat) throws {
        #expect(try hairpinLevels(format, [.mark("mf"), .open, .note, .note, .mark("f"), .close, .note]) == ["0 mf", "2 f"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_markFurtherOff_isAStepOfItsOwn(_ format: HairpinFormat) throws {
        let items: [HairpinItem] = [.mark("mf"), .open, .note, .close, .note, .note, .mark("f"), .note]

        #expect(try hairpinLevels(format, items) == ["0 mf", "1 ff", "3 ff", "3 f"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_markInTheOppositeDirection_isAStepOfItsOwn(_ format: HairpinFormat) throws {
        let items: [HairpinItem] = [.mark("mf"), .open, .note, .note, .close, .mark("p"), .note]

        #expect(try hairpinLevels(format, items) == ["0 mf", "2 ff", "2 p"])
    }

    @Test
    func read_musicXML_markOnAnotherStaff_isIgnored() throws {
        let part = try onlyMusicXMLPart(hairpinMusicXML("""
            <attributes><divisions>1</divisions><staves>2</staves></attributes>
            <direction><direction-type><dynamics><p/></dynamics></direction-type><staff>1</staff></direction>
            <direction><direction-type><dynamics><mf/></dynamics></direction-type><staff>2</staff></direction>
            <direction><direction-type><wedge type="crescendo"/></direction-type><staff>1</staff></direction>
            \(hairpinNoteXML(voice: 1, staff: 1))
            <direction><direction-type><wedge type="stop"/></direction-type><staff>1</staff></direction>
            <direction><direction-type><dynamics><ff/></dynamics></direction-type><staff>2</staff></direction>
            \(hairpinNoteXML(voice: 1, staff: 1))
            <backup><duration>2</duration></backup>
            \(hairpinNoteXML(voice: 2, staff: 2))
            \(hairpinNoteXML(voice: 2, staff: 2))
            """))

        #expect(hairpinSummary(part.strands[0].dynamicMap ?? part.dynamicMap) == ["0 p", "1 mf"])
        #expect(hairpinSummary(part.strands[1].dynamicMap ?? part.dynamicMap) == ["0 mf", "1 mf", "1 ff"])
    }

    @Test
    func read_musicXML_soundDynamicsOffTheScale_stillRamps() throws {
        let part = try onlyMusicXMLPart(hairpinMusicXML("""
            <attributes><divisions>1</divisions></attributes>
            <sound dynamics="88.89"/>
            <direction><direction-type><wedge type="crescendo"/></direction-type></direction>
            \(hairpinNoteXML(voice: 1, staff: 1))
            <direction><direction-type><wedge type="stop"/></direction-type></direction>
            """))

        #expect(part.dynamicMap.count == 2)
        #expect(part.dynamicMap.last?.dynamic == .ff)
    }

    // A one-staff part's marks and wedges are on the same staff, whether they say so or not.
    @Test
    func read_musicXML_staffNamedOnlyByTheWedge_isTheSameStaff() throws {
        let part = try onlyMusicXMLPart(hairpinMusicXML("""
            <attributes><divisions>1</divisions></attributes>
            <direction><direction-type><dynamics><p/></dynamics></direction-type></direction>
            <direction><direction-type><wedge type="crescendo"/></direction-type><staff>1</staff></direction>
            \(hairpinNoteXML(voice: 1, staff: 1))
            <direction><direction-type><wedge type="stop"/></direction-type><staff>1</staff></direction>
            <direction><direction-type><dynamics><f/></dynamics></direction-type></direction>
            \(hairpinNoteXML(voice: 1, staff: 1))
            """))

        #expect(hairpinSummary(part.dynamicMap) == ["0 p", "1 f"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func read_sforzandoAtTheStop_isNotTheTarget(_ format: HairpinFormat) throws {
        let items: [HairpinItem] = [.mark("p"), .open, .note, .note, .mark("sfz"), .close, .note]

        #expect(try hairpinLevels(format, items) == ["0 p", "2 mf", "2 mf"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func roundTrip_chainedRamps_keepTheirLevels(_ format: HairpinFormat) throws {
        #expect(try hairpinRoundTrip(format, [(0, .p), (Number(0.5), .f), (1, .p)]) == ["0 p", "2 f", "4 p"])
        #expect(try hairpinRoundTrip(format, [(0, .pp), (Number(0.5), .mf), (1, .ff)]) == ["0 pp", "2 mf", "4 ff"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func roundTrip_ramp_keepsItsLevels(_ format: HairpinFormat) throws {
        #expect(try hairpinRoundTrip(format, [(0, .p), (1, .f)]) == ["0 p", "4 f"])
        #expect(try hairpinRoundTrip(format, [(0, .p), (Number(0.5), .f)]) == ["0 p", "2 f"])
        #expect(try hairpinRoundTrip(format, [(0, .ff), (Number(0.75), .pp)]) == ["0 ff", "3 pp"])
    }

    @Test(arguments: HairpinFormat.allCases)
    func roundTrip_rampAfterAStep_keepsItsLevels(_ format: HairpinFormat) throws {
        #expect(try hairpinRoundTrip(format, [(0, .mf), (Number(0.5), .mf), (Number(0.5), .p), (1, .f)]) == ["0 mf", "2 mf", "2 p", "4 f"])
        #expect(try hairpinRoundTrip(format, [(0, .p), (Number(0.5), .f), (Number(0.5), .p), (1, .f)]) == ["0 p", "2 f", "2 p", "4 f"])
    }

    // The last mark is written though the hairpin has reached its level already.
    @Test
    func shapes_ofBareHairpins_haveOnlyTheMarksGiven() {
        #expect(dynamicShapeSummary(DynamicMapBuilder.dynamicMap(of: [markEvent(0, .p),
                                                                      hairpinEvent(.crescendo, 0, 4),
                                                                      markEvent(8, .mf)])) == ["ramp 0 p 4 -", "mark 8 mf"])
        #expect(dynamicShapeSummary(DynamicMapBuilder.dynamicMap(of: [markEvent(0, .p),
                                                                      hairpinEvent(.crescendo, 4, 8)])) == ["mark 0 p", "ramp 4 - 8 -"])
        #expect(dynamicShapeSummary(DynamicMapBuilder.dynamicMap(of: [hairpinEvent(.crescendo, 4, 8)])) == ["ramp 4 - 8 -"])
    }
}
