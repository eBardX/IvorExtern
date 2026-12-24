// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorTiming

private import XestiNumbers

// The order a score's repeats and jumps play it in. Every voice is cut at the same times, wherever
// one has a `\repeatBegin`, a `\repeatEnd`, either end of a `\volta` or a jump mark, into
// *regions*, and `order` lists the regions to visit: repeats twice, or as many times as their
// highest ending, and each ending only on its own passes. It's worked out from all the voices
// together, since often only one has the marks, and the others have to stay in step with it.
//
// Each `\daCapo` or `\dalSegno` is taken once, and what it goes back over is played without its
// repeats, taking the last ending of each. From then on a `\fine` ends the score, and a `\daCoda`
// goes to the next `\coda`.
extension Guido.Importer {

    // MARK: Internal Nested Types

    internal struct RepeatPlan {

        // MARK: Internal Initializers

        // `nil` if no voice has a mark, and so everything is played once, as written.
        internal init?(_ voices: [[RepeatItem]]) throws(Guido.Error) {
            var regions: [ScoreTime: Region] = [:]
            var times: Set<ScoreTime> = []

            for voice in voices {
                for item in voice {
                    if case .mark = item.content {
                        times.insert(item.start)
                    }
                }
            }

            guard !times.isEmpty
            else { return nil }

            let starts = times.sorted()

            for voice in voices {
                Self._readMarks(of: voice, starts: starts, into: &regions)
            }

            self.regionStarts = starts
            let walk = try Self._walk(([nil] + starts.map(\.self)).map { $0.flatMap { regions[$0] } ?? Region() })

            self.leaps = walk.leaps
            self.order = walk.order
        }

        // MARK: Internal Instance Properties

        // The places in `order` that a jump is made after.
        internal let leaps: Set<Int>

        // The regions to visit, by number: 0 is what comes before the first of `regionStarts`,
        // and may have no notes.
        internal let order: [Int]

        // When each region after region 0 starts.
        internal let regionStarts: [ScoreTime]

        // MARK: Private Nested Types

        // Where a jump goes back to.
        private enum Leap {
            case segno
            case start
        }

        // What the marks say about one region. A `\repeatEnd`, or a mark to jump or stop at, acts
        // at the end of the region *before* the time it's at, so it's kept on the one that follows.
        private struct Region {

            // MARK: Fileprivate Instance Properties

            fileprivate var endings: Set<Int>?
            fileprivate var followsClose = false
            fileprivate var followsDaCoda = false
            fileprivate var followsFine = false
            fileprivate var isCoda = false
            fileprivate var isSegno = false
            fileprivate var leap: Leap?
            fileprivate var opens = false
        }

        // How far the player has got. `jumpEnd` is the region that ends what the last jump goes
        // back over, until it's reached, and `taken` holds the jumps already made.
        private struct Walk {

            // MARK: Fileprivate Instance Properties

            fileprivate var index = 0
            fileprivate var jumpEnd: Int?
            fileprivate var leaps: Set<Int> = []
            fileprivate var loopStart = 0
            fileprivate var order: [Int] = []
            fileprivate var pass = 1
            fileprivate var taken: Set<Int> = []
        }
    }
}

// MARK: -

extension Guido.Importer.RepeatPlan {

    // MARK: Internal Instance Methods

    // Where each region of `voice` lies in it. A voice with marks of its own at the time a region
    // starts is cut at them: after the marks that end something, before those that start
    // something. Any other is cut after the last bar line at that time, or else ahead of
    // everything there but the ends of slurs, ties and the like.
    internal func ranges(in voice: [Guido.Importer.RepeatItem]) -> [Range<Int>] {
        var cuts = [0]

        for start in regionStarts {
            let from = voice.firstIndex { $0.start >= start } ?? voice.endIndex
            let until = voice[from...].firstIndex { $0.start > start || $0.hasLength } ?? voice.endIndex

            cuts.append(max(cuts[cuts.count - 1], Self._cut(voice, from..<until)))
        }

        cuts.append(voice.count)

        return zip(cuts, cuts.dropFirst()).map { $0..<$1 }
    }

