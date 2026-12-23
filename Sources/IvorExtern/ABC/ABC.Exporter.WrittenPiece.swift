// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorTiming

extension ABC.Exporter {

    // MARK: Internal Nested Types

    // One piece of a voice with the length it's written at (see
    // `writtenPieces(_:directiveTimes:report:)`).
    internal struct WrittenPiece {

        // MARK: Internal Instance Properties

        // How long the written note, chord or rest sounds, or each half of a
        // two-note tremolo.
        internal let duration: ScoreDuration

        // Its length in `L:1/4` units, before any tuplet's ratio, or `nil` for
        // a rest too short to write, which is left out.
        internal let length: ABCLength?
        internal let slice: ExportSlice

        // The marker of the tuplet that starts here, if one does.
        internal let tuplet: ABCTuplet?
    }
}

// MARK: - Sendable

extension ABC.Exporter.WrittenPiece: Sendable {
}
