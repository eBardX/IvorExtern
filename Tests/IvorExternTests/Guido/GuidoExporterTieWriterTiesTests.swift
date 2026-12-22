// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorTuning
import Testing

struct GuidoExporterTieWriterTiesTests {
}

// MARK: -

extension GuidoExporterTieWriterTiesTests {
    @Test
    func init_default_hasNoTies() {
        let ties = Guido.Exporter.TieWriter.Ties()

        #expect(ties.toneBegins.isEmpty)
        #expect(ties.toneEnds.isEmpty)
        #expect(ties.wholeBegin == nil)
        #expect(ties.wholeEnd == nil)
    }

    // Only the C of the first chord goes on, and then the whole note does.
    @Test
    func ties_ofSlices_areOfTonesOrWhole() throws {
        let slices = exportSlices([(0, 3, .c4), (0, 1, "E4")], at: [0, 1, 2, 3])
        let index = try #require(slices[0].tones.first { $0.pitch == .c4 }).index
        var writer = Guido.Exporter.TieWriter()
        let ties = slices.map { writer.advance(to: $0) }

        #expect(ties[0].toneBegins.mapValues(\.uintValue) == [index: 1])
        #expect(ties[0].wholeBegin == nil)
        #expect(ties[1].toneEnds.mapValues(\.uintValue) == [index: 1])
        #expect(ties[1].wholeBegin?.uintValue == 2)
        #expect(ties[2].wholeEnd?.uintValue == 2)
        #expect(ties[2].toneEnds.isEmpty)
        #expect(ties[2].wholeBegin == nil)
    }
}
