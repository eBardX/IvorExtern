// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming
internal import XestiNumbers

extension ExportSpeller {

    // MARK: Internal Nested Types

    // A way to write some spans as one tuplet filling a window.
    internal struct Group {

        // MARK: Internal Initializers

        // `nil` if the window's spans can't be one tuplet: when their
        // positions don't all divide it by one tuplet number, a span has no
        // note values in that tuplet, or a two-note tremolo would be cut.
        internal init?(_ spans: ArraySlice<Span>,
                       in window: ExportBeatGrid.Window,
                       isWithinBeat: Bool) {
            let inside = spans.filter { $0.start < window.end && $0.end > window.start }
            let clipped = inside.map { $0.clipped(from: window.start, to: window.end) }
            var number = 1
            var parts: Set<Int> = []

            for span in clipped {
                guard let part = ExportSpeller.oddPart(span.end - window.start)
                else { return nil }

                parts.insert(part)
                number = lcm(Number(number), Number(part)).intValue

                guard number <= NoteValue.tupletNumbers.upperBound
                else { return nil }
            }

            guard NoteValue.tupletNumbers.contains(number)
            else { return nil }

            if Self._isSextuplet(clipped, number: number, window: window, isWithinBeat: isWithinBeat) {
                number = 6
            }

            let normalNumber = NoteValue.tupletDenominator(number)
            var values: [[NoteValue]] = []

            for span in clipped {
                guard let written = ScoreDuration(numberValue: span.length * Number(numerator: number, denominator: normalNumber)),
                      let untupled = NoteValue.decompose(written),
                      untupled.allSatisfy({ $0.tuplet == nil }),
                      !span.isIndivisible || untupled.count == 1
                else { return nil }

                values.append(untupled.compactMap { NoteValue(exponent: $0.exponent, dots: $0.dots, tuplet: number) })
            }

            let cuts = zip(inside, clipped).filter { $0.length != $1.length }

            guard !cuts.contains(where: { $0.0.isIndivisible })
            else { return nil }

            self.cost = Self._cost(clipped: clipped,
                                   cutSpans: cuts.map(\.0),
                                   hasOwnNumber: parts.contains(number) || number == 6,
                                   unit: (window.end - window.start) / Number(number),
                                   window: window,
                                   isWithinBeat: isWithinBeat)
                + values.reduce(0) { $0 + $1.count - 1 }
            self.number = number
            self.spans = clipped
            self.values = values
            self.window = window
        }

        // MARK: Internal Instance Properties

        // How unnatural this reading is; 0 is a plain tuplet.
        internal let cost: Int
        internal let number: Int
        internal let spans: [Span]

        // The note values of each span, tied if there are several.
        internal let values: [[NoteValue]]
        internal let window: ExportBeatGrid.Window
    }
}

// MARK: -

extension ExportSpeller.Group {

    // MARK: Private Type Methods

    //
    // One for each thing that makes a reader look twice:
    //
    // - a note cut at the window's edge, or a rest cut there that doesn't reach plain time on its
    //   other side (cutting a rest that does costs nothing, since no tie shows);
    // - a span that would be plain outside the tuplet, starting and ending in plain time;
    // - notes too short for the window, which belong to a smaller one: none as long as its
    //   `unit` within a beat, or any shorter than it across beats;
    // - and two if the number comes only from mixing tuplets, such as a triplet beside a
    //   quintuplet.
    //
    private static func _cost(clipped: [ExportSpeller.Span],
                              cutSpans: [ExportSpeller.Span],
                              hasOwnNumber: Bool,
                              unit: Number,
                              window: ExportBeatGrid.Window,
                              isWithinBeat: Bool) -> Int {
        let cutCost = cutSpans.filter {
            !$0.isRest || ExportSpeller.oddPart($0.start) != 1 && ExportSpeller.oddPart($0.end) != 1
        }.count
        let plainCost = clipped.filter {
            ExportSpeller.oddPart($0.start - window.start) == 1 && ExportSpeller.oddPart($0.end - window.start) == 1
        }.count
        let isTooWide = isWithinBeat
            ? clipped.allSatisfy { $0.length < unit }
            : clipped.contains { $0.length < unit }

        return cutCost + plainCost + (isTooWide ? 1 : 0) + (hasOwnNumber ? 0 : 2)
    }

    // Whether `clipped` are six equal notes and rests filling a quarter note or less of a beat, which are
    // written as one sextuplet rather than two triplets. In a longer beat, such as a half, they're
    // read as a triplet to each quarter.
    private static func _isSextuplet(_ clipped: [ExportSpeller.Span],
                                     number: Int,
                                     window: ExportBeatGrid.Window,
                                     isWithinBeat: Bool) -> Bool {
        let length = window.end - window.start

        return isWithinBeat
            && number == 3
            && clipped.count == 6
            && length <= Number(numerator: 1, denominator: 4)
            && clipped.allSatisfy { $0.length * 6 == length }
    }
}

// MARK: - Sendable

extension ExportSpeller.Group: Sendable {
}
