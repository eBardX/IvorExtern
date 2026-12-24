// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import IvorTiming
import Testing

struct MusicXMLImporterInstrumentChangeTests {
}

// MARK: -

extension MusicXMLImporterInstrumentChangeTests {
    @Test
    func equality_comparesEveryValue() {
        let change = MusicXML.Importer.InstrumentChange(scoreTime: scoreTime(1, 2), id: "I2")

        #expect(change == MusicXML.Importer.InstrumentChange(scoreTime: scoreTime(1, 2), id: "I2"))
        #expect(change != MusicXML.Importer.InstrumentChange(scoreTime: scoreTime(1, 2), id: "I1"))
        #expect(change != MusicXML.Importer.InstrumentChange(scoreTime: .zero, id: "I2"))
    }

    @Test
    func init_defaults() {
        #expect(MusicXML.Importer.InstrumentChange(scoreTime: .zero, id: "I1").replacement == nil)
    }

    @Test
    func init_storesValues() throws {
        let mxlChange = MXLInstrumentChange(id: "I1",
                                            virtualInstrumentData: MXLVirtualInstrumentData(instrumentSound: "wind.flutes.flute"))
        let replacement = try #require(MusicXML.Importer.InstrumentReplacement(mxlChange, midiInstrument: nil))
        let change = MusicXML.Importer.InstrumentChange(scoreTime: scoreTime(3, 4),
                                                        id: "I2",
                                                        replacement: replacement)

        #expect(change.scoreTime == scoreTime(3, 4))
        #expect(change.id == "I2")
        #expect(change.replacement == replacement)
    }
}
