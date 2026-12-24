// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct MusicXMLExporterDynamicsTests {
}

// MARK: -

extension MusicXMLExporterDynamicsTests {
    @Test
    func makeDynamicsDirection_betweenStandardLevels_hasTheExactLevelBesideIt() throws {
        let level = try DynamicShape.Level(#require(Dynamic(plain: "0.45")))
        let direction = MusicXML.Exporter.makeDynamicsDirection(level, mark: nil)

        #expect(notatedDynamicsText(direction) == "mp")
        #expect(direction.sound?.dynamics == 63.5)
    }

    @Test
    func makeDynamicsDirection_mark_hasItsLevelOnlyIfItSaysAnother() {
        #expect(MusicXML.Exporter.makeDynamicsDirection(.init(.f), mark: "sfz").sound == nil)
        #expect(MusicXML.Exporter.makeDynamicsDirection(.init(.p), mark: "fp").sound == nil)
        #expect(MusicXML.Exporter.makeDynamicsDirection(.init(.mf), mark: "fp").sound?.dynamics == 84.67)
    }

    @Test
    func makeDynamicsDirection_standardLevel_hasNoSound() {
        let direction = MusicXML.Exporter.makeDynamicsDirection(.init(.p), mark: nil)

        #expect(notatedDynamicsText(direction) == "p")
        #expect(direction.sound == nil)
    }

    @Test
    func makeRampItems_nothingToWrite_isEmpty() {
        #expect(MusicXML.Exporter.makeRampItems(level: nil, content: nil).isEmpty)
    }

    @Test
    func roundTrip_betweenStandardLevels_keepsTheLevels() throws {
        let levels = try ["0.42", "0.44", "0.72"].map { try #require(Dynamic(plain: $0)) }
        let quarter = Number(numerator: 1, denominator: 4)
        let map = makeDynamicMap([(0, levels[0]), (quarter, levels[0]), (quarter, levels[1]), (3 * quarter, levels[2])])
        let part = Part(name: "P", noteTable: quarterNotes([.c4, .d4, .e4, .f4]), dynamicMap: map)
        let text = try writeMusicXML(standardScoreWork(parts: [part]))
        let back = try #require(musicXMLImportedParts(text).first).dynamicMap

        // The second level is still nearest to p, so that isn't written twice.
        #expect(text.matches(of: /<p *\/>/).count == 1)
        #expect(Set(back.map(\.time)) == Set(map.map(\.time)))
        #expect(map.map(\.time).allSatisfy { abs(back[$0].doubleValue - map[$0].doubleValue) < 0.0005 })
    }

    // As a diminuendo to nothing, then `pp`.
    @Test
    func roundTrip_markWhereARampEndsAtAnotherLevel_lasts() throws {
        let half = Number(numerator: 1, denominator: 2)
        let part = Part(name: "P",
                        noteTable: quarterNotes([.c4, .d4, .e4, .f4]),
                        dynamicMap: makeDynamicMap([(0, .p), (half, .pppp), (half, .pp)]))
        let back = try #require(musicXMLImportedParts(writeMusicXML(standardScoreWork(parts: [part]))).first).dynamicMap

        #expect(back[scoreTime(1, 2)] == .pp)
        #expect(back[scoreTime(3, 4)] == .pp)
        #expect(back[scoreTime(1, 4)] < .p)
    }
}
