// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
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
        let part = try #require(standardBeatParts(of: work)?.first)

        #expect(part.instrumentTable.map(\.time) == [.zero, beat(3, 4)])
        #expect(instrumentNames(part.instrumentTable, in: work) == ["Flute", "Piccolo"])
        #expect(part.strands.allSatisfy { $0.instrumentTable == nil })
    }

    @Test
    func read_notesNamingAnotherInstrumentWithNoChange_keepTheMostNamed() throws {
        let work = try readMusicXMLText(Fixtures.musicXMLScore(scoreParts: """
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
        let part = try #require(standardBeatParts(of: work)?.first)

        #expect(instrumentNames(part.instrumentTable, in: work) == ["Piccolo"])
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
        let part = try #require(standardBeatParts(of: work)?.first)

        #expect(part.strands.map(\.balance) == [0, -12])
        #expect(part.strands.allSatisfy { $0.instrumentTable == nil })
        #expect(part.instrumentTable.map { doubleValue($0.extras, .midiVolume) } == [80])
    }

    @Test
    func roundTrip_instrumentChanges_keepTheirTimes() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero, instrumentID: instrumentID("Flute"))
        instrumentTable.insert(time: beat(2, 4), instrumentID: instrumentID("Piccolo"))
        instrumentTable.insert(time: beat(3, 4), instrumentID: instrumentID("Flute"))

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5, .d5, .e5, .f5]), instrumentTable: instrumentTable)
        let back = try readMusicXMLText(writeMusicXML(standardBeatWork(parts: [part])))
        let backPart = try #require(standardBeatParts(of: back)?.first)

        #expect(backPart.instrumentTable.map(\.time) == [.zero, beat(2, 4), beat(3, 4)])
        #expect(instrumentNames(backPart.instrumentTable, in: back) == ["Flute", "Piccolo", "Flute"])
        #expect(backPart.strands.allSatisfy { $0.instrumentTable == nil })
    }

    @Test
    func roundTrip_positiveBalanceOnALoudPart_losesItsTop() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Piano"),
                               extras: Extras(elements: [Extra(name: Extra.midiVolume.name, values: [.double(80)])]))

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5]), balance: 12)],
                        instrumentTable: instrumentTable)
        let back = try readMusicXMLText(writeMusicXML(standardBeatWork(parts: [part])))
        let backPart = try #require(standardBeatParts(of: back)?.first)

        #expect(backPart.strands.map(\.balance) == [4])
    }

    @Test
    func roundTrip_strandBalance_keepsBalanceAndVolume() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Piano"),
                               extras: Extras(elements: [Extra(name: Extra.midiVolume.name, values: [.double(80)])]))

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.e5]), extras: staffExtras(1)),
                                  Strand(noteTable: quarterNotes([.c3]), balance: -6, extras: staffExtras(2))],
                        instrumentTable: instrumentTable)
        let back = try readMusicXMLText(writeMusicXML(standardBeatWork(parts: [part])))
        let backPart = try #require(standardBeatParts(of: back)?.first)

        #expect(backPart.strands.map(\.balance) == [0, -6])
        #expect(backPart.strands.allSatisfy { $0.instrumentTable == nil })
        #expect(backPart.instrumentTable.map { doubleValue($0.extras, .midiVolume) } == [80])
    }

    @Test
    func roundTrip_strandBalanceOnly_addsNoVolume() throws {
        let part = Part(name: "Lead", strands: [Strand(noteTable: quarterNotes([.c5]), balance: -12)])
        let back = try readMusicXMLText(writeMusicXML(standardBeatWork(parts: [part])))
        let backPart = try #require(standardBeatParts(of: back)?.first)

        #expect(backPart.strands.map(\.balance) == [-12])
        #expect(backPart.instrumentTable.allSatisfy { $0.extras == nil })
    }

    @Test
    func roundTrip_strandInstrumentChange_staysTheStrands() throws {
        var piano = InstrumentTable<BeatTime>()
        var celesta = InstrumentTable<BeatTime>()

        piano.insert(time: .zero, instrumentID: instrumentID("Piano"))
        celesta.insert(time: .zero, instrumentID: instrumentID("Celesta"))
        celesta.insert(time: beat(2, 4), instrumentID: instrumentID("Glockenspiel"))

        let part = Part(name: "Keys",
                        strands: [Strand(noteTable: quarterNotes([.e5, .f5, .g5, .a5]), extras: staffExtras(1)),
                                  Strand(noteTable: quarterNotes([.c4, .d4, .e4, .f4]), instrumentTable: celesta, extras: staffExtras(2))],
                        instrumentTable: piano)
        let back = try readMusicXMLText(writeMusicXML(standardBeatWork(parts: [part])))
        let backPart = try #require(standardBeatParts(of: back)?.first)
        let strandTable = try #require(backPart.strands.last?.instrumentTable)

        #expect(instrumentNames(backPart.instrumentTable, in: back) == ["Piano"])
        #expect(strandTable.map(\.time) == [.zero, beat(2, 4)])
        #expect(instrumentNames(strandTable, in: back) == ["Celesta", "Glockenspiel"])
    }
}
