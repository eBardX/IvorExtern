// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

extension DynamicEvent {

    // MARK: Internal Nested Types

    internal enum Kind {
        // A hairpin from the event's own time to `end`. None of the formats gives one a level
        // at either end.
        case hairpin(direction: Direction, end: BeatTime)

        // An instant change to a level.
        case mark(Dynamic)

        // A mark that names no level, such as `sfz`, kept as its literal text (see
        // `dynamicMark` in `Extra+DynamicMap.swift`).
        case text(String)
    }
}

// MARK: - Equatable

extension DynamicEvent.Kind: Equatable {
}

// MARK: - Sendable

extension DynamicEvent.Kind: Sendable {
}
