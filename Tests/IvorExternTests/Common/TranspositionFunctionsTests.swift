// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct TranspositionFunctionsTests {
}

// MARK: -

extension TranspositionFunctionsTests {
    @Test(arguments: [("-M2", "Instrument in B♭"),
                      ("-M9", "Instrument in B♭"),
                      ("-m3", "Instrument in A"),
                      ("+m3", "Instrument in E♭"),
                      ("-P8", "Instrument in C")])
    func instrumentName_isItsSoundingC(transposition: String,
                                       expected: String) throws {
        #expect(try instrumentName(transposition: Instrument.Transposition(stringValue: transposition)) == expected)
        #expect(InstrumentCatalog.match(names: [expected], soundID: nil, transposition: nil) == nil)
    }

    @Test
    func instrumentName_noTransposition_isVanilla() {
        #expect(instrumentName(transposition: nil) == Instrument.vanilla.name)
    }

    @Test(arguments: [(-1, -2, 0, "-M2"), (0, 1, 0, "+A1"), (-1, -2, -1, "-M9"), (-3, -5, 0, "-P4"), (0, 0, 0, nil), (1, -1, 0, nil), (0, 5, 0, nil)])
    func makeTransposition_diatonicChromatic(diatonic: Int,
                                             chromatic: Int,
                                             octaves: Int,
                                             expected: String?) {
        #expect(makeTransposition(diatonic: diatonic, chromatic: chromatic, octaves: octaves)?.stringValue == expected)
    }

    @Test(arguments: [(-3, "-m3"), (-12, "-P8"), (6, "+A4"), (-14, "-M9")])
    func makeTransposition_noDiatonic_spellsFromTheSemitones(chromatic: Int,
                                                             expected: String) {
        #expect(makeTransposition(diatonic: nil, chromatic: chromatic)?.stringValue == expected)
    }

    @Test(arguments: [(1, "+m2"), (2, "+M2"), (-3, "-m3"), (6, "+A4"), (7, "+P5"), (11, "+M7"), (12, "+P8"), (-14, "-M9")])
    func makeTransposition_semitones(semitones: Int,
                                     expected: String) {
        #expect(makeTransposition(semitones: semitones)?.stringValue == expected)
    }

    @Test
    func makeTransposition_semitones_zeroIsNil() {
        #expect(makeTransposition(semitones: 0) == nil)
    }

    @Test(arguments: [("C", nil), ("B&", "-M2"), ("A", "-m3"), ("C#", "-d8"), ("C&", "-A1"), ("F#", "-d5")])
    func makeTransposition_soundingPitchClass(name: String,
                                              expected: String?) throws {
        let pitchClass = try #require(convertToPitchClass(transp: name))

        #expect(makeTransposition(soundingPitchClass: pitchClass)?.stringValue == expected)
    }

    @Test(arguments: [("-M2", "B&"), ("-m3", "A"), ("-P5", "F"), ("-M6", "E&"), ("-P8", nil), ("+P8", nil), ("-M9", nil), ("+M2", nil)])
    func soundingPitchClass_forTransp(transposition: String,
                                      expected: String?) throws {
        let value = try Instrument.Transposition(stringValue: transposition)

        #expect(soundingPitchClass(value).map(convertToGuidoTransp) == expected)
    }

    @Test(arguments: [("-M2", -1, -2, 0), ("+P8", 0, 0, 1), ("-M9", -1, -2, -1), ("-P5", -4, -7, 0)])
    func transpositionComponents(transposition: String,
                                 diatonic: Int,
                                 chromatic: Int,
                                 octaves: Int) throws {
        let components = try IvorExtern.transpositionComponents(Instrument.Transposition(stringValue: transposition))

        #expect(components.diatonic == diatonic)
        #expect(components.chromatic == chromatic)
        #expect(components.octaves == octaves)
    }
}
