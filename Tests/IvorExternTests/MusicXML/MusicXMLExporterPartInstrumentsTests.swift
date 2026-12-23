// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import IvorTiming
import Testing
import XestiNumbers

struct MusicXMLExporterPartInstrumentsTests {
}

// MARK: -

extension MusicXMLExporterPartInstrumentsTests {
    @Test
    func changes_laterEntries_carryTheChangeAndItsMidiInstrument() throws {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: ["P1-I2": MXLMidiInstrument(id: "P1-I2")],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1"),
                                                                                   (time: ScoreTime(4), id: "P1-I2")]])
        let changes = partInstruments.changes(forStrand: 0)
        let group = try #require(changes.first?.1.group.first)

        #expect(changes.map(\.0) == [ScoreTime(4)])
        #expect(group.instrumentChange?.id == "P1-I2")
        #expect(group.midiInstrument?.id == "P1-I2")
    }

    @Test
    func changes_onlyTheFirstEntry_isEmpty() {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1")]])

        #expect(partInstruments.changes(forStrand: 0).isEmpty)
    }

    @Test
    func changes_strandOutOfRange_isEmpty() {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: nil,
                                                                midiInstruments: [:],
                                                                strandTimelines: [])

        #expect(partInstruments.changes(forStrand: 2).isEmpty)
    }

    @Test
    func changes_withoutMidiInstrument_carriesOnlyTheChange() throws {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1"),
                                                                                   (time: ScoreTime(2), id: "P1-I2")]])
        let group = try #require(partInstruments.changes(forStrand: 0).first?.1.group.first)

        #expect(group.instrumentChange?.id == "P1-I2")
        #expect(group.midiInstrument == nil)
    }

    @Test
    func instrument_afterAChange_namesTheNewOne() {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1"),
                                                                                   (time: ScoreTime(4), id: "P1-I2")]])

        #expect(partInstruments.instrument(forStrand: 0, at: ScoreTime(4))?.id == "P1-I2")
        #expect(partInstruments.instrument(forStrand: 0, at: ScoreTime(6))?.id == "P1-I2")
    }

    @Test
    func instrument_beforeTheFirstEntry_namesTheFirst() {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: ScoreTime(2), id: "P1-I2")]])

        #expect(partInstruments.instrument(forStrand: 0, at: .zero)?.id == "P1-I2")
    }

    @Test
    func instrument_partsFirst_isNil() {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1"),
                                                                                   (time: ScoreTime(4), id: "P1-I2")]])

        #expect(partInstruments.instrument(forStrand: 0, at: .zero) == nil)
        #expect(partInstruments.instrument(forStrand: 0, at: ScoreTime(3)) == nil)
    }

    @Test
    func instrument_strandOutOfRange_isNil() {
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: nil,
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1")]])

        #expect(partInstruments.instrument(forStrand: 1, at: .zero) == nil)
    }
}
