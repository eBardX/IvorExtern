// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorABC
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct ABCExporterLayoutTests {
}

// MARK: -

extension ABCExporterLayoutTests {
    @Test
    func voiceLayout_keyboardWithoutHints_bracesAStaffPerStrand() {
        let layout = ABC.Exporter.voiceLayout(parts: [unhintedPart(instrument: "Acoustic Grand Piano")], in: testWork())

        #expect(layout.clefs == [convertToABCClef("treble"), convertToABCClef("bass")])
        #expect(layout.score == "{V1 | V2}")
    }

    @Test
    func voiceLayout_numbersVoicesThroughTheWork() {
        let layout = ABC.Exporter.voiceLayout(parts: [Part(name: "Solo", noteTable: quarterNotes([.c4])),
                                                      unhintedPart(instrument: "Flute")],
                                              in: testWork())

        #expect(layout.clefs.count == 3)
        #expect(layout.clefs[0] == nil)
        #expect(layout.score == "V1 (V2 V3)")
    }

    @Test
    func voiceLayout_oneStaffOfTwoVoices_parenthesizesThem() {
        let layout = ABC.Exporter.voiceLayout(parts: [unhintedPart(instrument: "Flute")], in: testWork())

        #expect(layout.clefs.allSatisfy { $0 != nil })
        #expect(layout.score == "(V1 V2)")
    }

    @Test
    func voiceLayout_roundTrip_parenthesizedPair_comesBackOneStaff() throws {
        let original = try abcParts("""
            X:1
            T:Flutes
            %%score (F1 F2)
            M:4/4
            L:1/4
            V:F1 name="Flutes"
            V:F2
            K:C
            [V:F1] e f|
            [V:F2] c d|
            """)
        let abc = try writeABC(Work(name: "Flutes",
                                    content: .standardScore(original, TempoMap(), MeterTable(), KeyTable()),
                                    instruments: testInstruments(),
                                    defaultInstrumentID: vanillaID))
        let flutes = try onlyABCPart(abc)

        #expect(abc.contains("%%score (V1 V2)"))
        #expect(flutes.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5, .f5], [.c5, .d5]])
    }

    @Test
    func voiceLayout_roundTrip_piano_writesTheScoreAndClefs() throws {
        let work = try readABC(Fixtures.pianoABC)
        let abc = try writeABC(work)
        let piano = try onlyABCPart(abc)

        #expect(abc.contains("%%score {V1 | V2}"))
        #expect(abc.contains("clef=bass"))
        #expect(piano.strands.map { intValue($0.extras, .exportStaff) } == [1, 2])
        #expect(piano.strands.map { stringValue($0.extras, .exportClef) } == ["treble", "bass"])
        #expect(piano.strands.map { $0.noteTable.map(\.startPitch) } == [[.c4, .d4], [.c3, .d3]])
    }

    @Test
    func voiceLayout_singleVoiceParts_writeNoScoreAndNoClefs() {
        let layout = ABC.Exporter.voiceLayout(parts: [Part(name: "A", noteTable: quarterNotes([.c4])),
                                                      Part(name: "B", noteTable: quarterNotes([.c3]))],
                                              in: testWork())

        #expect(layout.clefs == [nil, nil])
        #expect(layout.score == nil)
    }

    @Test
    func voiceLayout_singleVoiceWithAClefHint_writesItsClef() {
        let part = Part(name: "Cello",
                        strands: [Strand(noteTable: quarterNotes([.c3]), extras: staffExtras(1, clef: "bass"))])
        let layout = ABC.Exporter.voiceLayout(parts: [part], in: testWork())

        #expect(layout.clefs == [convertToABCClef("bass")])
        #expect(layout.score == nil)
    }
}