    // MARK: Private Type Properties

    private static let maximumPassCount = 1_000

    // MARK: Private Type Methods

    private static func _cut(_ voice: [Guido.Importer.RepeatItem],
                             _ range: Range<Int>) -> Int {
        let isEnd: (Int) -> Bool = { index in
            if case let .mark(mark) = voice[index].content { mark.isEnd } else { false }
        }

        if let end = range.last(where: isEnd) {
            return end + 1
        }

        let mark = range.first {
            if case .mark = voice[$0].content { true } else { false }
        }

        if let mark {
            return mark
        }

        let barLine = range.last {
            if case .symbol(.tag(.barLine)) = voice[$0].content { true } else { false }
        }

        if let barLine {
            return barLine + 1
        }

        return range.first { !voice[$0].isSpanEnd } ?? range.upperBound
    }

    // Whether a chain of endings ends just before region `index`, with a `\repeatEnd` in it or
    // after it, so that what's there is past the repeat.
    private static func _followsEndings(_ index: Int,
                                        in regions: [Region]) -> Bool {
        guard index > 0,
              regions[index].endings == nil,
              regions[index - 1].endings != nil
        else { return false }

        let chainStart = regions[..<index].lastIndex { $0.endings == nil } ?? -1

        return regions[(chainStart + 1)...index].dropFirst().contains(where: \.followsClose)
    }

    // Whether the chain of endings that carries on from region `index` has one for `pass`.
    private static func _hasEnding(for pass: Int,
                                   from index: Int,
                                   in regions: [Region]) -> Bool {
        regions[index...].prefix { $0.endings != nil }.contains { $0.endings?.contains(pass) ?? false }
    }

    // The last pass of the chain of endings that region `index` is in: the one to play when no
    // repeats are taken.
    private static func _lastPass(at index: Int,
                                  in regions: [Region]) -> Int {
        let start = (regions[..<index].lastIndex { $0.endings == nil } ?? -1) + 1

        return regions[start...].prefix { $0.endings != nil }.reduce(2) { max($0, $1.endings?.max() ?? 0) }
    }

    // Where the jump at the end of the region before `index` goes, if there's one to take there. A
    // `\dalSegno` needs a `\segno` before it.
    private static func _leapTarget(at index: Int,
                                    in regions: [Region]) -> Int? {
        switch regions[index].leap {
        case .segno:
            regions[..<index].lastIndex(where: \.isSegno)

        case .start:
            0

        case nil:
            nil
        }
    }

    // The passes the repeat starting at region `start` takes: two, or as many as its highest
    // ending, up to the next repeat that opens.
    private static func _passCount(from start: Int,
                                   in regions: [Region]) -> Int {
        var count = 2

        for index in start..<regions.count {
            if index > start,
               regions[index].opens {
                break
            }

            count = max(count, regions[index].endings?.max() ?? 0)
        }

        return count
    }

    private static func _readJump(_ kind: GMNJump.Kind,
                                  into region: inout Region) {
        switch kind {
        case .coda:
            region.isCoda = true

        case .daCapo,
             .daCapoAlFine:
            region.leap = .start

        case .daCoda:
            region.followsDaCoda = true

        case .dalSegno,
             .dalSegnoAlFine:
            region.leap = region.leap ?? .segno

        case .fine:
            region.followsFine = true

        case .segno:
            region.isSegno = true
        }
    }

    private static func _readMarks(of voice: [Guido.Importer.RepeatItem],
                                   starts: [ScoreTime],
                                   into regions: inout [ScoreTime: Region]) {
        var endings: (start: ScoreTime, numbers: Set<Int>)?

        for item in voice {
            guard case let .mark(mark) = item.content
            else { continue }

            switch mark {
            case .close:
                regions[item.start, default: Region()].followsClose = true

            case .endingEnd:
                guard let ending = endings
                else { continue }

                for start in starts where ending.start <= start && start < item.start {
                    regions[start, default: Region()].endings = ending.numbers
                }

                endings = nil

            case let .endingStart(numbers):
                endings = numbers.isEmpty ? nil : (item.start, numbers)

            case let .jump(kind):
                // At the very start there's nothing to jump or stop after.
                if !mark.isEnd || item.start > .zero {
                    _readJump(kind, into: &regions[item.start, default: Region()])
                }

            case .open:
                regions[item.start, default: Region()].opens = true
            }
        }
    }

