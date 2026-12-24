// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct GuidoImporterTests {
}

// MARK: -

extension GuidoImporterTests {
    @Test
    func convert_bracedPiano_isOnePart_aStrandPerStaff() throws {
        let piano = try onlyGuidoPart(Fixtures.pianoGuido)

        #expect(piano.name == "Piano")
        #expect(piano.strands.map { intValue($0.extras, .exportStaff) } == [1, 2])
        #expect(piano.strands.map { stringValue($0.extras, .exportClef) } == ["treble", "bass"])
        #expect(piano.strands.map { $0.noteTable.map(\.startPitch) } == [[.c5, .d5], [.c3, .d3]])
    }

    @Test
    func convert_bracedPiano_joinBracedPartsOff_isTwoParts() throws {
        #expect(try guidoParts(Fixtures.pianoGuido, options: ImportOptions(joinBracedParts: false)).count == 2)
    }

    @Test
    func convert_bracedViolinsInsideABracket_stayParts() throws {
        let parts = try guidoParts("""
            { [ \\accolade<id=1, range="1-3", type="standard"> \\accolade<id=2, range="1-2", type="curlyBrace"> \\staff<1> c2 d2 ],
              [ \\staff<2> e1 f1 ],
              [ \\staff<3> \\clef<"c3"> c1 d1 ] }
            """)

        #expect(parts.count == 3)
        #expect(stringValue(parts[2].strands[0].extras, .exportClef) == "alto")
    }

    @Test
    func convert_crossStaffNotes_followTheirSequencesHomeStaff() throws {
        let piano = try onlyGuidoPart("""
            { [ \\accolade<id=1, range="1-2", type="curlyBrace"> \\staff<1> e2 d2 \\staff<2> g0 \\staff<1> c2 ],
              [ \\staff<2> c0*1/1 ] }
            """)

        #expect(piano.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5, .d5, .g3, .c5], [.c3]])
    }

