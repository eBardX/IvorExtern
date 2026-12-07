// © 2026 John Gary Pusey (see LICENSE.md)

import IvorABC
@testable import IvorExtern
import Testing

struct ABCImporterWalkerTranspositionTests {
}

// MARK: -

extension ABCImporterWalkerTranspositionTests {
    @Test
    func soundingPitch_noClef_isTheWrittenPitch() throws {
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let written = ABCPitch(letter: .f, accidental: .sharp, octave: octave)

        let sounding = try ABC.Importer.Walker().soundingPitch(written, ABC.Importer.Context())

        #expect(sounding == written)
    }

    @Test
    func soundingPitch_octaveUnderATransposingClef_foldsInFirst() throws {
        var context = ABC.Importer.Context()
        let octave = try #require(ABCPitch.Octave(uintValue: 4))

        context.activeClef = try #require(ABCClef(transpose: -2, octave: 1))

        let sounding = try ABC.Importer.Walker().soundingPitch(ABCPitch(letter: .d, accidental: .natural, octave: octave),
                                                               context)

        #expect(sounding.letter == .c)
        #expect(sounding.accidental == .natural)
        #expect(sounding.octave.uintValue == 5)
    }

    @Test
    func soundingPitch_transposingClef_readsBackAtConcertPitch() throws {
        var context = ABC.Importer.Context()
        let octave = try #require(ABCPitch.Octave(uintValue: 4))

        context.activeClef = try #require(ABCClef(transpose: -2))

        let sounding = try ABC.Importer.Walker().soundingPitch(ABCPitch(letter: .e, accidental: .natural, octave: octave),
                                                               context)

        #expect(sounding.letter == .d)
        #expect(sounding.accidental == .natural)
        #expect(sounding.octave.uintValue == 4)
    }
}
