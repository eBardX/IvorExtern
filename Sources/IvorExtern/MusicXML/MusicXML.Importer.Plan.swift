// © 2026 John Gary Pusey (see LICENSE.md)

private import IvorMXL

// The measure-visit order for one score: a list of measure indices, honoring
// repeats (with `times`), numbered `<ending>`s played only on their pass, and
// a single `da capo`/`dal segno` jump respecting `fine`/`toCoda`. Ported from
// upstream's own play-order walk plus its measure-grid reconstruction, but
// built directly from the AST rather than reconstructed from a resolved,
// onset-flattened timeline — walking the AST, the measures are still there,
// so the measure grid shrinks to a per-index marker scan (see
// `_measures(_:)`) with no onset bookkeeping.
//
// A deliberate simplification from upstream's onset-boundary disambiguation:
// every barline- or `<sound>`-carried marker (repeat, ending, segno, coda,
// `da capo`/`dal segno`/`fine`) is attributed to whichever measure's own item
// list contains it, regardless of the barline's `location` attribute. This
// matches standard MusicXML authoring — a forward repeat or a segno/coda
// target is written with `location="left"` as the first item of the measure
// it opens; a backward repeat, an ending stop, or a `da capo`/`fine` trigger
// is written with `location="right"` as the last item of the measure it
// closes — so both cases already read naturally as "the measure containing
// the element."
extension MusicXML.Importer {

    // MARK: Internal Nested Types

    internal struct Plan {

        // MARK: Internal Initializers

        // Without `playsRepeats`, every measure is visited once, as written.
        internal init(_ score: MusicXML.Score,
                      playsRepeats: Bool = true) throws(MusicXML.Error) {
            let measures = Self._measures(score)

            self.order = playsRepeats ? try Self._playOrder(measures) : Array(measures.indices)
        }

        // MARK: Internal Instance Properties

        internal let order: [Int]

        // MARK: Private Nested Types

        // One measure's navigation markers, gathered by index across every
        // part (a repeat or ending is often only marked in one part, but
        // applies to the whole score).
        private struct Measure {

            // MARK: Fileprivate Instance Properties

            fileprivate var closesRepeat: Int?
            fileprivate var coda: String?
            fileprivate var dalsegno: String?
            fileprivate var endingNumbers: [Int]?
            fileprivate var endingStopNumbers: [Int] = []
            fileprivate var endingStops = false
            fileprivate var isDaCapo = false
            fileprivate var isFine = false
            fileprivate var opensRepeat = false
            fileprivate var segno: String?
            fileprivate var toCoda: String?
        }

        // The running state of the play-order walk: the current measure
        // `index`, the `loopStart` a backward repeat returns to, the current
        // `pass` through the active repeat span (also the `<ending>`
        // selector), whether an ending is being skipped this pass, and
        // whether a `da capo`/`dal segno` jump is in progress (which
        // suppresses further repeats and jumps).
        private struct Walk {

            // MARK: Fileprivate Instance Properties

            fileprivate var index = 0
            fileprivate var inJump = false
            fileprivate var loopStart = 0
            fileprivate var pass = 1
            fileprivate var skipEnding = false
        }
    }
}

// MARK: -

extension MusicXML.Importer.Plan {

    // MARK: Private Type Methods

    // Advances past a just-played measure, applying its repeat and
    // navigation markers. Returns `true` when the walk should stop (a `fine`
    // reached during a jump).
    private static func _advance(after measure: Measure,
                                 in measures: [Measure],
                                 _ state: inout Walk) -> Bool {
        if measure.endingStops {
            state.skipEnding = false
        }

        if !state.inJump,
           measure.isDaCapo || measure.dalsegno != nil {
            state.inJump = true
            state.pass = 1
            state.index = measure.isDaCapo ? 0 : (_index(segno: measure.dalsegno, in: measures) ?? 0)

            return false
        }

        if state.inJump {
            if measure.isFine {
                return true
            }

            if let coda = _index(coda: measure.toCoda, in: measures) {
                state.index = coda

                return false
            }
        }

        _closeRepeat(after: measure, in: measures, &state)

        return false
    }

    private static func _apply(_ barline: MXLBarline,
                               to measure: inout Measure) {
        if barline.repeat?.direction == .forward {
            measure.opensRepeat = true
        }

        if barline.repeat?.direction == .backward {
            measure.closesRepeat = barline.repeat?.times ?? 2
        }

        if barline.ending?.kind == .start {
            measure.endingNumbers = barline.ending?.number
        }

        if let ending = barline.ending,
           ending.kind == .stop || ending.kind == .discontinue {
            measure.endingStopNumbers = ending.number
            measure.endingStops = true
        }

        if barline.segno != nil || barline.segnoAttribute != nil {
            measure.segno = barline.segnoAttribute ?? ""
        }

        if barline.coda != nil || barline.codaAttribute != nil {
            measure.coda = barline.codaAttribute ?? ""
        }
    }

    private static func _apply(_ sound: MXLSound,
                               to measure: inout Measure) {
        if let segno = sound.segno {
            measure.segno = segno
        }

        if let coda = sound.coda {
            measure.coda = coda
        }

        if sound.isDaCapo == true {
            measure.isDaCapo = true
        }

        if let dalsegno = sound.dalsegno {
            measure.dalsegno = dalsegno
        }

        if let toCoda = sound.tocoda {
            measure.toCoda = toCoda
        }

        if sound.fine != nil {
            measure.isFine = true
        }
    }

