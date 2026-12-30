// © 2025–2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorSMF
import IvorSMPTE
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct MIDIImporterContextTests {
}

// MARK: -

extension MIDIImporterContextTests {
    @Test
    func handleNote_zeroLength_lastsOneTick() {
        let scoreMap = MIDI.ScoreMap(division: .metrical(SMFTickRate(480)))
        var context = MIDI.Importer.Context(timeMap: scoreMap)

        context.handleNote(makeMIDINote(startTime: 480, duration: 0))

        #expect(context.noteTable.map(\.attack) == [scoreTime(1, 4)])
        #expect(context.noteTable.map(\.duration) == [dur(1, 1_920)])
    }

    @Test
    func handleNote_zeroLength_wallTime_lastsOneTick() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))
        let wallMap = MIDI.WallMap(timeCode: timeCode)
        var context = MIDI.Importer.Context(timeMap: wallMap)

        context.handleNote(makeMIDINote(startTime: 1_000, duration: 0))

        #expect(context.noteTable.map(\.attack) == [WallTime(1_000_000)])
        #expect(context.noteTable.map(\.duration) == [WallDuration(1_000)])
    }

    @Test
    func handlePan_insertsPanValue() {
        let scoreMap = MIDI.ScoreMap(division: .metrical(SMFTickRate(480)))
        var context = MIDI.Importer.Context(timeMap: scoreMap)

        context.handlePan(SMFEventTime(0), MIDI.PanValue(64), nil)

        #expect(!context.panMap.isEmpty)
    }

    @Test
    func handlePan_laterEvent_isStep() {
        let scoreMap = MIDI.ScoreMap(division: .metrical(SMFTickRate(480)))
        var context = MIDI.Importer.Context(timeMap: scoreMap)

        context.handlePan(SMFEventTime(0), MIDI.PanValue(0), nil)

        let early = context.panMap[ScoreTime(0)]

        context.handlePan(SMFEventTime(960), MIDI.PanValue(127), nil)

        let times = context.panMap.map(\.time)

        #expect(times == [scoreTime(0), scoreTime(1, 2), scoreTime(1, 2)])
        #expect(context.panMap[scoreTime(1, 4)] == early)
        #expect(context.panMap[ScoreTime(2)] != early)
    }

    @Test
    func handlePedal_keepsEveryEventExactly() {
        let scoreMap = MIDI.ScoreMap(division: .metrical(SMFTickRate(480)))
        var context = MIDI.Importer.Context(timeMap: scoreMap)

        context.handlePedal(SMFEventTime(0), .sustain, MIDI.PedalValue(127))
        context.handlePedal(SMFEventTime(480), .sustain, MIDI.PedalValue(0))
        context.handlePedal(SMFEventTime(480), .sustain, MIDI.PedalValue(64))
        context.handlePedal(SMFEventTime(480), .soft, MIDI.PedalValue(127))

        #expect(context.pedals[.sustain]?.map(\.time) == [scoreTime(0), scoreTime(1, 4), scoreTime(1, 4)])
        #expect(context.pedals[.sustain]?.map(\.level) == [.down, .up, Pedal.Level(Number(numerator: 64, denominator: 127))])
        #expect(context.pedals[.soft]?.map(\.level) == [.down])
    }

    @Test
    func init_emptyState() {
        let scoreMap = MIDI.ScoreMap(division: .metrical(SMFTickRate(480)))
        let context = MIDI.Importer.Context(timeMap: scoreMap)

        #expect(context.noteTable.isEmpty)
        #expect(context.dynamicMap.isEmpty)
        #expect(context.panMap.isEmpty)
        #expect(context.pedals.isEmpty)
    }
}
