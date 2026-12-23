// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct MusicXMLHarpFunctionsTests {
}

// MARK: -

extension MusicXMLHarpFunctionsTests {
    @Test
    func convertToHarpMuffle_noDamp_isNil() {
        let direction = MXLDirection(kind: [MXLDirection.Kind(content: .words(MXLFormattedTextID(value: "D3")))])

        #expect(convertToHarpMuffle(direction) == nil)
    }

    @Test(arguments: [("<damp-all/>", nil, "all"),
                      ("<damp/>", nil, "bass"),
                      ("<damp/>", "C2–G2", "C2–G2"),
                      ("<damp/>", "A3 D3", "D3 A3"),
                      ("<damp/>", "dolce", "bass"),
                      ("<damp/>", "all", "bass")])
    func convertToHarpMuffle_readsEachMark(mark: String,
                                           words: String?,
                                           muffle: String) throws {
        let types = "<direction-type>\(mark)</direction-type>" + (words.map { "<direction-type><words>\($0)</words></direction-type>" } ?? "")
        let direction = try #require(directions(in: parseMusicXMLScore(musicXMLDocument([["<direction>\(types)</direction>"]]))).first)

        #expect(convertToHarpMuffle(direction)?.description == muffle)
    }

    @Test
    func convertToHarpPedalChanges_diagram_skipsOddAlters() {
        let harpPedals = MXLHarpPedals(pedalTuning: [MXLPedalTuning(pedalStep: .d, pedalAlter: -1),
                                                     MXLPedalTuning(pedalStep: .c, pedalAlter: 1),
                                                     MXLPedalTuning(pedalStep: .b, pedalAlter: 0),
                                                     MXLPedalTuning(pedalStep: .e, pedalAlter: 0.5),
                                                     MXLPedalTuning(pedalStep: .f, pedalAlter: 2)])

        #expect(convertToHarpPedalChanges(harpPedals) == HarpPedals.Changes([.d: .flat, .c: .sharp, .b: .natural]))
    }

    @Test(arguments: [("E♭ F♯\nC♮", true),
                      ("Eb, f#", true),
                      ("D♮", true),
                      ("A", false),
                      ("G\nD", false),
                      ("dolce", false),
                      ("C♯ C♭", false),
                      ("", false)])
    func convertToHarpPedalChanges_text(text: String,
                                        isChanges: Bool) {
        #expect((convertToHarpPedalChanges(text: text) != nil) == isChanges)
    }

    @Test
    func makeHarpMuffleTable_inTimeOrder() throws {
        let table = try makeHarpMuffleTable([(scoreTime: scoreTime(1), muffle: .all),
                                             (scoreTime: .zero, muffle: HarpMuffle(parsing: "D3")),
                                             (scoreTime: scoreTime(1), muffle: .bassWire)])

        #expect(table.map(\.time) == [.zero, scoreTime(1), scoreTime(1)])
        #expect(table.map(\.muffle.description) == ["D3", "all", "bass"])
    }

    @Test
    func makeHarpPedalTable_foldsInTimeOrder() {
        let table = makeHarpPedalTable([(scoreTime: .zero, changes: HarpPedals.Changes([.d: .natural]), isDiagram: true),
                                        (scoreTime: scoreTime(2), changes: HarpPedals.Changes([.c: .sharp]), isDiagram: false),
                                        (scoreTime: scoreTime(1), changes: HarpPedals.Changes([.d: .flat]), isDiagram: false)])

        #expect(harpPedalSummary(table) == ["0 ---|----", "1 ^--|----", "2 ^v-|----"])
    }

    @Test
    func makeHarpPedalTable_partialDiagram_keepsTheOtherPedals() {
        let table = makeHarpPedalTable([(scoreTime: .zero, changes: HarpPedals.Changes([.b: .flat]), isDiagram: true),
                                        (scoreTime: scoreTime(1), changes: HarpPedals.Changes([.e: .flat]), isDiagram: true),
                                        (scoreTime: scoreTime(2), changes: HarpPedals.Changes([.e: .flat]), isDiagram: true)])

        #expect(harpPedalSummary(table) == ["0 --^|----", "1 --^|^---"])
    }