    // Ends the jump or starts the repeat that region `walk.index` does.
    private static func _startRegion(_ walk: inout Walk,
                                     in regions: [Region]) {
        let index = walk.index

        if let jumpEnd = walk.jumpEnd {
            guard index >= jumpEnd
            else { return }

            walk.jumpEnd = nil
            walk.loopStart = index
            walk.pass = regions[index].endings == nil ? 1 : _lastPass(at: index, in: regions)
        } else if index != walk.loopStart,
                  regions[index].opens || (_followsEndings(index, in: regions)
                      && walk.pass >= _passCount(from: walk.loopStart, in: regions)) {
            walk.loopStart = index
            walk.pass = 1
        }
    }

    // Makes the jump at the end of the region just played, if there's one to make.
    private static func _takeJump(_ walk: inout Walk,
                                  in regions: [Region]) {
        let index = walk.index

        if !walk.taken.isEmpty,
           regions[index].followsDaCoda,
           let coda = regions[index...].firstIndex(where: \.isCoda) {
            if coda != index {
                walk.leaps.insert(walk.order.count - 1)
            }

            walk.index = coda
        } else if !walk.taken.contains(index),
                  let target = _leapTarget(at: index, in: regions) {
            walk.index = target
            walk.jumpEnd = max(walk.jumpEnd ?? 0, index)
            walk.leaps.insert(walk.order.count - 1)
            walk.taken.insert(index)
        }
    }

    // Takes the `\repeatEnd` just before region `walk.index`, if it's to be taken, and returns
    // whether it was. One at the end of an ending that isn't played this time is taken all the same
    // when no ending after it is played either: some scores write only one, after the last.
    private static func _takeRepeat(_ walk: inout Walk,
                                    isPlayed: Bool,
                                    in regions: [Region]) throws(Guido.Error) -> Bool {
        let index = walk.index

        guard walk.jumpEnd == nil,
              regions[index].followsClose
        else { return false }

        // A repeat sign beside a `\daCapo` or the like, with nothing to go back to but the start,
        // is the bar line the jump is made at. Taking both would play too much again.
        if !regions[walk.loopStart].opens,
           _leapTarget(at: index, in: regions) != nil {
            walk.loopStart = index
            walk.pass = 1

            return false
        }

        let hasEndingAhead = _hasEnding(for: walk.pass, from: index, in: regions)

        if walk.pass < _passCount(from: walk.loopStart, in: regions),
           isPlayed || !hasEndingAhead {
            walk.pass += 1
            walk.index = walk.loopStart

            guard walk.pass <= maximumPassCount
            else { throw Guido.Error.unbalancedRepeat("more than \(maximumPassCount) passes") }

            return true
        }

        if isPlayed,
           !hasEndingAhead {
            walk.loopStart = index
            walk.pass = 1
        }

        return false
    }

    private static func _walk(_ regions: [Region]) throws(Guido.Error) -> Walk {
        var walk = Walk()

        while walk.index < regions.count {
            _startRegion(&walk, in: regions)

            let pass = walk.jumpEnd == nil ? walk.pass : _lastPass(at: walk.index, in: regions)
            let isPlayed = regions[walk.index].endings?.contains(pass) ?? true

            if isPlayed {
                walk.order.append(walk.index)
            }

            walk.index += 1

            guard walk.index < regions.count
            else { break }

            if isPlayed,
               !walk.taken.isEmpty,
               regions[walk.index].followsFine {
                break
            }

            if try !_takeRepeat(&walk, isPlayed: isPlayed, in: regions),
               isPlayed {
                _takeJump(&walk, in: regions)
            }
        }

        return walk
    }
}

// MARK: - Sendable

extension Guido.Importer.RepeatPlan: Sendable {
}
