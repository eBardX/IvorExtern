// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorTiming

extension Guido.Importer {

    // MARK: Internal Nested Types

    // One symbol or repeat mark of a voice laid out flat, for a `RepeatPlan` to cut: when it's
    // written, and what a note there that gives no length or octave takes from the notes before
    // it, so that it reads the same however the walk comes to it.
    internal struct RepeatItem {

        // MARK: Internal Initializers

        internal init(content: Content,
                      start: ScoreTime = .zero,
                      hasLength: Bool = false,
                      lastDuration: Guido.Duration,
                      lastOctave: GMNPitch.Octave) {
            self.content = content
            self.hasLength = hasLength
            self.lastDuration = lastDuration
            self.lastOctave = lastOctave
            self.start = start
        }

        // MARK: Internal Instance Properties

        internal let content: Content
        internal let hasLength: Bool
        internal let lastDuration: Guido.Duration
        internal let lastOctave: GMNPitch.Octave
        internal let start: ScoreTime
    }
}

// MARK: -

extension Guido.Importer.RepeatItem {

    // MARK: Internal Instance Properties

    // Whether this closes something opened before it, such as a slur.
    internal var isSpanEnd: Bool {
        guard case let .symbol(.tag(tag)) = content
        else { return false }

        return tag.span == .end
    }
}

// MARK: - Sendable

extension Guido.Importer.RepeatItem: Sendable {
}
