// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorSMF
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct MIDIFormatterTests {
}

// MARK: -

extension MIDIFormatterTests {
    @Test
    func format_invalidSequence_throwsFormatFailure() throws {
        let text = try #require(SMFText(stringValue: "\u{1F3B5}"))     // not encodable as Latin-1
        let track = SMFTrack(events: [.meta(.zero, .text(text)),
                                      .meta(.zero, .endOfTrack)])
        let sequence = SMFSequence(format: .format1,
                                   division: .metrical(SMFTickRate(480)),
                                   tracks: [track])

        let error = #expect(throws: MIDI.Error.self) {
            try MIDI.Formatter().format(sequence)
        }

        #expect(error?.message == "Unable to format SMF sequence")
        #expect(error?.cause != nil)
    }

    @Test
    func format_minimalSequence_nonEmpty() throws {
        let track = SMFTrack(events: [.meta(.zero, .endOfTrack)])
        let sequence = SMFSequence(format: .format1,
                                   division: .metrical(SMFTickRate(480)),
                                   tracks: [track])
        let data = try MIDI.Formatter().format(sequence)

        #expect(!data.isEmpty)
    }

    @Test
    func format_roundTrip_preservesNoteCount() throws {
        var table = NoteTable<ScoreTime, NoteNumber>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: NoteNumber(60))
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: NoteNumber(62))
        table.insert(attack: ScoreTime(2), duration: ScoreDuration(1), pitch: NoteNumber(64))

        let part = Part(name: "RoundTrip", noteTable: table)
        let original = Work(name: "RT",
                            content: .keyboardScore([part],
                                                    TempoMap(),
                                                    MeterTable(),
                                                    KeyTable()),
                            instruments: testInstruments(),
                            defaultInstrumentID: vanillaID)

        let exportedSequence = try MIDI.Exporter().convert(original)
        let data = try MIDI.Formatter().format(exportedSequence)

        let parsedSequence = try MIDI.Parser().parse(data)
        let recovered = try MIDI.Importer().convert(parsedSequence)

        guard case let .keyboardScore(recoveredParts, _, _, _) = recovered.content.cases
        else { Issue.record("Unexpected content type"); return }

        var totalNotes = 0

        recoveredParts.forEach { part in
            for _ in part.mergedNoteTable {
                totalNotes += 1
            }
        }

        #expect(totalNotes == 3)
    }

    @Test
    func format_startsWithMThd() throws {
        let track = SMFTrack(events: [.meta(.zero, .endOfTrack)])
        let sequence = SMFSequence(format: .format1,
                                   division: .metrical(SMFTickRate(480)),
                                   tracks: [track])
        let data = try MIDI.Formatter().format(sequence)

        #expect(data.count >= 4)
        #expect(data[0] == 0x4d)  // 'M'
        #expect(data[1] == 0x54)  // 'T'
        #expect(data[2] == 0x68)  // 'h'
        #expect(data[3] == 0x64)  // 'd'
    }
}
