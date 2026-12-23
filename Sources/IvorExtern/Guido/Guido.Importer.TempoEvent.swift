// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

extension Guido.Importer {

    // MARK: Internal Nested Types

    // A `\tempo` tag where it was written. `tempo` is `nil` for one that's only
    // words, such as "a tempo", which means something after a gradual change
    // (see `TempoMapBuilder`).
    internal struct TempoEvent {

        // MARK: Internal Instance Properties

        internal let scoreTime: ScoreTime
        internal let tempo: Tempo?
        internal let text: String?
    }
}
