// © 2025–2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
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

    // A beam inside another only divides it.
    @Test
    func endBeam_nested_recordsOnlyTheOutermost() {
        var context = Guido.Importer.Context()

        context.openBeams = [(ident: GMNTag.Ident(uintValue: 1), attacks: []), (ident: GMNTag.Ident(uintValue: 2), attacks: [])]
        context.recordBeamedNote()
        context.endBeam(GMNTag.Ident(uintValue: 2))

        #expect(context.beamGroups.isEmpty)

        context.endBeam(GMNTag.Ident(uintValue: 1))

        #expect(context.beamGroups.map(\.attacks) == [[.zero]])
        #expect(context.openBeams.isEmpty)
    }

    @Test
    func endBeam_noneOpen_changesNothing() {
        var context = Guido.Importer.Context()

        context.endBeam(nil)

        #expect(context.beamGroups.isEmpty)
    }

    @Test
    func endBeam_unknownIdent_endsTheLast() {
        var context = Guido.Importer.Context()

        context.openBeams = [(ident: GMNTag.Ident(uintValue: 1), attacks: [.zero])]
        context.endBeam(GMNTag.Ident(uintValue: 7))

        #expect(context.beamGroups.map(\.attacks) == [[.zero]])
    }

    @Test
    func init_defaultState() {
        let context = Guido.Importer.Context()

        #expect(context.currentScoreTime == .zero)
        #expect(context.noteTable.isEmpty)
        #expect(context.sustainTable.isEmpty)
    }

    // Known to have flags only after a `\beamsOff`.
    @Test
    func recordBeamedNote_outsideABeam_recordsOnlyFlags() {
        var context = Guido.Importer.Context()

        context.recordBeamedNote()

        #expect(context.beamGroups.isEmpty)

        context.joinsNoBeams = true
        context.recordBeamedNote()

        #expect(context.beamGroups.map(\.attacks) == [[.zero]])
    }
}
