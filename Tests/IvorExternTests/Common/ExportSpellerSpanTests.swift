// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct ExportSpellerSpanTests {
}

// MARK: -

extension ExportSpellerSpanTests {
    @Test
    func clipped_isThePartBetweenThePositions() throws {
        let span = try #require(exportSpans("1/2").first)
        let inner = span.clipped(from: frac(1, 8), to: frac(3, 8))
        let outer = span.clipped(from: 0, to: 1)

        #expect(inner.start == frac(1, 8))
        #expect(inner.end == frac(3, 8))
        #expect(inner.length == frac(1, 4))
        #expect(outer.start == span.start)
        #expect(outer.end == span.end)
    }

    @Test
    func isIndivisible_isATwoNoteTremolo() throws {
        #expect(try exportSpans("1/2", ornament: measuredTremolo(.e4)).map(\.isIndivisible) == [true])
        #expect(try exportSpans("1/2", ornament: measuredTremolo()).map(\.isIndivisible) == [false])
        #expect(try exportSpans("1/2").map(\.isIndivisible) == [false])
    }

    @Test
    func isRest() throws {
        #expect(try exportSpans("1/4 r1/4").map(\.isRest) == [false, true])
    }

    @Test
    func length() throws {
        #expect(try exportSpans("1/4 r1/6").map(\.length) == [frac(1, 4), frac(1, 6)])
    }

    @Test
    func startsTremolo_isOnlyWhereItsNoteIsAttacked() throws {
        let span = try #require(exportSpans("1/2", ornament: measuredTremolo()).first)
        let tiedSlice = ExportSlice(end: span.slice.end, start: scoreTime(1, 4), tones: span.slice.tones)
        let tiedSpan = ExportSpeller.Span(end: span.end, slice: tiedSlice, start: frac(1, 4))

        #expect(span.startsTremolo)
        #expect(!tiedSpan.startsTremolo)
        #expect(try exportSpans("1/2 r1/2").map(\.startsTremolo) == [false, false])
    }
}
