// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorMIDI
import IvorModel
import IvorSMF
import IvorTiming
import Testing
import XestiTools

struct MIDIImporterInstrumentsTests {
}

// MARK: -

extension MIDIImporterInstrumentsTests {
    @Test
    func makeInstrumentTable_bankMSBAndLSB_combineIntoTheDefinitionsBank() throws {
        let collector = InstrumentCollector()
        let channel = MIDIChannel(1)
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(channel, MIDIProgram(49)))],
                                                                [.midi(.zero, .controlChange(channel, .bankSelectMSB, MIDIData1Value(1))),
                                                                 .midi(.zero, .controlChange(channel, .bankSelectLSB, MIDIData1Value(2)))],
                                                                [],
                                                                [],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                collector)
        let instrumentID = try #require(instrumentTable.first?.instrumentID)

        #expect(collector.instruments[instrumentID]?.profile.defaultProgram?.program == 49)
        #expect(collector.instruments[instrumentID]?.profile.defaultProgram?.bank == 130)
    }

    @Test
    func makeInstrumentTable_bankMSBOnly_selectsNoBank() throws {
        let collector = InstrumentCollector()
        let channel = MIDIChannel(1)
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(channel, MIDIProgram(49)))],
                                                                [.midi(.zero, .controlChange(channel, .bankSelectMSB, MIDIData1Value(1)))],
                                                                [],
                                                                [],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                collector)
        let instrumentID = try #require(instrumentTable.first?.instrumentID)

        #expect(collector.instruments[instrumentID]?.profile.defaultProgram?.program == 49)
        #expect(collector.instruments[instrumentID]?.profile.defaultProgram?.bank == nil)
    }

    @Test
    func makeInstrumentTable_channelVolume_becomesTheEntrysMidiVolume() throws {
        let channel = MIDIChannel(1)
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(channel, MIDIProgram(74)))],
                                                                [],
                                                                [.midi(.zero, .controlChange(channel, .channelVolumeMSB, MIDIData1Value(127)))],
                                                                [],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                InstrumentCollector())
        let entry = try #require(instrumentTable.first)

        #expect(doubleValue(entry.extras, .midiVolume) == 100)
    }

    @Test
    func makeInstrumentTable_instrumentName_namesTheDefinition() throws {
        let collector = InstrumentCollector()
        let name = try #require(SMFText(stringValue: "Flauto  1"))
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(MIDIChannel(1), MIDIProgram(74)))],
                                                                [],
                                                                [],
                                                                [.meta(.zero, .instrumentName(name))],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                collector)
        let instrumentID = try #require(instrumentTable.first?.instrumentID)

        #expect(collector.instruments[instrumentID]?.name == "Flauto 1")
    }

    @Test
    func makeInstrumentTable_laterInstrumentName_namesOnlyLaterPrograms() throws {
        let collector = InstrumentCollector()
        let channel = MIDIChannel(1)
        let name = try #require(SMFText(stringValue: "Fiddle"))
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(channel, MIDIProgram(41))),
                                                                 .midi(SMFEventTime(960), .programChange(channel, MIDIProgram(41)))],
                                                                [],
                                                                [],
                                                                [.meta(SMFEventTime(480), .instrumentName(name))],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                collector)
        let names = instrumentTable.map { $0.instrumentID.flatMap { collector.instruments[$0]?.name } }

        #expect(instrumentTable.map(\.time) == [.zero, beat(1, 2)])
        #expect(names == ["Violin", "Fiddle"])
    }

    @Test
    func makeInstrumentTable_noEvents_isEmpty() {
        let instrumentTable = MIDI.Importer.makeInstrumentTable([],
                                                                [],
                                                                [],
                                                                [],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                InstrumentCollector())

        #expect(instrumentTable.isEmpty)
    }

    @Test
    func makeInstrumentTable_programChange_takesItsGeneralMIDIName() throws {
        let collector = InstrumentCollector()
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(MIDIChannel(1), MIDIProgram(41)))],
                                                                [],
                                                                [],
                                                                [],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                collector)
        let entry = try #require(instrumentTable.first)
        let instrumentID = try #require(entry.instrumentID)

        #expect(entry.time == .zero)
        #expect(entry.extras == nil)
        #expect(collector.instruments[instrumentID]?.name == "Violin")
        #expect(collector.instruments[instrumentID]?.profile.defaultProgram?.program == 41)
    }

    @Test
    func makeInstrumentTable_sameProgramTwice_sharesADefinition() {
        let channel = MIDIChannel(1)
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(channel, MIDIProgram(41))),
                                                                 .midi(SMFEventTime(480), .programChange(channel, MIDIProgram(74))),
                                                                 .midi(SMFEventTime(960), .programChange(channel, MIDIProgram(41)))],
                                                                [],
                                                                [],
                                                                [],
                                                                nil,
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                InstrumentCollector())
        let instrumentIDs = instrumentTable.map(\.instrumentID)

        #expect(instrumentIDs.count == 3)
        #expect(instrumentIDs[0] == instrumentIDs[2])
        #expect(instrumentIDs[0] != instrumentIDs[1])
    }

    @Test
    func makeInstrumentTable_voiceNameMatchesTheCatalog() throws {
        let collector = InstrumentCollector()
        let channel = MIDIChannel(1)
        let instrumentTable = MIDI.Importer.makeInstrumentTable([.midi(.zero, .programChange(channel, MIDIProgram(89)))],
                                                                [],
                                                                [],
                                                                [],
                                                                "Violin",
                                                                MIDI.BeatMap(division: .metrical(SMFTickRate(480))),
                                                                collector)
        let instrumentID = try #require(instrumentTable.first?.instrumentID)
        let instrument = try #require(collector.instruments[instrumentID])

        #expect(instrument.origin?.catalogID == InstrumentCatalog.Entry.violin.catalogID)
        #expect(instrument.profile.defaultProgram?.program == 89)
    }
}
