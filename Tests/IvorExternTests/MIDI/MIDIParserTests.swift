// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorSMF
import Testing
import XestiTools

struct MIDIParserTests {
}

// MARK: -

extension MIDIParserTests {
    @Test
    func parse_invalidData_throws() {
        let data = Data([0x00, 0x01, 0x02, 0x03])

        #expect(throws: (any Error).self) {
            try MIDI.Parser().parse(data)
        }
    }

    // Each file declares `trackCount` tracks and has one, with `trailing` after its end-of-track event.
    @Test(arguments: [(1, [], []),
                      (2, [], [.repairedContent]),
                      (1, [0x00, 0x90, 0x3c], [.lostContent])] as [(UInt8, [UInt8], [ExternWarning.Kind])])
    func parse_reportsWhatItLostOrRepaired(trackCount: UInt8,
                                           trailing: [UInt8],
                                           expected: [ExternWarning.Kind]) throws {
        let header: [UInt8] = [0x4d, 0x54, 0x68, 0x64, 0x00, 0x00, 0x00, 0x06, 0x00, 0x01, 0x00, trackCount, 0x01, 0xe0]
        let events: [UInt8] = [0x00, 0xff, 0x2f, 0x00] + trailing
        let track: [UInt8] = [0x4d, 0x54, 0x72, 0x6b, 0x00, 0x00, 0x00, UInt8(events.count)] + events
        let warnings = WarningCollector()

        _ = try MIDI.Parser().parse(Data(header + track), warnings: warnings)

        #expect(warnings.warnings.map(\.kind) == expected)
    }

    // The MIDI file specification says to ignore a chunk of an unknown type.
    @Test
    func parse_unknownChunk_isIgnoredWithoutAWarning() throws {
        let header: [UInt8] = [0x4d, 0x54, 0x68, 0x64, 0x00, 0x00, 0x00, 0x06, 0x00, 0x01, 0x00, 0x01, 0x01, 0xe0]
        let chunk: [UInt8] = [0x58, 0x54, 0x52, 0x41, 0x00, 0x00, 0x00, 0x00]
        let track: [UInt8] = [0x4d, 0x54, 0x72, 0x6b, 0x00, 0x00, 0x00, 0x04, 0x00, 0xff, 0x2f, 0x00]
        let warnings = WarningCollector()

        let sequence = try MIDI.Parser().parse(Data(header + chunk + track), warnings: warnings)

        #expect(sequence.tracks.count == 1)
        #expect(warnings.warnings.isEmpty)
    }

    @Test
    func parse_validData_returnsSequence() throws {
        let track = SMFTrack(events: [.meta(.zero, .endOfTrack)])
        let original = SMFSequence(format: .format1,
                                   division: .metrical(SMFTickRate(480)),
                                   tracks: [track])
        let data = try MIDI.Formatter().format(original)

        let parsed = try MIDI.Parser().parse(data)

        #expect(parsed.tracks.count == 1)
    }
}
