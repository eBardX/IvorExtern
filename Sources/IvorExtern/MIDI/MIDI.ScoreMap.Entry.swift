// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

extension MIDI.ScoreMap {

    // MARK: Internal Nested Types

    internal struct Entry {

        // MARK: Internal Initializers

        internal init(eventTime: MIDI.EventTime,
                      scoreTime: ScoreTime,
                      tempo: UInt) {
            self.eventTime = eventTime
            self.scoreTime = scoreTime
            self.tempo = tempo
        }

        // MARK: Internal Instance Properties

        internal let eventTime: MIDI.EventTime
        internal let scoreTime: ScoreTime
        internal let tempo: UInt
    }
}

// MARK: - Sendable

extension MIDI.ScoreMap.Entry: Sendable {
}
