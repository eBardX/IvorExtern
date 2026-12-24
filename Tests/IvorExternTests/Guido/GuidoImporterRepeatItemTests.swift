// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorTiming
import Testing
import XestiNumbers

struct GuidoImporterRepeatItemTests {
}

// MARK: -

extension GuidoImporterRepeatItemTests {
    @Test
    func init_defaults() throws {
        let duration = Guido.Duration(numberValue: Number(numerator: 1, denominator: 4))
        let octave = try #require(GMNPitch.Octave(intValue: 1))
        let item = Guido.Importer.RepeatItem(content: .mark(.open),
                                             lastDuration: duration,
                                             lastOctave: octave)

        #expect(!item.hasLength)
        #expect(item.start == .zero)
    }

    @Test
    func init_storesValues() throws {
        let duration = Guido.Duration(numberValue: Number(numerator: 3, denominator: 8))
        let octave = try #require(GMNPitch.Octave(intValue: 2))
        let item = Guido.Importer.RepeatItem(content: .mark(.close),
                                             start: scoreTime(1, 2),
                                             hasLength: true,
                                             lastDuration: duration,
                                             lastOctave: octave)

        #expect(repeatItemSummary([item]) == ["close"])
        #expect(item.hasLength)
        #expect(item.lastDuration == duration)
        #expect(item.lastOctave == octave)
        #expect(item.start == scoreTime(1, 2))
    }

    // Only the last tag of each voice counts.
    @Test(arguments: [("[ \\slurBegin c d \\slurEnd ]", true),
                      ("[ c d \\slurBegin ]", false),
                      ("[ \\slur( c d ) ]", false)])
    func isSpanEnd_tag(gmn: String,
                       expected: Bool) throws {
        let items = try Guido.Importer.Walker(variables: [:]).repeatItems(guidoVoice(gmn))

        #expect(items.last?.isSpanEnd == expected)
    }

    @Test
    func isSpanEnd_withoutATag_isFalse() throws {
        let items = try Guido.Importer.Walker(variables: [:]).repeatItems(guidoVoice("[ c \\repeatEnd ]"))

        #expect(items.map(\.isSpanEnd) == [false, false])
    }
}
