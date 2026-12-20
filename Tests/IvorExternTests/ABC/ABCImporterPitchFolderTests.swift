// © 2026 John Gary Pusey (see LICENSE.md)

import IvorABC
@testable import IvorExtern
import Testing

struct ABCImporterPitchFolderTests {
    private let pitchFolder = ABC.Importer.PitchFolder()
}

// MARK: -

extension ABCImporterPitchFolderTests {
    @Test
    func clef_clefOnly_returnsClef() throws {
        let clef = try #require(ABCClef(name: .treble))

        let result = pitchFolder.clef(from: .clefOnly(clef))

        #expect(result == clef)
    }

    @Test
    func clef_empty_returnsNil() {
        #expect(pitchFolder.clef(from: .empty) == nil)
    }

    @Test
    func clef_highlandPipes_returnsNil() {
        #expect(pitchFolder.clef(from: .highlandPipes) == nil)
    }

    @Test
    func clef_highlandPipesPreset_returnsNil() {
        #expect(pitchFolder.clef(from: .highlandPipesPreset) == nil)
    }

    @Test
    func clef_standard_noClef_returnsNil() throws {
        let standard = try #require(ABCKeySignature.Standard(tonic: .c, mode: .major))

        let result = pitchFolder.clef(from: .standard(standard))

        #expect(result == nil)
    }

