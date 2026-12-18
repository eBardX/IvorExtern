// © 2026 John Gary Pusey (see LICENSE.md)

extension DynamicEvent {

    // MARK: Internal Nested Types

    // Which way a hairpin goes.
    internal enum Direction {
        case crescendo
        case diminuendo
    }
}

// MARK: - Sendable

extension DynamicEvent.Direction: Sendable {
}
