// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorTiming

private import XestiTools

extension Guido.Exporter {

    // MARK: Internal Type Methods

    // A ramp that ends with the music ends after its last note.
    internal static func appendTrailingTempos(_ tempos: ArraySlice<(ScoreTime, GMNTag)>,
                                              to chunks: inout [(start: ScoreTime, symbols: [GMNSymbol])]) {
        if let last = chunks.indices.last, case .tempoChange = tempos.first?.1 {
            chunks[last].symbols += tempos.map { .tag($0.1) }
        }
    }

    // A rest, or if it's hidden, an `empty`: a note that takes its time but isn't drawn.
    internal static func makeRestSymbols(duration: ScoreDuration,
                                         isHidden: Bool) throws(Guido.Error) -> [GMNSymbol] {
        guard let length = convertToGuidoDuration(duration)
        else { throw Guido.Error.unrepresentableDuration("\(duration)") }

        guard isHidden
        else { return [.rest(GMNRest(duration: length))] }

        return [.note(GMNNote(pitch: GMNPitch(name: .empty, accidental: .omitted, octave: nil), duration: length))]
    }

    // A tone in `beginIdents` gets a `\tieBegin` before it, and one in
    // `endIdents` a `\tieEnd` after it, both keyed by the tone's index; only
    // a chord segment can hold them, so a lone tone with either is written
    // as a one-tone chord.
    internal static func makeSymbols(tones: [ExportTone],
                                     duration: ScoreDuration,
                                     beginIdents: [Int: GMNTag.Ident],
                                     endIdents: [Int: GMNTag.Ident]) throws(Guido.Error) -> [GMNSymbol] {
        guard let length = convertToGuidoDuration(duration)
        else { throw Guido.Error.unrepresentableDuration("\(duration)") }

        if tones.count == 1, beginIdents.isEmpty, endIdents.isEmpty {
            let pitch = try convertToGuidoPitch(tones[0].pitch)

            return [.note(GMNNote(pitch: pitch, duration: length))]
        }

        var segments: [GMNChord.Segment] = []

        for tone in tones {
            let gPitch = try convertToGuidoPitch(tone.pitch)
            var symbols: [GMNSymbol] = []

            if let ident = beginIdents[tone.index] {
                symbols.append(.tag(.tie(GMNTie(ident: ident, span: .begin).require())))
            }

            symbols.append(.note(GMNNote(pitch: gPitch, duration: length)))

            if let ident = endIdents[tone.index] {
                symbols.append(.tag(.tie(GMNTie(ident: ident, span: .end).require())))
            }

            guard let segment = GMNChord.Segment(symbols: symbols)
            else { throw Guido.Error.unrepresentableDuration("\(duration)") }

            segments.append(segment)
        }

        guard let chord = GMNChord(segments: segments)
        else { throw Guido.Error.unrepresentableDuration("\(duration)") }

        return [.chord(chord)]
    }

    internal static func makeTieSymbols(_ ident: GMNTag.Ident?,
                                        _ span: GMNTag.Span) -> [GMNSymbol] {
        ident.map { [.tag(.tie(GMNTie(ident: $0, span: span).require()))] } ?? []
    }
}
