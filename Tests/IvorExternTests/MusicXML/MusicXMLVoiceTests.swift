// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct MusicXMLVoiceTests {
}

// MARK: -

extension MusicXMLVoiceTests {
    @Test
    func init_nilID_forImplicitVoice() {
        let voice = MusicXML.Voice(id: nil,
                                   noteTable: NoteTable<ScoreTime, Pitch>())

        #expect(voice.id == nil)
    }

    @Test
    func init_storesBeamGroups() {
        let noteTable = NoteTable<ScoreTime, Pitch>()
        let group = WrittenBeamGroup(attacks: [.zero, scoreTime(1, 8)], beams: [[.begin], [.end]])

        #expect(MusicXML.Voice(id: "1", noteTable: noteTable).beamGroups.isEmpty)
        #expect(MusicXML.Voice(id: "1", beamGroups: [group], noteTable: noteTable).beamGroups.map(\.attacks) == [group.attacks])
    }

    @Test
    func init_storesIDAndNoteTable() {
        var noteTable = NoteTable<ScoreTime, Pitch>()

        noteTable.insert(attack: .zero,
                         duration: ScoreDuration(1),
                         pitch: "C4")

        let voice = MusicXML.Voice(id: "1",
                                   noteTable: noteTable)

        #expect(voice.id == "1")
        #expect(!voice.noteTable.isEmpty)
    }
}
