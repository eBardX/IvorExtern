// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct ExportToneTests {
}

// MARK: -

extension ExportToneTests {
    @Test
    func end_isAttackPlusDuration() {
        var noteTable = NoteTable<ScoreTime, Pitch>()

        noteTable.insert(attack: scoreTime(1, 4), duration: dur(1, 2), pitch: "C4")

        #expect(ExportTone.tones(of: noteTable).first?.end == scoreTime(3, 4))
    }

    @Test
    func tones_emptyTable() {
        #expect(ExportTone.tones(of: NoteTable<ScoreTime, Pitch>()).isEmpty)
    }

    @Test
    func tones_inAttackOrder_withIndices() {
        var noteTable = NoteTable<ScoreTime, Pitch>()

        noteTable.insert(attack: scoreTime(1), duration: dur(1), pitch: "E4")
        noteTable.insert(attack: scoreTime(0), duration: dur(1), pitch: "C4")

        let tones = ExportTone.tones(of: noteTable)

        #expect(tones.map(\.pitch) == ["C4", "E4"])
        #expect(tones.map(\.index) == [0, 1])
        #expect(tones.map(\.attack) == [scoreTime(0), scoreTime(1)])
    }

    @Test
    func tones_keepsExtrasAndOrnamentation() throws {
        var noteTable = NoteTable<ScoreTime, Pitch>()
        let trill = try #require(ScoreNotes.Ornament(sign: .trill, partner: .step(.above, written: nil)))

        try noteTable.insert(attack: scoreTime(0),
                             duration: dur(1),
                             pitch: "C4",
                             extras: channelExtras(3),
                             ornamentation: .init(ornament: trill))

        let tone = try #require(ExportTone.tones(of: noteTable).first)

        #expect(tone.extras == channelExtras(3))
        #expect(tone.ornamentation?.ornament == trill)
    }

    @Test
    func tones_sameAttack_keepTableOrder() {
        var noteTable = NoteTable<ScoreTime, Pitch>()

        noteTable.insert(attack: scoreTime(0), duration: dur(1), pitch: "G4")
        noteTable.insert(attack: scoreTime(0), duration: dur(1), pitch: "C4")

        let tones = ExportTone.tones(of: noteTable)
        let expected = noteTable.map(\.startPitch)

        #expect(tones.map(\.pitch) == expected)
        #expect(tones.map(\.index) == [0, 1])
    }
}
