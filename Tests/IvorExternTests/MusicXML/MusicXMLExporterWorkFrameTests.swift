// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing

struct MusicXMLExporterWorkFrameTests {
}

// MARK: -

extension MusicXMLExporterWorkFrameTests {
    @Test
    func init_storesValues() {
        let frame = MusicXML.Exporter.WorkFrame(bars: [],
                                                divisions: 12,
                                                keyTimes: [.zero],
                                                tempoMap: TempoMap())

        #expect(frame.bars.isEmpty)
        #expect(frame.divisions == 12)
        #expect(frame.keyTimes == [.zero])
        #expect(frame.tempoMap.isEmpty)
    }
}
