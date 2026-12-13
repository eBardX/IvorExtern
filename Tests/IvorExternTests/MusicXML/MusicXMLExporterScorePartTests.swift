// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct MusicXMLExporterScorePartTests {
}

// MARK: -

extension MusicXMLExporterScorePartTests {
    @Test
    func makeScorePart_channelWithoutInstrument_declaresTheVanillaInstrument() {
        let part = Part(name: "Lead", noteTable: quarterNotes([.c4]), extras: channelExtras(3))
        let (scorePart, partInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.id) == ["P1-I1"])
        #expect(scorePart.instrument.map(\.name) == ["Vanilla"])
        #expect(timelineIDs(partInstruments) == [["P1-I1"]])
        #expect(partInstruments.instrument(forStrand: 0, at: .zero) == nil)
    }

    @Test
    func makeScorePart_instrumentChange_declaresBothAndChangesAtItsTime() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero, instrumentID: instrumentID("Flute"))
        instrumentTable.insert(time: BeatTime(2), instrumentID: instrumentID("Piccolo"))
        instrumentTable.insert(time: BeatTime(3), instrumentID: instrumentID("Flute"))

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5, .d5, .e5, .f5]), instrumentTable: instrumentTable)
        let (scorePart, partInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())
        let changes = partInstruments.changes(forStrand: 0)

        #expect(scorePart.instrument.map(\.name) == ["Flute", "Piccolo"])
        #expect(try #require(partInstruments.strandTimelines.first).map(\.time) == [.zero, BeatTime(2), BeatTime(3)])
        #expect(changes.map(\.0) == [BeatTime(2), BeatTime(3)])
        #expect(changes.map { $0.1.group.first?.instrumentChange?.id } == ["P1-I2", "P1-I1"])
        #expect(changes.map { $0.1.group.first?.midiInstrument?.midiProgram?.uintValue } == [73, 74])
        #expect(partInstruments.instrument(forStrand: 0, at: BeatTime(1)) == nil)
        #expect(partInstruments.instrument(forStrand: 0, at: BeatTime(2))?.id == "P1-I2")
        #expect(partInstruments.instrument(forStrand: 0, at: BeatTime(3)) == nil)
    }

    @Test
    func makeScorePart_noInstrument_declaresNone() {
        let part = Part(name: "Melody", noteTable: quarterNotes([.c4]))
        let (scorePart, partInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.id == "P1")
        #expect(scorePart.name.value == "Melody")
        #expect(scorePart.instrument.isEmpty)
        #expect(partInstruments.strandTimelines.isEmpty)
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
    func makeScorePart_strandBalance_declaresItsInstrumentAtItsVolume() {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Piano"),
                               extras: Extras(elements: [Extra(name: Extra.midiVolume.name, values: [.double(80)])]))

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5])),
                                  Strand(noteTable: quarterNotes([.c3]), balance: -6),
                                  Strand(noteTable: quarterNotes([.c4]), balance: 12)],
                        instrumentTable: instrumentTable)
        let (scorePart, partInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.name) == ["Piano", "Piano", "Piano"])
        #expect(scorePart.group2.map(\.midiInstrument?.volume) == [80, 56.6357, 100])
        #expect(timelineIDs(partInstruments) == [["P1-I1"], ["P1-I2"], ["P1-I3"]])
    }

    @Test
    func makeScorePart_strandBalanceWithoutVolume_scalesTheDefaultChannelVolume() {
        let part = Part(name: "Lead", strands: [Strand(noteTable: quarterNotes([.c5]), balance: -12)])
        let (scorePart, _) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.name) == ["Vanilla", "Vanilla"])
        #expect(scorePart.group2.last?.midiInstrument?.volume == 39.4636)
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
        let (scorePart, partInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.name) == ["Piano", "Celesta"])
        #expect(timelineIDs(partInstruments) == [["P1-I1"], ["P1-I2"]])
        #expect(partInstruments.instrument(forStrand: 0, at: .zero) == nil)
        #expect(partInstruments.instrument(forStrand: 1, at: .zero)?.id == "P1-I2")
    }

    @Test
    func makeScorePart_strandNamingThePartsInstrument_reusesItsDeclaration() {
        var piano = InstrumentTable<BeatTime>()

        piano.insert(time: .zero, instrumentID: instrumentID("Piano"))

        let part = Part(name: "Keys",
                        strands: [Strand(noteTable: quarterNotes([.e5])),
                                  Strand(noteTable: quarterNotes([.c5]), instrumentTable: piano)],
                        instrumentTable: piano)
        let (scorePart, partInstruments) = MusicXML.Exporter.makeScorePart(id: "P1", part: part, work: testWork())

        #expect(scorePart.instrument.map(\.id) == ["P1-I1"])
        #expect(timelineIDs(partInstruments) == [["P1-I1"], ["P1-I1"]])
        #expect(partInstruments.instrument(forStrand: 1, at: .zero) == nil)
    }
}