    // Applies a backward repeat: loops to the span start until its `times`,
    // or the highest ending in the span if that's more, are exhausted, then
    // falls through to the next measure.
    private static func _closeRepeat(after measure: Measure,
                                     in measures: [Measure],
                                     _ state: inout Walk) {
        guard !state.inJump,
              let times = measure.closesRepeat
        else {
            state.index += 1

            return
        }

        guard state.pass < max(times, _highestEnding(from: state.loopStart, in: measures))
        else {
            state.pass = 1
            state.loopStart = state.index + 1
            state.index += 1

            return
        }

        state.pass += 1
        state.skipEnding = false
        state.index = state.loopStart
    }

    // The highest `<ending>` number in the repeat span starting at `start`,
    // which runs up to the next forward repeat.
    private static func _highestEnding(from start: Int,
                                       in measures: [Measure]) -> Int {
        var highest = 0

        for index in measures.indices.dropFirst(start) {
            if index > start,
               measures[index].opensRepeat {
                break
            }

            highest = max(highest, measures[index].endingNumbers?.max() ?? 0)
        }

        return highest
    }

    private static func _index(coda name: String?,
                               in measures: [Measure]) -> Int? {
        guard let name
        else { return nil }

        return measures.firstIndex { $0.coda == name }
            ?? measures.firstIndex { $0.coda != nil }
    }

    private static func _index(segno name: String?,
                               in measures: [Measure]) -> Int? {
        measures.firstIndex { $0.segno == name }
            ?? measures.firstIndex { $0.segno != nil }
    }

    // Old Finale exports (MusicXML 0.6a) close a first ending that was never
    // opened, often with an empty number, on the barline of its backward
    // repeat. Left as is, that measure would play on every pass, and the
    // exhausted repeat would then skip the next ending, so the stop is taken
    // to close a one-measure ending of its own number (or 1). Any other stop
    // with no start ends nothing.
    private static func _inferEndingStarts(_ measures: inout [Measure]) {
        var isOpen = false

        for index in measures.indices {
            if measures[index].endingNumbers != nil {
                isOpen = true
            }

            guard measures[index].endingStops
            else { continue }

            if !isOpen,
               measures[index].closesRepeat != nil {
                let numbers = measures[index].endingStopNumbers.filter { $0 > 0 }

                measures[index].endingNumbers = numbers.isEmpty ? [1] : numbers
            }

            isOpen = false
        }
    }

    // Whether no other `<ending>` comes straight after the one at `index`.
    private static func _isLastEnding(at index: Int,
                                      in measures: [Measure]) -> Bool {
        guard let stop = measures[index...].firstIndex(where: \.endingStops),
              stop + 1 < measures.count
        else { return true }

        return measures[stop + 1].endingNumbers == nil
    }

    // Gathers each measure index's navigation markers across every part.
    private static func _measures(_ score: MusicXML.Score) -> [Measure] {
        let count = score.parts.map(\.measures.count).max() ?? 0
        var measures = Array(repeating: Measure(), count: count)

        for part in score.parts {
            for (index, sourceMeasure) in part.measures.enumerated() {
                for item in sourceMeasure.items {
                    switch item {
                    case let .barline(barline):
                        _apply(barline, to: &measures[index])

                    case let .direction(direction):
                        if let sound = direction.sound {
                            _apply(sound, to: &measures[index])
                        }

                    case let .sound(sound):
                        _apply(sound, to: &measures[index])

                    default:
                        break
                    }
                }
            }
        }

        _inferEndingStarts(&measures)

        return measures
    }

    // Applies a forward repeat, the first time the walk reaches it: a new
    // span starts its own passes, whatever the one before it left behind.
    private static func _openRepeat(_ measure: Measure,
                                    _ state: inout Walk) {
        guard !state.inJump,
              measure.opensRepeat,
              state.index != state.loopStart
        else { return }

        state.loopStart = state.index
        state.pass = 1
        state.skipEnding = false
    }

    // The linear play/skip walk over the measure grid. Bounded by a generous
    // step cap so a malformed structure terminates rather than spins.
    private static func _playOrder(_ measures: [Measure]) throws(MusicXML.Error) -> [Int] {
        let cap = max(10_000, measures.count * 100)

        var order: [Int] = []
        var state = Walk()
        var steps = 0

        while state.index < measures.count {
            steps += 1

            guard steps <= cap
            else { throw MusicXML.Error.unbalancedRepeat("repeat/ending unfolding exceeded the safety cap") }

            let measure = measures[state.index]

            _openRepeat(measure, &state)

            if _skips(measure, in: measures, &state) {
                continue
            }

            order.append(state.index)

            if _advance(after: measure, in: measures, &state) {
                break
            }
        }

        return order
    }

    // Applies a measure's `<ending>` markers to the skip flag and, when the
    // measure is in an ending not played this pass, steps over it. A jump
    // takes no repeats, so after one only the last ending of a chain plays.
    // Returns `true` when the measure was skipped.
    private static func _skips(_ measure: Measure,
                               in measures: [Measure],
                               _ state: inout Walk) -> Bool {
        if let numbers = measure.endingNumbers {
            state.skipEnding = state.inJump
                ? !_isLastEnding(at: state.index, in: measures)
                : !(numbers.isEmpty || numbers.contains(state.pass))
        }

        guard state.skipEnding
        else { return false }

        if measure.endingStops {
            state.skipEnding = false
        }

        state.index += 1

        return true
    }
}