    @Test
    func makeHarpPedalTable_textBeforeADiagram_isIgnored() {
        let table = makeHarpPedalTable([(scoreTime: .zero, changes: HarpPedals.Changes([.c: .sharp]), isDiagram: false),
                                        (scoreTime: scoreTime(1), changes: HarpPedals.Changes([.d: .flat]), isDiagram: true),
                                        (scoreTime: scoreTime(2), changes: HarpPedals.Changes([.f: .sharp]), isDiagram: false)])

        #expect(harpPedalSummary(table) == ["1 ^--|----", "2 ^--|-v--"])
    }

    @Test
    func makeMusicXMLHarpMuffleDirections_writesEachFlavor() throws {
        var table = HarpMuffleTable<ScoreTime>()

        table.insert(time: .zero, muffle: .all)
        table.insert(time: scoreTime(1), muffle: .bassWire)
        try table.insert(time: scoreTime(2), muffle: HarpMuffle(parsing: "C2–G2"))

        let directions = makeMusicXMLHarpMuffleDirections(table, staff: MXLStaff(uintValue: 2))

        #expect(directions.map(\.0) == [.zero, scoreTime(1), scoreTime(2)])
        #expect(directions.map { convertToHarpMuffle($0.1)?.description } == ["all", "bass", "C2–G2"])
        #expect(directions.allSatisfy { $0.1.placement == .below && $0.1.staff?.uintValue == 2 })
    }

    @Test
    func makeMusicXMLHarpPedalDirections_emptyTable_writesNothing() {
        #expect(makeMusicXMLHarpPedalDirections(HarpPedalTable(), keyTimes: [.zero], staff: nil).isEmpty)
    }

    @Test
    func makeMusicXMLHarpPedalDirections_firstEntry_isADiagram() throws {
        let table = try harpPedalTable([(.zero, "--^|^--^")])
        let directions = makeMusicXMLHarpPedalDirections(table, keyTimes: [], staff: nil)

        #expect(directions.map { harpPedalDirectionSummary($0.0, $0.1) } == ["0 diagram --^|^--^"])
        #expect(directions.allSatisfy { $0.1.placement == .below && $0.1.staff == nil })
    }

    @Test
    func makeMusicXMLHarpPedalDirections_keyChanges_writeDiagrams() throws {
        let table = try harpPedalTable([(scoreTime(1), "---|----"),
                                        (scoreTime(2), "-v-|----"),
                                        (scoreTime(3), "-v-|-v--")])
        let directions = makeMusicXMLHarpPedalDirections(table,
                                                         keyTimes: [.zero, scoreTime(2), scoreTime(5, 2)],
                                                         staff: nil)

        #expect(directions.map { harpPedalDirectionSummary($0.0, $0.1) } == ["1 diagram ---|----",
                                                                             "2 diagram -v-|----",
                                                                             "2 1/2 diagram -v-|----",
                                                                             "3 text F♯"])
    }

    @Test
    func makeMusicXMLHarpPedalDirections_laterEntries_areChangeTextRightFootFirst() throws {
        let table = try harpPedalTable([(.zero, "---|----"),
                                        (scoreTime(1), "-v-|^v--"),
                                        (scoreTime(2), "-v-|^v-^"),
                                        (scoreTime(3), "^v-|^v-^")])
        let directions = makeMusicXMLHarpPedalDirections(table, keyTimes: [], staff: nil)

        #expect(directions.map { harpPedalDirectionSummary($0.0, $0.1) } == ["0 diagram ---|----",
                                                                             "1 text E♭ F♯\nC♯",
                                                                             "2 text A♭",
                                                                             "3 text D♭"])
    }

    @Test
    func makeMusicXMLHarpPedalDirections_staff_isWritten() throws {
        let table = try harpPedalTable([(.zero, "---|----"), (scoreTime(1), "-v-|----")])
        let directions = makeMusicXMLHarpPedalDirections(table, keyTimes: [], staff: MXLStaff(uintValue: 2))

        #expect(directions.map { $0.1.staff?.uintValue } == [2, 2])
    }
}
