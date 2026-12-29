// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTuning
import Testing
import XestiTools

struct ChordMarkFunctionsTests {
}

// MARK: -

extension ChordMarkFunctionsTests {
    @Test
    func chordWideElements_allHarmonics_areMarkedOnceInABCAndGuido() throws {
        let work = harpChordWork(harmonics: [.c4, .e4])

        #expect(try writeABC(work).components(separatedBy: "!harmonic!").count == 2)
        #expect(try harmonicPitches(readABC(writeABC(work))) == [.c4, .e4])
        #expect(try writeGuido(work).components(separatedBy: "\\harmonic").count == 2)
        #expect(try abcExportWarnings(work).isEmpty)
        #expect(try guidoExportWarnings(work).isEmpty)
        #expect(try harmonicPitches(musicXMLRoundTrip(work)) == [.c4, .e4])
    }

    @Test
    func chordWideElements_allHarmonics_keepsOneAfterTheOthers() {
        var reported: [ExternWarning.Kind] = []
        let elements = chordWideElements([Extras(elements: [.harmonic, .staccato]), Extras(elements: [.harmonic])]) {
            reported.append($0)
        }

        #expect(elements == [.staccato, .harmonic])
        #expect(reported.isEmpty)
    }

    @Test
    func chordWideElements_noHarmonics_keepsEveryTonesMarks() {
        var reported: [ExternWarning.Kind] = []
        let elements = chordWideElements([Extras(elements: [.staccato]), nil, Extras(elements: [.accent])]) {
            reported.append($0)
        }

        #expect(elements == [.staccato, .accent])
        #expect(reported.isEmpty)
    }

    @Test
    func chordWideElements_oneHarmonic_isDroppedAndReportedOnce() {
        var reported: [ExternWarning.Kind] = []
        let elements = chordWideElements([Extras(elements: [.harmonic, .staccato]), nil, Extras(elements: [.harmonic])]) {
            reported.append($0)
        }

        #expect(elements == [.staccato])
        #expect(reported == [.droppedHarmonic])
    }

    @Test
    func chordWideElements_oneHarmonic_isKeptInMusicXMLAndDroppedElsewhere() throws {
        let work = harpChordWork(harmonics: [.c4])
        let dropped = [ExternWarning(kind: .droppedHarmonic, count: 1, workIndex: 0)]

        #expect(try harmonicPitches(musicXMLRoundTrip(work)) == [.c4])
        #expect(try harmonicPitches(readABC(writeABC(work))).isEmpty)
        #expect(try !writeGuido(work).contains("harm"))
        #expect(try abcExportWarnings(work) == dropped)
        #expect(try guidoExportWarnings(work) == dropped)
        #expect(try musicXMLExportWarnings(work).isEmpty)
    }

    @Test
    func chordWideElements_singleTone_keepsItsHarmonic() {
        var reported: [ExternWarning.Kind] = []
        let elements = chordWideElements([Extras(elements: [.harmonic])]) { reported.append($0) }

        #expect(elements == [.harmonic])
        #expect(reported.isEmpty)
    }
}
