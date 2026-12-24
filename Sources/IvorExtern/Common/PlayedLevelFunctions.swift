// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

private import XestiNumbers
private import XestiTools

// MARK: Internal Functions

// `part` with an empty mark (see `DynamicMapBuilder`) at each level that only says how hard a note
// there was played, as the levels of a MIDI file do. A score that marked them all would have one
// at nearly every note.
internal func markingPlayedLevels(of part: Part<ScoreTime, Pitch>) -> Part<ScoreTime, Pitch> {
    var velocities: [ScoreTime: [Int]] = [:]

    for note in part.mergedNoteTable {
        if let velocity = intValue(note.extras, .attackVelocity) {
            velocities[note.attack, default: []].append(velocity)
        }
    }

    guard !velocities.isEmpty
    else { return part }

    var result = part

    _markPlayedLevels(in: &result.dynamicMap, velocities)

    for strandID in part.strandIDs {
        result.modifyStrand(strandID) { strand in
            guard var dynamicMap = strand.dynamicMap
            else { return }

            _markPlayedLevels(in: &dynamicMap, velocities)

            strand.dynamicMap = dynamicMap
        }
    }

    return result
}

// MARK: Private Functions

private func _markPlayedLevels(in dynamicMap: inout DynamicMap<ScoreTime>,
                               _ velocities: [ScoreTime: [Int]]) {
    for entry in Array(dynamicMap) where stringValue(entry.extras, .dynamicMark) == nil {
        // Half a step of velocity, since it's rounded to a whole one.
        let isPlayed = (velocities[entry.time] ?? []).contains {
            abs(Double($0) / 127 - entry.dynamic.doubleValue) <= 0.5 / 127 + 1e-9
        }

        if isPlayed {
            let mark = Extra(name: Extra.dynamicMark.name, values: [.string("")])

            dynamicMap.update(entryID: entry.entryID,
                              dynamic: entry.dynamic,
                              extras: Extras(elements: (entry.extras?.elements ?? []) + [mark]))
        }
    }
}
