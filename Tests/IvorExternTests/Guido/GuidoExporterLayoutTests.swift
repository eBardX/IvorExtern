// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct GuidoExporterLayoutTests {
}

// MARK: -

extension GuidoExporterLayoutTests {
    @Test
    func layoutTags_keyboardWithoutHints_placesStavesAccoladeAndClefs() throws {
        let tags = Guido.Exporter.layoutTags(parts: [unhintedPart(instrument: "Acoustic Grand Piano")], in: testWork())
        let treble = try #require(convertToGuidoClefType("treble"))
        let bass = try #require(convertToGuidoClefType("bass"))

        #expect(tags == [[.staff(GMNStaff(id: .number(1))),
                          .accolade(GMNAccolade(id: 1, range: "1-2", type: "curlyBrace")),
                          .clef(GMNClef(type: treble))],
                         [.staff(GMNStaff(id: .number(2))),
                          .clef(GMNClef(type: bass))]])
    }

    @Test
    func layoutTags_numbersStavesThroughTheWork() {
        let tags = Guido.Exporter.layoutTags(parts: [unhintedPart(instrument: "Acoustic Grand Piano"),
                                                     Part(name: "Solo", noteTable: quarterNotes([.c4]))],
                                             in: testWork())

        #expect(tags.count == 3)
        #expect(tags[2] == [.staff(GMNStaff(id: .number(3)))])
    }

    @Test
    func layoutTags_oneStaffOfTwoVoices_sharesTheStaff_noAccolade() {
        let tags = Guido.Exporter.layoutTags(parts: [unhintedPart(instrument: "Flute")], in: testWork())

        #expect(tags.map(\.count) == [2, 2])
        #expect(tags.map(\.first) == [.staff(GMNStaff(id: .number(1))), .staff(GMNStaff(id: .number(1)))])
    }

    @Test
    func layoutTags_roundTrip_piano_writesStavesAccoladeAndClefs() throws {
        let gmn = try writeGuido(readGuido(Fixtures.pianoGuido))
        let piano = try onlyGuidoPart(gmn)

        #expect(gmn.contains(#"\staff<2>"#))
        #expect(gmn.contains("curlyBrace"))
        #expect(gmn.contains(#"\clef<"f4">"#))
        #expect(piano.strands.map { intValue($0.extras, .exportStaff) } == [1, 2])
        #expect(piano.strands.map { stringValue($0.extras, .exportClef) } == ["treble", "bass"])
        #expect(piano.strands.map { $0.noteTable.map(\.startPitch) } == [[.c5, .d5], [.c3, .d3]])
    }

    @Test
    func layoutTags_roundTrip_sharedStaff_comesBackOnePart() throws {
        let gmn = try writeGuido(readGuido("{ [ \\staff<1> e2 f2 ], [ \\staff<1> c2 d2 ] }"))
        let flutes = try onlyGuidoPart(gmn)

        #expect(flutes.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5, .f5], [.c5, .d5]])
    }

    @Test
    func layoutTags_singleVoiceParts_writeNoTags() {
        let tags = Guido.Exporter.layoutTags(parts: [Part(name: "A", noteTable: quarterNotes([.c4])),
                                                     Part(name: "B", noteTable: quarterNotes([.c3]))],
                                             in: testWork())

        #expect(tags == [[], []])
    }

    @Test
    func layoutTags_singleVoiceWithAClefHint_writesOnlyItsClef() throws {
        let part = Part(name: "Cello",
                        strands: [Strand(noteTable: quarterNotes([.c3]), extras: staffExtras(1, clef: "bass"))])
        let bass = try #require(convertToGuidoClefType("bass"))

        #expect(Guido.Exporter.layoutTags(parts: [part], in: testWork()) == [[.clef(GMNClef(type: bass))]])
    }
}