    @Test
    func clef_standard_returnsClef() throws {
        let clef = try #require(ABCClef(name: .bass))
        let standard = try #require(ABCKeySignature.Standard(tonic: .c,
                                                             mode: .major,
                                                             clef: clef))

        let result = pitchFolder.clef(from: .standard(standard))

        #expect(result == clef)
    }

    @Test(arguments: [(ABCPitch.Letter.b, ABCPitch.Accidental.doubleSharp, 11, ABCPitch.Letter.c, ABCPitch.Accidental.natural, 6),
                      (.f, .doubleFlat, 10, .c, .sharp, 5),
                      (.b, .doubleSharp, 2, .d, .sharp, 5),
                      (.f, .doubleFlat, 1, .e, .natural, 4),
                      (.b, .doubleSharp, 4, .f, .natural, 5),
                      (.f, .doubleFlat, 3, .f, .sharp, 4),
                      (.b, .doubleSharp, 6, .g, .natural, 5),
                      (.b, .doubleSharp, 7, .g, .sharp, 5),
                      (.b, .doubleSharp, 9, .a, .sharp, 5),
                      (.f, .doubleFlat, 8, .b, .natural, 4)])
    func foldedPitch_beyondDoubleAccidental_isRespelled(letter: ABCPitch.Letter,
                                                        accidental: ABCPitch.Accidental,
                                                        transpose: Int,
                                                        expectedLetter: ABCPitch.Letter,
                                                        expectedAccidental: ABCPitch.Accidental,
                                                        expectedOctave: UInt) throws {
        let clef = try #require(ABCClef(transpose: transpose))
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: letter, accidental: accidental, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, clef)

        #expect(folded.letter == expectedLetter)
        #expect(folded.accidental == expectedAccidental)
        #expect(folded.octave.uintValue == expectedOctave)
    }

    @Test
    func foldedPitch_beyondDoubleAccidentalFallsBackToSharps() throws {
        let clef = try #require(ABCClef(transpose: 1))
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .doubleFlat, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, clef)

        #expect(folded.letter == .b)
        #expect(folded.accidental == .natural)
        #expect(folded.octave.uintValue == 3)
    }

    @Test
    func foldedPitch_keepsOctaveOfLetterAcrossOctaveBoundary() throws {
        let octave = try #require(ABCPitch.Octave(uintValue: 3))
        let clef = try #require(ABCClef(octave: 1))
        let pitch = ABCPitch(letter: .b, accidental: .sharp, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, clef)

        #expect(folded.letter == .b)
        #expect(folded.accidental == .sharp)
        #expect(folded.octave.uintValue == 4)
    }

    @Test
    func foldedPitch_keepsWrittenSpelling() throws {
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .d, accidental: .flat, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, nil)

        #expect(folded == pitch)
    }

    @Test
    func foldedPitch_noClef_appliesNoShift() throws {
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .natural, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, nil)

        #expect(folded == pitch)
    }

    @Test
    func foldedPitch_octaveShiftKeepsSpelling() throws {
        let clef = try #require(ABCClef(ottava: .bassa))
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .e, accidental: .flat, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, clef)

        #expect(folded.letter == .e)
        #expect(folded.accidental == .flat)
        #expect(folded.octave.uintValue == 3)
    }

    @Test(arguments: [(ABCClef.Ottava?.none, 0, Int.max),     // the octaves, in semitones
                      (nil, Int.max, 1),                      // the octaves and the transposition
                      (.alta, Int.max, 0),                    // the ottava
                      (nil, Int.max, 0)])                     // the pitch
    func foldedPitch_shiftThatOverflows_throws(ottava: ABCClef.Ottava?,
                                               transpose: Int,
                                               octaves: Int) throws {
        let clef = try #require(ABCClef(ottava: ottava, transpose: transpose, octave: octaves))
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .natural, octave: octave)

        #expect(throws: ABC.Error.self) {
            try pitchFolder.foldedPitch(pitch, clef)
        }
    }

    @Test
    func foldedPitch_throwsWhenOutOfRepresentableRange() throws {
        let clef = try #require(ABCClef(octave: 1))
        let octave = try #require(ABCPitch.Octave(uintValue: 9))
        let pitch = ABCPitch(letter: .c, accidental: .natural, octave: octave)

        #expect(throws: ABC.Error.self) {
            try pitchFolder.foldedPitch(pitch, clef)
        }
    }

    @Test(arguments: [(-2, ABCPitch.Letter.c, ABCPitch.Accidental.flat, 4),      // D♭4 down a major second
                      (1, .e, .doubleFlat, 4),                                   // up a minor second
                      (3, .f, .flat, 4),                                         // up a minor third
                      (6, .g, .natural, 4),                                      // up an augmented fourth
                      (-9, .f, .flat, 3)])                                       // down a major sixth
    func foldedPitch_transposeMovesSpellingByInterval(transpose: Int,
                                                      letter: ABCPitch.Letter,
                                                      accidental: ABCPitch.Accidental,
                                                      octaveValue: UInt) throws {
        let clef = try #require(ABCClef(transpose: transpose))
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .d, accidental: .flat, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, clef)

        #expect(folded.letter == letter)
        #expect(folded.accidental == accidental)
        #expect(folded.octave.uintValue == octaveValue)
    }

    @Test
    func foldedPitch_withTransposeAndOctaveAndOttava_appliesCombinedShift() throws {
        let clef = try #require(ABCClef(ottava: .alta, transpose: 2, octave: 1))
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .natural, octave: octave)

        let folded = try pitchFolder.foldedPitch(pitch, clef)

        #expect(folded.letter == .d)
        #expect(folded.accidental == .natural)
        #expect(folded.octave.uintValue == 6)
    }

    @Test
    func resolvedAccidental_barAccidentalUsedWhenNoneWritten() throws {
        var context = ABC.Importer.Context()
        context.barAccidentals[.c] = .flat

        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .omitted, octave: octave)

        let result = pitchFolder.resolvedAccidental(for: pitch, context)

        #expect(result == .flat)
    }

    @Test
    func resolvedAccidental_defaultsToNaturalWhenNoneSet() throws {
        let context = ABC.Importer.Context()
        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .omitted, octave: octave)

        let result = pitchFolder.resolvedAccidental(for: pitch, context)

        #expect(result == .natural)
    }

    @Test
    func resolvedAccidental_keyAccidentalUsedWhenNoBarAccidental() throws {
        var context = ABC.Importer.Context()
        context.keyAccidentals[.c] = .sharp

        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .omitted, octave: octave)

        let result = pitchFolder.resolvedAccidental(for: pitch, context)

        #expect(result == .sharp)
    }

    @Test
    func resolvedAccidental_writtenAccidentalTakesPrecedence() throws {
        var context = ABC.Importer.Context()
        context.barAccidentals[.c] = .flat
        context.keyAccidentals[.c] = .natural

        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .c, accidental: .sharp, octave: octave)

        let result = pitchFolder.resolvedAccidental(for: pitch, context)

        #expect(result == .sharp)
    }

    @Test
    func resolvedWrittenPitch_leavesBarAccidentalsUnchangedWhenAccidentalOmitted() throws {
        var context = ABC.Importer.Context()
        context.keyAccidentals[.f] = .sharp

        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .f, accidental: .omitted, octave: octave)

        let resolved = pitchFolder.resolvedWrittenPitch(pitch, &context)

        #expect(resolved.accidental == .sharp)
        #expect(context.barAccidentals[.f] == nil)
    }

    @Test
    func resolvedWrittenPitch_recordsWrittenAccidentalInBarAccidentals() throws {
        var context = ABC.Importer.Context()

        let octave = try #require(ABCPitch.Octave(uintValue: 4))
        let pitch = ABCPitch(letter: .f, accidental: .sharp, octave: octave)

        let resolved = pitchFolder.resolvedWrittenPitch(pitch, &context)

        #expect(resolved.accidental == .sharp)
        #expect(context.barAccidentals[.f] == .sharp)
    }
}
