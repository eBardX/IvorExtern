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

struct MusicXMLImporterInstrumentsTests {
}

// MARK: -

extension MusicXMLImporterInstrumentsTests {
    @Test(arguments: [("<ensemble/>", Players.section),
                      ("<ensemble>2</ensemble>", Players(count: 2)),
                      ("<solo/>", .one),
                      ("", .one)])
    func makePlayers_fromEnsemble(content: String,
                                  players: Players?) throws {
        let scorePart = """
            <score-part id="P1"><part-name>Clarinet</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Clarinet</instrument-name>\(content)</score-instrument></score-part>
            """
        let xml = clarinetMusicXML().replacingOccurrences(of: #"<score-part id="P1"><part-name>Clarinet</part-name></score-part>"#,
                                                          with: scorePart)
        let format = try #require(ImportFileFormat.importFileFormat(for: "musicxml"))
        let work = try #require(try format.read(from: FileWrapper(regularFileWithContents: Data(xml.utf8))).works.first)
        let part = try #require(work.part(work.partIDs[0], as: Part<ScoreTime, Pitch>.self))

        #expect(part.players == players)
    }

    @Test
    func makePlayers_severalEnsembles_takesTheLargestOrASection() {
        #expect(MusicXML.Importer.makePlayers([ensembleInstrument(2), ensembleInstrument(3), ensembleInstrument(1)]) == Players(count: 3))
        #expect(MusicXML.Importer.makePlayers([ensembleInstrument(2), ensembleInstrument(nil)]) == .section)
        #expect(MusicXML.Importer.makePlayers([ensembleInstrument(0)]) == .section)
        #expect(MusicXML.Importer.makePlayers([]) == .one)
    }

    @Test
    func read_bareChoralParts_matchTheVoices() throws {
        let work = try readMusicXMLBareParts(["Soprano", "Alto", "Tenor", "Bass"].map { "<part-name>\($0)</part-name>" })

        #expect(try openingCatalogIDs(of: work) == ["soprano", "alto", "tenor", "bass"])
    }

    @Test
    func read_bareLoneBass_isNotTheVoice() throws {
        let work = try readMusicXMLBareParts(["<part-name>Bass</part-name>"])

        #expect(try openingCatalogIDs(of: work) != ["bass"])
    }

    @Test(arguments: [("<part-name>Flute</part-name>", "flute"),
                      ("<part-name>Solo</part-name><part-abbreviation>Ob.</part-abbreviation>", "oboe"),
                      ("<part-name/><part-abbreviation>Ob.</part-abbreviation>", "oboe"),
                      ("<part-name>Melody</part-name>", nil),
                      ("<part-name/>", nil)])
    func read_barePart_isMatchedByItsName(names: String,
                                          expected: String?) throws {
        let work = try readMusicXMLBareParts([names])
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(try openingCatalogIDs(of: work) == [expected])
        #expect(part.instrumentTable.isEmpty == (expected == nil))
        #expect(work.instruments.count == (expected == nil ? 1 : 2))
    }

    @Test
    func read_barePart_keepsThePartLabels() throws {
        let work = try readMusicXMLBareParts(["<part-name>Flute 1</part-name><part-abbreviation>Fl. 1</part-abbreviation>"])
        let part = try #require(standardScoreParts(of: work)?.first)
        let instrumentID = try #require(part.instrumentTable.first?.instrumentID)
        let instrument = try #require(work.instruments[instrumentID])

        #expect(instrument.name == "Flute 1")
        #expect(instrument.shortName == "Fl. 1")
        #expect(!instrument.isEdited)
    }

    @Test
    func read_barePart_matchesItsTransposition() throws {
        let work = try readMusicXMLBareParts(["<part-name>Clarinet</part-name>"],
                                             attributes: "<transpose><diatonic>-2</diatonic><chromatic>-3</chromatic></transpose>")

        #expect(try openingCatalogIDs(of: work) == ["clarinet-in-a"])
    }

