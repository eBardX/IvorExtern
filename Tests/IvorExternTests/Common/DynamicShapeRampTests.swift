// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers
import XestiTools

struct DynamicShapeRampTests {
}

// MARK: -

extension DynamicShapeRampTests {
    @Test
    func init_storesValues() {
        let ramp = DynamicShape.Ramp(direction: .diminuendo,
                                     end: scoreTime(2),
                                     endMark: .init(.p),
                                     start: scoreTime(1),
                                     startMark: nil,
                                     words: "dim.")

        #expect(ramp.direction == .diminuendo)
        #expect(ramp.end == scoreTime(2))
        #expect(ramp.endMark == .init(.p))
        #expect(ramp.start == scoreTime(1))
        #expect(ramp.startMark == nil)
        #expect(ramp.words == "dim.")
    }

    @Test
    func words_ofAHairpin_areNil() throws {
        let map = DynamicMapBuilder.dynamicMap(of: [markEvent(0, .p), hairpinEvent(.crescendo, 0, 1), markEvent(1, .f)])
        let ramp = try #require(dynamicRamps(map).first)

        #expect(ramp.direction == .crescendo)
        #expect(ramp.words == nil)
    }

    @Test
    func words_ofAWrittenChange_areKept() throws {
        let map = DynamicMapBuilder.dynamicMap(of: [markEvent(0, .p), wordsEvent("cresc.", .crescendo, 0), markEvent(1, .f)])
        let ramp = try #require(dynamicRamps(map).first)

        #expect(ramp.direction == .crescendo)
        #expect(ramp.startMark == .init(.p))
        #expect(ramp.endMark == .init(.f))
        #expect(ramp.words == "cresc.")
    }

    // The levels have been changed since the words were read.
    @Test
    func words_thatSayTheOtherWay_areDropped() throws {
        var map = DynamicMap<ScoreTime>()

        map.insert(time: .zero,
                   dynamic: .p,
                   extras: Extras(elements: [Extra(name: Extra.dynamicWords.name, values: [.string("dim.")])]))
        map.insert(time: scoreTime(1), dynamic: .f)

        let ramp = try #require(dynamicRamps(map).first)

        #expect(ramp.direction == .crescendo)
        #expect(ramp.words == nil)
    }

    @Test
    func write_words_areHairpinsInABCAndGuido() throws {
        let work = try readMusicXMLText(musicXMLDocument([dynamicQuarters(["p cresc.", "", "f", ""])]))

        #expect(try writeGuido(work).contains("\\crescendo"))
        #expect(try writeABC(work).contains("!crescendo(!"))
    }
}
