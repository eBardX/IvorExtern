// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorSMF
import IvorTiming
import Testing
import XestiNumbers
import XestiTools

struct MIDIScoreMapEntryTests {
}

// MARK: -

extension MIDIScoreMapEntryTests {
    @Test
    func init_setsProperties() {
        let entry = MIDI.ScoreMap.Entry(eventTime: SMFEventTime(96),
                                        scoreTime: ScoreTime(2),
                                        tempo: 600_000)

        #expect(entry.eventTime == SMFEventTime(96))
        #expect(entry.scoreTime == ScoreTime(2))
        #expect(entry.tempo == 600_000)
    }
}
