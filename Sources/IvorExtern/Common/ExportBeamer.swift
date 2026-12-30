// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming
internal import XestiNumbers

//
// Joins notes shorter than a quarter with beams, so that a reader sees the beat:
//
// - Notes are joined within a beat, or within each quarter of a longer, undivided one.
// - Plain eighths are joined across a half bar of an even number of quarters, a bar of three, or
//   a beat of up to three quarters, unless a shorter note or a tuplet starts there too. Joined in
//   pairs, they're joined only within each quarter, as other notes are.
// - Beats shorter than a quarter are joined up to one: 4/8 is 2+2 and 7/8 is 2+2+3. A meter
//   written in groups keeps its own, and so does a pulse set by hand that shapes the notation
//   (see `ExportBar.shapingPulse`).
// - Each term of a meter such as 3/4+3/8 is joined by its own rules.
// - Between 32nds or shorter notes, only the first beam crosses from one eighth of a beat to the
//   next, unless they're in a tuplet or the beat isn't a whole number of eighths.
// - A tuplet longer than a beat is joined as a whole.
// - A longer note and a two-note tremolo each end a beam. So does a rest, unless it's between two
//   notes of one beat and no longer than either, as in an eighth, a 16th rest and a 16th.
//
// Notes whose `exportBeam`s make a whole group are joined as those say, whatever the beat, and the
// notes around them as if there were none there. If the group no longer fits its notes, it's ignored.
//
// Free meter has no beats, so its notes are joined a quarter at a time, counted from the start of
// each run of short notes. Any rest ends a run.
//
internal struct ExportBeamer {
}

// MARK: -

extension ExportBeamer {

    // MARK: Internal Type Methods

    // `pieces`, which are those of `bar` in order, with their beams.
    internal static func beamed(_ pieces: [ExportPiece],
                                in bar: ExportBar,
                                eighthsInPairs: Bool = false) -> [ExportPiece] {
        let grid = ExportBeatGrid(bar)
        let pieces = _hinted(pieces)

        guard !grid.edges.isEmpty
        else { return _beamedFreely(pieces) }

        let spans = _spans(of: bar, in: grid)
        let starts = pieces.indices.map { index in
            pieces[index].isBeamHinted
                ? nil
                : _groupStart(of: index, in: pieces, spans: spans, grid: grid, eighthsInPairs: eighthsInPairs)
        }
        var result = pieces
        var first = 0

        while first < pieces.count {
            var end = first + 1

            guard let start = starts[first]
            else { first = end; continue }

            var indices = [first]

            while end < pieces.count {
                if starts[end] == start {
                    indices.append(end)
                } else if !_isInnerRest(end, in: pieces, starts: starts, spans: spans, grid: grid) {
                    break
                }

                end += 1
            }

            for (index, beams) in zip(indices, _beams(joining: indices, of: pieces, from: start, in: grid)) {
                result[index].beams = beams
            }

            first = end
        }

        return result
    }

    // The beams of the pieces at `indices` when they're joined in one group, whatever the beat.
    internal static func beams(joining indices: [Int],
                               of pieces: [ExportPiece],
                               in bar: ExportBar) -> [[ExportBeam]] {
        guard let first = indices.first
        else { return [] }

        let grid = ExportBeatGrid(bar)
        let position = grid.position(of: pieces[first].slice.start)

        return _beams(joining: indices,
                      of: pieces,
                      from: grid.beat(at: position)?.start ?? position,
                      in: grid)
    }

