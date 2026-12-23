// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming
internal import XestiNumbers

extension MIDI.TickMap {

    // MARK: Internal Nested Types

    internal struct Entry {

        // MARK: Internal Initializers

        internal init(scoreTime: ScoreTime,
                      seconds: Number,
                      tempo: UInt) {
            self.scoreTime = scoreTime
            self.seconds = seconds
            self.tempo = tempo
        }

        // MARK: Internal Instance Properties

        internal let scoreTime: ScoreTime
        internal let seconds: Number
        internal let tempo: UInt
    }
}

// MARK: - Sendable

extension MIDI.TickMap.Entry: Sendable {
}
