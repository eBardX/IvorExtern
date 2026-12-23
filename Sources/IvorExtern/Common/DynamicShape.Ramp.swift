// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

extension DynamicShape {

    // MARK: Internal Nested Types

    // A gradual change of level. Its marks are the levels to write at its ends, or `nil` where
    // there's none to write, and `words` is what it's written with, if it isn't drawn as a
    // hairpin.
    internal struct Ramp {

        // MARK: Internal Instance Properties

        internal let direction: DynamicEvent.Direction
        internal let end: ScoreTime
        internal let endMark: Dynamic?
        internal let start: ScoreTime
        internal let startMark: Dynamic?
        internal let words: String?
    }
}
