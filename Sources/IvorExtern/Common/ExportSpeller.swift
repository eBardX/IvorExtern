// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming
internal import XestiNumbers

//
// Cuts slices into pieces that one note value each can write, so that a reader sees the beat:
//
// - A rest filling its bar stays whole.
// - Notes whose times divide a beat, part of one, two beats or the bar by a tuplet number are
//   grouped as one tuplet, and cut only at its edges. Six equal ones in a quarter are a sextuplet.
// - A note within one beat is cut only if it needs several tied values.
// - A note starting on a beat is one value if it ends on a beat and has one dot at most, or if
//   it's a dotted value over an undotted beat. Otherwise it's cut at a beat.
// - A note starting off the beat is cut at the next one, except for simple syncopation: a value
//   one beat long, starting halfway through a beat.
// - In a bar of four equal beats, only a note filling whole beats crosses the middle, unless it
//   starts the bar.
// - Rests follow the same rules without those exceptions.
//
// Free meter has no beats, so its notes are only cut into note values. A slice that no note
// values write stays whole, with none. So does a two-note tremolo, and a single-note tremolo
// that one value can write.
//
internal struct ExportSpeller {
}

// MARK: -

extension ExportSpeller {

    // MARK: Internal Type Methods

    // The pieces of `slices` in each of `bars`, in order, without beams. The slices' boundaries must
    // include every bar line of `bars`.
    internal static func barPieces(of slices: [ExportSlice],
                                   in bars: [ExportBar]) -> [(bar: ExportBar, pieces: [ExportPiece])] {
        var index = 0

        return bars.enumerated().map { barIndex, bar in
            let isLastBar = barIndex == bars.count - 1
            let first = index

            while index < slices.count,
                  isLastBar || slices[index].start < bar.end {
                index += 1
            }

            return (bar, _pieces(of: slices[first..<index], in: bar))
        }
    }

    // What's left of the denominator of `number` without its factors of 2: 1 for a plain
    // position or length, 3 for one in a triplet. `nil` if it's inexact or too fine.
    internal static func oddPart(_ number: Number) -> Int? {
        guard number.isExact,
              number.denominator <= maximumDenominator
        else { return nil }

        var part = number.denominator.intValue

        while part.isMultiple(of: 2) {
            part /= 2
        }

        return part
    }

    // The pieces of `slices`, in order, with their beams (see `barPieces(of:in:)`). With `eighthsInPairs`, plain eighths are
    // joined a quarter at a time (see `ExportBeamer`).
    internal static func pieces(of slices: [ExportSlice],
                                in bars: [ExportBar],
                                eighthsInPairs: Bool = false) -> [ExportPiece] {
        barPieces(of: slices, in: bars).flatMap { bar, pieces in
            ExportBeamer.beamed(pieces, in: bar, eighthsInPairs: eighthsInPairs)
        }
    }

    // MARK: Private Type Properties

    private static let maximumDenominator = Number(1 << 24)

    // MARK: Private Type Methods

    // The end of the first piece of a plain span starting on a beat, or `nil` if it needs no
    // cut at a beat.
    private static func _cutFromBeat(_ span: Span,
                                     in grid: ExportBeatGrid) -> Number? {
        let isCutAtMiddle = grid.middle.map { span.start > 0 && span.start < $0 && $0 < span.end } ?? false
        let value = _singleValue(span.length)

        if grid.isEdge(span.end) {
            if let value, value.dots < 2, !(span.isRest && isCutAtMiddle) {
                return nil
            }
        } else if !span.isRest,
                  !isCutAtMiddle,
                  let value, value.dots > 0,
                  let beat = grid.beat(at: span.start),
                  _singleValue(beat.end - beat.start)?.dots == 0 {
            return nil
        }

        let limit = isCutAtMiddle ? grid.middle ?? span.end : span.end
        let edges = grid.edges.filter { $0 > span.start && $0 <= limit && $0 < span.end }

        return edges.last { _singleValue($0 - span.start).map { $0.dots < 2 } ?? false } ?? edges.first
    }

    // The group that reads most naturally around `position`, or `nil` if there's none. It
    // can't start before the first span does, since what comes before is already written.
    private static func _group(around position: Number,
                               of spans: ArraySlice<Span>,
                               in grid: ExportBeatGrid) -> Group? {
        let beat = grid.beat(at: position)
        let lowerBound = spans.first?.start ?? grid.start
        var best: Group?

        for window in grid.tupletWindows(around: position) where window.start >= lowerBound {
            let isWithinBeat = beat.map { window.start >= $0.start && window.end <= $0.end } ?? false

            if let group = Group(spans, in: window, isWithinBeat: isWithinBeat),
               best.map({ group.cost < $0.cost }) ?? true {
                best = group
            }
        }

        return best
    }

