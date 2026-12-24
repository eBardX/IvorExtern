// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct PlayedLevelFunctionsTests {
}

// MARK: -

extension PlayedLevelFunctionsTests {
    // Only the first level is that of the note it's at.
    @Test
    func markingPlayedLevels_leavesOtherLevelsAlone() throws {
        let velocity = Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(64)])])
        let played = try #require(Dynamic(numberValue: Number(64.0 / 127)))
        let part = Part(name: "P",
                        noteTable: quarterNotes([.c4, .d4], extras: velocity),
                        dynamicMap: makeDynamicMap([(0, played), (Number(numerator: 1, denominator: 4), .p)]))
        let marks = markingPlayedLevels(of: part).dynamicMap.map { stringValue($0.extras, .dynamicMark) }

        #expect(marks == ["", nil])
    }

    @Test
    func markingPlayedLevels_noVelocities_changesNothing() throws {
        let level = try #require(Dynamic(numberValue: Number(64.0 / 127)))
        let part = Part(name: "P", noteTable: quarterNotes([.c4]), dynamicMap: makeDynamicMap([(0, level)]))

        #expect(markingPlayedLevels(of: part).dynamicMap.map(\.extras) == [nil])
    }

    @Test
    func write_playedLevels_haveNoMarks() throws {
        let velocity = Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(64)])])
        let played = try #require(Dynamic(numberValue: Number(64.0 / 127)))
        let work = standardScoreWork(parts: [Part(name: "P",
                                                  noteTable: quarterNotes([.c4], extras: velocity),
                                                  dynamicMap: makeDynamicMap([(0, played)]))])

        #expect(try !writeMusicXML(work).contains("dynamics"))
        #expect(try !writeABC(work).contains("!mp!"))
        #expect(try !writeGuido(work).contains(#"\int"#))
    }
}