    // The beams of notes joined in one group, the first beam of each first. They're empty for a
    // note alone, or if one of them has no flag to turn into a beam.
    internal static func beams(joining stems: [Stem]) -> [[ExportBeam]] {
        guard stems.count > 1,
              stems.allSatisfy({ $0.flagCount > 0 })
        else { return stems.map { _ in [] } }

        func joins(_ index: Int,
                   _ nextIndex: Int,
                   _ level: Int) -> Bool {
            min(stems[index].flagCount, stems[nextIndex].flagCount) >= level
                && (level == 1 || !stems[nextIndex].breaksInnerBeams)
        }

        return stems.indices.map { index in
            (1...stems[index].flagCount).map { level in
                let joinsPrevious = index > 0 && joins(index - 1, index, level)
                let joinsNext = index + 1 < stems.count && joins(index, index + 1, level)

                switch (joinsPrevious, joinsNext) {
                case (false, false):
                    let pointsForward = index == 0 || (index + 1 < stems.count && stems[index].pointsForward)

                    return pointsForward ? .forwardHook : .backwardHook

                case (false, true):
                    return .begin

                case (true, false):
                    return .end

                case (true, true):
                    return .continue
                }
            }
        }
    }

    // Whether the pieces at `indices` can be one group with `beams`, or a note with flags if there's
    // one with none: they have only rests between them, each is untied, with as many flags as beams,
    // and each beam that begins goes on to its end.
    internal static func canBeam(_ indices: [Int],
                                 of pieces: [ExportPiece],
                                 as beams: [[ExportBeam]]) -> Bool {
        guard let first = indices.first,
              let last = indices.last,
              indices.count == beams.count,
              indices.allSatisfy({ _flagCount(pieces[$0]) > 0 && _isUntied(pieces[$0].slice) }),
              (first...last).filter({ !pieces[$0].slice.tones.isEmpty }) == indices
        else { return false }

        guard beams != [[]]
        else { return true }

        guard zip(indices, beams).allSatisfy({ _flagCount(pieces[$0]) == $1.count }),
              beams.first?.first == .begin,
              beams.last?.first == .end,
              beams.dropFirst().dropLast().allSatisfy({ $0.first == .continue })
        else { return false }

        return (1..<max(1, beams.map(\.count).max() ?? 1)).allSatisfy { level in
            _closes(beams.map { $0.count > level ? $0[level] : nil })
        }
    }

    // The runs of `indices` whose pieces have flags, without those that have none.
    internal static func flaggedRuns(_ indices: [Int],
                                     of pieces: [ExportPiece]) -> [[Int]] {
        indices.split { _flagCount(pieces[$0]) == 0 && _isUntied(pieces[$0].slice) }.map(Array.init)
    }

    // MARK: Private Type Properties

    private static let eighth  = Number(numerator: 1, denominator: 8)
    private static let quarter = Number(numerator: 1, denominator: 4)

    // MARK: Private Type Methods

    // `pieces` in free meter, with their beams. A note that runs past the end of its quarter ends
    // the group, and the next starts after it.
    private static func _beamedFreely(_ pieces: [ExportPiece]) -> [ExportPiece] {
        var result = pieces
        var first = 0

        while first < pieces.count {
            let start = pieces[first].slice.start.numberValue
            var end = first

            while end < pieces.count,
                  !pieces[end].isBeamHinted,
                  _flagCount(pieces[end]) > 0,
                  end == first || pieces[end].slice.start.numberValue - start < quarter {
                end += 1
            }

            let stems = pieces[first..<end].map { piece in
                let position = piece.slice.start.numberValue - start
                let length = piece.slice.end.numberValue - piece.slice.start.numberValue

                return Stem(flagCount: _flagCount(piece),
                            pointsForward: (position / (length * 2)).isInteger)
            }

            for (index, beams) in zip(first..<end, beams(joining: stems)) {
                result[index].beams = beams
            }

            first = max(end, first + 1)
        }

        return result
    }

    // The beams of the pieces at `indices`, joined in one group. A hook points away from the stretch it
    // ends, counting from `start`.
    private static func _beams(joining indices: [Int],
                               of pieces: [ExportPiece],
                               from start: Number,
                               in grid: ExportBeatGrid) -> [[ExportBeam]] {
        beams(joining: zip([nil] + indices, indices).map { previousIndex, index in
            let piece = pieces[index]
            let position = grid.position(of: piece.slice.start) - start
            let length = piece.slice.end.numberValue - piece.slice.start.numberValue

            return Stem(flagCount: _flagCount(piece),
                        breaksInnerBeams: previousIndex.map { _breaksInnerBeams(between: pieces[$0], and: piece, in: grid) } ?? false,
                        pointsForward: (position / (length * 2)).isInteger)
        })
    }

