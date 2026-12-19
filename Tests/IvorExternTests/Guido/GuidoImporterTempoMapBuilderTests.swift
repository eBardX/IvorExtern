// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiTools

struct GuidoImporterTempoMapBuilderTests {
}

// MARK: -

extension GuidoImporterTempoMapBuilderTests {
    @Test(arguments: Fixtures.guidoTempoOneVoice)
    func build_oneVoice(body: String,
                        expected: [String]) throws {
        #expect(try tempoSummary(readGuido("[ \(body) ]")) == expected)
    }

    @Test(arguments: Fixtures.guidoTempoSeveralVoices)
    func build_severalVoices(gmn: String,
                             expected: [String]) throws {
        #expect(try tempoSummary(readGuido(gmn)) == expected)
    }

    @Test
    func read_tempoChange_keepsItsNotes() throws {
        let notes = try guidoNotes(#"[ c/4 \rit(d e) \accelBegin f \accelEnd g ]"#)

        #expect(notes.count == 5)
    }
}
