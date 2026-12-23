// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing

// Harp pedals and muffles, which Guido has no sign for, written as `\text` tags.
struct GuidoExporterHarpTests {
}

// MARK: -

extension GuidoExporterHarpTests {
    @Test
    func convert_harpPedalChangesOnBothFeet_joinTheirLines() throws {
        let work = try harpWork(harpPedalTable([(.zero, "---|----"), (scoreTime(1, 2), "-v-|v---")]))

        #expect(try textTags(in: Guido.Exporter().convert(work)).last == "E♯ / C♯")
    }

    @Test
    func convert_harpPedalsAndMuffles_areTextTags() throws {
        var work = try harpWork(harpPedalTable([(.zero, "---|----"), (scoreTime(1, 2), "-v-|----")]))

        _ = try work.modifyPart(work.partIDs[0], as: Part<ScoreTime, Pitch>.self) {
            $0.harpMuffles.insert(time: scoreTime(1, 4), muffle: .all)
        }

        #expect(try textTags(in: Guido.Exporter().convert(work)) == ["D♮ C♮ B♮ | E♮ F♮ G♮ A♮", "damp all", "C♯"])
    }

    @Test
    func convert_noHarpPedals_writesNoText() throws {
        #expect(try textTags(in: Guido.Exporter().convert(harpWork(HarpPedalTable()))).isEmpty)
    }
}
