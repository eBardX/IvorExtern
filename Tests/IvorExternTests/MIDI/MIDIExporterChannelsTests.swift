// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct MIDIExporterChannelsTests {
}

// MARK: -

extension MIDIExporterChannelsTests {
    @Test
    func channelUsers_sharedStrands_nameThePart() {
        let part = Part(name: "Piano",
                        strands: [Strand(name: "RH", noteTable: keyboardQuarter(72)),
                                  Strand(name: "LH", noteTable: keyboardQuarter(48))])
        let users = MIDI.Exporter.channelUsers([(part, ChannelGroup.groups(of: part))])

        #expect(users == ["Piano"])
    }

    @Test
    func channelUsers_strandOnItsOwnChannel_namesPartAndStrand() {
        var violin = InstrumentTable<ScoreTime>()

        violin.insert(time: .zero, instrumentID: instrumentID("Violin"))

        let part = Part(name: "Duo",
                        strands: [Strand(name: "RH", noteTable: keyboardQuarter(72)),
                                  Strand(name: "LH", noteTable: keyboardQuarter(48), instrumentTable: violin),
                                  Strand(noteTable: keyboardQuarter(36), instrumentTable: violin)])
        let users = MIDI.Exporter.channelUsers([(part, ChannelGroup.groups(of: part))])

        #expect(users == ["Duo", "Duo (LH)", "Duo (strand 3)"])
    }

    @Test
    func channelUsers_tooManyChannels_namesTheStrands() {
        var lower = NoteTable<ScoreTime, NoteNumber>()
        var violin = InstrumentTable<ScoreTime>()

        lower.insert(attack: .zero, duration: dur(1, 4), pitch: NoteNumber(48))
        violin.insert(time: .zero, instrumentID: instrumentID("Violin"))

        let parts = (1...15).map { Part(name: "P\($0)", noteTable: NoteTable<ScoreTime, NoteNumber>()) }
            + [Part(name: "Piano", strands: [Strand(name: "RH"), Strand(name: "LH", noteTable: lower, instrumentTable: violin)])]
        let work = Work(name: "TooMany",
                        content: .keyboardScore(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        do {
            _ = try MIDI.Exporter().convert(work)
            Issue.record("Expected tooManyChannels")
        } catch {
            guard case let .convertFailure(inner) = error,
                  case let .tooManyChannels(users)? = inner as? MIDI.Error
            else { Issue.record("Unexpected error \(error)"); return }

            #expect(users.count == 17)
            #expect(users.suffix(2) == ["Piano", "Piano (LH)"])
        }
    }

    @Test
    func channelUsers_unnamedPart_isNamedByItsPosition() {
        let first = Part(name: "Flute", noteTable: keyboardQuarter(72))
        let second = Part(name: "", noteTable: keyboardQuarter(48))
        let users = MIDI.Exporter.channelUsers([(first, ChannelGroup.groups(of: first)),
                                                (second, ChannelGroup.groups(of: second))])

        #expect(users == ["Flute", "Part 2"])
    }
}
