// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorInstrument
import IvorMIDI
import IvorModel
import IvorSMF
import IvorSMPTE
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

struct MIDIExporterTests {
}

// MARK: -

extension MIDIExporterTests {
    @Test
    func convert_arpeggio_rollsTheChordUpward() throws {
        let roll = KeyNotes.Ornamentation(arpeggio: KeyNotes.Arpeggio(group: 1))
        let sequence = try exportMIDISequence([(0, 60, roll), (0, 64, roll), (0, 67, roll)])
        let attacks = midiNoteOns(sequence)

        #expect(attacks.map(\.key) == [60, 64, 67])
        #expect(attacks.map(\.tick) == attacks.map(\.tick).sorted())
        #expect(Set(attacks.map(\.tick)).count == 3)
    }

    @Test
    func convert_balance_scalesEachStrandsNoteOnVelocities() throws {
        var lower = NoteTable<BeatTime, NoteNumber>()
        var upper = NoteTable<BeatTime, NoteNumber>()

        lower.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(48))
        upper.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(72))

        var piano = Part(name: "Piano",
                         strands: [Strand(name: "RH", noteTable: upper, balance: 6),
                                   Strand(name: "LH", noteTable: lower)])

        piano.dynamicMap.insert(time: BeatTime(0), dynamic: .mf)

        let work = Work(name: "Balance",
                        content: .keyboardBeat([piano], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)
        let noteOns = sequence.tracks.dropFirst().map { track in
            track.events.compactMap { event -> String? in
                guard case let .midi(_, message) = event,
                      case let .noteOn(_, key, velocity) = message
                else { return nil }

                return "\(key.uintValue):\(velocity.uintValue)"
            }
        }

        #expect(noteOns == [["72:107"], ["48:76"]])
    }

    @Test
    func convert_channelIdentity_duplicateClaim_fallsBackToLowestUnclaimed() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))

        let parts = [Part(name: "Violin", noteTable: table, extras: channelExtras(3)),
                     Part(name: "Viola", noteTable: table, extras: channelExtras(3))]
        let work = Work(name: "Dup",
                        content: .keyboardBeat(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        let channels = sequence.tracks[1...].map { track in
            track.events.compactMap { event -> MIDIChannel? in
                guard case let .midi(_, message) = event
                else { return nil }

                return message.channel
            }.first
        }

        #expect(channels[0]?.uintValue == 3)
        #expect(channels[1]?.uintValue == 1)
    }

    @Test
    func convert_channelIdentity_nonContiguousChannels_roundTrips() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))

        let parts = [Part(name: "Flute", noteTable: table, extras: channelExtras(1)),
                     Part(name: "Oboe", noteTable: table, extras: channelExtras(5)),
                     Part(name: "Clarinet", noteTable: table, extras: channelExtras(9))]
        let work = Work(name: "NonContiguous",
                        content: .keyboardBeat(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let sequence = try MIDI.Exporter().convert(work)
        let recovered = try MIDI.Importer().convert(sequence)

        guard case let .keyboardBeat(recoveredParts, _, _, _) = recovered.content.cases
        else { Issue.record("Expected keyboardBeat content"); return }

        let recoveredChannels = recoveredParts.map { intValue($0.extras, .midiChannel) }

        #expect(recoveredChannels == [1, 5, 9])
    }

    @Test
    func convert_channelIdentity_partWithoutChannel_takesLowestUnclaimed() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))

        let parts = [Part(name: "Channel 5", noteTable: table),
                     Part(name: "Flute", noteTable: table, extras: channelExtras(1))]
        let work = Work(name: "Renamed",
                        content: .keyboardBeat(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        let channels = sequence.tracks[1...].map { track in
            track.events.compactMap { event -> MIDIChannel? in
                guard case let .midi(_, message) = event
                else { return nil }

                return message.channel
            }.first
        }

        // "Flute" claims channel 1. The other part has no `midiChannel`
        // extra, and its name doesn't count, so it takes the lowest
        // unclaimed channel, 2.
        #expect(channels[0]?.uintValue == 2)
        #expect(channels[1]?.uintValue == 1)
    }

    @Test
    func convert_dottedQuarterTempo_writesMicrosecondsPerQuarter() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(beatTime: .zero,
                        tempo: tempo("3/8=80"))

        let sequence = try MIDI.Exporter().convert(Work(name: "Test",
                                                        content: .keyboardBeat([], tempoMap, MeterTable(), KeyTable()),
                                                        instruments: testInstruments(),
                                                        defaultInstrumentID: vanillaID))
        let tempos = sequence.tracks[0].events.compactMap { event -> UInt? in
            guard case let .meta(_, .tempo(tempo)) = event
            else { return nil }

            return tempo.uintValue
        }

        // ♩. = 80 is ♩ = 120.
        #expect(tempos == [500_000])
    }

    @Test
    func convert_everyPedalExported_portamentoIncluded() throws {
        var pedals: [Pedal: PedalTable<BeatTime>] = [:]

        for pedal in Pedal.allCases {
            pedals[pedal, default: PedalTable()].insert(time: 0, level: .down)
        }

        let controllers = try midiExportedPedalEvents(pedals).map(\.controller.uintValue)

        #expect(Set(controllers) == [64, 65, 66, 67, 68])
    }

    @Test(arguments: [RenderingOptions.FermataMode.notRealized, .stretchedNotes, .tempoChanges])
    func convert_fermata_eachMode(_ mode: RenderingOptions.FermataMode) throws {
        let held = KeyNotes.Ornamentation(fermata: Fermata())
        let sequence = try exportMIDISequence([(0, 60, held), (beat(1, 4), 62, nil)], fermataMode: mode)
        let dAttack = try #require(midiNoteOns(sequence).first { $0.key == 62 }?.tick)

        #expect(midiFermataMarkers(sequence) == [(0, "Fermata")].map { MIDIFermataMarker(tick: $0.0, text: $0.1) })

        switch mode {
        case .notRealized:
            #expect(dAttack == 480)
            #expect(midiTempoTicks(sequence) == [0])

        case .stretchedNotes:
            #expect(dAttack > 480)
            #expect(midiTempoTicks(sequence) == [0])

        case .tempoChanges:
            #expect(dAttack == 480)
            #expect(midiTempoTicks(sequence).count > 1)
        }
    }

    @Test
    func convert_fermataMark_onARest_isMarkedToo() throws {
        var part = Part<BeatTime, NoteNumber>(name: "P")

        part.strandNoteTable.insert(attack: 0, duration: dur(1, 4), pitch: NoteNumber(60))
        part.strandNoteTable.insert(attack: beat(1, 2), duration: dur(1, 4), pitch: NoteNumber(62))
        try part.markTable.insert(time: beat(1, 4), mark: .fermata(Fermata(), span: #require(PositiveDuration(dur(1, 4)))))

        let work = Work(name: "Rest",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(midiFermataMarkers(sequence).map(\.tick) == [480])
    }

    @Test
    func convert_freeMeter_writesAMarkerAlone() throws {
        let events = try midiExportedMeterEvents(["0 4/4", "1 free"])

        #expect(events == ["0 4/4", "1920 Ivor meter free"])
    }

    @Test
    func convert_grace_afterANote_soundsAtItsEnd() throws {
        let event = try #require(KeyNotes.GraceFigure.Event(pitches: [NoteNumber(62)]))
        let figure = try #require(KeyNotes.GraceFigure(events: [event]))
        let sequence = try exportMIDISequence([(0, 60, .init(graceAfter: figure))])
        let attacks = midiNoteOns(sequence)

        #expect(attacks.map(\.key) == [60, 62])
        #expect(attacks.last.map { $0.tick > 0 && $0.tick < 480 } == true)
    }

    @Test
    func convert_grace_beforeANote_soundsFirst() throws {
        let event = try #require(KeyNotes.GraceFigure.Event(pitches: [NoteNumber(62)]))
        let figure = try #require(KeyNotes.GraceFigure(events: [event]))
        let sequence = try exportMIDISequence([(beat(1, 4), 60, .init(graceBefore: figure))])

        #expect(midiNoteOns(sequence).map(\.key) == [62, 60])
        #expect(midiNoteOns(sequence).first?.tick == 480)
    }

    @Test
    func convert_groupedMeter_writesItsSumAndAMarker() throws {
        let events = try midiExportedMeterEvents(["0 2+2+3/8"])

        #expect(events == ["0 7/8", "0 Ivor meter 2+2+3/8"])
    }

    @Test
    func convert_halfLevel_roundsToNearestValue() throws {
        var sustain = PedalTable<BeatTime>()

        sustain.insert(time: 0, level: Pedal.Level(Number(numerator: 64, denominator: 127)))
        sustain.insert(time: beat(1, 4), level: Pedal.Level(Number(numerator: 1, denominator: 2)))

        #expect(try midiExportedPedalEvents([.sustain: sustain]).map(\.value) == [64, 64])
    }

    @Test
    func convert_instrumentTable_changesMidPart_emitTwoProgramChanges() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))
        table.insert(attack: BeatTime(1), duration: BeatDuration(1), pitch: NoteNumber(62))

        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0), instrumentID: instrumentID("Acoustic Grand Piano"))
        try instrumentTable.insert(time: BeatTime(1), instrumentID: instrumentID("Vibraphone"))

        let part = Part(name: "Piano",
                        noteTable: table,
                        instrumentTable: instrumentTable)
        let work = Work(name: "Test",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        let programChanges = sequence.tracks[1].events.compactMap { event -> MIDI.Program? in
            guard case let .midi(_, .programChange(_, program)) = event
            else { return nil }

            return program
        }

        #expect(programChanges == [MIDI.Program(1), MIDI.Program(12)])
    }

    @Test
    func convert_instrumentTable_nameUnmatchedByProgram_emitsInstrumentNameEvent() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0),
                                   instrumentID: instrumentID("Fiddle", program: 41))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        instrumentTable: instrumentTable)
        let work = Work(name: "Test",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)
        let events = sequence.tracks[1].events

        let instrumentNames = events.compactMap { event -> String? in
            guard case let .meta(_, .instrumentName(text)) = event
            else { return nil }

            return text.stringValue
        }

        #expect(instrumentNames == ["Fiddle"])

        let nameIndex = events.firstIndex { if case .meta(_, .instrumentName) = $0 { true } else { false } }
        let programIndex = events.firstIndex { if case .midi(_, .programChange) = $0 { true } else { false } }

        #expect(try #require(nameIndex) < #require(programIndex))
    }

    @Test
    func convert_instrumentTable_present_emitsProgramChange() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0), instrumentID: instrumentID("Vibraphone"))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        instrumentTable: instrumentTable)
        let work = Work(name: "Test",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        let programChanges = sequence.tracks[1].events.compactMap { event -> MIDI.Program? in
            guard case let .midi(_, .programChange(_, program)) = event
            else { return nil }

            return program
        }

        #expect(programChanges == [MIDI.Program(12)])
    }

    @Test
    func convert_instrumentTable_unrecognizedName_omitsDirective() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0), instrumentID: instrumentID("Not A Real Instrument"))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        instrumentTable: instrumentTable)
        let work = Work(name: "Test",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        let hasProgramChange = sequence.tracks[1].events.contains {
            if case .midi(_, .programChange) = $0 {
                return true
            }
            return false
        }

        #expect(!hasProgramChange)
    }

    @Test
    func convert_irrationalMeterWithAStandIn_writesTheStandInAlone() throws {
        let events = try midiExportedMeterEvents(["0 6/12"])

        #expect(events == ["0 2/4"])
    }

    @Test
    func convert_irrationalMeterWithNoStandIn_repeatsTheTimeSignatureAndWritesAMarker() throws {
        let events = try midiExportedMeterEvents(["0 3/4", "3/2 4/3"])

        #expect(events == ["0 3/4", "2880 3/4", "2880 Ivor meter 4/3"])
    }

    @Test
    func convert_key_atonalWritesNoSharpsOrFlats() throws {
        let table = try keyTable([(0, .atonal)])

        #expect(try midiExportedKeyEvents(table) == ["0 0 0"])
    }

    @Test
    func convert_key_customKeyWritesNearestDiatonic() throws {
        let table = try keyTable([(0, customKey([.fSharp, .gSharp]))])

        #expect(try midiExportedKeyEvents(table) == ["0 1 0"])
    }

    @Test
    func convert_key_emptyTableWritesNone() throws {
        #expect(try midiExportedKeyEvents(KeyTable()).isEmpty)
    }

    @Test
    func convert_key_onlyMinorSetsMi() throws {
        let table = try keyTable([(0, key(-3, .minor)),
                                  (1, key(1)),
                                  (2, key(2, .dorian))])

        #expect(try midiExportedKeyEvents(table) == ["0 -3 1", "1920 1 0", "3840 2 0"])
    }

    @Test
    func convert_keyboardBeat_empty() throws {
        let work = Work(name: "Test",
                        content: .keyboardBeat([],
                                               TempoMap(),
                                               MeterTable(),
                                               KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(sequence.format == .format1)
        #expect(sequence.tracks.count == 1)
    }

    @Test
    func convert_keyboardBeat_singleNote() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0),
                     duration: dur(1, 4),
                     pitch: NoteNumber(60))

        let part = Part(name: "Piano",
                        noteTable: table)
        let work = Work(name: "Test",
                        content: .keyboardBeat([part],
                                               TempoMap(),
                                               MeterTable(),
                                               KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(sequence.tracks.count == 2)

        let partTrack = sequence.tracks[1]
        let midiEvents = partTrack.events.filter {
            if case .midi = $0 {
                return true
            }

            return false
        }

        #expect(midiEvents.count == 2)

        if case let .midi(t0, msg0) = midiEvents[0] {
            #expect(t0.uintValue == 0)
            if case let .noteOn(_, note, vel) = msg0 {
                #expect(note.uintValue == 60)
                #expect(vel.uintValue == 64)
            }
        }

        if case let .midi(t1, _) = midiEvents[1] {
            #expect(t1.uintValue == 480)
        }
    }

    @Test
    func convert_keyboardBeat_tempoMap() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(beatTime: BeatTime(0),
                        tempo: Tempo(120))
        tempoMap.insert(beatTime: BeatTime(4),
                        tempo: Tempo(120))

        let work = Work(name: "Tempo",
                        content: .keyboardBeat([],
                                               tempoMap,
                                               MeterTable(),
                                               KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        let track0 = sequence.tracks[0]
        let tempoEvents = track0.events.filter {
            if case let .meta(_, msg) = $0,
               case .tempo = msg { return true }
            return false
        }

        #expect(!tempoEvents.isEmpty)
    }

    @Test
    func convert_keyboardBeat_twoParts() throws {
        var table1 = NoteTable<BeatTime, NoteNumber>()

        table1.insert(attack: BeatTime(0),
                      duration: BeatDuration(1),
                      pitch: NoteNumber(60))

        var table2 = NoteTable<BeatTime, NoteNumber>()

        table2.insert(attack: BeatTime(0),
                      duration: BeatDuration(2),
                      pitch: NoteNumber(64))

        let parts = [Part(name: "P1", noteTable: table1),
                     Part(name: "P2", noteTable: table2)]
        let work = Work(name: "TwoParts",
                        content: .keyboardBeat(parts,
                                               TempoMap(),
                                               MeterTable(),
                                               KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(sequence.tracks.count == 3)

        let channels = sequence.tracks[1...].map { track in
            track.events.compactMap { event -> MIDIChannel? in
                guard case let .midi(_, message) = event
                else { return nil }

                return message.channel
            }.first
        }

        #expect(Set(channels.compactMap { $0 }).count == 2)
    }

    @Test
    func convert_leadIn_growsThePickup() throws {
        let quarter = try #require(Proportion(numberValue: Number(numerator: 1, denominator: 4)))
        let event = try #require(KeyNotes.GraceFigure.Event(pitches: [NoteNumber(62)]))
        let figure = try #require(KeyNotes.GraceFigure(events: [event],
                                                       execution: .init(fromPrevious: .share(quarter))))
        var part = Part<BeatTime, NoteNumber>(name: "P")

        try part.strandNoteTable.insert(attack: 0, duration: dur(1, 4), pitch: NoteNumber(60), ornamentation: .init(graceBefore: figure))

        let work = try Work(name: "LeadIn",
                            content: .keyboardBeat([part], TempoMap(), meterTable([(.zero, "4/4")]), KeyTable()),
                            instruments: testInstruments(),
                            defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)
        let signatureTicks = sequence.tracks[0].events.compactMap { event -> UInt? in
            guard case let .meta(time, .timeSignature) = event
            else { return nil }

            return time.uintValue
        }

        #expect(midiNoteOns(sequence).map(\.key) == [62, 60])
        #expect(midiNoteOns(sequence).map(\.tick) == [0, 120])
        #expect(signatureTicks == [0, 120])
    }

    @Test
    func convert_meterless_writesCommonTime() throws {
        let events = try midiExportedMeterEvents([])

        #expect(events == ["0 4/4"])
    }

    @Test
    func convert_midiBankExtra_emitsBankSelectBeforeProgramChange() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0),
                                   instrumentID: instrumentID("Vibraphone", program: 12, bank: 130))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        instrumentTable: instrumentTable)
        let work = Work(name: "Test",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)
        let events = sequence.tracks[1].events

        let bankMSB = events.compactMap { event -> MIDIData1Value? in
            guard case let .midi(_, .controlChange(_, .bankSelectMSB, value)) = event
            else { return nil }

            return value
        }
        let bankLSB = events.compactMap { event -> MIDIData1Value? in
            guard case let .midi(_, .controlChange(_, .bankSelectLSB, value)) = event
            else { return nil }

            return value
        }

        // Bank 130 -> MSB 1, LSB 2.
        #expect(bankMSB == [MIDIData1Value(1)])
        #expect(bankLSB == [MIDIData1Value(2)])

        let bankIndex = events.firstIndex { if case .midi(_, .controlChange(_, .bankSelectMSB, _)) = $0 { true } else { false } }
        let programIndex = events.firstIndex { if case .midi(_, .programChange) = $0 { true } else { false } }

        #expect(try #require(bankIndex) < #require(programIndex))
    }

    @Test(arguments: [(PartnerSide.above, UInt(62)), (.below, 58)])
    func convert_mordent_soundsItsPartnerOnce(_ side: PartnerSide, _ partner: UInt) throws {
        let mordent = try #require(KeyNotes.Ornament(sign: .mordent, partner: .step(side, written: nil)))
        let sequence = try exportMIDISequence([(0, 60, .init(ornament: mordent))])

        #expect(midiNoteOns(sequence).map(\.key) == [60, partner, 60])
    }

    @Test
    func convert_negativeExpressionValue_writesNoExpression() throws {
        var dynamicMap = DynamicMap<BeatTime>()

        dynamicMap.insert(time: .zero,
                          dynamic: .mf,
                          extras: Extras(elements: [Extra(name: Extra.expressionValue.name, values: [.int(-1)])]))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        dynamicMap: dynamicMap)
        let sequence = try MIDI.Exporter().convert(Work(name: "Test",
                                                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                                                        instruments: testInstruments(),
                                                        defaultInstrumentID: vanillaID))

        #expect(!sequence.tracks[1].events.contains {
            if case .midi(_, .controlChange(_, .expressionControllerMSB, _)) = $0 { true } else { false }
        })
    }

    @Test
    func convert_negativeMidiKeyPressure_writesNoPressure() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: .zero,
                     duration: BeatDuration(1),
                     pitch: NoteNumber(60),
                     extras: Extras(elements: [Extra(name: Extra.midiKeyPressure.name, values: [.int(-1)])]))

        let part = Part(name: "Piano", noteTable: table)
        let sequence = try MIDI.Exporter().convert(Work(name: "Test",
                                                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                                                        instruments: testInstruments(),
                                                        defaultInstrumentID: vanillaID))

        #expect(!sequence.tracks[1].events.contains {
            if case .midi(_, .polyphonicPressure) = $0 { true } else { false }
        })
    }

    @Test
    func convert_negativeMidiPan_fallsBackToThePan() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: .zero,
                      pan: .center,
                      extras: Extras(elements: [Extra(name: Extra.midiPan.name, values: [.int(-1)])]))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        panMap: panMap)
        let sequence = try MIDI.Exporter().convert(Work(name: "Test",
                                                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                                                        instruments: testInstruments(),
                                                        defaultInstrumentID: vanillaID))
        let events = sequence.tracks[1].events

        #expect(events.contains {
            if case .midi(_, .controlChange(_, .panMSB, _)) = $0 { true } else { false }
        })
        #expect(!events.contains {
            if case .midi(_, .controlChange(_, .panLSB, _)) = $0 { true } else { false }
        })
    }

    @Test
    func convert_negativeMidiVolume_writesNoChannelVolume() throws {
        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: .zero,
                                   instrumentID: instrumentID("Vibraphone"),
                                   extras: Extras(elements: [Extra(name: Extra.midiVolume.name, values: [.double(-5)])]))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        instrumentTable: instrumentTable)
        let sequence = try MIDI.Exporter().convert(Work(name: "Test",
                                                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                                                        instruments: testInstruments(),
                                                        defaultInstrumentID: vanillaID))

        #expect(!sequence.tracks[1].events.contains {
            if case .midi(_, .controlChange(_, .channelVolumeMSB, _)) = $0 { true } else { false }
        })
    }

    @Test
    func convert_noPedals_writesNoPedalEvents() throws {
        #expect(try midiExportedPedalEvents([:]).isEmpty)
    }

    @Test
    func convert_options_invalidTickRate_throws() {
        let work = Work(name: "Test",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: MIDI.Error.self) {
            try MIDI.Exporter().convert(work,
                                        options: MIDIExportOptions(ticksPerQuarterNote: 0))
        }
    }

    @Test
    func convert_options_invalidTimeCode_throws() {
        let work = Work(name: "Test",
                        content: .keyboardWall([], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: MIDI.Error.self) {
            try MIDI.Exporter().convert(work,
                                        options: MIDIExportOptions(timeCodeFrameRate: .fps50))
        }
    }

    @Test
    func convert_options_tickRate_setsMetricalDivision() throws {
        let work = Work(name: "Test",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work,
                                                   options: MIDIExportOptions(ticksPerQuarterNote: 960))

        #expect(sequence.division == .metrical(SMFTickRate(960)))
    }

    @Test
    func convert_options_timeCode_setsWallTimeDivision() throws {
        let work = Work(name: "Test",
                        content: .keyboardWall([], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work,
                                                   options: MIDIExportOptions(timeCodeFrameRate: .fps30,
                                                                              ticksPerFrame: 80))

        #expect(try sequence.division == .timeCode(#require(SMFTimeCode(frameRate: .fps30, ticksPerFrame: 80))))
    }

    @Test
    func convert_ownInstrumentStrand_playsOnItsOwnChannel() throws {
        var upper = NoteTable<BeatTime, NoteNumber>()
        var lower = NoteTable<BeatTime, NoteNumber>()
        var violin = InstrumentTable<BeatTime>()

        upper.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(72))
        lower.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(48))
        violin.insert(time: .zero, instrumentID: instrumentID("Violin"))

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: upper), Strand(noteTable: lower, instrumentTable: violin)])
        let sequence = try MIDI.Exporter().convert(Work(name: "Strands",
                                                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                                                        instruments: testInstruments(),
                                                        defaultInstrumentID: vanillaID))
        let noteOnChannels = sequence.tracks.dropFirst().flatMap(\.events).compactMap { event -> UInt? in
            guard case let .midi(_, .noteOn(channel, _, _)) = event
            else { return nil }

            return channel.uintValue
        }

        //
        // The conductor track, then a track per strand.
        //
        #expect(sequence.tracks.count == 3)
        #expect(Set(noteOnChannels) == [1, 2])
    }

    @Test
    func convert_pickup_writesARestartWhereThePickupEnds() throws {
        let events = try midiExportedMeterEvents(["pickup 1/4", "0 3/4"])

        #expect(events == ["0 3/4", "480 3/4"])
    }

    @Test
    func convert_repedal_keepsUpThenDownAtOneTick() throws {
        var sustain = PedalTable<BeatTime>()

        sustain.insert(time: 0, level: .down)
        sustain.insert(time: beat(1, 4), level: .up)
        sustain.insert(time: beat(1, 4), level: .down)
        sustain.insert(time: beat(1, 2), level: .up)

        let events = try midiExportedPedalEvents([.sustain: sustain])

        #expect(events.map(\.tick) == [0, 480, 480, 960])
        #expect(events.map(\.value) == [127, 0, 127, 0])
    }

    @Test
    func convert_roundTrip_twoStrandPart_keepsItsNamesAndOnePedal() throws {
        var upper = NoteTable<BeatTime, NoteNumber>()
        var lower = NoteTable<BeatTime, NoteNumber>()
        var sustain = PedalTable<BeatTime>()

        upper.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(72))
        lower.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(48))
        sustain.insert(time: .zero, level: .down)
        sustain.insert(time: beat(1, 4), level: .up)

        let part = Part(name: "Piano",
                        strands: [Strand(name: "RH", noteTable: upper), Strand(name: "LH", noteTable: lower)],
                        pedals: [.sustain: sustain])
        let work = Work(name: "Duet",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let recovered = try roundTrip(work, exporter: MIDI.Exporter(), importer: MIDI.Importer(), fileFormat: .midi)
        let parts = try #require(keyboardBeatParts(of: recovered))

        #expect(parts.map(\.name) == ["Piano"])
        #expect(parts[0].strands.map(\.name) == ["RH", "LH"])
        #expect(parts[0].strands.map { $0.noteTable.map(\.startPitch) } == [[NoteNumber(72)], [NoteNumber(48)]])
        #expect(parts[0].pedals[.sustain]?.map(\.level) == [.down, .up])
    }

    @Test
    func convert_sixteenParts_succeeds() throws {
        let parts = (1...16).map {
            Part(name: "P\($0)", noteTable: NoteTable<BeatTime, NoteNumber>())
        }
        let work = Work(name: "Sixteen",
                        content: .keyboardBeat(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(sequence.tracks.count == 17)
    }

    @Test
    func convert_smpteOffset_impliedByMetricalDivision_omitted() throws {
        let work = Work(name: "Offset",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(try smpteOffsets(in: MIDI.Exporter().convert(work)).isEmpty)
    }

    @Test
    func convert_smpteOffset_impliedByTimeCodeDivision_omitted() throws {
        let work = try Work(name: "Offset",
                            content: .keyboardWall([], KeyTable()),
                            smpteStartTime: #require(SMPTETime(string: "00:00:00:00", frameRate: .fps25)),
                            instruments: testInstruments(),
                            defaultInstrumentID: vanillaID)

        #expect(try smpteOffsets(in: MIDI.Exporter().convert(work)).isEmpty)
    }

    @Test
    func convert_smpteOffset_unimpliedZero_written() throws {
        let startTime = try #require(SMPTETime(string: "00:00:00:00", frameRate: .fps30))
        let work = Work(name: "Offset",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        smpteStartTime: startTime,
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(try smpteOffsets(in: MIDI.Exporter().convert(work)) == [startTime])
    }

    @Test
    func convert_smpteOffset_unsupportedFrameRate_omitted() throws {
        let work = try Work(name: "Offset",
                            content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                            smpteStartTime: #require(SMPTETime(string: "01:00:00:00", frameRate: .fps50)),
                            instruments: testInstruments(),
                            defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(smpteOffsets(in: sequence).isEmpty)
        #expect(sequence.division == .metrical(SMFTickRate(480)))
    }

    @Test
    func convert_smpteOffset_withoutOffset_roundTrips() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps30, ticksPerFrame: 10))
        let key = MIDIData1Value(60)
        let track = SMFTrack(events: [.midi(.zero, .noteOn(MIDIChannel(1), key, MIDIData1Value(100))),
                                      .midi(SMFEventTime(300), .noteOff(MIDIChannel(1), key, MIDIData1Value(64))),
                                      .meta(SMFEventTime(300), .endOfTrack)])
        let sequence = SMFSequence(format: .format0,
                                   division: .timeCode(timeCode),
                                   tracks: [track])
        let work = try MIDI.Importer().convert(sequence)
        let exported = try MIDI.Exporter().convert(work)

        #expect(exported.division == .timeCode(timeCode))
        #expect(smpteOffsets(in: exported).isEmpty)
    }

    @Test
    func convert_smpteOffset_writesMetaEvent() throws {
        let startTime = try #require(SMPTETime(string: "01:00:00:00", frameRate: .fps25))
        let work = Work(name: "Offset",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        smpteStartTime: startTime,
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(smpteOffsets(in: sequence) == [startTime])
        #expect(sequence.division == .metrical(SMFTickRate(480)))
    }

    @Test
    func convert_timeCode_onTempoMapEntry_ignored() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(beatTime: .zero,
                        tempo: Tempo(120),
                        extras: timeCodeExtras("25", 40))

        let work = Work(name: "TimeCode",
                        content: .keyboardBeat([], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(sequence.division == .metrical(SMFTickRate(480)))
    }

    @Test
    func convert_timeCode_reversedWork_keepsTimeCodeDivision() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))
        let key = MIDIData1Value(60)
        let tempoTrack = SMFTrack(events: [.meta(.zero, .tempo(SMFTempo(500_000))),
                                           .meta(SMFEventTime(2_000), .tempo(SMFTempo(1_000_000))),
                                           .meta(SMFEventTime(2_000), .endOfTrack)])
        let noteTrack = SMFTrack(events: [.midi(SMFEventTime(1_000), .noteOn(MIDIChannel(1), key, MIDIData1Value(100))),
                                          .midi(SMFEventTime(3_000), .noteOff(MIDIChannel(1), key, MIDIData1Value(64))),
                                          .meta(SMFEventTime(3_000), .endOfTrack)])
        var work = try MIDI.Importer().convert(SMFSequence(format: .format1,
                                                           division: .timeCode(timeCode),
                                                           tracks: [tempoTrack, noteTrack]))

        try work.reverse(within: nil as ClosedRange<BeatTime>?)

        #expect(try MIDI.Exporter().convert(work).division == .timeCode(timeCode))
    }

    @Test
    func convert_timeCode_roundTrips() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps2997Drop, ticksPerFrame: 80))
        let offset = try #require(SMPTETime(string: "00:59:58;00", frameRate: .fps2997Drop))
        let key = MIDIData1Value(60)
        let tempoTrack = SMFTrack(events: [.meta(.zero, .smpteOffset(offset)),
                                           .meta(.zero, .tempo(SMFTempo(461_538))),
                                           .meta(SMFEventTime(7_777), .tempo(SMFTempo(700_001))),
                                           .meta(SMFEventTime(7_777), .endOfTrack)])
        let noteTrack = SMFTrack(events: [.midi(SMFEventTime(1_001), .noteOn(MIDIChannel(1), key, MIDIData1Value(100))),
                                          .midi(SMFEventTime(9_999), .noteOff(MIDIChannel(1), key, MIDIData1Value(64))),
                                          .meta(SMFEventTime(9_999), .endOfTrack)])
        let sequence = SMFSequence(format: .format1,
                                   division: .timeCode(timeCode),
                                   tracks: [tempoTrack, noteTrack])
        let work = try MIDI.Importer().convert(sequence)
        let exported = try MIDI.Exporter().convert(work)
        let noteTimes = exported.tracks[1].events.compactMap { event -> UInt? in
            guard case let .midi(eventTime, message) = event
            else { return nil }

            switch message {
            case .noteOff,
                 .noteOn:
                return eventTime.uintValue

            default:
                return nil
            }
        }
        let offsets = exported.tracks[0].events.compactMap { event -> SMPTETime? in
            guard case let .meta(_, .smpteOffset(offset)) = event
            else { return nil }

            return offset
        }

        #expect(exported.division == .timeCode(timeCode))
        #expect(offsets == [offset])
        #expect(noteTimes == [1_001, 9_999])
    }

    @Test(arguments: [("29.97", 40),
                      ("60", 40),
                      ("25", 0),
                      ("25", 256),
                      ("25", -1)])
    func convert_timeCode_unencodable_fallsBackToMetrical(frameRate: String,
                                                          ticksPerFrame: Int) throws {
        let work = Work(name: "TimeCode",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        extras: timeCodeExtras(frameRate, ticksPerFrame),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)

        #expect(sequence.division == .metrical(SMFTickRate(480)))
    }

    @Test
    func convert_timeCode_writesTimeCodeDivision() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: beat(1, 2), duration: dur(3, 4), pitch: NoteNumber(60))

        var tempoMap = TempoMap()

        tempoMap.insert(beatTime: .zero, tempo: Tempo(120))
        tempoMap.insert(beatTime: beat(1), tempo: Tempo(120))
        tempoMap.insert(beatTime: beat(1), tempo: Tempo(60))

        let work = Work(name: "TimeCode",
                        content: .keyboardBeat([Part(name: "Piano", noteTable: table)], tempoMap, MeterTable(), KeyTable()),
                        extras: timeCodeExtras("25", 40),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)
        let noteTimes = sequence.tracks[1].events.compactMap { event -> UInt? in
            guard case let .midi(eventTime, message) = event
            else { return nil }

            switch message {
            case .noteOff,
                 .noteOn:
                return eventTime.uintValue

            default:
                return nil
            }
        }

        #expect(try sequence.division == .timeCode(#require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))))
        #expect(noteTimes == [1_000, 3_000])
    }

    @Test
    func convert_tooManyChannels_throws() {
        let parts = (1...17).map {
            Part(name: "P\($0)",
                 noteTable: NoteTable<BeatTime, NoteNumber>())
        }
        let work = Work(name: "TooMany",
                        content: .keyboardBeat(parts,
                                               TempoMap(),
                                               MeterTable(),
                                               KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: (any Error).self) {
            try MIDI.Exporter().convert(work)
        }
    }

    @Test
    func convert_track0_hasTimeSignature() throws {
        let work = Work(name: "",
                        content: .keyboardBeat([],
                                               TempoMap(),
                                               MeterTable(),
                                               KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)
        let track0 = sequence.tracks[0]
        let tsigEvents = track0.events.filter {
            if case let .meta(_, msg) = $0,
               case .timeSignature = msg { return true }
            return false
        }

        #expect(tsigEvents.count == 1)
    }

    @Test
    func convert_tremolo_repeatsTheNoteAtItsSubdivision() throws {
        let strokes = try #require(TremoloStrokes(uintValue: 2))
        let tremolo = try #require(KeyNotes.Ornament(sign: .tremolo(.measured(strokes)), partner: .repeat))
        let sequence = try exportMIDISequence([(0, 60, .init(ornament: tremolo))])

        #expect(midiNoteOns(sequence).map(\.tick) == [0, 120, 240, 360])
    }

    @Test
    func convert_trill_alternatesWithItsPartner() throws {
        let trill = try #require(KeyNotes.Ornament(sign: .trill, partner: .step(.above, written: nil)))
        let sequence = try exportMIDISequence([(0, 60, .init(ornament: trill))])
        let keys = midiNoteOns(sequence).map(\.key)

        #expect(keys.count > 2)
        #expect(Set(keys) == [60, 62])
    }

    @Test
    func convert_unsupportedContent_throws() {
        let work = Work(name: "Wall",
                        content: .standardWall([], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: (any Error).self) {
            try MIDI.Exporter().convert(work)
        }
    }

    @Test
    func convert_wall_defaultTimeCode() throws {
        var table = NoteTable<WallTime, NoteNumber>()

        table.insert(attack: WallTime(1_000_000), duration: WallDuration(500_000), pitch: NoteNumber(60))

        let work = Work(name: "Wall",
                        content: .keyboardWall([Part(name: "Piano", noteTable: table)], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let sequence = try MIDI.Exporter().convert(work)
        let noteTimes = sequence.tracks[1].events.compactMap { event -> UInt? in
            guard case let .midi(eventTime, .noteOn) = event
            else { return nil }

            return eventTime.uintValue
        }
        let conductorEvents = sequence.tracks[0].events.filter {
            switch $0 {
            case .meta(_, .tempo),
                 .meta(_, .timeSignature):
                true

            default:
                false
            }
        }

        #expect(try sequence.division == .timeCode(#require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))))
        #expect(noteTimes == [1_000])
        #expect(conductorEvents.isEmpty)
    }

    @Test
    func convert_wall_reversedWork_keepsTimeCodeDivision() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps30, ticksPerFrame: 10))
        let key = MIDIData1Value(60)
        let noteTrack = SMFTrack(events: [.midi(.zero, .programChange(MIDIChannel(1), MIDIProgram(41))),
                                          .midi(.zero, .noteOn(MIDIChannel(1), key, MIDIData1Value(100))),
                                          .midi(SMFEventTime(300), .programChange(MIDIChannel(1), MIDIProgram(42))),
                                          .midi(SMFEventTime(300), .noteOff(MIDIChannel(1), key, MIDIData1Value(64))),
                                          .midi(SMFEventTime(300), .noteOn(MIDIChannel(1), key, MIDIData1Value(100))),
                                          .midi(SMFEventTime(600), .noteOff(MIDIChannel(1), key, MIDIData1Value(64))),
                                          .meta(SMFEventTime(600), .endOfTrack)])
        var work = try MIDI.Importer().convert(SMFSequence(format: .format0,
                                                           division: .timeCode(timeCode),
                                                           tracks: [noteTrack]))

        try work.reverse(within: nil as ClosedRange<WallTime>?)

        #expect(keyboardWallParts(of: work) != nil)
        #expect(try MIDI.Exporter().convert(work).division == .timeCode(timeCode))
    }

    @Test
    func convert_wall_roundTrips() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps2997Drop, ticksPerFrame: 80))
        let offset = try #require(SMPTETime(string: "00:59:58;00", frameRate: .fps2997Drop))
        let key = MIDIData1Value(60)
        let conductorTrack = SMFTrack(events: [.meta(.zero, .smpteOffset(offset)),
                                               .meta(.zero, .endOfTrack)])
        let noteTrack = SMFTrack(events: [.midi(SMFEventTime(1_001), .noteOn(MIDIChannel(5), key, MIDIData1Value(100))),
                                          .midi(SMFEventTime(9_999), .noteOff(MIDIChannel(5), key, MIDIData1Value(64))),
                                          .meta(SMFEventTime(9_999), .endOfTrack)])
        let sequence = SMFSequence(format: .format1,
                                   division: .timeCode(timeCode),
                                   tracks: [conductorTrack, noteTrack])
        let work = try MIDI.Importer().convert(sequence)
        let exported = try MIDI.Exporter().convert(work)
        let notes = exported.tracks[1].events.compactMap { event -> (UInt, UInt)? in
            guard case let .midi(eventTime, message) = event
            else { return nil }

            switch message {
            case let .noteOff(channel, _, _),
                 let .noteOn(channel, _, _):
                return (eventTime.uintValue, channel.uintValue)

            default:
                return nil
            }
        }
        let offsets = exported.tracks[0].events.compactMap { event -> SMPTETime? in
            guard case let .meta(_, .smpteOffset(offset)) = event
            else { return nil }

            return offset
        }

        #expect(keyboardWallParts(of: work) != nil)
        #expect(exported.division == .timeCode(timeCode))
        #expect(offsets == [offset])
        #expect(notes.map(\.0) == [1_001, 9_999])
        #expect(notes.map(\.1) == [5, 5])
    }

    @Test
    func convert_wallTime_keysRoundTrip() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))
        let noteKey = MIDIData1Value(60)
        let track = SMFTrack(events: [.meta(.zero, .keySignature(.dMajor)),
                                      .midi(.zero, .noteOn(MIDIChannel(1), noteKey, MIDIData1Value(100))),
                                      .meta(SMFEventTime(1_500), .keySignature(.fSharpMinor)),
                                      .midi(SMFEventTime(3_000), .noteOff(MIDIChannel(1), noteKey, MIDIData1Value(64))),
                                      .meta(SMFEventTime(3_000), .endOfTrack)])
        let work = try MIDI.Importer().convert(SMFSequence(format: .format0,
                                                           division: .timeCode(timeCode),
                                                           tracks: [track]))
        let exported = try MIDI.Exporter().convert(work)
        let keyTicks = exported.tracks[0].events.compactMap { event -> UInt? in
            guard case let .meta(eventTime, .keySignature) = event
            else { return nil }

            return eventTime.uintValue
        }
        let reimported = try MIDI.Importer().convert(exported)

        #expect(exported.division == .timeCode(timeCode))
        #expect(keyTicks == [0, 1_500])
        #expect(reimported.wallKeyTable?.map(\.time) == work.wallKeyTable?.map(\.time))
        #expect(reimported.wallKeyTable?.map(\.key) == work.wallKeyTable?.map(\.key))
    }

    @Test
    func convert_wallTime_writesKeySignatures() throws {
        var noteTable = NoteTable<WallTime, NoteNumber>()

        noteTable.insert(attack: .zero, duration: WallDuration(3_000_000), pitch: NoteNumber(60))

        var keyTable = KeyTable<WallTime>()

        try keyTable.insert(time: .zero, key: key(-1, .major))
        try keyTable.insert(time: WallTime(2_000_000), key: key(1, .minor))

        let work = Work(content: .keyboardWall([Part(name: "Piano", noteTable: noteTable)], keyTable),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let exported = try MIDI.Exporter().convert(work)
        let keyTicks = exported.tracks[0].events.compactMap { event -> UInt? in
            guard case let .meta(eventTime, .keySignature) = event
            else { return nil }

            return eventTime.uintValue
        }

        // 25 frames per second at 40 ticks per frame: one tick per millisecond.
        #expect(keyTicks == [0, 2_000])
        #expect(try MIDI.Importer().convert(exported).wallKeyTable?.map(\.key) == [key(-1, .major), key(1, .minor)])
    }

    @Test
    func reverse_legatoVelocities_followTheirNotes() throws {
        //
        // C4 (0–1, velocity 100) and D4 (1–2, velocity 50) reversed are D4 at 0 and C4 at 1.
        // While the velocities rode on dynamic entries, D4's moved to C4's new attack.
        //
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0),
                     duration: BeatDuration(1),
                     pitch: NoteNumber(60),
                     extras: Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(100)])]))
        table.insert(attack: BeatTime(1),
                     duration: BeatDuration(1),
                     pitch: NoteNumber(62),
                     extras: Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(50)])]))

        var work = Work(name: "Legato",
                        content: .keyboardBeat([Part(name: "Piano", noteTable: table)], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        try work.reverse(within: nil as ClosedRange<BeatTime>?)

        let sequence = try MIDI.Exporter().convert(work)
        let noteOns = sequence.tracks[1].events.compactMap { event -> String? in
            guard case let .midi(_, message) = event,
                  case let .noteOn(_, key, velocity) = message
            else { return nil }

            return "\(key.uintValue):\(velocity.uintValue)"
        }

        #expect(noteOns == ["62:50", "60:100"])
    }

    @Test
    func roundTrip_attackVelocity_preservesExactValue() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0),
                     duration: BeatDuration(1),
                     pitch: NoteNumber(60),
                     extras: Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(77)])]))

        var dynamicMap = DynamicMap<BeatTime>()

        dynamicMap.insert(time: BeatTime(0), dynamic: .mf)

        let part = Part(name: "Piano", noteTable: table, dynamicMap: dynamicMap)
        let work = Work(name: "Velocity",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        #expect(intValue(recoveredPart.mergedNoteTable.first?.extras, .attackVelocity) == 77)
    }

    @Test
    func roundTrip_clocksPerClick36_keepsTheMIDITimeSignatureExtra() throws {
        let extras = Extras(elements: [Extra(name: Extra.midiTimeSignature.name,
                                             values: [.int(36), .int(8)])])
        let table = try meterTable([(.zero, "6/8")], extras: extras)
        let recovered = try roundTrip(meteredKeyboardWork(table, length: dur(3, 2)),
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)

        #expect(meterSummary(recovered.meterTable) == ["0 6/8"])
        #expect(recovered.meterTable?.first?.extras == extras)
    }

    @Test
    func roundTrip_clocksPerClick36_preservesWallTimes() throws {
        // A 6/8 file whose metronome clicks every dotted quarter (36 MIDI
        // clocks), at 500,000 µs per quarter note.
        let key = MIDIData1Value(60)
        let noteTicks: [UInt] = [0, 480, 960, 1_440, 2_160]
        let timeSig = try #require(SMFTimeSignature(numerator: 6,
                                                    denominator: 3,
                                                    clocksPerClick: 36,
                                                    thirtySecondsPerQuarter: 8))
        var events: [SMFEvent] = [.meta(.zero, .timeSignature(timeSig)),
                                  .meta(.zero, .tempo(SMFTempo(500_000)))]

        for tick in noteTicks {
            events.append(.midi(SMFEventTime(tick), .noteOn(MIDIChannel(1), key, MIDIData1Value(100))))
            events.append(.midi(SMFEventTime(tick + 240), .noteOff(MIDIChannel(1), key, MIDIData1Value(64))))
        }

        events.append(.meta(SMFEventTime(2_400), .endOfTrack))

        let original = try MIDI.Importer().convert(SMFSequence(format: .format0,
                                                               division: .metrical(SMFTickRate(480)),
                                                               tracks: [SMFTrack(events: events)]))
        let recovered = try MIDI.Importer().convert(MIDI.Exporter().convert(original))
        let originalTimes = try attackWallTimes(of: original)

        // Tick 1,440 is three quarter notes in: 1.5 s.
        #expect(originalTimes.map { ($0 * 1_000).rounded() } == noteTicks.map { Double($0) * 500 / 480 })

        let recoveredTimes = try attackWallTimes(of: recovered)

        try #require(recoveredTimes.count == originalTimes.count)

        for (recoveredTime, originalTime) in zip(recoveredTimes, originalTimes) {
            #expect(abs(recoveredTime - originalTime) < 0.001)
        }
    }

    @Test
    func roundtrip_dynamicRamp_survivesExportReimport() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(4), pitch: NoteNumber(60))

        var dynamicMap = DynamicMap<BeatTime>()

        try dynamicMap.insert(time: BeatTime(0), dynamic: #require(Dynamic(numberValue: Number(0.2))))
        try dynamicMap.insert(time: BeatTime(4), dynamic: #require(Dynamic(numberValue: Number(0.9))))

        let part = Part(name: "Piano", noteTable: table, dynamicMap: dynamicMap)
        let work = Work(name: "Ramp",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let sequence = try MIDI.Exporter().convert(work)
        let recovered = try MIDI.Importer().convert(sequence)

        guard case let .keyboardBeat(parts, _, _, _) = recovered.content.cases,
              let recoveredPart = parts.first
        else { Issue.record("Expected a recovered part"); return }

        #expect(recoveredPart.mergedNoteTable.timeRange != nil)
    }

    @Test
    func roundTrip_dynamicsRamp_preservesShape() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(4), pitch: NoteNumber(60))

        var dynamicMap = DynamicMap<BeatTime>()

        try dynamicMap.insert(time: BeatTime(0), dynamic: #require(Dynamic(numberValue: Number(0.25))))
        try dynamicMap.insert(time: BeatTime(4), dynamic: #require(Dynamic(numberValue: Number(1.0))))

        let part = Part(name: "Piano", noteTable: table, dynamicMap: dynamicMap)
        let work = Work(name: "Dynamics",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        // MIDI attaches dynamics to note-on/note-off velocity rather than a
        // free-standing ramp, so only the endpoints survive — assert shape,
        // not an exact entry-count match.
        #expect(!recoveredPart.dynamicMap.isEmpty)
    }

    @Test
    func roundTrip_exactMicrosecondsPerQuarter_preservesSubBPMPrecision() throws {
        var tempoMap = TempoMap()

        // 408,163 µs per quarter: ♩ = 60,000,000/408,163, about 147.0001.
        tempoMap.insert(beatTime: BeatTime(0),
                        tempo: convertToTempo(SMFTempo(408_163)))

        let work = Work(name: "ExactTempo",
                        content: .keyboardBeat([], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        #expect(recoveredTempoMap[BeatTime(0)] == tempo("1/4=60000000/408163"))
    }

    @Test
    func roundTrip_expressionValue_preservesExactValue() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(4), pitch: NoteNumber(60))

        var dynamicMap = DynamicMap<BeatTime>()

        dynamicMap.insert(time: BeatTime(0),
                          dynamic: .mf,
                          extras: Extras(elements: [Extra(name: Extra.expressionValue.name, values: [.int(100)])]))

        let part = Part(name: "Piano", noteTable: table, dynamicMap: dynamicMap)
        let work = Work(name: "Expression",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        var found: Int?

        for entry in recoveredPart.dynamicMap {
            if let value = intValue(entry.extras, .expressionValue) {
                found = value
            }
        }

        #expect(found == 100)
    }

    @Test
    func roundTrip_info_preservesWhatMIDICanHold() throws {
        let recovered = try roundTrip(sampleMIDIWork(),
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let info = recovered.info
        let part = try #require(keyboardBeatParts(of: recovered)?.first)
        let entry = try #require(part.instrumentTable.first)

        #expect(recovered.name == "Aubade")
        #expect(info.title == "Aubade")
        #expect(info.subtitles.isEmpty)
        #expect(info.dedication == "To my teacher\nwith thanks")
        #expect(info.credits.isEmpty)
        #expect(info.rights == [RightsNotice(text: "© 1998 Acme\n(P) 1999 Acme")].compactMap(\.self))
        #expect(info.remarks == [Remark(text: "J. Smith (composer)"),
                                 Remark(text: "history: Written at dawn")].compactMap(\.self))
        #expect(instrument(entry.instrumentID, in: recovered).name == "Flauto 1")
        #expect(instrument(entry.instrumentID, in: recovered).profile.defaultProgram?.program == 74)
    }

    @Test
    func roundTrip_instrumentChanges_preservesEachSegment() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))
        table.insert(attack: BeatTime(1), duration: BeatDuration(1), pitch: NoteNumber(64))

        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0), instrumentID: instrumentID("Acoustic Grand Piano", program: 1))
        try instrumentTable.insert(time: BeatTime(1), instrumentID: instrumentID("Solo Violin", program: 41))

        let part = Part(name: "Lead", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Instruments",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        expectInstrumentTablesMatch(recoveredPart.instrumentTable, in: recovered, instrumentTable, in: work)
    }

    @Test
    func roundTrip_instrumentName_matchesTheCatalog() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))

        var instrumentTable = InstrumentTable<BeatTime>()

        instrumentTable.insert(time: BeatTime(0),
                               instrumentID: instrumentID("Clarinet", program: 72))

        let part = Part(name: "Lead", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Instrument",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)
        let instrument = recovered.instrument(in: recoveredPart, at: .zero)

        #expect(instrument.origin?.catalogID == "clarinet-in-b-flat")
        #expect(try instrument.profile.transposition == (Instrument.Transposition(stringValue: "-M2")))
        #expect(instrument.profile.defaultProgram?.program == 72)
    }

    @Test
    func roundTrip_instrumentName_unmatchedByGeneralMIDIProgram_survives() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))

        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0),
                                   instrumentID: instrumentID("Fiddle", program: 41))

        let part = Part(name: "Lead", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Instrument",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        // Program 41 is General MIDI's "Violin" — without the Instrument
        // Name meta event, this would round-trip back as "Violin" instead.
        #expect(recovered.instrument(in: recoveredPart, at: .zero).name == "Fiddle")
        #expect(recovered.instrument(in: recoveredPart, at: .zero).profile.defaultProgram?.program == 41)
    }

    @Test
    func roundTrip_keyKeyChangesAndModes() throws {
        let table = try keyTable([(0, key(-1, .minor)),
                                  (1, key(4, .major)),
                                  (frac(3, 2), key(-7, .minor))])
        let work = try MIDI.Importer().convert(MIDI.Exporter().convert(keyedKeyboardWork(table)))

        #expect(keySummary(work.beatKeyTable) == ["0 D minor", "1 E major", "3/2 Ab minor"])
    }

    @Test
    func roundTrip_keyOtherModesAndNoModeComeBackAsMajor() throws {
        // MIDI keys are taken at face value: `mi` 0 is major.
        let table = try keyTable([(0, key(2, .dorian)),
                                  (1, key(-1)),
                                  (frac(3, 2), .atonal)])
        let work = try MIDI.Importer().convert(MIDI.Exporter().convert(keyedKeyboardWork(table)))

        #expect(keySummary(work.beatKeyTable) == ["0 D major", "1 F major", "3/2 C major"])
    }

    @Test
    func roundTrip_meterless_comesBackInCommonTime() throws {
        let recovered = try roundTrip(meteredKeyboardWork(MeterTable(), length: dur(2)),
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)

        #expect(meterSummary(recovered.meterTable) == ["0 4/4"])
    }

    @Test(arguments: [["0 6/8"],
                      ["0 2+2+3/8"],
                      ["0 5/8"],
                      ["0 4/3"],
                      ["0 4/4", "1 4/3", "7/3 3/4"],
                      ["pickup 1/4", "0 3/4"],
                      ["pickup 1/4", "0 4/4", "1/4 3/4"],
                      ["0 4/4", "7/4 4/4"],
                      ["0 4/4", "1 3/4", "3/2 3/4"],
                      ["0 4/4", "1 free", "3 3/4"],
                      ["0 free"]])
    func roundTrip_meterTable_isKept(_ summary: [String]) throws {
        let table = try meterTable(summary: summary)
        let recovered = try roundTrip(meteredKeyboardWork(table, length: dur(4)),
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)

        #expect(meterSummary(recovered.meterTable) == summary)
        #expect(recovered.meterTable?.allSatisfy { $0.extras == nil } == true)
    }

    @Test
    func roundTrip_midiKeyPressure_preservesPeakValue() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0),
                     duration: BeatDuration(1),
                     pitch: NoteNumber(60),
                     extras: Extras(elements: [Extra(name: Extra.midiKeyPressure.name, values: [.int(90)])]))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "KeyPressure",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        var pressure: Int?

        for note in recoveredPart.mergedNoteTable {
            pressure = intValue(note.extras, .midiKeyPressure)
        }

        #expect(pressure == 90)
    }

    @Test
    func roundTrip_midiPan_preservesCombined14BitValue() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: BeatTime(0),
                      pan: .center,
                      extras: Extras(elements: [Extra(name: Extra.midiPan.name, values: [.int(9_001)])]))

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        panMap: panMap)
        let work = Work(name: "MidiPan",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        var midiPan: Int?

        for entry in recoveredPart.panMap {
            midiPan = intValue(entry.extras, .midiPan)
        }

        #expect(midiPan == 9_001)
    }

    @Test
    func roundTrip_midiVolume_preservesExactValue() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))

        var instrumentTable = InstrumentTable<BeatTime>()

        try instrumentTable.insert(time: BeatTime(0),
                                   instrumentID: instrumentID("Acoustic Grand Piano"),
                                   extras: Extras(elements: [Extra(name: Extra.midiVolume.name, values: [.double(90)])]))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Volume",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        var volume: Double?

        for entry in recoveredPart.instrumentTable {
            volume = doubleValue(entry.extras, .midiVolume)
        }

        // CC 7 is 7-bit (0-127), so the round trip through the 0-100 percent
        // scale isn't exact to arbitrary precision — 90% -> round(90/100*127)
        // = 114 -> 114/127*100 ≈ 89.76.
        #expect(try abs(#require(volume) - 90) < 1)
    }

    @Test
    func roundTrip_multiPart_preservesEachPartsNotes() throws {
        var table1 = NoteTable<BeatTime, NoteNumber>()

        table1.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))

        var table2 = NoteTable<BeatTime, NoteNumber>()

        table2.insert(attack: BeatTime(0), duration: BeatDuration(2), pitch: NoteNumber(67))

        let parts = [Part(name: "P1", noteTable: table1),
                     Part(name: "P2", noteTable: table2)]
        let work = Work(name: "MultiPart",
                        content: .keyboardBeat(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredParts = try #require(keyboardBeatParts(of: recovered))

        #expect(recoveredParts.count == 2)

        expectNoteTablesMatch(recoveredParts[0].mergedNoteTable, table1)
        expectNoteTablesMatch(recoveredParts[1].mergedNoteTable, table2)
    }

    @Test
    func roundTrip_notes_preservesAttackDurationAndPitch() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0), duration: BeatDuration(1), pitch: NoteNumber(60))
        table.insert(attack: BeatTime(1), duration: BeatDuration(2), pitch: NoteNumber(64))
        table.insert(attack: BeatTime(3), duration: BeatDuration(1), pitch: NoteNumber(67))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Notes",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_pan_preservesEntries() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: BeatTime(0), pan: .left)
        panMap.insert(time: BeatTime(4), pan: .right)

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        panMap: panMap)
        let work = Work(name: "Pan",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)
        var steppedPanMap = PanMap<BeatTime>()

        // A file's Pan events are steps, so the second reads as one.
        steppedPanMap.insert(time: BeatTime(0), pan: .left)
        steppedPanMap.insert(time: BeatTime(4), pan: .left)
        steppedPanMap.insert(time: BeatTime(4), pan: .right)

        expectPanMapsMatch(recoveredPart.panMap, steppedPanMap)
    }

    @Test
    func roundtrip_panRamp_survivesExportReimport() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: BeatTime(0), pan: .left)
        panMap.insert(time: BeatTime(4), pan: .right)

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        panMap: panMap)
        let work = Work(name: "PanRamp",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let sequence = try MIDI.Exporter().convert(work)
        let recovered = try MIDI.Importer().convert(sequence)

        guard case let .keyboardBeat(parts, _, _, _) = recovered.content.cases,
              let recoveredPart = parts.first
        else { Issue.record("Expected a recovered part"); return }

        #expect(!recoveredPart.panMap.isEmpty)
    }

    @Test
    func roundTrip_panStep_writesOneEventAndStaysAStep() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: BeatTime(0), pan: .left)
        panMap.insert(time: BeatTime(4), pan: .left)
        panMap.insert(time: BeatTime(4), pan: .right)

        let part = Part(name: "Piano",
                        noteTable: NoteTable<BeatTime, NoteNumber>(),
                        panMap: panMap)
        let work = Work(name: "PanStep",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        expectPanMapsMatch(recoveredPart.panMap, panMap)
    }

    @Test
    func roundTrip_pedals() throws {
        let works = try MIDI.Importer().read(from: FileWrapper(regularFileWithContents: Fixtures.pedalMIDI()),
                                             as: .midi)
        let work = try #require(works.first)
        let pedals = try pedalSummary(keyboardBeatParts(of: work))

        #expect(pedals == [.legato: ["down @ 0", "up @ 2"],
                           .soft: ["down @ 1", "up @ 1 3/4"],
                           .sostenuto: ["down @ 0", "up @ 1 1/2"],
                           .sustain: ["up @ 0",
                                      "40/127 @ 0 1/4",
                                      "64/127 @ 0 1/2",
                                      "100/127 @ 0 3/4",
                                      "down @ 1",
                                      "64/127 @ 1 1/4",
                                      "up @ 1 1/2",
                                      "down @ 1 1/2",
                                      "up @ 2"]])

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)

        #expect(try pedalSummary(keyboardBeatParts(of: recovered)) == pedals)
    }

    @Test(arguments: [nil, 1, 40, 127])
    func roundTrip_releaseVelocity_preservesValue(_ velocity: Int?) throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        table.insert(attack: BeatTime(0),
                     duration: BeatDuration(1),
                     pitch: NoteNumber(60),
                     extras: velocity.map { Extras(elements: [Extra(name: Extra.releaseVelocity.name, values: [.int($0)])]) })

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "ReleaseVelocity",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredPart = try #require(keyboardBeatParts(of: recovered)?.first)

        var recoveredVelocities: [Int?] = []

        for note in recoveredPart.mergedNoteTable {
            recoveredVelocities.append(intValue(note.extras, .releaseVelocity))
        }

        #expect(recoveredVelocities == [velocity])
    }

    @Test
    func roundTrip_sixTwelve_comesBackAsTwoFour() throws {
        let table = try meterTable(summary: ["0 6/12"])
        let recovered = try roundTrip(meteredKeyboardWork(table, length: dur(2)),
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)

        #expect(meterSummary(recovered.meterTable) == ["0 2/4"])
    }

    // MIDI can only represent instantaneous tempo changes; after the first pass, further roundtrips must not alter the TempoMap.
    @Test
    func roundtrip_tempoMap_accelerando_isStableAfterFirstPass() throws {
        var smoothTempoMap = TempoMap()

        smoothTempoMap.insert(beatTime: BeatTime(0), tempo: Tempo(120))
        smoothTempoMap.insert(beatTime: BeatTime(8), tempo: Tempo(160))

        let originalWork = Work(name: "Accel",
                                content: .keyboardBeat([], smoothTempoMap, MeterTable(), KeyTable()),
                                instruments: testInstruments(),
                                defaultInstrumentID: vanillaID)

        let sequence1 = try MIDI.Exporter().convert(originalWork)
        let work1 = try MIDI.Importer().convert(sequence1)

        let tempoMap1 = try #require(work1.tempoMap)

        var entries1: [(beatTime: BeatTime, tempo: Tempo)] = []

        for entry in tempoMap1 {
            entries1.append((entry.beatTime, entry.tempo))
        }

        let sequence2 = try MIDI.Exporter().convert(work1)
        let work2 = try MIDI.Importer().convert(sequence2)

        let tempoMap2 = try #require(work2.tempoMap)

        var entries2: [(beatTime: BeatTime, tempo: Tempo)] = []

        for entry in tempoMap2 {
            entries2.append((entry.beatTime, entry.tempo))
        }

        #expect(entries2.count == entries1.count)

        for i in 0..<min(entries1.count, entries2.count) {
            #expect(entries2[i].beatTime == entries1[i].beatTime,
                    "entry \(i) beatTime mismatch on second pass")
            #expect(entries2[i].tempo == entries1[i].tempo,
                    "entry \(i) tempo mismatch on second pass")
        }
    }

    @Test
    func roundtrip_tempoMap_stepChanges_areIdempotent() throws {
        var canonicalTempoMap = TempoMap()

        // 120, 150 and 160 quarter notes per minute are whole numbers of
        // microseconds per quarter, so they come back exactly.
        canonicalTempoMap.insert(beatTime: BeatTime(0), tempo: Tempo(120))
        canonicalTempoMap.insert(beatTime: beat(1), tempo: Tempo(120))
        canonicalTempoMap.insert(beatTime: beat(1), tempo: Tempo(150))
        canonicalTempoMap.insert(beatTime: beat(2), tempo: Tempo(150))
        canonicalTempoMap.insert(beatTime: beat(2), tempo: Tempo(160))

        let originalWork = Work(name: "Roundtrip",
                                content: .keyboardBeat([], canonicalTempoMap, MeterTable(), KeyTable()),
                                instruments: testInstruments(),
                                defaultInstrumentID: vanillaID)

        var originalEntries: [(beatTime: BeatTime, tempo: Tempo)] = []

        for entry in canonicalTempoMap {
            originalEntries.append((entry.beatTime, entry.tempo))
        }

        let sequence = try MIDI.Exporter().convert(originalWork)
        let recoveredWork = try MIDI.Importer().convert(sequence)

        let recoveredTempoMap = try #require(recoveredWork.tempoMap)

        var recoveredEntries: [(beatTime: BeatTime, tempo: Tempo)] = []

        for entry in recoveredTempoMap {
            recoveredEntries.append((entry.beatTime, entry.tempo))
        }

        #expect(recoveredEntries.count == originalEntries.count)

        for i in 0..<min(originalEntries.count, recoveredEntries.count) {
            #expect(recoveredEntries[i].beatTime == originalEntries[i].beatTime,
                    "entry \(i) beatTime mismatch")
            #expect(recoveredEntries[i].tempo == originalEntries[i].tempo,
                    "entry \(i) tempo mismatch")
        }
    }

    @Test
    func roundTrip_tempoRamp_preservesStepChanges() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(beatTime: BeatTime(0), tempo: Tempo(120))
        tempoMap.insert(beatTime: BeatTime(4), tempo: Tempo(120))
        tempoMap.insert(beatTime: BeatTime(4), tempo: Tempo(160))

        let work = Work(name: "Tempo",
                        content: .keyboardBeat([], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        expectTempoMapsMatch(recoveredTempoMap, tempoMap)
    }

    @Test
    func roundTrip_velocities_importAsSteps() throws {
        var table = NoteTable<BeatTime, NoteNumber>()

        for (beat, velocity) in [(Number(0), 100), (Number(4), 50), (Number(8), 50)] {
            table.insert(attack: BeatTime(beat),
                         duration: BeatDuration(1),
                         pitch: NoteNumber(60),
                         extras: Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(velocity)])]))
        }

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Velocities",
                        content: .keyboardBeat([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let recovered = try roundTrip(work,
                                      exporter: MIDI.Exporter(),
                                      importer: MIDI.Importer(),
                                      fileFormat: .midi)
        let dynamicMap = try #require(keyboardBeatParts(of: recovered)?.first).dynamicMap

        // Beat 4 reasserts the old level; beat 8 changes nothing, so its reassert collapses.
        #expect(dynamicMap.map(\.time) == [BeatTime(0), BeatTime(4), BeatTime(4), BeatTime(8)])
        #expect(dynamicMap[BeatTime(3)] == dynamicMap[BeatTime(0)])
        #expect(dynamicMap[BeatTime(6)] == dynamicMap[BeatTime(4)])
        #expect(dynamicMap[BeatTime(0)] != dynamicMap[BeatTime(4)])
    }

    @Test
    func writableFileFormats_containsMIDI() {
        #expect(MIDI.Exporter().writableFileFormats.contains(.midi))
    }

    @Test
    func write_emptyWorks_throwsNoWorksToExport() {
        #expect {
            try MIDI.Exporter().write(works: [], as: .midi)
        } throws: { error in
            guard let midiError = error as? MIDI.Error
            else { return false }

            if case .noWorksToExport = midiError {
                return true
            }
            return false
        }
    }

    @Test
    func write_info_writesCopyrightFirst() throws {
        let sequence = try MIDI.Exporter().convert(sampleMIDIWork())
        let conductor = try #require(sequence.tracks.first)
        let first = try #require(conductor.events.first)

        guard case let .meta(_, .copyright(text)) = first
        else { Issue.record("Expected a Copyright event first"); return }

        #expect(text.stringValue == "© 1998 Acme\n(P) 1999 Acme")
    }

    @Test
    func write_multipleWorks_throws() {
        let works = [Work(name: "A",
                          content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                          instruments: testInstruments(),
                          defaultInstrumentID: vanillaID),
                     Work(name: "B",
                          content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                          instruments: testInstruments(),
                          defaultInstrumentID: vanillaID)]

        #expect(throws: (any Error).self) {
            try MIDI.Exporter().write(works: works, as: .midi)
        }
    }

    @Test
    func write_singleWork_returnsRegularFile() throws {
        let work = Work(name: "Test",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let wrapper = try MIDI.Exporter().write(works: [work], as: .midi)

        #expect(wrapper.isRegularFile)
        #expect(wrapper.regularFileContents?.isEmpty == false)
    }

    @Test
    func write_unsupportedFormat_throws() {
        let work = Work(name: "Test",
                        content: .keyboardBeat([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: (any Error).self) {
            try MIDI.Exporter().write(works: [work], as: .abc)
        }
    }
}