    private static func _breaksInnerBeams(between previous: ExportPiece,
                                          and piece: ExportPiece,
                                          in grid: ExportBeatGrid) -> Bool {
        let position = grid.position(of: piece.slice.start)

        guard let beat = grid.beat(at: position),
              ((beat.end - beat.start) / eighth).isInteger,
              ((position - beat.start) / eighth).isInteger
        else { return false }

        return [previous, piece].allSatisfy { _flagCount($0) > 2 && $0.noteValue?.tuplet == nil }
    }

    // Whether each beam of one level, by note, goes on from its beginning to its end without a gap.
    private static func _closes(_ beams: [ExportBeam?]) -> Bool {
        var isOpen = false

        for beam in beams {
            switch beam {
            case .backwardHook where !isOpen,
                 .forwardHook where !isOpen,
                 nil where !isOpen:
                break

            case .begin where !isOpen:
                isOpen = true

            case .continue where isOpen:
                break

            case .end where isOpen:
                isOpen = false

            default:
                return false
            }
        }

        return !isOpen
    }

    // The flags of a note that can be joined to others, or 0 for anything else.
    private static func _flagCount(_ piece: ExportPiece) -> Int {
        guard let noteValue = piece.noteValue,
              !piece.slice.tones.isEmpty,
              !piece.slice.isTwoNoteTremolo
        else { return 0 }

        return Int(convertToFlagCount(noteValue))
    }

    // Where the notes that the piece at `index` may be joined to start, as a position in `grid`,
    // or `nil` if it can't be joined to any.
    private static func _groupStart(of index: Int,
                                    in pieces: [ExportPiece],
                                    spans: [[Number]],
                                    grid: ExportBeatGrid,
                                    eighthsInPairs: Bool) -> Number? {
        let piece = pieces[index]
        let position = grid.position(of: piece.slice.start)

        guard _flagCount(piece) > 0,
              let span = _span(at: position, in: spans),
              let first = span.first,
              let inner = span.last(where: { $0 <= position }),
              let innerEnd = span.first(where: { $0 > position })
        else { return nil }

        if let tuplet = piece.tuplet {
            let start = grid.position(of: pieces[index - tuplet.index].slice.start)
            let end = grid.position(of: pieces[index - tuplet.index + tuplet.count - 1].slice.end)

            return start < inner || end > innerEnd ? start : inner
        }

        guard !eighthsInPairs
        else { return inner }

        let isPlain = pieces.allSatisfy {
            _span(at: grid.position(of: $0.slice.start), in: spans)?.first != first
                || _flagCount($0) == 0
                || (_flagCount($0) == 1 && $0.noteValue?.tuplet == nil)
        }

        return isPlain ? first : inner
    }

    // The beams `piece`'s notes ask for, none for flags; `nil` if none asks, or if they disagree.
    private static func _hint(_ piece: ExportPiece) -> [ExportBeam]? {
        let hints = piece.slice.tones.compactMap { convertToExportBeams($0.extras) }

        guard let first = hints.first,
              hints.allSatisfy({ $0 == first })
        else { return nil }

        return first
    }

    // `pieces` with the beams of every group their notes ask for that they can have.
    private static func _hinted(_ pieces: [ExportPiece]) -> [ExportPiece] {
        let hints = pieces.map(_hint)
        var result = pieces
        var open: [Int] = []

        for index in pieces.indices where !pieces[index].slice.tones.isEmpty {
            switch hints[index]?.first {
            case .begin:
                open = [index]
                continue

            case .continue:
                open.append(index)
                continue

            case .end:
                open.append(index)

            default:
                open = hints[index]?.isEmpty == true ? [index] : []
            }

            let beams = open.compactMap { hints[$0] }

            if canBeam(open, of: pieces, as: beams) {
                for (index, beams) in zip(open, beams) {
                    result[index].beams = beams
                    result[index].isBeamHinted = true
                }
            }

            open = []
        }

        return result
    }

