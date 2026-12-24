// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

private import IvorModel
private import XestiTools

extension Guido.Exporter {

    // MARK: Internal Nested Types

    // The idents of the ties open from one slice to the next. Where every tone of a note or chord
    // continues, one tie holds them all: `\tieBegin:1 c c \tieEnd:1`. Where only some do, each has
    // its own, inside the chord: `{ \tieBegin:1 c, e } { c \tieEnd:1, g }`. guidolib draws a tie
    // only between the two tags.
    internal struct TieWriter {

        // MARK: Private Instance Properties

        private var toneIdents: [Int: GMNTag.Ident] = [:]
        private var wholeIdent: GMNTag.Ident?
    }
}

// MARK: -

extension Guido.Exporter.TieWriter {

    // MARK: Internal Instance Methods

    // Ends the ties open into `slice`, and starts one for what continues past it. An ident that
    // ends here isn't used again until the next slice, as the new tie starts before it ends.
    internal mutating func advance(to slice: ExportSlice) -> Ties {
        var ties = Ties(wholeEnd: wholeIdent)

        wholeIdent = nil

        for tone in slice.tones {
            ties.toneEnds[tone.index] = toneIdents.removeValue(forKey: tone.index)
        }

        var usedValues = Set(toneIdents.values.map(\.uintValue)
            + ties.toneEnds.values.map(\.uintValue)
            + [ties.wholeEnd?.uintValue].compactMap(\.self))

        func nextIdent() -> GMNTag.Ident {
            let value = (1...).first { !usedValues.contains($0) } ?? 1

            usedValues.insert(value)

            return GMNTag.Ident(uintValue: value).require()
        }

        if slice.isWhollyTied {
            wholeIdent = nextIdent()
            ties.wholeBegin = wholeIdent
        } else {
            for tone in slice.tones where slice.continues(tone) {
                toneIdents[tone.index] = nextIdent()
                ties.toneBegins[tone.index] = toneIdents[tone.index]
            }
        }

        if slice.attackedTones.contains(where: { $0.ornamentation?.graceBefore?.isTiedToMainNote ?? false }) {
            ties.grace = nextIdent()
        }

        return ties
    }
}
