// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorModel
import Testing

struct GuidoExporterVoiceFrameTests {
}

// MARK: -

extension GuidoExporterVoiceFrameTests {
    @Test
    func init_storesValues() {
        let frame = Guido.Exporter.VoiceFrame(hidesRests: true,
                                              part: Part(name: "Violin"),
                                              showsInstrument: false,
                                              stemDirectives: [(scoreTime(1), .stemDirection(GMNStemDirection(kind: .down)))])

        #expect(frame.hidesRests)
        #expect(frame.part.name == "Violin")
        #expect(!frame.showsInstrument)
        #expect(frame.stemDirectives.map(\.0) == [scoreTime(1)])
    }
}
