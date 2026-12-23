// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorTiming

extension Guido.Exporter {

    // MARK: Internal Nested Types

    // Gathers the pieces of each sextuplet into one chunk, wrapped in a `\tuplet`. guidolib works
    // tuplets out from the lengths of their notes, but labels a sextuplet as two triplets, so no
    // other tuplet needs the tag. A sextuplet that a ramp starts or ends inside goes without it,
    // since the two tags would overlap.
    internal struct SextupletWriter {

        // MARK: Internal Initializers

        internal init(rampEdges: Set<ScoreTime>) {
            self.rampEdges = rampEdges
        }

        // MARK: Private Instance Properties

        private let rampEdges: Set<ScoreTime>

        private var body: [GMNSymbol] = []
        private var opening: (start: ScoreTime, tags: [GMNSymbol])?
    }
}

// MARK: -

extension Guido.Exporter.SextupletWriter {

    // MARK: Internal Instance Methods

    // Starts a sextuplet if one starts with the piece at `index`, taking the tags written before
    // it from `symbols` to go outside it.
    internal mutating func begin(at index: Int,
                                 of pieces: [ExportPiece],
                                 after symbols: inout [GMNSymbol]) {
        guard let tuplet = pieces[index].tuplet,
              tuplet.number == 6,
              tuplet.isFirst
        else { return }

        let start = pieces[index].slice.start
        let end = pieces[index + tuplet.count - 1].slice.end

        guard !rampEdges.contains(where: { $0 > start && $0 < end })
        else { return }

        opening = (start, symbols)
        symbols = []
    }

    // The chunk to write once `piece` is, or `nil` partway through a sextuplet.
    internal mutating func chunk(of piece: ExportPiece,
                                 _ symbols: [GMNSymbol]) -> (start: ScoreTime, symbols: [GMNSymbol])? {
        guard let opening
        else { return (piece.slice.start, symbols) }

        body += symbols

        guard piece.tuplet?.isLast == true
        else { return nil }

        defer {
            self.opening = nil
            body = []
        }

        return (opening.start, opening.tags + [.tag(.tuplet(makeGuidoSextuplet(body)))])
    }
}
