// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

private import XestiNumbers

// MARK: Internal Functions

// How many flags or beams a written note of `duration` has: none for a quarter
// or longer, one for an eighth, two for a sixteenth, and so on. A dotted value
// counts as its undotted base, one in a tuplet as it's written (a triplet
// eighth has one), and one that takes several tied values as the first. A measured tremolo's strokes are its marks plus
// these.
internal func convertToFlagCount(_ duration: ScoreDuration) -> UInt {
    if let noteValue = NoteValue.decompose(duration)?.first {
        return convertToFlagCount(noteValue)
    }

    var length = duration.numberValue
    var flags: UInt = 0

    while length < Number(numerator: 1, denominator: 4), flags < 8 {
        length *= 2
        flags += 1
    }

    return flags
}

// The flags or beams of a note written as `noteValue`.
internal func convertToFlagCount(_ noteValue: NoteValue) -> UInt {
    UInt(max(0, -noteValue.exponent - 2))
}
