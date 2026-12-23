// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorSMF
import IvorSMPTE
import IvorTiming
import Testing
import XestiNumbers
import XestiTools

struct MIDITickMapTests {
}

// MARK: -

extension MIDITickMapTests {
    @Test
    func subscript_metrical() {
        let tickMap = MIDI.TickMap(tickRate: SMFTickRate(480))

        #expect(tickMap[.zero] == .zero)
        #expect(tickMap[scoreTime(3, 8)] == SMFEventTime(720))
    }

    @Test
    func subscript_timeCode_defaultTempo() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))
        let tickMap = MIDI.TickMap(timeCode: timeCode, tempoChanges: [])

        #expect(tickMap[scoreTime(1, 2)] == SMFEventTime(1_000))
    }

    @Test
    func subscript_timeCode_dropFrame_roundsToNearestTick() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps2997Drop, ticksPerFrame: 4))
        let tickMap = MIDI.TickMap(timeCode: timeCode, tempoChanges: [])

        // Two beats at 120 BPM is one second: 119.88 ticks.
        #expect(tickMap[scoreTime(1, 2)] == SMFEventTime(120))
    }

    @Test
    func subscript_timeCode_invertsScoreMap() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps2997Drop, ticksPerFrame: 80))
        var scoreMap = MIDI.ScoreMap(division: .timeCode(timeCode))

        try scoreMap.append(eventTime: SMFEventTime(1_234), tempo: 461_538)
        try scoreMap.append(eventTime: SMFEventTime(5_678), tempo: 700_001)

        let tickMap = MIDI.TickMap(timeCode: timeCode,
                                   tempoChanges: [(ScoreTime.zero, SMFTempo(500_000)),
                                                  (scoreMap[SMFEventTime(1_234)], SMFTempo(461_538)),
                                                  (scoreMap[SMFEventTime(5_678)], SMFTempo(700_001))])

        for ticks in stride(from: UInt(0), to: 20_000, by: 37) {
            #expect(tickMap[scoreMap[SMFEventTime(ticks)]] == SMFEventTime(ticks))
        }
    }

    @Test
    func subscript_timeCode_tempoChanges() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))
        let tickMap = MIDI.TickMap(timeCode: timeCode,
                                   tempoChanges: [(ScoreTime.zero, SMFTempo(250_000)),
                                                  (scoreTime(1), SMFTempo(1_000_000))])

        #expect(tickMap[scoreTime(1, 2)] == SMFEventTime(500))
        #expect(tickMap[scoreTime(1)] == SMFEventTime(1_000))
        #expect(tickMap[scoreTime(5, 4)] == SMFEventTime(2_000))
    }
}
