// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct MusicXMLKeyPlacementTests {
}

// MARK: -

extension MusicXMLKeyPlacementTests {
    @Test
    func placeMusicXMLKeys_atABarLine_goesInThatBar() throws {
        let work = try transposingWork([(0, .flute), (1, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c5, .d5, .e5, .f5, .g4])
        let part = try #require(standardScoreParts(of: work)?.first)
        let bars = try exportBars(meterTable(summary: ["0 4/4"]), through: scoreTime(8, 4))
        let placement = placeMusicXMLKeys(work.writtenPitchMap(for: part), in: bars)

        #expect(placement.barKeys.mapValues(musicXMLKeyDescription) == [0: "0", 1: "2"])
        #expect(placement.barTransposes.keys.sorted() == [1])
        #expect(placement.midBarKeys.isEmpty)
    }

    @Test
    func placeMusicXMLKeys_inTheMiddleOfABar_getsItemsOfItsOwn() throws {
        let work = try keyedStandardWork(keyTable([(0, key(0)), (Number(numerator: 1, denominator: 2), key(2))]), pitches: [.c4, .d4, .e4, .f4])
        let part = try #require(standardScoreParts(of: work)?.first)
        let bars = try exportBars(meterTable(summary: ["0 4/4"]), through: scoreTime(4, 4))
        let placement = placeMusicXMLKeys(work.writtenPitchMap(for: part), in: bars)

        #expect(placement.barKeys.keys.sorted() == [0])
        #expect(placement.barTransposes.isEmpty)
        #expect(placement.midBarKeys.keys.sorted() == [scoreTime(1, 2)])
    }
}
