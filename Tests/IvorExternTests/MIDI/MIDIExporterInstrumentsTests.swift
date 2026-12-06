// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMIDI
import IvorModel
import IvorSMF
import IvorTiming
import Testing
import XestiTools

struct MIDIExporterInstrumentsTests {
}

// MARK: -

extension MIDIExporterInstrumentsTests {
    @Test
    func instrumentEvents_bank_selectsMSBThenLSBFirst() {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Strings 1", program: 49, bank: 130))

        let events = MIDI.Exporter.instrumentEvents(instrumentTable,
                                                    of: testWork(),
                                                    channel: MIDIChannel(1),
                                                    tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(instrumentEventSummary(events) == ["0 cc 0 1",
                                                   "0 cc 32 2",
                                                   "0 name Strings 1",
                                                   "0 program 49"])
    }

    @Test
    func instrumentEvents_defaultProgram_writesNameThenProgramChange() {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Flute 1", program: 74))

        let events = MIDI.Exporter.instrumentEvents(instrumentTable,
                                                    of: testWork(),
                                                    channel: MIDIChannel(1),
                                                    tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(instrumentEventSummary(events) == ["0 name Flute 1", "0 program 74"])
    }

    @Test
    func instrumentEvents_eachEntry_atItsTick() {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Flute 1", program: 74))
        instrumentTable.insert(time: beat(1),
                               instrumentID: instrumentID("Oboe 1", program: 69))

        let events = MIDI.Exporter.instrumentEvents(instrumentTable,
                                                    of: testWork(),
                                                    channel: MIDIChannel(1),
                                                    tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(instrumentEventSummary(events) == ["0 name Flute 1",
                                                   "0 program 74",
                                                   "1920 name Oboe 1",
                                                   "1920 program 69"])
    }

    @Test
    func instrumentEvents_midiVolumeExtra_writesChannelVolumeBeforeName() {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Flute 1", program: 74),
                               extras: Extras(elements: [Extra(name: Extra.midiVolume.name, values: [.double(100)])]))

        let events = MIDI.Exporter.instrumentEvents(instrumentTable,
                                                    of: testWork(),
                                                    channel: MIDIChannel(1),
                                                    tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(instrumentEventSummary(events) == ["0 cc 7 127",
                                                   "0 name Flute 1",
                                                   "0 program 74"])
    }

    @Test
    func instrumentEvents_nilEntry_readsTheWorksDefault() {
        let flute = instrumentID("Flute 1", program: 74)
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero, instrumentID: nil)

        let events = MIDI.Exporter.instrumentEvents(instrumentTable,
                                                    of: Work(instruments: testInstruments(),
                                                             defaultInstrumentID: flute),
                                                    channel: MIDIChannel(1),
                                                    tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(instrumentEventSummary(events) == ["0 name Flute 1", "0 program 74"])
    }

    @Test
    func instrumentEvents_noProgram_writesNothing() {
        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Theremin Ensemble"))

        let events = MIDI.Exporter.instrumentEvents(instrumentTable,
                                                    of: testWork(),
                                                    channel: MIDIChannel(1),
                                                    tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(events.isEmpty)
    }
}
