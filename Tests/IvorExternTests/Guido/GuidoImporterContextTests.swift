// © 2025–2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

struct GuidoImporterContextTests {
}

// MARK: -

extension GuidoImporterContextTests {
    @Test
    func advance_incrementsCurrentScoreTime() {
        var context = Guido.Importer.Context()

        context.advance(ScoreDuration(1))

        #expect(context.currentScoreTime == ScoreTime(1))
    }

    @Test
    func init_defaultState() {
        let context = Guido.Importer.Context()

        #expect(context.currentScoreTime == .zero)
        #expect(context.noteTable.isEmpty)
        #expect(context.sustainTable.isEmpty)
    }
}