    @Test
    func convert_differentMetersPerVoice_takesTheFirstVoices() throws {
        let work = try readGuido(#"{ [ \meter<"3/4"> c d e ], [ \meter<"6/8"> c/8 d e f g a ] }"#)

        #expect(meterSummary(work.meterTable) == ["0 3/4"])
    }

    @Test
    func convert_dottedQuarterTempo_isExact() throws {
        let work = try readGuido(#"[ \tempo<"Andante", "3/8=67"> c ]"#)

        #expect(work.tempoMap?[.zero] == tempo("3/8=67"))
    }

    @Test
    func convert_failingWalk_wrapsErrorInConvertFailure() {
        let rest = GMNRest(duration: GMNDuration(milliseconds: 500))
        let score = Guido.Score(variables: [],
                                voices: [Guido.Voice(symbols: [.rest(rest)])])

        do {
            _ = try Guido.Importer().convert(score)

            Issue.record("Expected convert to throw")
        } catch {
            guard case let .convertFailure(cause) = error
            else { Issue.record("Expected convertFailure, got \(error)"); return }

            #expect(cause != nil)
        }
    }

    @Test
    func convert_instrumentTag_namesPart() throws {
        let data = Data("[ \\instr<\"Piano\"> c ]".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.map(\.name) == ["Piano"])
    }

    @Test
    func convert_instrumentTag_populatesInstrumentTable() throws {
        let data = Data("[ \\instr<\"Piano\"> c ]".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        let part = try #require(parts.first)

        #expect(work.instrument(in: part, at: .zero).name == "Piano")
        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == "piano")
        #expect(!work.instrument(in: part, at: .zero).isEdited)
    }

    @Test
    func convert_instrumentTagAfterLeadingRest_startsAtZero() throws {
        //
        // No note comes before the tag, so its instrument starts at zero, rather than leaving
        // the default instrument in effect for the rest.
        //
        let data = Data("[ _/4 \\instr<\"Piano\"> c ]".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.first?.instrumentTable.map(\.time) == [.zero])
        #expect(try instrumentNames(#require(parts.first?.instrumentTable), in: work) == ["Piano"])
    }

    @Test
    func convert_instrumentTagAfterNote_leavesEarlierNoteOnDefault() throws {
        //
        // The note before the tag has no instrument, so the default instrument is in effect
        // for it.
        //
        let data = Data("[ c/4 \\instr<\"Piano\"> d ]".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        let instrumentTable = try #require(parts.first?.instrumentTable)

        #expect(instrumentTable.map(\.time) == [scoreTime(1, 4)])
        #expect(instrumentTable[.zero] == nil)
        #expect(work.resolvedInstrumentID(instrumentTable[.zero]) == work.defaultInstrumentID)
        #expect(instrument(instrumentTable[ScoreTime(1)], in: work).name == "Piano")
    }

    @Test
    func convert_instrumentTagInsideVariable_namesPart() throws {
        let data = Data("$intro = \"\\instr<\\\"Flute\\\"> c d\"; [ $intro e ]".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.map(\.name) == ["Flute"])
        #expect(try work.instrument(in: #require(parts.first), at: .zero).name == "Flute")
    }

    @Test
    func convert_instrumentTagWithMIDI_givesTheDefinitionItsProgram() throws {
        let work = try readGuido(#"[ \instr<"Flauto 1", MIDI=73> c ]"#)
        let part = try #require(standardScoreParts(of: work)?.first)
        let instrument = work.instrument(in: part, at: .zero)

        #expect(instrument.name == "Flauto 1")
        #expect(instrument.profile.defaultProgram?.program == 74)
    }

    @Test
    func convert_intensityChange_isAStep() throws {
        let part = try #require(standardScoreParts(of: readGuido(#"[ \intens<"p"> c d \intens<"f"> e ]"#))?.first)

        #expect(part.dynamicMap.map(\.time) == [.zero, scoreTime(1, 2), scoreTime(1, 2)])
        #expect(part.dynamicMap.map(\.dynamic) == [.p, .p, .f])
    }

    @Test
    func convert_intensityWithoutACanonicalLevel_keepsItsMark() throws {
        let part = try #require(standardScoreParts(of: readGuido(#"[ \intens<"p"> c \intens<"sfz"> d ]"#))?.first)
        let marks = part.dynamicMap.map { stringValue($0.extras, .dynamicMark) }

        #expect(part.dynamicMap.map(\.time) == [.zero, scoreTime(1, 4)])
        #expect(part.dynamicMap.map(\.dynamic) == [.p, .p])
        #expect(marks == [nil, "sfz"])
    }

    @Test
    func convert_libraryInstruments_tagNameMatches() throws {
        let score = try Guido.Parser().parse(Data(#"[\instr<"Shawm"> c/4]"#.utf8))
        let work = try Guido.Importer().convert(score, options: shawmLibraryOptions())
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).name == "Shawm")
        #expect(work.instrument(in: part, at: .zero).profile.family == .brass)
    }

    @Test
    func convert_multipleVoicesWithoutInstrumentTags_fallsBackToVoiceN() throws {
        let data = Data("{ [ c d ], [ \\instr<\"Bass\"> e f ], [ g a ] }".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.map(\.name) == ["Voice 1", "Bass", "Voice 3"])
    }

    @Test
    func convert_noMeter_hasNoMeter() throws {
        let work = try readGuido("[ c d e f ]")

        #expect(meterSummary(work.meterTable).isEmpty)
    }

    @Test
    func convert_noPedalTags_hasNoPedals() throws {
        #expect(try guidoPedalPart("[ c d e f ]").pedals.isEmpty)
    }

    @Test
    func convert_noteTiedAcrossBarAndMeterChange_staysOneNote() throws {
        let work = try readGuido(#"[ \meter<"4/4"> c*1/1 \tieEnd \bar \meter<"3/4"> c*3/4 ]"#)
        let notes = try notes(in: #require(standardScoreParts(of: work)?.first))

        #expect(meterSummary(work.meterTable) == ["0 4/4", "1 3/4"])
        #expect(notes.map(\.duration) == [dur(7, 4)])
    }

    @Test
    func convert_pedalOnAndOff_populateSustainTable() throws {
        let part = try guidoPedalPart("[ \\pedalOn c d \\pedalOff e f ]")

        #expect(Array(part.pedals.keys) == [.sustain])
        #expect(part.pedals[.sustain]?.map(\.time) == [scoreTime(0), scoreTime(1, 2)])
        #expect(part.pedals[.sustain]?.map(\.level) == [.down, .up])
    }

    @Test
    func convert_rampTag_leavesAGlideBetweenItsEndpoints() throws {
        let part = try #require(standardScoreParts(of: readGuido(#"[ \cresc( c d ) e ]"#))?.first)

        #expect(part.dynamicMap.map(\.time) == [.zero, scoreTime(1, 2)])
        #expect(part.dynamicMap.map(\.dynamic) == [.mp, .f])
    }

    @Test
    func convert_repedal_keepsUpThenDown() throws {
        let part = try guidoPedalPart("[ \\pedalOn c d \\pedalOff \\pedalOn e \\pedalOff ]")

        #expect(part.pedals[.sustain]?.map(\.time) == [scoreTime(0), scoreTime(1, 2), scoreTime(1, 2), scoreTime(3, 4)])
        #expect(part.pedals[.sustain]?.map(\.level) == [.down, .up, .down, .up])
    }

    @Test
    func convert_sequencesSharingAStaff_areOnePart_aStrandPerSequence() throws {
        let flutes = try onlyGuidoPart("""
            { [ \\staff<1> e2 f2 ], [ \\staff<1> c2 d2 ] }
            """)

        #expect(flutes.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5, .f5], [.c5, .d5]])
        #expect(flutes.strands.map { intValue($0.extras, .exportStaff) } == [1, 1])
        #expect(flutes.strands.map { $0.noteTable.map { intValue($0.extras, .exportVoice) } } == [[1, 1], [2, 2]])
    }

    @Test
    func convert_shortBarMidPiece_isARestart() throws {
        let work = try readGuido(#"[ \meter<"4/4"> c/4 d e f \bar g a b \bar c d e f ]"#)

        #expect(meterSummary(work.meterTable) == ["0 4/4", "7/4 4/4"])
    }

    @Test
    func convert_shortFirstBar_isAPickup() throws {
        let work = try readGuido(#"[ \meter<"3/4"> c/4 \bar d e f \bar g*3/4 ]"#)

        #expect(meterSummary(work.meterTable) == ["pickup 1/4", "0 3/4"])
    }

    @Test
    func convert_singleVoiceWithoutInstrumentTag_leavesPartUnnamed() throws {
        let data = Data("[ c d ]".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.map(\.name) == [""])
    }

    @Test
    func convert_tempoChange_isAStep() throws {
        let work = try readGuido(#"[ \tempo<"Fast", "1/4=120"> c \tempo<"Slow", "1/4=60"> d ]"#)

        guard case let .standardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(tempoMap.map(\.scoreTime) == [.zero, scoreTime(1, 4), scoreTime(1, 4)])
        #expect(tempoMap.map(\.tempo) == [Tempo(120), Tempo(120), Tempo(60)])
    }

    @Test
    func convert_tempoTag_populatesTempoMap() throws {
        let data = Data("[ \\tempo<\"Allegro\", \"1/4=144\"> c ]".utf8)
        let score = try Guido.Parser().parse(data)
        let work = try Guido.Importer().convert(score)

        guard case let .standardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(!tempoMap.isEmpty)
    }

    @Test
    func convert_tieAcrossIntensity_staysOneNote() throws {
        let work = try readGuido(#"[ c1/4 \tieEnd \intens<"p"> c ]"#)
        let notes = try notes(in: #require(standardScoreParts(of: work)?.first))

        #expect(notes.map(\.duration) == [dur(1, 2)])
    }

    // Each is tied notes of a quarter each, then a C that isn't tied to them.
    @Test(arguments: [(#"[ \tieBegin c1/4 c \tieEnd c ]"#, 2),
                      (#"[ \tieBegin:1 c1/4 | c \tieEnd:1 c ]"#, 2),
                      (#"[ \tieBegin:1 c1/4 \tieBegin:2 c \tieEnd:1 | c \tieEnd:2 c ]"#, 3),
                      (#"[ \tieBegin:1 c1/4 \tuplet<"3">( c \tieEnd:1 c ) ]"#, 2),
                      (#"[ \tieBegin:1 c1/4 \intens<"p"> c \tieEnd:1 c ]"#, 2),
                      (#"[ \tieBegin:1 c1/4 c \intens<"p"> \tieEnd:1 c ]"#, 2),
                      (#"[ \tie( c1/4 c c ) c ]"#, 3)])
    func convert_tieBetweenTags_endsAtItsLastNote(gmn: String,
                                                  tiedCount: Int) throws {
        let notes = try guidoNotes(gmn)

        #expect(notes.map(\.duration) == [dur(tiedCount, 4), dur(1, 4)])
    }

    @Test
    func convert_tieBetweenTags_leavesOtherPitchesAlone() throws {
        #expect(try guidoNotes(#"[ \tieBegin:1 c1/4 d \tieEnd:1 d ]"#).map(\.duration) == [dur(1, 4), dur(1, 4), dur(1, 4)])
    }

    @Test(arguments: [#"[ { \tieBegin:1 c1/4, e } { c \tieEnd:1, g } ]"#,
                      #"[ \tieBegin:1 { c1/4, e } { c, g } \tieEnd:1 ]"#,
                      #"[ { c1/4, e } \tieEnd { c, g } ]"#])
    func convert_tieOnOneToneOfAChord_continuesOnlyThatTone(_ gmn: String) throws {
        let work = try readGuido(gmn)
        var expected = NoteTable<ScoreTime, Pitch>()

        expected.insert(attack: .zero, duration: dur(1, 2), pitch: "C4")
        expected.insert(attack: .zero, duration: .quarter, pitch: "E4")
        expected.insert(attack: ScoreTime.zero + .quarter, duration: .quarter, pitch: "G4")

        try expectNoteTablesMatch(#require(standardScoreParts(of: work)?.first).mergedNoteTable, expected)
    }

    @Test
    func convert_untiedToneOfAChord_isAttackedAgain() throws {
        let work = try readGuido(#"[ { c1/4, \tieBegin:1 e } { c, e \tieEnd:1 } ]"#)
        var expected = NoteTable<ScoreTime, Pitch>()

        expected.insert(attack: .zero, duration: .quarter, pitch: "C4")
        expected.insert(attack: .zero, duration: dur(1, 2), pitch: "E4")
        expected.insert(attack: ScoreTime.zero + .quarter, duration: .quarter, pitch: "C4")

        try expectNoteTablesMatch(#require(standardScoreParts(of: work)?.first).mergedNoteTable, expected)
    }

    @Test(arguments: [("B&", "clarinet-in-b-flat"),
                      ("A", "clarinet-in-a"),
                      ("a", "clarinet-in-a")])
    func import_clarinet_transpPicksTheEntry(transp: String,
                                             catalogID: String) throws {
        let work = try readGuido("[ \\instr<\"Clarinet\", transp=\"\(transp)\"> c1/4 ]")
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == Instrument.CatalogID(stringValue: catalogID))
        #expect(part.mergedNoteTable.map(\.startPitch) == [.c4])
    }

    @Test
    func import_clarinetInA() throws {
        let work = try readGuido("[ \\instr<\"Clarinet\", transp=\"A\"> c1/4 ]")
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == "clarinet-in-a")
    }

    @Test
    func import_noTransp_matchesThePrimaryEntry() throws {
        let work = try readGuido("[ \\instr<\"Clarinet\"> c1/4 ]")
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == "clarinet-in-b-flat")
    }

    @Test
    func import_unknownName_transposesDownToThePitchClass() throws {
        let work = try readGuido("[ \\instr<\"Melody\", transp=\"E&\"> c1/4 ]")
        let part = try #require(standardScoreParts(of: work)?.first)
        let instrument = work.instrument(in: part, at: .zero)

        #expect(instrument.origin == nil)
        #expect(try instrument.profile.transposition == (Instrument.Transposition(stringValue: "-M6")))
    }

    @Test
    func import_unreadableTransp_isIgnored() throws {
        let work = try readGuido("[ \\instr<\"Melody\", transp=\"3\"> c1/4 ]")
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).profile.transposition == nil)
    }

    @Test
    func read_crescendoInWords_startsAChangeThere() throws {
        let hairpin = try #require(standardScoreParts(of: readGuido(#"[ \intens<"p"> c \cresc( d e ) \intens<"f"> f ]"#))?.first)
        let words = try #require(standardScoreParts(of: readGuido(#"[ \intens<"p"> c \text<"cresc."> d e \intens<"f"> f ]"#))?.first)
        let other = try #require(standardScoreParts(of: readGuido(#"[ \intens<"p"> c \text<"dolce"> d e \intens<"f"> f ]"#))?.first)

        #expect(words.dynamicMap.map(\.time) == hairpin.dynamicMap.map(\.time))
        #expect(words.dynamicMap.map(\.dynamic) == hairpin.dynamicMap.map(\.dynamic))
        #expect(words.dynamicMap.map(\.time) != other.dynamicMap.map(\.time))
    }

    @Test
    func read_emptyData_throws() {
        let wrapper = FileWrapper(regularFileWithContents: Data())

        #expect(throws: (any Error).self) {
            try Guido.Importer().read(from: wrapper, as: .gmn)
        }
    }

    @Test
    func read_footer_isRightsNoticeOrRemark() throws {
        let work = try readGuido(#"[ \footer<"© 1998 Acme"> \footer<"Engraved by hand"> c ]"#)

        #expect(work.info.rights == [RightsNotice(text: "© 1998 Acme")].compactMap(\.self))
        #expect(work.info.remarks == [Remark(text: "Engraved by hand", label: "footer")].compactMap(\.self))
    }

    @Test
    func read_instrument_namesTheDefinition() throws {
        let work = try readGuido(#"[ \instr<"Flauto 1"> c ]"#)
        let part = try #require(standardScoreParts(of: work)?.first)
        let entry = try #require(part.instrumentTable.first)

        #expect(entry.extras == nil)
        #expect(instrument(entry.instrumentID, in: work).name == "Flauto 1")
    }

    @Test
    func read_label_onlyLeadingBodilessLabelIsRemark() throws {
        let work = try readGuido(#"[ \label<"Theme"> c \label<"Later"> d ]"#)

        #expect(work.info.remarks == [Remark(text: "Theme", label: "label")].compactMap(\.self))
    }

    @Test
    func read_titleAndComposer_populateInfo() throws {
        let work = try readGuido(#"{ [ \title<"Sonata"> \title<"No. 1"> \composer<"J. Smith"> c ], [ \title<"Ignored"> e ] }"#)

        #expect(work.name == "Sonata: No. 1")
        #expect(work.info.title == "Sonata")
        #expect(work.info.subtitles == ["No. 1"])
        #expect(work.info.composers == ["J. Smith"])
    }

    @Test
    func read_unsupportedFormat_throws() {
        let wrapper = FileWrapper(regularFileWithContents: Data())

        #expect(throws: (any Error).self) {
            try Guido.Importer().read(from: wrapper, as: .midi)
        }
    }

    @Test
    func readableFileFormats_containsGMN() {
        #expect(Guido.Importer().readableFileFormats.contains(.gmn))
    }
}
