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
                                                keys: (barKeys: [:], midBarKeys: [:]),
                                                keyTimes: [.zero],
                                                tempoMap: TempoMap())

        #expect(frame.bars.isEmpty)
        #expect(frame.divisions == 12)
        #expect(frame.keys.barKeys.isEmpty)
        #expect(frame.keys.midBarKeys.isEmpty)
        #expect(frame.keyTimes == [.zero])
        #expect(frame.tempoMap.isEmpty)
    }
}
