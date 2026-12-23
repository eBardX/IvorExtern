// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct GuidoExporterChunksTests {
}

// MARK: -

extension GuidoExporterChunksTests {
    @Test
    func appendTrailingTempos_noChunks_changesNothing() throws {
        let change = try GMNTag.tempoChange(#require(GMNTempoChange(direction: .accelerando, span: .end)))
        var chunks: [(start: ScoreTime, symbols: [GMNSymbol])] = []

        Guido.Exporter.appendTrailingTempos([(scoreTime(1), change)], to: &chunks)

        #expect(chunks.isEmpty)
    }

    @Test
    func appendTrailingTempos_rampEnd_goesAfterTheLastChunk() throws {
        let change = try GMNTag.tempoChange(#require(GMNTempoChange(direction: .accelerando, span: .end)))
        let tempo = GMNTag.tempo(GMNTempo(tempo: "Allegro"))
        var chunks: [(start: ScoreTime, symbols: [GMNSymbol])] = [(.zero, []), (scoreTime(1), [])]

        Guido.Exporter.appendTrailingTempos([(scoreTime(2), change), (scoreTime(2), tempo)], to: &chunks)

        #expect(chunks[0].symbols.isEmpty)
        #expect(chunks[1].symbols == [.tag(change), .tag(tempo)])
    }

    @Test
    func appendTrailingTempos_tempoOnly_isLeftOut() {
        var chunks: [(start: ScoreTime, symbols: [GMNSymbol])] = [(.zero, [])]

        Guido.Exporter.appendTrailingTempos([(scoreTime(1), .tempo(GMNTempo(tempo: "Allegro")))], to: &chunks)

        #expect(chunks[0].symbols.isEmpty)
    }

    @Test
    func makeRestSymbols_hidden_isAnEmptyNote() throws {
        let length = try #require(GMNDuration(numerator: 1, denominator: 4))
        let pitch = GMNPitch(name: .empty, accidental: .omitted, octave: nil)

        #expect(try Guido.Exporter.makeRestSymbols(duration: dur(1, 4), isHidden: true) == [.note(GMNNote(pitch: pitch, duration: length))])
        #expect(try Guido.Exporter.makeRestSymbols(duration: dur(1, 4), isHidden: false) == [.rest(GMNRest(duration: length))])
    }

    @Test
    func makeRestSymbols_noLength_throws() {
        #expect(throws: Guido.Error.self) {
            try Guido.Exporter.makeRestSymbols(duration: .zero, isHidden: false)
        }
    }

    @Test
    func makeSymbols_noLength_throws() {
        let tones = exportSlices([(0, 1, .c4)], at: [0, 1])[0].tones

        #expect(throws: Guido.Error.self) {
            try Guido.Exporter.makeSymbols(tones: tones, duration: .zero, beginIdents: [:], endIdents: [:])
        }
    }

    @Test
    func makeSymbols_oneTone_isAChordOnlyWithATie() throws {
        let tones = exportSlices([(0, 1, .c4)], at: [0, 1])[0].tones
        let ident = try #require(GMNTag.Ident(uintValue: 1))
        let note = try GMNSymbol.note(GMNNote(pitch: convertToGuidoPitch(.c4), duration: GMNDuration(numerator: 1, denominator: 1)))
        let tie = try GMNSymbol.tag(.tie(#require(GMNTie(ident: ident, span: .begin))))
        let segment = try #require(GMNChord.Segment(symbols: [tie, note]))
        let chord = try GMNSymbol.chord(#require(GMNChord(segments: [segment])))

        #expect(try Guido.Exporter.makeSymbols(tones: tones, duration: dur(1), beginIdents: [:], endIdents: [:]) == [note])
        #expect(try Guido.Exporter.makeSymbols(tones: tones, duration: dur(1), beginIdents: [0: ident], endIdents: [:]) == [chord])
    }

    @Test
    func makeSymbols_severalTones_haveTheirOwnTieEnds() throws {
        let tones = exportSlices([(0, 1, .c4), (0, 1, "E4")], at: [0, 1])[0].tones
        let ident = try #require(GMNTag.Ident(uintValue: 3))
        let symbols = try Guido.Exporter.makeSymbols(tones: tones, duration: dur(1), beginIdents: [:], endIdents: [1: ident])

        guard case let .chord(chord)? = symbols.first
        else { Issue.record("Expected a chord"); return }

        #expect(symbols.count == 1)
        #expect(chord.segments.map(\.symbols.count) == [1, 2])
        #expect(try chord.segments[1].symbols.last == .tag(.tie(#require(GMNTie(ident: ident, span: .end)))))
    }

    @Test
    func makeTieSymbols_ident_isATagOrNothing() throws {
        let ident = try #require(GMNTag.Ident(uintValue: 2))

        #expect(try Guido.Exporter.makeTieSymbols(ident, .end) == [.tag(.tie(#require(GMNTie(ident: ident, span: .end))))])
        #expect(Guido.Exporter.makeTieSymbols(nil, .begin).isEmpty)
    }
}
