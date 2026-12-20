// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import IvorTuning
import Testing

struct MusicXMLImporterWalkerTranspositionTests {
}

// MARK: -

extension MusicXMLImporterWalkerTranspositionTests {
    @Test
    func activeTranspose_noTranspose_isNil() throws {
        let context = MusicXML.Importer.Context()

        #expect(try MusicXML.Importer.Walker.activeTranspose(for: mxlRestNote(staff: 1),
                                                             in: context) == nil)
    }

    @Test
    func activeTranspose_otherStaff_fallsBackToThePartWideTranspose() throws {
        var context = MusicXML.Importer.Context()

        context.transposes[nil] = mxlTranspose(chromatic: -3)
        context.transposes[2] = mxlTranspose(chromatic: -2, staff: 2)

        let transpose = try MusicXML.Importer.Walker.activeTranspose(for: mxlRestNote(staff: 1),
                                                                     in: context)

        #expect(transpose?.content.chromatic == -3)
    }

    @Test
    func activeTranspose_ownStaff_winsOverThePartWideTranspose() throws {
        var context = MusicXML.Importer.Context()

        context.transposes[nil] = mxlTranspose(chromatic: -3)
        context.transposes[2] = mxlTranspose(chromatic: -2, staff: 2)

        let transpose = try MusicXML.Importer.Walker.activeTranspose(for: mxlRestNote(staff: 2),
                                                                     in: context)

        #expect(transpose?.content.chromatic == -2)
    }

    @Test
    func soundingPitch_double_above_movesUpAnOctave() throws {
        var context = MusicXML.Importer.Context()
        let octave = try #require(MXLOctave(uintValue: 4))

        context.transposes[nil] = mxlTranspose(chromatic: -2, diatonic: -1, double: MXLDouble(isAbove: true))

        let sounding = try MusicXML.Importer.Walker().soundingPitch(MXLPitch(step: .d, octave: octave),
                                                                    for: mxlRestNote(),
                                                                    in: context,
                                                                    label: "note")

        #expect(sounding == "C5")
    }

    @Test
    func soundingPitch_double_movesDownAnOctave() throws {
        var context = MusicXML.Importer.Context()
        let octave = try #require(MXLOctave(uintValue: 4))

        context.transposes[nil] = mxlTranspose(chromatic: -2, diatonic: -1, double: MXLDouble())

        let sounding = try MusicXML.Importer.Walker().soundingPitch(MXLPitch(step: .d, octave: octave),
                                                                    for: mxlRestNote(),
                                                                    in: context,
                                                                    label: "note")

        #expect(sounding == "C3")
    }

    @Test
    func soundingPitch_double_outOfRange_throws() throws {
        var context = MusicXML.Importer.Context()
        let octave = try #require(MXLOctave(uintValue: 9))

        context.transposes[nil] = mxlTranspose(chromatic: -2, diatonic: -1, double: MXLDouble(isAbove: true))

        #expect(throws: MusicXML.Error.self) {
            try MusicXML.Importer.Walker().soundingPitch(MXLPitch(step: .g, octave: octave),
                                                         for: mxlRestNote(),
                                                         in: context,
                                                         label: "note")
        }
    }

    @Test
    func soundingPitch_microtonalTranspose_usesTheTransposer() throws {
        var context = MusicXML.Importer.Context()
        let octave = try #require(MXLOctave(uintValue: 4))

        context.transposes[nil] = mxlTranspose(chromatic: 0.5)

        let sounding = try MusicXML.Importer.Walker().soundingPitch(MXLPitch(step: .c, alter: -0.5, octave: octave),
                                                                    for: mxlRestNote(),
                                                                    in: context,
                                                                    label: "note")

        #expect(sounding == "C4")
    }

    @Test
    func soundingPitch_noTranspose_isTheWrittenPitch() throws {
        let context = MusicXML.Importer.Context()
        let octave = try #require(MXLOctave(uintValue: 4))

        let sounding = try MusicXML.Importer.Walker().soundingPitch(MXLPitch(step: .f, alter: 1, octave: octave),
                                                                    for: mxlRestNote(),
                                                                    in: context,
                                                                    label: "note")

        #expect(sounding == "F#4")
    }

    @Test
    func soundingPitch_wholeSemitones_readsBackAtConcertPitch() throws {
        var context = MusicXML.Importer.Context()
        let octave = try #require(MXLOctave(uintValue: 4))

        context.transposes[nil] = mxlTranspose(chromatic: -2, diatonic: -1)

        let sounding = try MusicXML.Importer.Walker().soundingPitch(MXLPitch(step: .e, octave: octave),
                                                                    for: mxlRestNote(),
                                                                    in: context,
                                                                    label: "note")

        #expect(sounding == "D4")
    }
}
