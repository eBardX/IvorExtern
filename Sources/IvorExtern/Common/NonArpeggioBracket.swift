// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

//
// A bracket over a chord of one part, saying that its notes are struck together: every note of the
// part that carries its number at its attack (see `Extra.nonArpeggio`), in any strand.
//
internal struct NonArpeggioBracket {

    // MARK: Internal Instance Properties

    internal let attack: ScoreTime
    internal let group: ArpeggioGroup
    internal let highest: Pitch
    internal let lowest: Pitch
}

// MARK: -

extension NonArpeggioBracket {

    // MARK: Internal Type Methods

    //
    // The brackets of `part`, in order of attack, then number. One left with a single pitch
    // brackets nothing, so it's skipped.
    //
    internal static func brackets(of part: Part<ScoreTime, Pitch>) -> [Self] {
        var pitches: [ScoreTime: [ArpeggioGroup: [Pitch]]] = [:]

        for note in part.mergedNoteTable {
            if let group = note.extras?.nonArpeggioGroup {
                pitches[note.attack, default: [:]][group, default: []].append(note.startPitch)
            }
        }

        return pitches.sorted { $0.key < $1.key }.flatMap { attack, groups in
            groups.sorted { $0.key.uintValue < $1.key.uintValue }.compactMap { group, pitches in
                guard let lowest = pitches.min(),
                      let highest = pitches.max(),
                      lowest < highest
                else { return nil }

                return Self(attack: attack,
                            group: group,
                            highest: highest,
                            lowest: lowest)
            }
        }
    }
}

// MARK: - Equatable

extension NonArpeggioBracket: Equatable {
}

// MARK: - Sendable

extension NonArpeggioBracket: Sendable {
}
