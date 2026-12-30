// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

struct ABCImporterTablesTests {
}

// MARK: -

extension ABCImporterTablesTests {
    @Test
    func makeKeyTable_atOrAfterTheEnd_isDropped() throws {
        var context = ABC.Importer.Context()

        context.keyEvents = try [(scoreTime(0), key(0)), (scoreTime(1, 2), key(1)), (scoreTime(1), key(2))]
        context.advance(ScoreDuration(1))

        #expect(ABC.Importer.makeKeyTable(context).map(\.time) == [scoreTime(0), scoreTime(1, 2)])
    }

    @Test
    func makeKeyTable_noMusic_keepsTheKeyAtZero() throws {
        var context = ABC.Importer.Context()

        context.keyEvents = try [(scoreTime(0), key(1))]

        #expect(ABC.Importer.makeKeyTable(context).map(\.time) == [scoreTime(0)])
    }

    @Test
    func makeKeyTable_noVoice_isEmpty() {
        #expect(ABC.Importer.makeKeyTable(nil).isEmpty)
    }

    // The bar line that closes the tune starts no bar.
    @Test
    func makeMeterTable_atOrAfterTheEnd_isDropped() {
        var context = ABC.Importer.Context()

        context.barlines = [(scoreTime(0), meter("2/4"), nil),
                            (scoreTime(1, 2), meter("3/4"), nil),
                            (scoreTime(1), meter("3/4"), nil)]
        context.advance(ScoreDuration(1))

        let table = ABC.Importer.makeMeterTable(context)

        #expect(table.map(\.scoreTime) == [scoreTime(0), scoreTime(1, 2)])
        #expect(table.map(\.meter) == [meter("2/4"), meter("3/4")])
    }

    @Test
    func makeMeterTable_noMusic_keepsTheMeterAtZero() {
        var context = ABC.Importer.Context()

        context.barlines = [(scoreTime(0), meter("3/4"), nil)]

        #expect(ABC.Importer.makeMeterTable(context).map(\.meter) == [meter("3/4")])
    }

    @Test
    func makeMeterTable_noVoice_isEmpty() {
        #expect(ABC.Importer.makeMeterTable(nil).isEmpty)
    }
}