    private static func _isSyncopation(_ span: Span,
                                       across edge: Number,
                                       in grid: ExportBeatGrid) -> Bool {
        guard !span.isRest,
              edge != grid.middle,
              let beat = grid.beat(at: span.start),
              let nextBeat = grid.beat(at: edge)
        else { return false }

        let length = beat.end - beat.start

        return nextBeat.end - nextBeat.start == length
            && _singleValue(length)?.dots == 0
            && span.length == length
            && span.start == beat.start + length / 2
    }

    private static func _piece(_ span: Span,
                               _ noteValue: NoteValue?,
                               _ tuplet: ExportPiece.Tuplet? = nil,
                               in grid: ExportBeatGrid) -> ExportPiece {
        ExportPiece(isBarRest: false,
                    noteValue: noteValue,
                    slice: ExportSlice(end: grid.time(at: span.end),
                                       start: grid.time(at: span.start),
                                       tones: span.slice.tones),
                    tuplet: tuplet)
    }

    private static func _pieces(of slices: ArraySlice<ExportSlice>,
                                in bar: ExportBar) -> [ExportPiece] {
        if slices.count == 1,
           let slice = slices.first,
           slice.tones.isEmpty,
           slice.start == bar.start,
           slice.end == bar.end {
            return [ExportPiece(isBarRest: true, noteValue: nil, slice: slice, tuplet: nil)]
        }

        let grid = ExportBeatGrid(bar)
        var spans = slices.map {
            Span(end: grid.position(of: $0.end), slice: $0, start: grid.position(of: $0.start))
        }
        var pieces: [ExportPiece] = []
        var index = 0

        while index < spans.count {
            let span = spans[index]

            guard let endPart = oddPart(span.end),
                  endPart > 1,
                  let group = _group(around: span.end,
                                     of: spans[index...],
                                     in: grid)
            else {
                pieces += _plainPieces(span, in: grid)
                index += 1
                continue
            }

            if span.start < group.window.start {
                pieces += _plainPieces(span.clipped(from: span.start, to: group.window.start), in: grid)
            }

            pieces += _tupletPieces(group, in: grid)
            index += group.spans.count

            // What's left of a span cut at the window's end comes next.
            if spans[index - 1].end > group.window.end {
                index -= 1
                spans[index] = spans[index].clipped(from: group.window.end, to: spans[index].end)
            }
        }

        return pieces
    }

    // A span outside any tuplet, cut at beats and into note values; whole, with no note value,
    // if any part of it has none.
    private static func _plainPieces(_ span: Span,
                                     in grid: ExportBeatGrid) -> [ExportPiece] {
        let wholeValue = _singleValue(span.length)

        if span.isIndivisible || span.startsTremolo && wholeValue != nil {
            return [_piece(span, wholeValue, in: grid)]
        }

        var pieces: [ExportPiece] = []

        for part in _splitAtBeats(span, in: grid) {
            guard let values = ScoreDuration(numberValue: part.length).flatMap(NoteValue.decompose)
            else { return [_piece(span, nil, in: grid)] }

            pieces += _tiedParts(part, values).map { _piece($0, $1, in: grid) }
        }

        return pieces
    }

    // The one note value as long as `length`, if there is one.
    private static func _singleValue(_ length: Number) -> NoteValue? {
        guard let values = ScoreDuration(numberValue: length).flatMap(NoteValue.decompose),
              values.count == 1
        else { return nil }

        return values[0]
    }

    // A span whose ends aren't both plain has no group it belongs to, so the beats mean
    // nothing to it, and it isn't cut.
    private static func _splitAtBeats(_ span: Span,
                                      in grid: ExportBeatGrid) -> [Span] {
        guard oddPart(span.start) == 1,
              oddPart(span.end) == 1
        else { return [span] }

        var parts: [Span] = []
        var rest = span

        while let beat = grid.beat(at: rest.start),
              rest.end > beat.end {
            let cut: Number? = if rest.start == beat.start {
                _cutFromBeat(rest, in: grid)
            } else {
                _isSyncopation(rest, across: beat.end, in: grid) ? nil : beat.end
            }

            guard let cut
            else { break }

            parts.append(rest.clipped(from: rest.start, to: cut))
            rest = rest.clipped(from: cut, to: rest.end)
        }

        return parts + [rest]
    }

    // `span` cut into one part per note value.
    private static func _tiedParts(_ span: Span,
                                   _ values: [NoteValue]) -> [(Span, NoteValue)] {
        var start = span.start

        return values.map { value in
            let part = span.clipped(from: start, to: start + value.duration)

            start += value.duration

            return (part, value)
        }
    }

    private static func _tupletPieces(_ group: Group,
                                      in grid: ExportBeatGrid) -> [ExportPiece] {
        let parts = zip(group.spans, group.values).flatMap(_tiedParts)

        return parts.enumerated().map { index, part in
            _piece(part.0,
                   part.1,
                   ExportPiece.Tuplet(count: parts.count,
                                      index: index,
                                      normalNumber: NoteValue.tupletDenominator(group.number),
                                      number: group.number),
                   in: grid)
        }
    }
}

// MARK: - Sendable

extension ExportSpeller: Sendable {
}
