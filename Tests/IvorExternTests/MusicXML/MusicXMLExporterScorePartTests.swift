// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct MusicXMLExporterScorePartTests {
}

// MARK: -

extension MusicXMLExporterScorePartTests {
    @Test
    func makeScorePart_channelWithoutInstrument_declaresTheVanillaInstrument() {
        let part = Part(name: "Lead", noteTable: quarterNotes([.c4]), extras: channelExtras(3))
        let (scorePart, strandInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.id) == ["P1-I1"])
        #expect(scorePart.instrument.map(\.name) == ["Vanilla"])
        #expect(strandInstruments.isEmpty)
    }

    @Test
    func makeScorePart_noInstrument_declaresNone() {
        let part = Part(name: "Melody", noteTable: quarterNotes([.c4]))
        let (scorePart, strandInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.id == "P1")
        #expect(scorePart.name.value == "Melody")
        #expect(scorePart.instrument.isEmpty)
        #expect(strandInstruments.isEmpty)
    }

    @Test
    func makeScorePart_partInstrument_isTheFirstScoreInstrument() {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero, instrumentID: instrumentID("Flute"))

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5]), instrumentTable: instrumentTable)
        let (scorePart, _) = MusicXML.Exporter.makeScorePart(id: "P2", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.id) == ["P2-I1"])
        #expect(scorePart.instrument.map(\.name) == ["Flute"])
    }

    @Test
    func makeScorePart_strandInstrument_addsAScoreInstrument() {
        var piano = InstrumentTable<BeatTime>()
        var celesta = InstrumentTable<BeatTime>()

        piano.insert(time: .zero, instrumentID: instrumentID("Piano"))
        celesta.insert(time: .zero, instrumentID: instrumentID("Celesta"))

        let part = Part(name: "Keys",
                        strands: [Strand(noteTable: quarterNotes([.e5])),
                                  Strand(noteTable: quarterNotes([.c5]), instrumentTable: celesta)],
                        instrumentTable: piano)
        let (scorePart, strandInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.name) == ["Piano", "Celesta"])
        #expect(strandInstruments == [1: "P1-I2"])
    }

    @Test
    func makeScorePart_strandNamingThePartsInstrument_reusesItsDeclaration() {
        var piano = InstrumentTable<BeatTime>()

        piano.insert(time: .zero, instrumentID: instrumentID("Piano"))

        let part = Part(name: "Keys",
                        strands: [Strand(noteTable: quarterNotes([.e5])),
                                  Strand(noteTable: quarterNotes([.c5]), instrumentTable: piano)],
                        instrumentTable: piano)
        let (scorePart, strandInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.id) == ["P1-I1"])
        #expect(strandInstruments == [1: "P1-I1"])
    }
}
