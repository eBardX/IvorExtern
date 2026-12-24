// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import IvorTiming
import Testing

struct MusicXMLImporterInstrumentSegmentTests {
}

// MARK: -

extension MusicXMLImporterInstrumentSegmentTests {
    @Test
    func equality_comparesEveryValue() {
        let segment = MusicXML.Importer.InstrumentSegment(time: scoreTime(1, 2), id: "I2")

        #expect(segment == MusicXML.Importer.InstrumentSegment(time: scoreTime(1, 2), id: "I2"))
        #expect(segment != MusicXML.Importer.InstrumentSegment(time: scoreTime(1, 2), id: "I1"))
        #expect(segment != MusicXML.Importer.InstrumentSegment(time: .zero, id: "I2"))
    }

    @Test
    func init_defaults() {
        #expect(MusicXML.Importer.InstrumentSegment(time: .zero, id: "I1").replacement == nil)
    }

    @Test
    func init_noID() {
        let segment = MusicXML.Importer.InstrumentSegment(time: .zero, id: nil)

        #expect(segment.id == nil)
    }

    @Test
    func init_storesValues() throws {
        let mxlChange = MXLInstrumentChange(id: "I1",
                                            virtualInstrumentData: MXLVirtualInstrumentData(instrumentSound: "wind.flutes.flute"))
        let replacement = try #require(MusicXML.Importer.InstrumentReplacement(mxlChange, midiInstrument: nil))
        let segment = MusicXML.Importer.InstrumentSegment(time: scoreTime(3, 4),
                                                          id: "I2",
                                                          replacement: replacement)

        #expect(segment.time == scoreTime(3, 4))
        #expect(segment.id == "I2")
        #expect(segment.replacement == replacement)
    }
}
