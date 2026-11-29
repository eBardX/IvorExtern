// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

//
// What makes tones one rolled chord: their attack and their arpeggio group, anywhere in the work
// (resolution 13 of the grace-notes plan).
//
internal struct RollKey {

    // MARK: Internal Instance Properties

    internal let attack: BeatTime
    internal let group: ArpeggioGroup
}

// MARK: -

extension RollKey {

    // MARK: Internal Type Methods

    //
    // The rolls whose tones are in more than one of `parts` (one part's voices), each with the
    // first voice it's in: the notation formats roll a chord within one voice only, so each
    // voice writes its own.
    //
    internal static func sharedRolls(_ parts: [Part<BeatTime, Pitch>]) -> [Self: Int] {
        var partsByRoll: [Self: Set<Int>] = [:]

        for (index, part) in parts.enumerated() {
            for note in part.mergedNoteTable {
                if let arpeggio = note.ornamentation?.arpeggio {
                    partsByRoll[Self(attack: note.attack, group: arpeggio.group), default: []].insert(index)
                }
            }
        }

        return partsByRoll.filter { $0.value.count > 1 }.compactMapValues { $0.min() }
    }

    //
    // For the formats that write each voice on its own (ABC, Guido): the rolls written split
    // across voices, each with the index (among every voice of `voiceGroups`, flattened) of the
    // first voice it's in. Each group is one part's voices: a roll never spans parts, so a group
    // number that recurs in another part is another roll.
    //
    internal static func sharedRolls(inGroups voiceGroups: [[Part<BeatTime, Pitch>]]) -> [Self: Int] {
        var sharedRolls: [Self: Int] = [:]
        var base = 0

        for group in voiceGroups {
            for (key, index) in Self.sharedRolls(group) where sharedRolls[key] == nil {
                sharedRolls[key] = base + index
            }

            base += group.count
        }

        return sharedRolls
    }
}

// MARK: - Hashable

extension RollKey: Hashable {
}

// MARK: - Sendable

extension RollKey: Sendable {
}
