// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import XestiTools

// MARK: Internal Functions

//
// The extras to write on a chord in a format whose marks go on the whole chord, ABC or Guido, from
// those of each of its tones: all of them, a simplification for tones with different articulations.
// A harmonic is the exception, since it changes how a note sounds: it's written, once, only if every
// tone has it, and otherwise dropped and reported.
//
internal func chordWideElements(_ extrasList: [Extras?],
                                report: (ExternWarning.Kind) -> Void) -> [Extra] {
    let elements = extrasList.flatMap { $0?.elements ?? [] }
    let harmonicCount = extrasList.count { $0?.isHarmonic == true }

    guard extrasList.count > 1,
          harmonicCount > 0
    else { return elements }

    let others = elements.filter { $0.name != Extra.harmonic.name }

    guard harmonicCount == extrasList.count
    else {
        report(.droppedHarmonic)

        return others
    }

    return others + [.harmonic]
}
