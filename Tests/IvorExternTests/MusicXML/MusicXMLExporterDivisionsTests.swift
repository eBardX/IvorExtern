// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct MusicXMLExporterDivisionsTests {
}

// MARK: -

extension MusicXMLExporterDivisionsTests {
    @Test
    func makeDivisions_countsEveryCut() throws {
        let part = Part<ScoreTime, Pitch>(name: "P")
        let pieces = try exportBarPieces("3/4", "1/12 r2/3")

        #expect(MusicXML.Exporter.makeDivisions(parts: [part], pieces: [], tempoMap: TempoMap(), bars: []) == 1)
        #expect(MusicXML.Exporter.makeDivisions(parts: [part], pieces: pieces, tempoMap: TempoMap(), bars: []) == 3)
    }
}