    // Whether the piece at `index` is a rest that the notes on either side of it are joined across.
    private static func _isInnerRest(_ index: Int,
                                     in pieces: [ExportPiece],
                                     starts: [Number?],
                                     spans: [[Number]],
                                     grid: ExportBeatGrid) -> Bool {
        func beatStart(_ index: Int) -> Number? {
            let position = grid.position(of: pieces[index].slice.start)

            return _span(at: position, in: spans)?.last { $0 <= position }
        }

        guard index > 0,
              index + 1 < pieces.count,
              pieces[index].slice.tones.isEmpty,
              let noteValue = pieces[index].noteValue,
              starts[index - 1] != nil,
              starts[index - 1] == starts[index + 1],
              beatStart(index - 1) == beatStart(index + 1)
        else { return false }

        return convertToFlagCount(noteValue) >= max(_flagCount(pieces[index - 1]), _flagCount(pieces[index + 1]))
    }

    private static func _isUntied(_ slice: ExportSlice) -> Bool {
        slice.tones.allSatisfy { !slice.isTiedIn($0) && !slice.continues($0) }
    }

    // Beats joined up to a quarter. One eighth or less left at the end joins the last.
    private static func _shortBeatSpans(_ edges: [Number],
                                        beat: Number) -> [[Number]] {
        var spans = _split(edges, every: ceiling(quarter / beat).intValue).map { [$0[0], $0[$0.count - 1]] }

        if spans.count > 1,
           let last = spans.last,
           last[1] - last[0] <= eighth {
            spans.removeLast()
            spans[spans.count - 1][1] = last[1]
        }

        return spans
    }

    private static func _span(at position: Number,
                              in spans: [[Number]]) -> [Number]? {
        spans.first { span in
            zip(span, span.dropFirst()).contains { $0 <= position && position < $1 }
        }
    }

    // The edges of each stretch of beats with these `edges` that plain eighths are joined across,
    // including those inside it that other notes aren't joined across. Beats that are groups are
    // kept apart.
    private static func _spans(_ edges: [Number],
                               isGrouped: Bool) -> [[Number]] {
        let beats = zip(edges, edges.dropFirst()).map { $1 - $0 }

        guard let beat = beats.first
        else { return [] }

        if !isGrouped, beat < quarter {
            return _shortBeatSpans(edges, beat: beat)
        }

        if !isGrouped, beat == quarter {
            let size = beats.count == 3 ? 3 : beats.count.isMultiple(of: 2) ? 2 : 1

            return _split(edges, every: size)
        }

        return zip(edges, beats).flatMap { start, length -> [[Number]] in
            let count = length / quarter

            guard count.isInteger
            else { return [[start, start + length]] }

            let quarters = (0...count.intValue).map { start + Number($0) * quarter }

            return _split(quarters, every: count <= 3 ? count.intValue : 2)
        }
    }

    // The same for a full bar.
    private static func _spans(of bar: ExportBar,
                               in grid: ExportBeatGrid) -> [[Number]] {
        guard bar.shapingPulse == nil
        else { return _spans(grid.edges, isGrouped: true) }

        var spans: [[Number]] = []
        var first = 0

        for term in bar.meter.terms {
            let last = first + term.pulse.count

            spans += _spans(Array(grid.edges[first...last]), isGrouped: term.numerators.count > 1)
            first = last
        }

        return spans
    }

    // `edges` in runs of `count` stretches, each starting at the edge where the one before ends.
    private static func _split(_ edges: [Number],
                               every count: Int) -> [[Number]] {
        stride(from: 0, to: edges.count - 1, by: count).map {
            Array(edges[$0...min($0 + count, edges.count - 1)])
        }
    }
}
