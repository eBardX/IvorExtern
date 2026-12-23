// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

extension DynamicMapBuilder {

    // MARK: Internal Nested Types

    // A hairpin under way. `level` is the level it's heading away from: the one in force where
    // it started, or the last one marked since.
    internal struct Hairpin {

        // MARK: Internal Instance Properties

        internal let direction: DynamicEvent.Direction
        internal let end: ScoreTime
        internal let staff: UInt?

        internal var level: Dynamic
    }
}

// MARK: - Sendable

extension DynamicMapBuilder.Hairpin: Sendable {
}
