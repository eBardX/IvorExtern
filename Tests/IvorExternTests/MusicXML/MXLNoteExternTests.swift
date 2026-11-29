// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import Testing

struct MXLNoteExternTests {
}

// MARK: -

extension MXLNoteExternTests {
    @Test
    func placed_allNil_keepsTheNote() throws {
        let note = try #require(notes(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).first)

        #expect(note.placed(voice: nil, staff: nil, instrument: nil) == note)
    }

    @Test
    func placed_setsVoiceStaffAndInstrument() throws {
        let note = try #require(notes(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).first)
        let placed = note.placed(voice: MXLVoice(voice: "7"),
                                 staff: MXLStaff(uintValue: 2),
                                 instrument: MXLInstrument(id: "P1-I2"))

        #expect(placed.voice?.voice == "7")
        #expect(placed.staff?.uintValue == 2)
        #expect(placed.instrument.map(\.id) == ["P1-I2"])
        #expect(placed.content == note.content)
    }

    @Test
    func placed_someNil_keepsThoseAsTheNoteHasThem() throws {
        let note = try #require(notes(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).first)
        let placed = note.placed(voice: nil,
                                 staff: MXLStaff(uintValue: 2),
                                 instrument: nil)

        #expect(placed.voice == note.voice)
        #expect(placed.instrument == note.instrument)
        #expect(placed.staff?.uintValue == 2)
    }
}
