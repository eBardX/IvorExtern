// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorSMF
internal import IvorTiming
internal import XestiNumbers

private import IvorSMPTE

extension MIDI {

    // MARK: Internal Nested Types

    // The exporter's counterpart to `MIDI.ScoreMap`: maps score times (in
    // whole notes) to SMF event times. With a metrical division, a whole
    // note is a fixed number of ticks (four times the ticks per quarter). With a timecode division, a tick is a fixed fraction of a
    // second, so a score time is first converted to seconds through the
    // exact tempo changes the exporter writes — the same ones
    // `MIDI.ScoreMap` reads back on import — and only then to ticks, rounding
    // once.
    internal struct TickMap {

        // MARK: Internal Initializers

        internal init(tickRate: MIDI.TickRate) {
            self.entries = []
            self.tickRate = tickRate
            self.ticksPerSecond = nil
        }

        internal init(timeCode: MIDI.TimeCode,
                      tempoChanges: [(scoreTime: ScoreTime, tempo: MIDI.Tempo)]) {
            var entries: [Entry] = []
            var prevScoreTime = ScoreTime.zero
            var prevSeconds = Number(0)
            var prevTempo = MIDI.ScoreMap.defaultTempo

            for (scoreTime, tempo) in tempoChanges where tempo.uintValue > 0 {
                let seconds = prevSeconds + Self._seconds(scoreTime.numberValue - prevScoreTime.numberValue,
                                                          prevTempo)

                entries.append(Entry(scoreTime: scoreTime,
                                     seconds: seconds,
                                     tempo: tempo.uintValue))

                prevScoreTime = scoreTime
                prevSeconds = seconds
                prevTempo = tempo.uintValue
            }

            self.entries = entries
            self.tickRate = nil
            self.ticksPerSecond = timeCode.frameRate.numberValue * Number(timeCode.ticksPerFrame)
        }

        // MARK: Private Instance Properties

        private let entries: [Entry]
        private let tickRate: MIDI.TickRate?
        private let ticksPerSecond: Number?
    }
}

// MARK: -

extension MIDI.TickMap {

    // MARK: Internal Instance Subscripts

    internal subscript(scoreTime: ScoreTime) -> MIDI.EventTime? {
        if let tickRate {
            return convertToMIDIEventTime(scoreTime, tickRate)
        }

        guard let ticksPerSecond
        else { return nil }

        let seconds: Number = if let entry = entries.last(where: { $0.scoreTime <= scoreTime }) {
            entry.seconds + Self._seconds(scoreTime.numberValue - entry.scoreTime.numberValue,
                                          entry.tempo)
        } else {
            Self._seconds(scoreTime.numberValue,
                          MIDI.ScoreMap.defaultTempo)
        }

        let ticks = round(seconds * ticksPerSecond).exact

        guard !ticks.isNegative
        else { return nil }

        return MIDI.EventTime(uintValue: ticks.uintValue)
    }

    // MARK: Private Type Methods

    // `tempo` is in microseconds per quarter note, and a whole note is four
    // quarter notes.
    private static func _seconds(_ wholeNotes: Number,
                                 _ tempo: UInt) -> Number {
        wholeNotes * Number(tempo) / 250_000
    }
}

// MARK: - MIDI.ExportTimeMap

extension MIDI.TickMap: MIDI.ExportTimeMap {

    // MARK: Internal Instance Methods

    internal func eventTime(at time: ScoreTime) -> MIDI.EventTime? {
        self[time]
    }

    internal func releaseTime(attack: ScoreTime,
                              duration: ScoreDuration) throws(MIDI.Error) -> ScoreTime {
        guard duration > 0
        else { throw MIDI.Error.invalidScoreDuration(duration) }

        return attack + duration
    }
}

// MARK: - Sendable

extension MIDI.TickMap: Sendable {
}
