// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import Testing

struct MusicXMLExporterPlacementTests {
}

// MARK: -

extension MusicXMLExporterPlacementTests {
    @Test
    func place_direction_noDirectionStaff_isUnchanged() throws {
        let item = try #require(items(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).first { if case .direction = $0 { true } else { false } })
        let placement = MusicXML.Exporter.Placement(directionStaff: nil,
                                                    instrument: nil,
                                                    staff: MXLStaff(uintValue: 2),
                                                    voice: MXLVoice(voice: "2"))

        #expect(placement.place(item) == item)
    }

    @Test
    func place_direction_onAStaff_keepsIt() {
        let item = MXLMusicItem.direction(MXLDirection(kind: [MXLDirection.Kind(content: .words(MXLFormattedTextID(value: "C♯")))],
                                                       staff: MXLStaff(uintValue: 2)))
        let placement = MusicXML.Exporter.Placement(directionStaff: MXLStaff(uintValue: 1),
                                                    instrument: nil,
                                                    staff: nil,
                                                    voice: nil)

        #expect(placement.place(item) == item)
    }

    @Test
    func place_direction_placesItOnTheDirectionStaff() {
        let item = MXLMusicItem.direction(MXLDirection(kind: [MXLDirection.Kind(content: .words(MXLFormattedTextID(value: "dolce")))]))
        let placement = MusicXML.Exporter.Placement(directionStaff: MXLStaff(uintValue: 2),
                                                    instrument: nil,
                                                    staff: nil,
                                                    voice: nil)

        guard case let .direction(direction) = placement.place(item)
        else { Issue.record("Expected a direction"); return }

        #expect(direction.staff?.uintValue == 2)
    }

    @Test
    func place_forward_setsVoiceAndStaff() throws {
        let item = try MXLMusicItem.forward(MXLForward(duration: #require(MXLPositiveDivisions(intValue: 3))))
        let placement = MusicXML.Exporter.Placement(directionStaff: nil,
                                                    instrument: MXLInstrument(id: "P1-I2"),
                                                    staff: MXLStaff(uintValue: 2),
                                                    voice: MXLVoice(voice: "3"))

        guard case let .forward(forward) = placement.place(item)
        else { Issue.record("Expected a forward"); return }

        #expect(forward.duration.intValue == 3)
        #expect(forward.voice?.voice == "3")
        #expect(forward.staff?.uintValue == 2)
    }

    @Test
    func place_note_allNil_isUnchanged() throws {
        let item = try #require(items(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).first { if case .note = $0 { true } else { false } })
        let placement = MusicXML.Exporter.Placement(directionStaff: MXLStaff(uintValue: 2),
                                                    instrument: nil,
                                                    staff: nil,
                                                    voice: nil)

        #expect(placement.place(item) == item)
    }

    @Test
    func place_note_setsVoiceStaffAndInstrument() throws {
        let item = try #require(items(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).first { if case .note = $0 { true } else { false } })
        let placement = MusicXML.Exporter.Placement(directionStaff: nil,
                                                    instrument: MXLInstrument(id: "P1-I2"),
                                                    staff: MXLStaff(uintValue: 2),
                                                    voice: MXLVoice(voice: "3"))

        guard case let .note(note) = placement.place(item)
        else { Issue.record("Expected a note"); return }

        #expect(note.voice?.voice == "3")
        #expect(note.staff?.uintValue == 2)
        #expect(note.instrument.map(\.id) == ["P1-I2"])
    }

    @Test
    func place_otherItem_isUnchanged() throws {
        let item = try #require(items(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).first { if case .backup = $0 { true } else { false } })
        let placement = MusicXML.Exporter.Placement(directionStaff: MXLStaff(uintValue: 2),
                                                    instrument: MXLInstrument(id: "P1-I2"),
                                                    staff: MXLStaff(uintValue: 2),
                                                    voice: MXLVoice(voice: "3"))

        #expect(placement.place(item) == item)
    }
}
