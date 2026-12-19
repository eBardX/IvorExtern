// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import Testing

struct GuidoImporterTempoEventTests {
}

// MARK: -

extension GuidoImporterTempoEventTests {
    @Test
    func init_storesValues() {
        let event = Guido.Importer.TempoEvent(beatTime: beat(1, 4), tempo: tempo("1/4=80"), text: "Meno")

        #expect(event.beatTime == beat(1, 4))
        #expect(event.tempo == tempo("1/4=80"))
        #expect(event.text == "Meno")
    }

    @Test
    func init_wordsAlone_haveNoTempo() {
        let event = Guido.Importer.TempoEvent(beatTime: .zero, tempo: nil, text: "a tempo")

        #expect(event.tempo == nil)
        #expect(event.text == "a tempo")
    }
}
