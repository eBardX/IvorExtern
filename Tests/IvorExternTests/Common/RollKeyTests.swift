// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct RollKeyTests {
}

// MARK: -

extension RollKeyTests {
    @Test
    func sharedRolls_givesEachRollInSeveralPartsItsFirstPart() throws {
        var upper = ScoreNotes()
        var lower = ScoreNotes()
        let shared = ScoreNotes.Ornamentation(arpeggio: ScoreNotes.Arpeggio(group: 1))
        let own = ScoreNotes.Ornamentation(arpeggio: ScoreNotes.Arpeggio(group: 2))

        try upper.insert(attack: 0, duration: dur(1, 4), pitch: .c5, ornamentation: shared)
        try lower.insert(attack: 0, duration: dur(1, 4), pitch: .c4, ornamentation: shared)
        try lower.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .e4, ornamentation: own)
        try lower.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .g4, ornamentation: own)

        let parts = [Part(name: "Upper", noteTable: upper), Part(name: "Lower", noteTable: lower)]

        #expect(RollKey.sharedRolls(parts) == [RollKey(attack: 0, group: 1): 0])
    }

    @Test
    func sharedRolls_sameGroupAtAnotherAttack_isAnotherRoll() throws {
        var upper = ScoreNotes()
        var lower = ScoreNotes()
        let roll = ScoreNotes.Ornamentation(arpeggio: ScoreNotes.Arpeggio(group: 1))

        try upper.insert(attack: 0, duration: dur(1, 4), pitch: .c5, ornamentation: roll)
        try lower.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .c4, ornamentation: roll)

        #expect(RollKey.sharedRolls([Part(name: "Upper", noteTable: upper), Part(name: "Lower", noteTable: lower)]).isEmpty)
    }
}
