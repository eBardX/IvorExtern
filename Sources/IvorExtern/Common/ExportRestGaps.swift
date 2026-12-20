// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

//
// Where a voice rests, and whether those rests are hidden. A strand's later voices only come in
// where its lines overlap, so a rest there says nothing, as long as the first voice sounds at some
// time before the voice comes back in. Otherwise both voices rest, and both are written.
//
internal struct ExportRestGaps {

    // MARK: Internal Initializers

    // Every rest is visible.
    internal init() {
        self.gaps = []
    }

    // The gaps of a voice of `noteTable`, where its strand's first voice has `firstNoteTable`.
    internal init(noteTable: NoteTable<BeatTime, Pitch>,
                  firstNoteTable: NoteTable<BeatTime, Pitch>) {
        let firstSpans = Self._soundingSpans(firstNoteTable)
        let spans = Self._soundingSpans(noteTable)
        let starts = [.zero] + spans.map(\.upperBound)
        let ends = spans.map(\.lowerBound) + [nil]
        var index = 0

        self.gaps = zip(starts, ends).map { start, end in
            while index < firstSpans.count, firstSpans[index].upperBound <= start {
                index += 1
            }

            let isHidden = index < firstSpans.count && end.map { firstSpans[index].lowerBound < $0 } ?? true

            return (start, end, isHidden)
        }
    }

    // MARK: Private Instance Properties

    private let gaps: [(start: BeatTime, end: BeatTime?, isHidden: Bool)]
}

// MARK: -

extension ExportRestGaps {

    // MARK: Internal Instance Methods

    // Whether the voice has a hidden rest at `time`.
    internal func hidesRest(at time: BeatTime) -> Bool {
        gaps.contains { gap in
            gap.isHidden && gap.start <= time && gap.end.map { time < $0 } ?? true
        }
    }

    // MARK: Private Type Methods

    private static func _soundingSpans(_ noteTable: NoteTable<BeatTime, Pitch>) -> [Range<BeatTime>] {
        var spans: [Range<BeatTime>] = []

        for span in noteTable.map({ $0.attack..<($0.attack + $0.duration) }).sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = spans.last, span.lowerBound <= last.upperBound {
                spans[spans.count - 1] = last.lowerBound..<max(last.upperBound, span.upperBound)
            } else {
                spans.append(span)
            }
        }

        return spans
    }
}

// MARK: - Sendable

extension ExportRestGaps: Sendable {
}
