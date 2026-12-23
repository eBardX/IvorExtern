// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorTiming

extension Guido.Importer {

    // MARK: Internal Nested Types

    // A gradual tempo change, from an `\accelerando` or `\ritardando` tag: the
    // span of the notes it covers, and the tempo its `after` text names, if it
    // names one (`after="[1/4]=80"`).
    internal struct TempoChange {

        // MARK: Internal Instance Properties

        internal let after: Tempo?
        internal let direction: GMNTempoChange.Direction
        internal let end: ScoreTime
        internal let start: ScoreTime
    }
}
