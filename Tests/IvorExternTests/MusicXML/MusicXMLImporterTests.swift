// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

struct MusicXMLImporterTests {
}

// MARK: -

extension MusicXMLImporterTests {
    @Test
    func import_bFlatClarinet_storesConcertPitchAndMatchesTheCatalog() throws {
        let work = try musicXMLImportedTransposingWork(partName: "Clarinet in B♭",
                                                       attributes: "<transpose><diatonic>-1</diatonic><chromatic>-2</chromatic></transpose>",
                                                       notes: [("D", 4)])
        let part = try #require(standardScoreParts(of: work)?.first)
        let instrument = work.instrument(in: part, at: .zero)

        #expect(part.strands[0].noteTable.map(\.startPitch) == [.c4])
        #expect(instrument.origin?.catalogID == "clarinet-in-b-flat")
        #expect(instrument.profile.transposition?.stringValue == "-M2")
    }

    @Test
    func import_concertScore_ignoresTransposeWithAWarning() throws {
        let warnings = WarningCollector()
        let work = try musicXMLImportedTransposingWork(partName: "Oboe",
                                                       attributes: "<transpose><diatonic>-1</diatonic><chromatic>-2</chromatic></transpose>",
                                                       notes: [("C", 4)],
                                                       isConcertScore: true,
                                                       warnings: warnings)
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.strands[0].noteTable.map(\.startPitch) == [.c4])
        #expect(work.instrument(in: part, at: .zero).profile.transposition == nil)
        #expect(warnings.warnings.map(\.kind) == [.ignoredConcertTranspose])
    }

    @Test
    func import_concertScore_readsForPart() throws {
        let work = try musicXMLImportedTransposingWork(partName: "Horn",
                                                       attributes: "<for-part><part-transpose>"
                                        + "<diatonic>-4</diatonic><chromatic>-7</chromatic>"
                                        + "</part-transpose></for-part>",
                                                       notes: [("C", 4)],
                                                       isConcertScore: true)
        let part = try #require(standardScoreParts(of: work)?.first)
        let instrument = work.instrument(in: part, at: .zero)

        #expect(part.strands[0].noteTable.map(\.startPitch) == [.c4])
        #expect(instrument.origin?.catalogID == "horn-in-f")
        #expect(instrument.profile.transposition?.stringValue == "-P5")
    }

    @Test
    func import_instrumentSound() throws {
        let work = try musicXMLImportedTransposingWork(partName: "Solo",
                                                       instrumentSound: "brass.trumpet.c",
                                                       notes: [("C", 4)])
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == "trumpet-in-c")
    }

    @Test
    func import_instrumentSound_invalid_warns() throws {
        let warnings = WarningCollector()
        let work = try musicXMLImportedTransposingWork(partName: "Kazoo",
                                                       instrumentSound: "Not A Sound",
                                                       notes: [("C", 4)],
                                                       warnings: warnings)
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).profile.soundID == nil)
        #expect(warnings.warnings.map(\.kind) == [.droppedInstrumentSound])
    }

    @Test
    func import_instrumentSoundSharedByEntries_takesThePrimary() throws {
        let work = try musicXMLImportedTransposingWork(partName: "Bass",
                                                       instrumentSound: "strings.contrabass",
                                                       notes: [("C", 3)])
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == "double-bass")
    }

    @Test
    func import_midPartChange_givesTwoDefinitions() throws {
        let inA = "<transpose><diatonic>-2</diatonic><chromatic>-3</chromatic></transpose>"
        let work = try musicXMLImportedTransposingWork(partName: "Clarinet",
                                                       attributes: "<transpose><diatonic>-1</diatonic><chromatic>-2</chromatic></transpose>",
                                                       notes: [("D", 4)],
                                                       secondMeasure: (attributes: inA,
                                                                       note: ("E", 4)))
        let part = try #require(standardScoreParts(of: work)?.first)
        let ids = part.instrumentTable.map { work.resolvedInstrumentID($0.instrumentID) }

        #expect(part.strands[0].noteTable.map(\.startPitch) == [.c4, "C#4"])
        #expect(ids.compactMap { work.instrument($0)?.origin?.catalogID?.stringValue } == ["clarinet-in-b-flat", "clarinet-in-a"])
    }

    @Test
    func import_noTranspose_doesNotFilter() throws {
        let work = try musicXMLImportedTransposingWork(partName: "Clarinet", notes: [("C", 4)])
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == "clarinet-in-b-flat")
    }

    @Test
    func import_zeroTranspose_matchesOnlyNonTransposing() throws {
        let work = try musicXMLImportedTransposingWork(partName: "Trumpet",
                                                       attributes: "<transpose><diatonic>0</diatonic><chromatic>0</chromatic></transpose>",
                                                       notes: [("C", 4)])
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero).origin?.catalogID == "trumpet-in-c")
    }

    @Test
    func read_bracedParts_joinOnlyWhenAsked() throws {
        let musicXML = Fixtures.musicXMLScore(partList: """
            <part-group type="start" number="1"><group-symbol>brace</group-symbol></part-group>
            <score-part id="P1"><part-name>Upper</part-name></score-part>
            <score-part id="P2"><part-name>Lower</part-name></score-part>
            <part-group type="stop" number="1"/>
            """,
                                              scoreParts: "",
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>E</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P2"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            """)

        #expect(try musicXMLParts(musicXML).count == 2)

        let joined = try musicXMLParts(musicXML, options: ImportOptions(joinBracedParts: true))

        #expect(joined.map(\.name) == ["Upper"])
        #expect(joined.first?.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5], [.c3]])
    }

    @Test
    func read_change_isOffThenOnAtOneTime() throws {
        let pedals = try musicXMLImportedPedals(["<pedal type=\"start\"/>",
                                                 "<pedal type=\"change\"/>",
                                                 "<pedal type=\"stop\"/>"])

        #expect(pedals[.sustain]?.map(\.time) == [scoreTime(0), scoreTime(1, 4), scoreTime(1, 4), scoreTime(1, 2)])
        #expect(pedals[.sustain]?.map(\.level) == [.down, .up, .down, .up])
    }

    @Test
    func read_continueDiscontinueResume_leaveTheLevelAlone() throws {
        let pedals = try musicXMLImportedPedals(["<pedal type=\"start\"/>",
                                                 "<pedal type=\"discontinue\"/>",
                                                 "<pedal type=\"resume\"/>",
                                                 "<pedal type=\"continue\"/>"])

        #expect(pedals[.sustain]?.map(\.level) == [.down])
    }

    @Test
    func read_creditsOnly_fillWhatIdentificationLacks() throws {
        let work = try readMusicXML(header: """
              <credit page="1"><credit-type>title</credit-type><credit-words>Aubade</credit-words></credit>
              <credit page="1"><credit-type>subtitle</credit-type><credit-words>Dawn Song</credit-words></credit>
              <credit page="1"><credit-type>Dedication</credit-type><credit-words>For Anna</credit-words></credit>
              <credit page="1"><credit-type>composer</credit-type><credit-words>J. Smith</credit-words></credit>
              <credit page="1"><credit-type>rights</credit-type><credit-words>© 1998 Acme</credit-words></credit>
              <credit page="1"><credit-words>Untyped</credit-words></credit>
            """)

        #expect(work.info.title == "Aubade")
        #expect(work.info.subtitles == ["Dawn Song"])
        #expect(work.info.dedication == "For Anna")
        #expect(work.info.credits == [Credit(name: "J. Smith", role: .composer)].compactMap(\.self))
        #expect(work.info.rights == [RightsNotice(text: "© 1998 Acme")].compactMap(\.self))
    }

    @Test
    func read_crossStaffNotes_followTheirVoicesHomeStaff() throws {
        let piano = try onlyMusicXMLPart(Fixtures.crossStaffMusicXML)

        #expect(piano.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5, .d5, .g3, .c5], [.c3]])
    }

    @Test
    func read_directionDynamics_populatesDynamicMap_whenNoNoteHasDynamics() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Piano</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <direction><direction-type><dynamics><mf/></dynamics></direction-type></direction>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.first?.dynamicMap[.zero] == .mf)
    }

    @Test
    func read_emptyData_throws() {
        let wrapper = FileWrapper(regularFileWithContents: Data())

        #expect(throws: (any Error).self) {
            try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        }
    }

    @Test
    func read_endingStopWithNoNumber_imports() throws {
        //
        // Old Finale exports (MusicXML 0.6a) also close a first ending that was opened with an
        // empty number.
        //
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Violin</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <barline location="left">
                    <ending type="start" number="1"/>
                  </barline>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                  <barline location="right">
                    <ending type="stop" number=""/>
                    <repeat direction="backward"/>
                  </barline>
                </measure>
                <measure number="2">
                  <barline location="left">
                    <ending type="start" number="2"/>
                  </barline>
                  <note>
                    <pitch><step>D</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                  <barline location="right">
                    <ending type="discontinue" number="2"/>
                  </barline>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))

        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)
        let parts = try #require(standardScoreParts(of: work))

        #expect(notes(in: parts[0]).map(\.pitch) == ["C5", "D5"])
    }

    @Test
    func read_endingStopWithNoStart_imports() throws {
        //
        // Old Finale exports (MusicXML 0.6a) close a first ending that was never opened, with an
        // empty number, before the second ending starts.
        //
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Violin</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                  <barline location="right">
                    <ending type="stop" number=""/>
                    <repeat direction="backward"/>
                  </barline>
                </measure>
                <measure number="2">
                  <barline location="left">
                    <ending type="start" number="2"/>
                  </barline>
                  <note>
                    <pitch><step>D</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                  <barline location="right">
                    <ending type="discontinue" number="2"/>
                  </barline>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))

        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)
        let parts = try #require(standardScoreParts(of: work))

        // The stray stop closes a first ending of its own, so the repeat
        // returns once, skips it, and takes the second ending.
        #expect(notes(in: parts[0]).map(\.pitch) == ["C5", "D5"])
    }

    @Test
    func read_fermataOnBothStaves_isOneMark() throws {
        let piano = try onlyMusicXMLPart(Fixtures.fermataBothStavesMusicXML)

        #expect(piano.markTable.count == 1)
        #expect(piano.markTable.map(\.time) == [scoreTime(1, 2)])
    }

    @Test
    func read_flutes_oneStaff_getAStrandPerVoice() throws {
        let flutes = try onlyMusicXMLPart(Fixtures.flutesMusicXML)

        #expect(flutes.strands.count == 2)
        #expect(flutes.strands.map { intValue($0.extras, .exportStaff) } == [1, 1])
        #expect(flutes.strands.map { $0.noteTable.map { intValue($0.extras, .exportVoice) } } == [[1], [2]])
    }

    @Test
    func read_fugue_byDefault_aStrandPerStaff_keepingTheVoices() throws {
        let fugue = try onlyMusicXMLPart(Fixtures.fugueMusicXML)

        #expect(fugue.strands.count == 2)
        #expect(Set(fugue.strands[0].noteTable.map(\.startPitch)) == [.c5, .g5])
        #expect(Set(fugue.strands[0].noteTable.map { intValue($0.extras, .exportVoice) }) == [1, 2])
        #expect(fugue.strands[1].noteTable.map { intValue($0.extras, .exportVoice) } == [nil])
    }

    @Test
    func read_fugue_strandsFromVoices_aStrandPerVoice() throws {
        let fugue = try onlyMusicXMLPart(Fixtures.fugueMusicXML, options: ImportOptions(strandsFromVoices: true))

        #expect(fugue.strands.map { $0.noteTable.map(\.startPitch) } == [[.g5], [.c5], [.c3]])
        #expect(fugue.strands.map { intValue($0.extras, .exportStaff) } == [1, 1, 2])
    }

    @Test
    func read_harpMuffles_eachMarkAndNotAsChanges() throws {
        let part = try musicXMLImportedPart([harpPedalsDirectionXML("---|----"),
                                             "<direction><direction-type><damp/></direction-type>"
                                                 + "<direction-type><words>D3 A3</words></direction-type></direction>",
                                             quarterNoteXML,
                                             "<direction><direction-type><damp-all/></direction-type></direction>",
                                             wordsDirectionXML("F♯"),
                                             quarterNoteXML])

        #expect(part.harpMuffles.map(\.time) == [.zero, scoreTime(1, 4)])
        #expect(part.harpMuffles.map(\.muffle.description) == ["D3 A3", "all"])
        #expect(harpPedalSummary(part.harpPedals) == ["0 ---|----", "0 1/4 ---|-v--"])
    }

    @Test
    func read_harpPedals_aBackup_foldsInTimeOrder() throws {
        let table = try musicXMLImportedHarpPedals([harpPedalsDirectionXML("---|----"),
                                                    quarterNoteXML,
                                                    wordsDirectionXML("C♯"),
                                                    quarterNoteXML,
                                                    "<backup><duration>8</duration></backup>",
                                                    "<forward><duration>2</duration><voice>2</voice></forward>",
                                                    wordsDirectionXML("D♭"),
                                                    "<forward><duration>6</duration><voice>2</voice></forward>"])

        #expect(harpPedalSummary(table) == ["0 ---|----", "0 1/8 ^--|----", "0 1/4 ^v-|----"])
    }

    @Test
    func read_harpPedals_diagramThenText() throws {
        let table = try musicXMLImportedHarpPedals([harpPedalsDirectionXML("--^|^--^"),
                                                    quarterNoteXML,
                                                    wordsDirectionXML("A♮ F♯\nB♮"),
                                                    quarterNoteXML])

        #expect(harpPedalSummary(table) == ["0 --^|^--^", "0 1/4 ---|^v--"])
    }

    @Test
    func read_harpPedals_textWithoutADiagram_isIgnored() throws {
        let table = try musicXMLImportedHarpPedals([wordsDirectionXML("C♯"), quarterNoteXML])

        #expect(table.isEmpty)
    }

    @Test
    func read_harpPedals_wordsThatArentChanges_areIgnored() throws {
        let table = try musicXMLImportedHarpPedals([harpPedalsDirectionXML("---|----"),
                                                    quarterNoteXML,
                                                    wordsDirectionXML("A"),
                                                    quarterNoteXML,
                                                    wordsDirectionXML("dolce"),
                                                    quarterNoteXML])

        #expect(harpPedalSummary(table) == ["0 ---|----"])
    }

    @Test
    func read_identification_preferredOverCredits() throws {
        let work = try readMusicXML(header: """
              <work><work-number>Op. 2</work-number><work-title>Suite</work-title></work>
              <movement-number>3</movement-number>
              <movement-title>Aubade</movement-title>
              <identification>
                <creator type="composer">J. Smith</creator>
                <creator>Anon.</creator>
                <rights type="words">© 1998 Acme</rights>
                <encoding>
                  <encoder>T. Scribe</encoder>
                  <encoding-description>Proofread twice</encoding-description>
                </encoding>
                <source>Manuscript</source>
                <miscellaneous>
                  <miscellaneous-field name="mood">Wistful</miscellaneous-field>
                  <miscellaneous-field name="alternate title">Morning Piece</miscellaneous-field>
                </miscellaneous>
              </identification>
              <credit page="1"><credit-type>title</credit-type><credit-words>Printed Title</credit-words></credit>
              <credit page="1"><credit-type>composer</credit-type><credit-words>Printed Composer</credit-words></credit>
            """)
        let info = work.info

        #expect(info.title == "Aubade")
        #expect(info.parentWorkTitle == "Suite")
        #expect(info.alternateTitles == ["Morning Piece"])
        #expect(info.credits == [Credit(name: "J. Smith", role: .composer),
                                 Credit(name: "Anon."),
                                 Credit(name: "T. Scribe", role: .transcriber)].compactMap(\.self))
        #expect(info.rights == [RightsNotice(text: "© 1998 Acme", scope: .words)].compactMap(\.self))
        #expect(info.remarks == [Remark(text: "Op. 2", label: "work number"),
                                 Remark(text: "3", label: "movement number"),
                                 Remark(text: "Manuscript", label: "source"),
                                 Remark(text: "Proofread twice", label: "encoding description"),
                                 Remark(text: "Wistful", label: "mood")].compactMap(\.self))
    }

    @Test
    func read_implicitPickupMeasure_becomesThePickup() throws {
        let work = try readMusicXMLMeteredMeasures([(musicXMLTime("3", "4"), musicXMLNote("G", duration: 1)),
                                                    ("", musicXMLNote("C", duration: 3)),
                                                    ("", musicXMLNote("D", duration: 3))],
                                                   isFirstImplicit: true)

        #expect(meterSummary(work.meterTable) == ["pickup 1/4", "0 3/4"])
    }

    @Test
    func read_interleavedNumbers_pairStopWithItsOpener() throws {
        let pedals = try musicXMLImportedPedals(["<pedal type=\"start\" number=\"1\"/>",
                                                 "<pedal type=\"sostenuto\" number=\"2\"/>",
                                                 "<pedal type=\"stop\" number=\"1\"/>",
                                                 "<pedal type=\"stop\" number=\"2\"/>"])

        #expect(pedals[.sustain]?.map(\.time) == [scoreTime(0), scoreTime(1, 2)])
        #expect(pedals[.sustain]?.map(\.level) == [.down, .up])
        #expect(pedals[.sostenuto]?.map(\.time) == [scoreTime(1, 4), scoreTime(3, 4)])
        #expect(pedals[.sostenuto]?.map(\.level) == [.down, .up])
    }

    @Test
    func read_libraryInstruments_partNameMatches() throws {
        let score = Fixtures.musicXMLScore(scoreParts: #"<score-part id="P1"><part-name>Shawm 2</part-name></score-part>"#,
                                           parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note>\
            </measure></part>
            """)
        let (work, _) = try readMusicXMLWithWarnings(score, options: shawmLibraryOptions())
        let instrumentID = try #require(standardScoreParts(of: work)?.first?.instrumentTable.first?.instrumentID)

        #expect(work.instruments[instrumentID]?.name == "Shawm 2")
        #expect(work.instruments[instrumentID]?.profile.family == .brass)
    }

    @Test
    func read_libraryInstruments_programOnly_takesTheirName() throws {
        let score = Fixtures.musicXMLScore(scoreParts: #"""
            <score-part id="P1"><part-name>Shawm</part-name>\#
            <score-instrument id="I1"><instrument-name></instrument-name></score-instrument>\#
            <midi-instrument id="I1"><midi-program>69</midi-program></midi-instrument></score-part>
            """#,
                                           parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note>\
            </measure></part>
            """)
        let (work, _) = try readMusicXMLWithWarnings(score, options: shawmLibraryOptions())
        let instrumentID = try #require(standardScoreParts(of: work)?.first?.instrumentTable.first?.instrumentID)

        #expect(work.instruments[instrumentID]?.name == "Shawm")
        #expect(work.instruments[instrumentID]?.profile.defaultProgram?.program == 69)
    }

    @Test
    func read_meterChangesInLaterParts_areIgnored() throws {
        let attributes = "<divisions>1</divisions>"
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>A</part-name></score-part>
                <score-part id="P2"><part-name>B</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>\(attributes)\(musicXMLTime("2", "4"))</attributes>\(musicXMLNote("C", duration: 2))
                </measure>
              </part>
              <part id="P2">
                <measure number="1">
                  <attributes>\(attributes)\(musicXMLTime("3", "4"))</attributes>\(musicXMLNote("C", duration: 2))
                </measure>
              </part>
            </score-partwise>
            """
        let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)),
                                                 as: .musicXML)

        #expect(meterSummary(works.first?.meterTable) == ["0 2/4"])
    }

    @Test
    func read_metronomeMark_populatesTempoMap_whenNoSoundTempo() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Piano</part-name>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>
                    <divisions>1</divisions>
                  </attributes>
                  <direction>
                    <direction-type>
                      <metronome>
                        <beat-unit>quarter</beat-unit>
                        <per-minute>96</per-minute>
                      </metronome>
                    </direction-type>
                  </direction>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(tempoMap[.zero] == Tempo(96))
    }

    @Test
    func read_midiInstrumentChannelAndBank_reachPartAndDefinition() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Violin</part-name>
                  <score-instrument id="P1-I1"><instrument-name>Violin</instrument-name></score-instrument>
                  <midi-instrument id="P1-I1">
                    <midi-channel>3</midi-channel><midi-bank>131</midi-bank><midi-program>41</midi-program>
                  </midi-instrument>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        let foundChannel = intValue(parts.first?.extras, .midiChannel)
        let foundBank = try work.instrument(in: #require(parts.first), at: .zero).profile.defaultProgram?.bank

        #expect(foundChannel == 3)
        // `<midi-bank>131</midi-bank>` numbers from 1.
        #expect(foundBank == 130)
    }

    @Test
    func read_midiInstrumentChannelOnlyNoNameOrProgram_putsChannelExtraOnPart() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Unnamed</part-name>
                  <midi-instrument id="P1-I1"><midi-channel>5</midi-channel></midi-instrument>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.first?.instrumentTable.isEmpty == true)
        #expect(intValue(parts.first?.extras, .midiChannel) == 5)
    }

    @Test
    func read_multiplePartsWithEmptyPartNames_fallsBackToVoiceN() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name></part-name></score-part>
                <score-part id="P2"><part-name>Cello</part-name></score-part>
                <score-part id="P3"><part-name></part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
              <part id="P2">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>3</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
              <part id="P3">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>2</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.map(\.name) == ["Voice 1", "Cello", "Voice 3"])
    }

    @Test
    func read_multiVoicePart_oneStaff_producesAStrandPerVoice() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Piano</part-name>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>
                    <divisions>2</divisions>
                    <time>
                      <beats>4</beats>
                      <beat-type>4</beat-type>
                    </time>
                  </attributes>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>4</duration>
                    <type>half</type>
                    <voice>1</voice>
                  </note>
                  <note>
                    <chord/>
                    <pitch><step>E</step><octave>5</octave></pitch>
                    <duration>4</duration>
                    <type>half</type>
                    <voice>1</voice>
                  </note>
                  <note>
                    <pitch><step>D</step><octave>5</octave></pitch>
                    <duration>4</duration>
                    <type>half</type>
                    <voice>1</voice>
                  </note>
                  <backup>
                    <duration>8</duration>
                  </backup>
                  <note>
                    <pitch><step>C</step><octave>3</octave></pitch>
                    <duration>8</duration>
                    <type>whole</type>
                    <voice>5</voice>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)
        let parts = try #require(standardScoreParts(of: work))

        #expect(parts.map(\.name) == ["Piano"])
        #expect(parts[0].strands.count == 2)
        #expect(parts[0].strands.map(\.name) == ["", ""])

        let voice1Notes = notes(in: Part(name: "", noteTable: parts[0].strands[0].noteTable))

        #expect(voice1Notes.count == 3)
        #expect(voice1Notes[0].attack == .zero)
        #expect(voice1Notes[0].duration == dur(1, 2))
        #expect(Set(voice1Notes[0..<2].map(\.pitch)) == ["C5", "E5"])
        #expect(voice1Notes[2].attack == scoreTime(1, 2))
        #expect(voice1Notes[2].pitch == "D5")

        let voice2Notes = notes(in: Part(name: "", noteTable: parts[0].strands[1].noteTable))

        #expect(voice2Notes.count == 1)
        #expect(voice2Notes[0].attack == .zero)
        #expect(voice2Notes[0].duration == dur(1))
        #expect(voice2Notes[0].pitch == "C3")

        //
        // Both voices are on the one staff, so each note keeps its voice there.
        //
        #expect(parts[0].strands.map { $0.noteTable.map { intValue($0.extras, .exportVoice) } } == [[1, 1, 1], [2]])
    }

    @Test
    func read_nestedBraces_joinAsOnePart() throws {
        let musicXML = Fixtures.musicXMLScore(partList: """
            <part-group type="start" number="1"><group-symbol>brace</group-symbol></part-group>
            <score-part id="P1"><part-name>Upper</part-name></score-part>
            <part-group type="start" number="2"><group-symbol>brace</group-symbol></part-group>
            <score-part id="P2"><part-name>Lower</part-name></score-part>
            <part-group type="stop" number="2"/>
            <part-group type="stop" number="1"/>
            """,
                                              scoreParts: "",
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>E</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P2"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            """)

        let joined = try musicXMLParts(musicXML, options: ImportOptions(joinBracedParts: true))

        #expect(joined.map(\.name) == ["Upper"])
        #expect(joined.first?.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5], [.c3]])
    }

    @Test
    func read_noPedals_hasNoPedals() throws {
        #expect(try musicXMLImportedPedals([]).isEmpty)
    }

    @Test
    func read_noteDynamics_takesPrecedenceOverDirectionDynamics() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Piano</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <direction><direction-type><dynamics><pp/></dynamics></direction-type></direction>
                  <note dynamics="90">
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        //
        // The note's own `dynamics="90"` (a full default-forte velocity)
        // wins over the quiet `<pp/>` direction mark that precedes it,
        // since the note-level value is the more precise, MIDI-style
        // source.
        //
        #expect(parts.first?.dynamicMap[.zero] == Dynamic(numberValue: Number(numerator: 81, denominator: 127)))
    }

    @Test
    func read_noteInstruments_differingByStaff_giveAStrandItsOwnTable() throws {
        let musicXML = Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Keys</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Piano</instrument-name></score-instrument>\
            <score-instrument id="P1-I2"><instrument-name>Celesta</instrument-name></score-instrument></score-part>
            """,
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions><staves>2</staves></attributes>\
            <note><pitch><step>E</step><octave>5</octave></pitch><duration>4</duration><instrument id="P1-I1"/>\
            <voice>1</voice><type>whole</type><staff>1</staff></note>\
            <backup><duration>4</duration></backup>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><instrument id="P1-I2"/>\
            <voice>5</voice><type>whole</type><staff>2</staff></note></measure></part>
            """)
        let keys = try onlyMusicXMLPart(musicXML)

        let work = fourFourWork(keys)

        #expect(instrumentNames(keys.instrumentTable, in: work) == ["Piano"])
        #expect(keys.strands[0].instrumentTable == nil)
        #expect(try instrumentNames(#require(keys.strands[1].instrumentTable), in: work) == ["Celesta"])

        //
        // Exported, the celesta strand's notes name their own `<score-instrument>`.
        //
        let score = try MusicXML.Exporter().convert(work)
        let instrumentIDs = notes(in: score).compactMap { $0.instrument.first?.id }

        #expect(score.partList.items.count == 1)
        #expect(instrumentIDs == ["P1-I2"])
        let reimported = try onlyMusicXMLPart(writeMusicXML(work))

        #expect(try instrumentNames(#require(reimported.strands[1].instrumentTable), in: fourFourWork(reimported)) == ["Celesta"])
    }

    @Test
    func read_noTime_isMeterless() throws {
        let work = try readMusicXMLMeteredMeasures([("", musicXMLNote("C", duration: 4))])

        #expect(work.meterTable?.isEmpty == true)
    }

    @Test
    func read_numeralOnlyPartNamesInsideNamedGroup_combinesGroupNameWithNumerals() throws {
        // Mirrors `ActorPreludeSample.mxl`'s horns: a named brace
        // (`number="1"`) around an unnamed bracket (`number="2"`) around
        // the two numbered horn staves — the unnamed inner group must be
        // skipped in favor of the named outer one. `P3` (outside both
        // groups) keeps its own real name untouched.
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <part-group number="1" type="start">
                  <group-name>Horns in F</group-name>
                </part-group>
                <part-group number="2" type="start">
                  <group-symbol>bracket</group-symbol>
                </part-group>
                <score-part id="P1"><part-name>1 2</part-name></score-part>
                <score-part id="P2"><part-name>3 4</part-name></score-part>
                <part-group number="2" type="stop"/>
                <part-group number="1" type="stop"/>
                <score-part id="P3"><part-name>Tuba</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>F</step><octave>4</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
              <part id="P2">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
              <part id="P3">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>2</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(parts.map(\.name) == ["Horns in F (1, 2)", "Horns in F (3, 4)", "Tuba"])
    }

    @Test
    func read_organ_threeStaves_getThreeStrands() throws {
        let organ = try onlyMusicXMLPart(Fixtures.organMusicXML)

        #expect(organ.strands.map { intValue($0.extras, .exportStaff) } == [1, 2, 3])
        #expect(organ.strands.map { stringValue($0.extras, .exportClef) } == ["treble", "bass", "bass"])
        #expect(organ.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5, .e5], [.c4], [.c2]])
        #expect(organ.pedals[.sustain]?.count == 2)
    }

    @Test
    func read_partGroupClosedByTheWrongNumber_closesTheInnermost() throws {
        //
        // Old music21 exports open groups 1 and 2, then close 1 twice.  P3, after both, is in
        // neither.
        //
        let musicXML = Fixtures.musicXMLScore(partList: """
            <part-group type="start" number="1"><group-symbol>bracket</group-symbol></part-group>
            <part-group type="start" number="2"><group-name>Horns</group-name><group-symbol>brace</group-symbol></part-group>
            <score-part id="P1"><part-name>1</part-name></score-part>
            <score-part id="P2"><part-name>2</part-name></score-part>
            <part-group type="stop" number="1"/>
            <part-group type="stop" number="1"/>
            <score-part id="P3"><part-name>3</part-name></score-part>
            """,
                                              scoreParts: "",
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P2"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P3"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            """)

        #expect(try musicXMLParts(musicXML).map(\.name) == ["Horns (1)", "Horns (2)", "3"])
        #expect(try musicXMLParts(musicXML, options: ImportOptions(joinBracedParts: true)).count == 2)
    }

    @Test
    func read_partGroupNeverClosed_runsToTheEnd() throws {
        let musicXML = Fixtures.musicXMLScore(partList: """
            <part-group type="stop" number="1"/>
            <score-part id="P1"><part-name>1</part-name></score-part>
            <part-group type="start" number="1"><group-name>Horns</group-name><group-symbol>brace</group-symbol></part-group>
            <score-part id="P2"><part-name>2</part-name></score-part>
            <score-part id="P3"><part-name>3</part-name></score-part>
            """,
                                              scoreParts: "",
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P2"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P3"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            """)

        #expect(try musicXMLParts(musicXML).map(\.name) == ["1", "Horns (2)", "Horns (3)"])
        #expect(try musicXMLParts(musicXML, options: ImportOptions(joinBracedParts: true)).count == 2)
    }

    @Test
    func read_partGroupsOverlapping_closeByNumber() throws {
        let musicXML = Fixtures.musicXMLScore(partList: """
            <part-group type="start" number="1"><group-name>Horns</group-name></part-group>
            <score-part id="P1"><part-name>1</part-name></score-part>
            <part-group type="start" number="2"><group-name>Trumpets</group-name></part-group>
            <score-part id="P2"><part-name>2</part-name></score-part>
            <part-group type="stop" number="1"/>
            <score-part id="P3"><part-name>3</part-name></score-part>
            <part-group type="stop" number="2"/>
            <score-part id="P4"><part-name>4</part-name></score-part>
            """,
                                              scoreParts: "",
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>2</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P2"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P3"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            <part id="P4"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            """)

        #expect(try musicXMLParts(musicXML).map(\.name) == ["Horns (1)", "Trumpets (2)", "Trumpets (3)", "4"])
    }

    @Test
    func read_piano_differingDynamics_giveTheLowerStaffItsOwnMap() throws {
        let piano = try onlyMusicXMLPart(Fixtures.pianoMusicXML(lowerDynamic: "f"))

        #expect(piano.dynamicMap.map(\.dynamic) == [.p])
        #expect(piano.strands[0].dynamicMap == nil)
        #expect(piano.strands[1].dynamicMap?[.zero] == .f)
    }

    @Test
    func read_piano_twoStaves_getAStrandEach_withOnePartMapAndOnePedal() throws {
        let piano = try onlyMusicXMLPart(Fixtures.pianoMusicXML)

        #expect(piano.name == "Piano")
        #expect(piano.strands.map(\.name) == ["", ""])
        #expect(piano.strands.map { intValue($0.extras, .exportStaff) } == [1, 2])
        #expect(piano.strands.map { stringValue($0.extras, .exportClef) } == ["treble", "bass"])
        #expect(piano.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5, .e5], [.c3]])
        #expect(piano.dynamicMap.map(\.dynamic) == [.p])
        #expect(piano.strands.allSatisfy { $0.dynamicMap == nil })
        #expect(piano.pedals[.sustain]?.map(\.level) == [.down, .up])
    }

    @Test
    func read_playsRepeatsOff_readsEachMeasureOnce() throws {
        let note = "<note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>"
        let musicXML = Fixtures.musicXMLScore(scoreParts: #"<score-part id="P1"><part-name>P</part-name></score-part>"#,
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\(note)</measure>\
            <measure number="2">\(note)<barline location="right"><repeat direction="backward"/></barline></measure></part>
            """)

        let (played, _) = try readMusicXMLWithWarnings(musicXML)
        let (written, _) = try readMusicXMLWithWarnings(musicXML, options: ImportOptions(playsRepeats: false))

        #expect(try #require(standardScoreParts(of: played)?.first).mergedNoteTable.count == 4)
        #expect(try #require(standardScoreParts(of: written)?.first).mergedNoteTable.count == 2)
    }

    @Test
    func read_repeatedTime_keepsTheTableAndSymbol() throws {
        let time = musicXMLTime("4", "4", symbol: "common")
        let work = try readMusicXMLMeteredMeasures([(time, musicXMLNote("C", duration: 4)),
                                                    (time, musicXMLNote("D", duration: 4))])

        #expect(meterSummary(work.meterTable) == ["0 4/4"])
        #expect(stringValue(work.meterTable?.first?.extras, .meterSymbol) == "common")
    }

    @Test
    func read_scoreInstrument_populatesInstrumentTable() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Violin</part-name>
                  <score-instrument id="P1-I1">
                    <instrument-name>Violin</instrument-name>
                  </score-instrument>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>
                    <divisions>1</divisions>
                  </attributes>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(try work.instrument(in: #require(parts.first), at: .zero).name == "Violin")
    }

    @Test
    func read_scorePart_namesTheDefinition() throws {
        let work = try readMusicXML(header: "",
                                    scorePart: """
                                <part-name>Solo</part-name>
                                <score-instrument id="P1-I1">
                                  <instrument-name>Flauto 1</instrument-name>
                                  <instrument-abbreviation>Fl. 1</instrument-abbreviation>
                                </score-instrument>
                             """)
        let part = try #require(standardScoreParts(of: work)?.first)
        let entry = try #require(part.instrumentTable.first)

        #expect(entry.extras == nil)
        #expect(instrument(entry.instrumentID, in: work) == testInstrument("Flauto 1", shortName: "Fl. 1"))
    }

    @Test
    func read_scorePart_partNameMatchesTheCatalog() throws {
        let work = try readMusicXML(header: "",
                                    scorePart: """
                                <part-name>Trumpets in C</part-name>
                                <part-abbreviation>Tpt.</part-abbreviation>
                                <score-instrument id="P1-I1">
                                  <instrument-name>Tpt. (V2k)</instrument-name>
                                  <instrument-sound>brass.trumpet</instrument-sound>
                                </score-instrument>
                             """)
        let part = try #require(standardScoreParts(of: work)?.first)
        let entry = try #require(part.instrumentTable.first)

        #expect(instrument(entry.instrumentID, in: work).origin?.catalogID == InstrumentCatalog.Entry.trumpetInC.catalogID)
    }

    @Test
    func read_scorePart_shortNameProgramAndBank_makeTheDefinition() throws {
        let work = try readMusicXML(header: "",
                                    scorePart: """
                                        <part-name>Strings</part-name>
                                        <score-instrument id="P1-I1">
                                          <instrument-name>Strings 1</instrument-name>
                                          <instrument-abbreviation>Str. 1</instrument-abbreviation>
                                        </score-instrument>
                                        <midi-instrument id="P1-I1"><midi-bank>131</midi-bank><midi-program>49</midi-program></midi-instrument>
                                        """)
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(work.instrument(in: part, at: .zero) == testInstrument("Strings 1", shortName: "Str. 1", program: 49, bank: 130))
    }

    @Test(arguments: [([("Soprano", "Choir Aahs"), ("Alto", "Choir Aahs"), ("Piano", "Grand Piano")],
                       ["soprano", "alto", "piano"]),
                      ([("Soprano", "Choir Aahs"), ("Violin", "Violin")],
                       [nil, "violin"])])
    func read_scorePart_voicesMatchByNameWhenChoral(parts: [(name: String, instrument: String)],
                                                    expected: [String?]) throws {
        let work = try readMusicXMLScoreParts(parts.enumerated().map { index, part in
            #"<part-name>\#(part.name)</part-name><score-instrument id="P\#(index + 1)-I1">"#
                + "<instrument-name>\(part.instrument)</instrument-name></score-instrument>"
        })
        let parts = try #require(standardScoreParts(of: work))
        let matches = parts.map { part in
            part.instrumentTable.first.flatMap { instrument($0.instrumentID, in: work).origin?.catalogID?.stringValue }
        }

        #expect(matches == expected)
    }

    @Test
    func read_scorePartMidiInstrumentPan_populatesPanMap_whenNoSoundPanEvent() throws {
        // Regression test: a `<score-part><midi-instrument><pan>0</pan>`
        // (explicit center) must still seed `panMap`, even with no `<sound>`
        // pan event anywhere in the part — `0` is a real, present value, not
        // an absent one.
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Piano</part-name>
                  <midi-instrument id="P1-I1">
                    <pan>0</pan>
                  </midi-instrument>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(!(parts.first?.panMap.isEmpty ?? true))
        #expect(parts.first?.panMap[.zero] == .center)
    }

    @Test
    func read_scoreParts_sameInstrumentAndProgram_shareADefinition() throws {
        let flute = """
            <part-name>Flute</part-name>
            <score-instrument id="I1"><instrument-name>Flute</instrument-name></score-instrument>
            <midi-instrument id="I1"><midi-program>74</midi-program></midi-instrument>
            """
        let piccolo = """
            <part-name>Flute</part-name>
            <score-instrument id="I1"><instrument-name>Flute</instrument-name></score-instrument>
            <midi-instrument id="I1"><midi-program>73</midi-program></midi-instrument>
            """
        let work = try readMusicXMLScoreParts([flute, flute, piccolo])
        let parts = try #require(standardScoreParts(of: work))
        let instrumentIDs = parts.map { $0.instrumentTable[.zero] }

        #expect(instrumentIDs[0] != nil)
        #expect(instrumentIDs[0] == instrumentIDs[1])
        #expect(instrumentIDs[0] != instrumentIDs[2])
        #expect(parts.map { work.instrument(in: $0, at: .zero).profile.defaultProgram?.program } == [74, 74, 73])
        #expect(work.instruments.count == 3)
    }

    @Test
    func read_senzaMisura_isFree() throws {
        let work = try readMusicXMLMeteredMeasures([(musicXMLTime("4", "4"), musicXMLNote("C", duration: 4)),
                                                    ("<time><senza-misura/></time>", musicXMLNote("D", duration: 6)),
                                                    (musicXMLTime("3", "4"), musicXMLNote("E", duration: 3))])

        #expect(meterSummary(work.meterTable) == ["0 4/4", "1 free", "5/2 3/4"])
    }

    @Test
    func read_shortMeasureMidPiece_becomesARestart() throws {
        let work = try readMusicXMLMeteredMeasures([(musicXMLTime("4", "4"), musicXMLNote("C", duration: 4)),
                                                    ("", musicXMLNote("D", duration: 3)),
                                                    ("", musicXMLNote("E", duration: 4))])

        #expect(meterSummary(work.meterTable) == ["0 4/4", "7/4 4/4"])
    }

    @Test
    func read_soundAttributes_setLevels() throws {
        let pedals = try musicXMLImportedPedals([],
                                                sounds: ["<sound damper-pedal=\"yes\" soft-pedal=\"50\"/>",
                                                         "<sound damper-pedal=\"no\" sostenuto-pedal=\"yes\"/>"])

        #expect(pedals[.sustain]?.map(\.level) == [.down, .up])
        #expect(pedals[.soft]?.map(\.level) == [Pedal.Level(Number(numerator: 1, denominator: 2))])
        #expect(pedals[.sostenuto]?.map(\.time) == [scoreTime(1, 4)])
    }

    @Test
    func read_soundDynamics_setsLevelWithoutVelocityExtra() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Piano</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <direction>
                    <direction-type><words>loud</words></direction-type>
                    <sound dynamics="90"/>
                  </direction>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let work = try #require(MusicXML.Importer().read(from: wrapper, as: .musicXML).first)
        let part = try #require(standardScoreParts(of: work)?.first)
        var dynamicVelocities: [Int?] = []

        for entry in part.dynamicMap {
            dynamicVelocities.append(intValue(entry.extras, .attackVelocity))
        }

        //
        // A `<sound>`'s velocity is exactly the one its level converts back to, so only the level
        // is kept.
        //
        #expect(part.dynamicMap[.zero] == Dynamic(numberValue: Number(numerator: 81, denominator: 127)))
        #expect(dynamicVelocities.allSatisfy { $0 == nil })
        #expect(intValue(part.mergedNoteTable.first?.extras, .attackVelocity) == nil)
    }

    @Test
    func read_soundMidiInstrumentPan_populatesPanMap() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Piano</part-name>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>
                    <divisions>1</divisions>
                  </attributes>
                  <sound>
                    <midi-instrument id="P1-I1"><pan>-45</pan></midi-instrument>
                  </sound>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(!(parts.first?.panMap.isEmpty ?? true))
    }

    @Test
    func read_soundTempo_populatesTempoMap() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Piano</part-name>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>
                    <divisions>1</divisions>
                  </attributes>
                  <sound tempo="144"/>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(_, tempoMap, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        #expect(!tempoMap.isEmpty)
    }

    @Test
    func read_soundWinsOverPedalMarkInOneDirection() throws {
        let pedals = try musicXMLImportedPedals(["<pedal type=\"start\"/>"],
                                                directionSounds: ["<sound damper-pedal=\"40\"/>"])

        #expect(pedals[.sustain]?.map(\.level) == [Pedal.Level(Number(numerator: 2, denominator: 5))])
    }

    @Test
    func read_stopWithNoOpener_letsUpTheDamper() throws {
        let pedals = try musicXMLImportedPedals(["<pedal type=\"stop\"/>"])

        #expect(pedals[.sustain]?.map(\.level) == [.up])
    }

    @Test
    func read_tiedNotesWithDynamics_keepFirstVelocity() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Piano</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note dynamics="90">
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <tie type="start"/>
                    <type>quarter</type>
                  </note>
                  <note dynamics="50">
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <tie type="stop"/>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let work = try #require(MusicXML.Importer().read(from: wrapper, as: .musicXML).first)
        let part = try #require(standardScoreParts(of: work)?.first)
        var velocities: [Int?] = []

        for note in part.mergedNoteTable {
            velocities.append(intValue(note.extras, .attackVelocity))
        }

        // One note, attacked once: 90% of 90 is 81; the continuation's 45 doesn't replace it.
        #expect(velocities == [81])
    }

    @Test
    func read_unnamedMultiVoicePartAfterUnnamedPart_isOnePartWithAStrandPerVoice() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name></part-name></score-part>
                <score-part id="P2"><part-name></part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
              <part id="P2">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>E</step><octave>4</octave></pitch><duration>1</duration><voice>1</voice></note>
                  <backup><duration>1</duration></backup>
                  <note><pitch><step>C</step><octave>3</octave></pitch><duration>1</duration><voice>5</voice></note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)
        let parts = try #require(standardScoreParts(of: work))

        // P2's voices are strands of one part, which is named by its
        // position in the work.
        #expect(parts.map(\.name) == ["Voice 1", "Voice 2"])
        #expect(parts[1].strands.map { $0.noteTable.map(\.startPitch) } == [[.e4], [.c3]])
    }

    @Test
    func read_unsupportedFormat_throws() {
        let wrapper = FileWrapper(regularFileWithContents: Data())

        #expect(throws: (any Error).self) {
            try MusicXML.Importer().read(from: wrapper, as: .midi)
        }
    }

    @Test
    func read_unusedScorePart_throws() {
        let musicXML = Fixtures.musicXMLScore(partList: """
            <score-part id="P1"><part-name>1</part-name></score-part>
            <score-part id="P2"><part-name>2</part-name></score-part>
            """,
                                              scoreParts: "",
                                              parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note></measure></part>
            """)

        #expect {
            _ = try musicXMLParts(musicXML)
        } throws: { error in
            guard case let .convertFailure(cause) = error as? MusicXML.Error,
                  case let .validationFailure(issues) = cause as? MusicXML.Error
            else { return false }

            return issues == [.unusedScorePart("P2")]
        }
    }

    @Test
    func read_voicesAreStrandsOfOnePart_withItsPedalsOnce() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <direction><direction-type><pedal type="start"/></direction-type></direction>
                  <note><pitch><step>C</step><octave>5</octave></pitch><duration>2</duration><voice>1</voice><type>half</type></note>
                  <backup><duration>2</duration></backup>
                  <note><pitch><step>C</step><octave>3</octave></pitch><duration>1</duration><voice>2</voice><type>quarter</type></note>
                  <direction><direction-type><pedal type="stop"/></direction-type></direction>
                  <note><pitch><step>D</step><octave>3</octave></pitch><duration>1</duration><voice>2</voice><type>quarter</type></note>
                </measure>
              </part>
            </score-partwise>
            """
        let parts = try musicXMLImportedParts(musicXML)

        #expect(parts.count == 1)
        #expect(parts.first?.strands.count == 2)
        #expect(parts.first?.pedals[.sustain]?.map(\.time) == [scoreTime(0), scoreTime(1, 4)])
        #expect(parts.first?.pedals[.sustain]?.map(\.level) == [.down, .up])
    }

    @Test
    func read_wedgeDiminuendo_populatesDynamicMap_asGlide() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Piano</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <direction><direction-type><dynamics><f/></dynamics></direction-type></direction>
                  <direction><direction-type><wedge type="diminuendo" number="1"/></direction-type></direction>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>2</duration>
                    <type>half</type>
                  </note>
                  <direction><direction-type><wedge type="stop" number="1"/></direction-type></direction>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)

        guard case let .standardScore(parts, _, _, _) = work.content.cases
        else { Issue.record("Expected standardScore content"); return }

        let dynamicMap = try #require(parts.first?.dynamicMap)

        //
        // The wedge opens at `f` (the notated mark just before it) and
        // falls to `mp`, at least 4 dB down, by the time it closes two beats
        // later — with a genuinely interpolated (not stepped) value partway
        // through.
        //
        #expect(dynamicMap[.zero] == .f)
        #expect(dynamicMap[ScoreTime(2)] == .mp)
        #expect(dynamicMap[ScoreTime(1)] != .f)
        #expect(dynamicMap[scoreTime(1, 4)] != .mp)
    }

    @Test
    func read_zeroDurationForward_imports() throws {
        //
        // Old Finale exports (MusicXML 0.6a) write a zero-length forward after a voice's last
        // note.
        //
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Violin</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <voice>1</voice>
                    <type>quarter</type>
                  </note>
                  <forward>
                    <duration>0</duration>
                    <voice>1</voice>
                  </forward>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))

        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)

        #expect(works.count == 1)
    }

    @Test
    func readableFileFormats_containsMXLAndMusicXML() {
        let formats = MusicXML.Importer().readableFileFormats

        #expect(formats.contains(.mxl))
        #expect(formats.contains(.musicXML))
    }
}

// swiftlint:enable file_length
