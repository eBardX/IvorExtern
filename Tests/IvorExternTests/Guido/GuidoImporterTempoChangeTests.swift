// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorTiming
import Testing

struct GuidoImporterTempoChangeTests {
}

// MARK: -

extension GuidoImporterTempoChangeTests {
    @Test
    func init_storesValues() {
        let change = Guido.Importer.TempoChange(after: tempo("1/4=80"), direction: .accelerando, end: scoreTime(1, 2), start: scoreTime(1, 4))

        #expect(change.after == tempo("1/4=80"))
        #expect(change.direction == .accelerando)
        #expect(change.end == scoreTime(1, 2))
        #expect(change.start == scoreTime(1, 4))
    }

    @Test
    func init_withoutATargetTempo() {
        let change = Guido.Importer.TempoChange(after: nil, direction: .ritardando, end: scoreTime(1, 2), start: .zero)

        #expect(change.after == nil)
    }
}