    @Test
    func read_instrumentChangeBeforeTheFirstNote_startsThere() throws {
        let (work, warnings) = try readMusicXMLWithWarnings(Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Flute</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Flute</instrument-name></score-instrument>\
            <score-instrument id="P1-I2"><instrument-name>Piccolo</instrument-name></score-instrument></score-part>
            """,
                                                                                   parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <sound><instrument-change id="P1-I2"/></sound>\
            <note><pitch><step>C</step><octave>6</octave></pitch><duration>4</duration><instrument id="P1-I2"/>\
            <type>whole</type></note></measure></part>
            """))
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.instrumentTable.map(\.time) == [.zero])
        #expect(instrumentNames(part.instrumentTable, in: work) == ["Piccolo"])
        #expect(warnings.isEmpty)
    }

    @Test
    func read_instrumentChangeBeforeTheNotesNamingIt_changesThere() throws {
        // As MuseScore writes an instrument change: a `<sound>` with
        // `<instrument-change>` ahead of the notes that name the instrument.
        let work = try readMusicXMLText(Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Flute</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Flute</instrument-name></score-instrument>\
            <score-instrument id="P1-I2"><instrument-name>Piccolo</instrument-name></score-instrument></score-part>
            """,
                                                               parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>2</duration><type>half</type></note>\
            <note><rest/><duration>1</duration><type>quarter</type></note>\
            <sound><instrument-change id="P1-I2"/></sound>\
            <note><rest/><duration>1</duration><type>quarter</type></note></measure>\
            <measure number="2">\
            <note><pitch><step>C</step><octave>6</octave></pitch><duration>4</duration><instrument id="P1-I2"/>\
            <type>whole</type></note></measure></part>
            """))
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.instrumentTable.map(\.time) == [.zero, scoreTime(3, 4)])
        #expect(instrumentNames(part.instrumentTable, in: work) == ["Flute", "Piccolo"])
        #expect(part.strands.allSatisfy { $0.instrumentTable == nil })
    }

    // The change is to the instrument the notes already name, so it says what that now is.
    @Test
    func read_instrumentChangeInPlace_startsANewInstrumentThere() throws {
        let (work, warnings) = try readMusicXMLWithWarnings(Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Flute</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Flute</instrument-name></score-instrument>\
            <midi-instrument id="P1-I1"><midi-program>74</midi-program></midi-instrument></score-part>
            """,
                                                                                   parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>2</duration><type>half</type></note>\
            <sound><instrument-change id="P1-I1"><instrument-sound>wind.reed.oboe</instrument-sound></instrument-change>\
            <midi-instrument id="P1-I1"><midi-program>69</midi-program></midi-instrument></sound>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>\
            <sound><instrument-change id="P1-I1"><instrument-sound>not a sound</instrument-sound></instrument-change></sound>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>\
            </measure></part>
            """))
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.instrumentTable.map(\.time) == [.zero, scoreTime(2, 4), scoreTime(3, 4)])
        #expect(instrumentNames(part.instrumentTable, in: work) == ["Flute", "Oboe", "Flute"])
        #expect(warnings.map(\.kind) == [.droppedInstrumentSound])
    }

    @Test
    func read_notesNamingAnotherInstrumentWithNoChange_keepTheMostNamed() throws {
        let (work, warnings) = try readMusicXMLWithWarnings(Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Flute</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Flute</instrument-name></score-instrument>\
            <score-instrument id="P1-I2"><instrument-name>Piccolo</instrument-name></score-instrument></score-part>
            """,
                                                                                   parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><instrument id="P1-I2"/>\
            <type>quarter</type></note>\
            <note><pitch><step>D</step><octave>5</octave></pitch><duration>1</duration><instrument id="P1-I2"/>\
            <type>quarter</type></note>\
            <note><pitch><step>E</step><octave>5</octave></pitch><duration>1</duration><instrument id="P1-I1"/>\
            <type>quarter</type></note>\
            <note><pitch><step>F</step><octave>5</octave></pitch><duration>1</duration><instrument id="P1-I2"/>\
            <type>quarter</type></note></measure></part>
            """))
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(instrumentNames(part.instrumentTable, in: work) == ["Piccolo"])
        #expect(warnings.map(\.kind) == [.mixedStrandInstruments])
    }

    @Test
    func read_scoreInstrumentsAtDifferentVolumes_giveStrandsBalance() throws {
        let work = try readMusicXMLText(Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Piano</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Piano</instrument-name></score-instrument>\
            <score-instrument id="P1-I2"><instrument-name>Piano</instrument-name></score-instrument>\
            <midi-instrument id="P1-I1"><midi-program>1</midi-program><volume>80</volume></midi-instrument>\
            <midi-instrument id="P1-I2"><midi-program>1</midi-program><volume>40</volume></midi-instrument></score-part>
            """,
                                                               parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions><staves>2</staves></attributes>\
            <note><pitch><step>E</step><octave>5</octave></pitch><duration>4</duration>\
            <voice>1</voice><type>whole</type><staff>1</staff></note>\
            <backup><duration>4</duration></backup>\
            <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><instrument id="P1-I2"/>\
            <voice>5</voice><type>whole</type><staff>2</staff></note></measure></part>
            """))
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.strands.map(\.balance) == [0, -12])
        #expect(part.strands.allSatisfy { $0.instrumentTable == nil })
    }

    @Test(arguments: [("80", 0, []),
                      ("78.7402", 0, []),
                      ("50", -8, []),
                      ("100", 4, []),
                      ("20", -12, [ExternWarning.Kind.clampedVolume]),
                      ("0", -12, [.clampedVolume])])
    func read_volume_isMeasuredFromTheDefault(volume: String,
                                              balance: Int,
                                              warnings: [ExternWarning.Kind]) throws {
        let (work, collected) = try readMusicXMLWithWarnings(Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Lead</part-name>\
            <midi-instrument id="P1-I1"><volume>\(volume)</volume></midi-instrument></score-part>
            """,
                                                                                    parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><type>whole</type></note>\
            </measure></part>
            """))
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.strands.map(\.balance) == [balance])
        #expect(part.instrumentTable.isEmpty)
        #expect(collected.map(\.kind) == warnings)
    }

    @Test
    func read_volumeOfALaterInstrument_isIgnoredAndReported() throws {
        let (work, warnings) = try readMusicXMLWithWarnings(Fixtures.musicXMLScore(scoreParts: """
            <score-part id="P1"><part-name>Flute</part-name>\
            <score-instrument id="P1-I1"><instrument-name>Flute</instrument-name></score-instrument>\
            <score-instrument id="P1-I2"><instrument-name>Piccolo</instrument-name></score-instrument>\
            <midi-instrument id="P1-I1"><volume>78.7402</volume></midi-instrument>\
            <midi-instrument id="P1-I2"><volume>50</volume></midi-instrument></score-part>
            """,
                                                                                   parts: """
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>5</octave></pitch><duration>2</duration><type>half</type></note>\
            <sound><instrument-change id="P1-I2"/></sound>\
            <note><pitch><step>C</step><octave>6</octave></pitch><duration>2</duration><instrument id="P1-I2"/>\
            <type>half</type></note></measure></part>
            """))
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.strands.map(\.balance) == [0])
        #expect(warnings.map(\.kind) == [.ignoredVolumeChange])
        #expect(warnings.map(\.count) == [1])
    }

    @Test
    func roundTrip_balanceAboveFour_losesItsTop() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Piano"))

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5]), balance: 12)],
                        instrumentTable: instrumentTable)
        let back = try readMusicXMLText(writeMusicXML(standardScoreWork(parts: [part])))
        let backPart = try #require(standardScoreParts(of: back)?.first)

        #expect(backPart.strands.map(\.balance) == [4])
    }

    @Test
    func roundTrip_instrumentChanges_keepTheirTimes() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero, instrumentID: instrumentID("Flute"))
        instrumentTable.insert(time: scoreTime(2, 4), instrumentID: instrumentID("Piccolo"))
        instrumentTable.insert(time: scoreTime(3, 4), instrumentID: instrumentID("Flute"))

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5, .d5, .e5, .f5]), instrumentTable: instrumentTable)
        let back = try readMusicXMLText(writeMusicXML(standardScoreWork(parts: [part])))
        let backPart = try #require(standardScoreParts(of: back)?.first)

        #expect(backPart.instrumentTable.map(\.time) == [.zero, scoreTime(2, 4), scoreTime(3, 4)])
        #expect(instrumentNames(backPart.instrumentTable, in: back) == ["Flute", "Piccolo", "Flute"])
        #expect(backPart.strands.allSatisfy { $0.instrumentTable == nil })
    }

    @Test
    func roundTrip_strandBalance() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Piano"))

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.e5]), extras: staffExtras(1)),
                                  Strand(noteTable: quarterNotes([.c3]), balance: -6, extras: staffExtras(2))],
                        instrumentTable: instrumentTable)
        let back = try readMusicXMLText(writeMusicXML(standardScoreWork(parts: [part])))
        let backPart = try #require(standardScoreParts(of: back)?.first)

        #expect(backPart.strands.map(\.balance) == [0, -6])
        #expect(backPart.strands.allSatisfy { $0.instrumentTable == nil })
    }

    @Test
    func roundTrip_strandBalanceOnly_addsNoVolume() throws {
        let part = Part(name: "Lead", strands: [Strand(noteTable: quarterNotes([.c5]), balance: -12)])
        let back = try readMusicXMLText(writeMusicXML(standardScoreWork(parts: [part])))
        let backPart = try #require(standardScoreParts(of: back)?.first)

        #expect(backPart.strands.map(\.balance) == [-12])
        #expect(backPart.instrumentTable.allSatisfy { $0.extras == nil })
    }

    @Test
    func roundTrip_strandInstrumentChange_staysTheStrands() throws {
        var piano = InstrumentTable<ScoreTime>()
        var celesta = InstrumentTable<ScoreTime>()

        piano.insert(time: .zero, instrumentID: instrumentID("Piano"))
        celesta.insert(time: .zero, instrumentID: instrumentID("Celesta"))
        celesta.insert(time: scoreTime(2, 4), instrumentID: instrumentID("Glockenspiel"))

        let part = Part(name: "Keys",
                        strands: [Strand(noteTable: quarterNotes([.e5, .f5, .g5, .a5]), extras: staffExtras(1)),
                                  Strand(noteTable: quarterNotes([.c4, .d4, .e4, .f4]), instrumentTable: celesta, extras: staffExtras(2))],
                        instrumentTable: piano)
        let back = try readMusicXMLText(writeMusicXML(standardScoreWork(parts: [part])))
        let backPart = try #require(standardScoreParts(of: back)?.first)
        let strandTable = try #require(backPart.strands.last?.instrumentTable)

        #expect(instrumentNames(backPart.instrumentTable, in: back) == ["Piano"])
        #expect(strandTable.map(\.time) == [.zero, scoreTime(2, 4)])
        #expect(instrumentNames(strandTable, in: back) == ["Celesta", "Glockenspiel"])
    }
}
