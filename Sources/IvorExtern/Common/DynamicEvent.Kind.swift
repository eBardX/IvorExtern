// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

extension DynamicEvent {

    // MARK: Internal Nested Types

    internal enum Kind {
        // A hairpin from the event's own time to `end`. None of the formats gives one a level
        // at either end. `words` is what it's written with, if it isn't drawn as a hairpin.
        case hairpin(direction: Direction, end: ScoreTime, words: String? = nil)

        // An instant change to a level. `text` is the mark as written, where it isn't the name
        // of the level: `p` with a playback hint beside it that gives another level, or `fp`.
        case mark(Dynamic, text: String? = nil)

        // A mark that names no level, such as `sfz`, kept as its literal text (see
        // `dynamicMark` in `Extra+DynamicMap.swift`).
        case text(String)

        // A gradual change written in words, such as `cresc.`, which don't say where it ends.
        case words(String, direction: Direction)
    }
}

// MARK: - Equatable

extension DynamicEvent.Kind: Equatable {
}

// MARK: - Sendable

extension DynamicEvent.Kind: Sendable {
}
