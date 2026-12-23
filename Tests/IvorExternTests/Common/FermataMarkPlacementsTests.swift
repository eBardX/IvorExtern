// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers
import XestiTools

struct FermataMarkPlacementsTests {
}

// MARK: -

extension FermataMarkPlacementsTests {
    @Test
    func init_dropsCaesurasStrayMarksAndExecutions() throws {
        var markTable = MarkTable<ScoreTime>()
        let stretch = try #require(FermataStretch(numberValue: 2))
        let held = Fermata<ScoreTime>(execution: FermataExecution(hold: .stretch(stretch)))

        markTable.insert(time: scoreTime(1, 8), mark: .caesura(nil))
        try markTable.insert(time: scoreTime(1, 8), mark: .fermata(Fermata(), span: #require(PositiveDuration(dur(1, 16)))))
        try markTable.insert(time: 0, mark: .fermata(held, span: #require(PositiveDuration(dur(1, 4)))))

        var reported: [ExternWarning.Kind] = []
        let placements = FermataMarkPlacements(markTable,
                                               sliceStarts: [0, scoreTime(1, 4)],
                                               barTimes: []) { reported.append($0) }

        #expect(placements.atStart == [0: held])
        #expect(placements.beforeBar.isEmpty)
        #expect(reported.sorted { $0.rawValue < $1.rawValue } == [.droppedCaesura, .droppedExecution, .droppedFermata])
    }

    @Test
    func init_keepsCaesuras_dropsOnlyTheirExecutions() {
        var markTable = MarkTable<ScoreTime>()

        markTable.insert(time: scoreTime(1, 4), mark: .caesura(nil))
        markTable.insert(time: scoreTime(1, 2), mark: .caesura(CaesuraExecution()))

        var reported: [ExternWarning.Kind] = []
        let placements = FermataMarkPlacements(markTable,
                                               sliceStarts: [],
                                               barTimes: [],
                                               keepsCaesuras: true) { reported.append($0) }

        #expect(placements.caesuras == [scoreTime(1, 4), scoreTime(1, 2)])
        #expect(reported == [.droppedExecution])
    }

    @Test
    func init_placesEachMarkBeforeItsBarLineOrAtItsStart() throws {
        var markTable = MarkTable<ScoreTime>()
        let short = Fermata<ScoreTime>(shape: .short)

        try markTable.insert(time: scoreTime(3, 4), mark: .fermata(Fermata(), span: #require(PositiveDuration(dur(1, 4)))))
        try markTable.insert(time: scoreTime(5, 4), mark: .fermata(short, span: #require(PositiveDuration(dur(1, 4)))))

        var reported: [ExternWarning.Kind] = []
        let placements = FermataMarkPlacements(markTable,
                                               sliceStarts: [0, scoreTime(3, 4), scoreTime(5, 4)],
                                               barTimes: [scoreTime(1, 1)]) { reported.append($0) }

        #expect(placements.beforeBar == [scoreTime(1, 1): Fermata()])
        #expect(placements.atStart == [scoreTime(5, 4): short])
        #expect(reported.isEmpty)
    }
}
