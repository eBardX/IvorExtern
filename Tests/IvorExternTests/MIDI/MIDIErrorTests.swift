// © 2025–2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMIDI
import IvorSMF
import IvorSMPTE
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct MIDIErrorTests {
}

// MARK: -

extension MIDIErrorTests {
    @Test
    func category() {
        #expect(MIDI.Error.noWorksToExport.category?.stringValue == "IvorExtern")
    }

    @Test
    func cause_otherCase() {
        #expect(MIDI.Error.noWorksToExport.cause == nil)
    }

    @Test
    func cause_withoutUnderlyingError() {
        #expect(MIDI.Error.parseFailure(nil).cause == nil)
    }

    @Test
    func cause_wrapsUnderlyingError() {
        let underlying = MIDI.Error.noWorksToExport

        #expect(MIDI.Error.convertFailure(underlying).cause?.message == underlying.message)
        #expect(MIDI.Error.formatFailure(underlying).cause?.message == underlying.message)
        #expect(MIDI.Error.parseFailure(underlying).cause?.message == underlying.message)
    }

    @Test
    func convertFailure_message() {
        let error = MIDI.Error.convertFailure(nil)

        #expect(error.message == "Unable to convert Ivor work to SMF sequence")
    }

    @Test
    func emptyScoreMap_message() {
        let error = MIDI.Error.emptyScoreMap

        #expect(error.message == "Empty score map")
    }

    @Test
    func formatFailure_message() {
        let error = MIDI.Error.formatFailure(nil)

        #expect(error.message == "Unable to format SMF sequence")
    }

    @Test
    func invalidEventTime_message() {
        let error = MIDI.Error.invalidEventTime(SMFEventTime(100))

        #expect(error.message == "Invalid SMF event time: 100")
    }

    @Test
    func invalidNoteNumber_message() throws {
        let noteNumber = try #require(NoteNumber(uintValue: 60))
        let error = MIDI.Error.invalidNoteNumber(noteNumber)

        #expect(error.message.hasPrefix("Invalid note number:"))
    }

    @Test
    func invalidScoreDuration_message() {
        let error = MIDI.Error.invalidScoreDuration(ScoreDuration(1))

        #expect(error.message.hasPrefix("Invalid score duration:"))
    }

    @Test
    func invalidTempo_message() {
        let error = MIDI.Error.invalidTempo(0)

        #expect(error.message == "Invalid SMF tempo: 0 microseconds per quarter note")
    }

    @Test
    func invalidTimeCode_message() {
        let error = MIDI.Error.invalidTimeCode(.fps25, 0)

        #expect(error.message.hasPrefix("Invalid SMF time code: 0 ticks per frame at "))
    }

    @Test
    func invalidWallDuration_message() {
        let error = MIDI.Error.invalidWallDuration(.zero)

        #expect(error.message.hasPrefix("Invalid wall duration:"))
    }

    @Test
    func multipleWorksNotSupported_message() {
        let error = MIDI.Error.multipleWorksNotSupported

        #expect(error.message == "Multiple works are not supported")
    }

    @Test
    func noWorksToExport_message() {
        let error = MIDI.Error.noWorksToExport

        #expect(error.message == "No works to export")
    }

    @Test
    func parseFailure_message() {
        let error = MIDI.Error.parseFailure(nil)

        #expect(error.message == "Unable to parse SMF sequence")
    }

    @Test
    func tooManyChannels_message() {
        let error = MIDI.Error.tooManyChannels(["Flute", "Organ (Great)", "Organ (Swell)"])

        #expect(error.message == "Too many channels to export: 3 needed, by Flute, Organ (Great), Organ (Swell) (MIDI supports a maximum of 16)")
    }

    @Test
    func unexpectedNoteOff_message() throws {
        let channel = try #require(MIDIChannel(uintValue: 1))
        let key = try #require(MIDIData1Value(uintValue: 60))
        let error = MIDI.Error.unexpectedNoteOff(channel: channel, key: key, time: SMFEventTime(0))

        #expect(error.message == "Unexpected note-off on channel 1 for key 60 at time 0 with no matching note-on")
    }

    @Test
    func unpairedNoteOn_message() throws {
        let channel = try #require(MIDIChannel(uintValue: 1))
        let key = try #require(MIDIData1Value(uintValue: 60))
        let error = MIDI.Error.unpairedNoteOn(channel: channel, key: key, time: SMFEventTime(0))

        #expect(error.message == "Unpaired note-on on channel 1 for key 60 at time 0 with no matching note-off")
    }

    @Test
    func unsupportedFileFormat_message() {
        let error = MIDI.Error.unsupportedFileFormat("midi")

        #expect(error.message == "Unsupported file format: \u{2018}midi\u{2019}")
    }

    @Test
    func unsupportedPitchNotation_message() {
        let error = MIDI.Error.unsupportedPitchNotation(.absolute)

        #expect(error.message.hasPrefix("Unsupported pitch notation:"))
    }

    @Test
    func validationFailure_message() {
        let error = MIDI.Error.validationFailure([.invalidTrackCount(trackCount: 0,
                                                                     format: .format1)])

        #expect(error.message == "SMF sequence failed validation: The sequence has 0 track(s), which is not valid for format 1")
    }
}
