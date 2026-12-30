// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming
internal import XestiNumbers

// Where the beats of one bar fall (see `ExportBar.notatedPulse`), as positions in whole notes from where its
// meter's full bar starts. A pickup is the end of a full bar, so its own start
// is past 0; any other short bar is the start of one.
internal struct ExportBeatGrid {

    // MARK: Internal Initializers

    internal init(_ bar: ExportBar) {
        let length = bar.length.numberValue
        let fullLength = bar.meter.barLength?.numberValue ?? length
        let start = bar.isPickup && fullLength > length ? fullLength - length : Number(0)
        let pulse = bar.notatedPulse.map(\.numberValue)
        var edges: [Number] = pulse.isEmpty ? [] : [Number(0)]

        for beat in pulse {
            edges.append(edges[edges.count - 1] + beat)
        }

        self.barStart = bar.start.numberValue
        self.edges = edges
        self.end = start + length
        self.middle = pulse.count == 4 && Set(pulse).count == 1 && bar.meter.terms.count == 1 ? edges[2] : nil
        self.start = start
    }

    // MARK: Internal Instance Properties

    // The start of each beat of a full bar, and its end; none in free meter.
    internal let edges: [Number]

    // The position where the bar ends.
    internal let end: Number

    // The middle of a bar of four equal beats, which notation keeps visible.
    internal let middle: Number?

    // The position where the bar starts.
    internal let start: Number

    // MARK: Private Instance Properties

    private let barStart: Number
}

// MARK: -

extension ExportBeatGrid {

    // MARK: Internal Type Aliases

    internal typealias Window = (start: Number, end: Number)

    // MARK: Internal Instance Methods

    // The beat `position` falls in, as its edges; a position on an edge is in
    // the beat it starts.
    internal func beat(at position: Number) -> Window? {
        _beatIndex(at: position).map { (edges[$0], edges[$0 + 1]) }
    }

    internal func isEdge(_ position: Number) -> Bool {
        edges.contains(position)
    }

    internal func position(of time: ScoreTime) -> Number {
        time.numberValue - barStart + start
    }

    internal func time(at position: Number) -> ScoreTime {
        ScoreTime(position - start + barStart)
    }

    // The spans a tuplet around `position` might fill, most natural first: its
    // beat; ever smaller divisions of that beat; two beats, starting on an even
    // beat and then on an odd one; and the whole bar. All lie within the bar,
    // and each is as long as a single note value.
    internal func tupletWindows(around position: Number) -> [Window] {
        guard let index = _beatIndex(at: position)
        else { return [] }

        var windows: [Window] = [(edges[index], edges[index + 1])]
        var division = windows[0]

        while let next = Self._division(of: division, around: position) {
            windows.append(next)
            division = next
        }

        let pairStarts = [index, index - 1].filter { $0 >= 0 && $0 + 2 < edges.count }

        windows += pairStarts.sorted { $0.isMultiple(of: 2) && !$1.isMultiple(of: 2) }.map { (edges[$0], edges[$0 + 2]) }
        windows.append((edges[0], edges[edges.count - 1]))

        return windows.filter {
            $0.start >= start && $0.end <= end && Self._isSingleValue($0.end - $0.start)
        }
    }

    // MARK: Private Type Properties

    private static let shortestDivision = Number(numerator: 1, denominator: 32)

    // MARK: Private Type Methods

    // The half of `window` that `position` falls in, or the third if it's as
    // long as a dotted value.
    private static func _division(of window: Window,
                                  around position: Number) -> Window? {
        let length = window.end - window.start
        let count = length.numerator.intValue.isMultiple(of: 3) ? 3 : 2
        let part = length / Number(count)

        guard part >= shortestDivision
        else { return nil }

        let start = window.start + floor((position - window.start) / part) * part

        return (start, start + part)
    }

    private static func _isSingleValue(_ length: Number) -> Bool {
        let values = ScoreDuration(numberValue: length).flatMap(NoteValue.decompose)

        return values?.count == 1 && values?.first?.tuplet == nil
    }

    // MARK: Private Instance Methods

    private func _beatIndex(at position: Number) -> Int? {
        guard let index = edges.lastIndex(where: { $0 <= position }),
              index + 1 < edges.count
        else { return nil }

        return index
    }
}

// MARK: - Sendable

extension ExportBeatGrid: Sendable {
}
