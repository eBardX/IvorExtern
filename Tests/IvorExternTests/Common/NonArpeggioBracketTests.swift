// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct NonArpeggioBracketTests {
}

// MARK: -

extension NonArpeggioBracketTests {
    @Test
    func brackets_areOnePerNumberAtEachAttack() {
        var noteTable = ScoreNotes()

        for (attack, pitch, group) in [(scoreTime(1, 4), Pitch.c4, 1 as ArpeggioGroup),
                                       (scoreTime(1, 4), .g4, 1),
                                       (.zero, .c4, 3),
                                       (.zero, .e4, 3),
                                       (.zero, .g4, 3),
                                       (.zero, .c5, 2),
                                       (.zero, .e5, 2),
                                       (scoreTime(1, 2), .c4, 4)] {
            noteTable.insert(attack: attack,
                             duration: dur(1, 4),
                             pitch: pitch,
                             extras: Extras().settingNonArpeggioGroup(group))
        }

        noteTable.insert(attack: .zero, duration: dur(1, 4), pitch: .c3)

        let brackets = NonArpeggioBracket.brackets(of: Part(name: "P", noteTable: noteTable))

        #expect(brackets == [NonArpeggioBracket(attack: .zero, group: 2, highest: .e5, lowest: .c5),
                             NonArpeggioBracket(attack: .zero, group: 3, highest: .g4, lowest: .c4),
                             NonArpeggioBracket(attack: scoreTime(1, 4),
                                                group: 1,
                                                highest: .g4,
                                                lowest: .c4)])
    }
}
