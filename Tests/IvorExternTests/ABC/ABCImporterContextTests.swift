// © 2025–2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

struct ABCImporterContextTests {
}

// MARK: -

extension ABCImporterContextTests {
    @Test
    func advance_incrementsCurrentScoreTime() {
        var context = ABC.Importer.Context()

        context.advance(ScoreDuration(1))

        #expect(context.currentScoreTime == ScoreTime(1))
    }

    @Test
    func init_defaultState() {
        let context = ABC.Importer.Context()

        #expect(context.currentScoreTime == .zero)
        #expect(context.noteTable.isEmpty)
        #expect(context.sustainTable.isEmpty)
        #expect(context.unitNoteLength == (1, 8))
    }

    @Test
    func init_unitNoteLength_usesProvidedValue() {
        let context = ABC.Importer.Context(unitNoteLength: (1, 4))

        #expect(context.unitNoteLength == (1, 4))
    }

    @Test
    func recordBeamedNote_startsAGroupAfterEachBreak() {
        var context = ABC.Importer.Context()

        context.recordBeamedNote(at: scoreTime(0))
        context.recordBeamedNote(at: scoreTime(1, 8))
        context.endsBeam = true
        context.recordBeamedNote(at: scoreTime(1, 4))

        #expect(context.beamGroups == [0: [[scoreTime(0), scoreTime(1, 8)], [scoreTime(1, 4)]]])
        #expect(!context.endsBeam)
    }

    @Test
    func switchOverlay_keepsEachVoicesBeamsApart() {
        var context = ABC.Importer.Context()

        context.recordBeamedNote(at: scoreTime(0))
        context.switchOverlay(to: 1)

        #expect(context.endsBeam)

        context.recordBeamedNote(at: scoreTime(0))
        context.switchOverlay(to: 0)
        context.recordBeamedNote(at: scoreTime(1, 4))

        #expect(context.beamGroups == [0: [[scoreTime(0)], [scoreTime(1, 4)]], 1: [[scoreTime(0)]]])
    }
}
