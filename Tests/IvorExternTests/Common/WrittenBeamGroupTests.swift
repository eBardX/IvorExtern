// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import Testing
import XestiNumbers

struct WrittenBeamGroupTests {
}

// MARK: -

extension WrittenBeamGroupTests {
    // Each group's notes, by index, and their beams.
    @Test(arguments: [("b e b c e", ["0b 1e", "2b 3c 4e"]),
                      ("bb e< - b e", ["0bb 1e<", "2", "3b 4e"]),
                      ("b c - b e", ["2", "3b 4e"]),
                      ("e e b e", ["2b 3e"]),
                      ("c b b e", ["2b 3e"]),
                      ("- - -", []),
                      ("b", [])])
    func groups_areThoseThatClose(letters: String,
                                  expected: [String]) {
        let notes = letters.split(separator: " ").enumerated().map { index, item in
            (attack: scoreTime(index, 1), beams: beams(String(item)))
        }
        let groups = WrittenBeamGroup.groups(of: notes).map { group in
            zip(group.attacks, group.beams ?? []).map { attack, beams in
                "\(attack.numberValue.numerator)" + beams.map(beamLetter).joined()
            }
            .joined(separator: " ")
        }

        #expect(groups == expected)
    }

    @Test
    func start_isTheFirstAttack() {
        #expect(WrittenBeamGroup(attacks: [scoreTime(1, 4), scoreTime(1, 2)], beams: nil).start == scoreTime(1, 4))
        #expect(WrittenBeamGroup(attacks: [], beams: nil).start == .zero)
    }
}
