// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorTiming

private import IvorModel
private import XestiNumbers
private import XestiTools

// The lengths and tuplet markers a voice is written with, every length in units of the `L:1/4`
// this exporter always writes. An ABC length's denominator is a power of 2 of at most 512, and a
// tuplet's number is at most 9.
extension ABC.Exporter {

    // MARK: Internal Type Methods

    // The times of the pieces that need a space before them, since ABC joins short notes with
    // nothing between them, even across a rest. A longer note ends a beam by itself, and so does
    // a bar line, so neither needs one.
    internal static func beamBreakTimes(_ pieces: [ExportPiece],
                                        barTimes: Set<ScoreTime>) -> Set<ScoreTime> {
        func endsBeams(_ piece: ExportPiece) -> Bool {
            piece.isBarRest
                || (!piece.slice.isTwoNoteTremolo && piece.noteValue.map { convertToFlagCount($0) == 0 } ?? false)
        }

        var isInBeam = false

        return Set(zip(pieces, pieces.dropFirst()).compactMap { previous, piece in
            //
            // A rest inside a beam has none of its own, and leaves it open.
            //
            if let beam = previous.beams.first {
                isInBeam = beam == .begin || beam == .continue
            } else if !previous.slice.tones.isEmpty {
                isInBeam = false
            }

            guard !isInBeam,
                  !barTimes.contains(piece.slice.start),
                  !endsBeams(previous),
                  !endsBeams(piece)
            else { return nil }

            return piece.slice.start
        })
    }

    //
    // `pieces` with the length each is written at.
    //
    // A group written as one tuplet has one marker, `(m:n:r`, on its first piece, where r counts
    // its notes, chords and rests. A directive needs a line of its own, and abcm2ps rejects a
    // tuplet with a line break in it, so a group with one of `directiveTimes` inside it has a
    // marker on each piece, as a piece in no group does.
    //
    // A length ABC can't write is rounded and reported, and so is one finer than a 128th note that's
    // almost a note value, since a program that counts in ticks often writes a triplet slightly
    // short. What follows is then written slightly early or late, until a piece can make up the
    // difference and still have a simple length, as the last of a bar usually can. Each rounding
    // makes up for the one before, so the error doesn't add up.
    //
    internal static func writtenPieces(_ pieces: [ExportPiece],
                                       directiveTimes: [ScoreTime],
                                       report: (ExternWarning.Kind) -> Void) -> [WrittenPiece] {
        var writtenPieces: [WrittenPiece] = []
        var position = pieces.first?.slice.start.numberValue ?? 0
        var index = 0

        while index < pieces.count {
            let slice = pieces[index].slice

            if let group = _writtenGroup(pieces[index...], directiveTimes: directiveTimes) {
                writtenPieces += group
                index += group.count
                position += pieces[index - 1].slice.end.numberValue - slice.start.numberValue
            } else {
                let (writtenPiece, end) = _writtenPiece(slice, from: position, report: report)

                writtenPieces.append(writtenPiece)
                index += 1
                position = end
            }
        }

        return writtenPieces
    }

    // MARK: Private Type Properties

    private static let coarsestRounding = 128
    private static let finestRounding   = 2_048

    // How long each note value ABC can write sounds, with one dot at most.
    private static let noteValueDurations = ([nil, 3, 5, 7, 9] as [Int?]).flatMap { tuplet in
        NoteValue.exponents.flatMap { exponent in
            (0...1).compactMap { NoteValue(exponent: exponent, dots: $0, tuplet: tuplet)?.duration }
        }
    }

    // The finest denominator of a simple length, in `L:1/4` units: a 128th note's.
    private static let simplestDenominator: UInt = 32

    // MARK: Private Type Methods

    // `slice` with each of its notes sounding for `duration`, or `nil` if ABC can't write that.
    private static func _exactPiece(_ slice: ExportSlice,
                                    _ duration: Number) -> WrittenPiece? {
        guard let number = ExportSpeller.oddPart(duration),
              let length = _length(duration, number: number)
        else { return nil }

        let tuplet = number == 1 ? nil : _tuplet(number: number, affectedCount: slice.isTwoNoteTremolo ? 2 : 1)

        guard number == 1 || tuplet != nil
        else { return nil }

        return WrittenPiece(duration: ScoreDuration(duration),
                            length: length,
                            slice: slice,
                            tuplet: tuplet)
    }

    // The written length of a note that sounds for `duration` in a tuplet of `number`, or in none
    // if it's 1; `nil` if ABC can't write it.
    private static func _length(_ duration: Number,
                                number: Int) -> ABCLength? {
        let length = duration * 4 * Number(numerator: number,
                                           denominator: number == 1 ? 1 : NoteValue.tupletDenominator(number))

        guard length > 0,
              ExportSpeller.oddPart(length) == 1
        else { return nil }

        return ABCLength(numerator: length.numerator.uintValue,
                         denominator: length.denominator.uintValue)
    }

    // The note value within 0.5% of `duration`, if there is one, as how long it sounds.
    private static func _nearbyNoteValue(_ duration: Number) -> Number? {
        noteValueDurations.first { abs($0 - duration) * 200 <= duration }
    }

    // `duration` rounded to the nearest 128th note, or a finer power of 2 for a shorter length. It's
    // zero only if that's nearer than the shortest.
    private static func _rounded(_ duration: Number) -> Number {
        var denominator = coarsestRounding

        while true {
            let numerator = round(duration * Number(denominator)).exact

            if numerator > 0 || denominator == finestRounding {
                return max(0, numerator) / Number(denominator)
            }

            denominator *= 2
        }
    }

    private static func _tuplet(number: Int,
                                affectedCount: Int) -> ABCTuplet? {
        ABCTuplet(noteCount: UInt(number),
                  beatCount: UInt(NoteValue.tupletDenominator(number)),
                  affectedCount: UInt(affectedCount))
    }

    // The tuplet that starts with the first of `pieces`, or `nil` if none does, or if one marker
    // can't write it.
    private static func _writtenGroup(_ pieces: ArraySlice<ExportPiece>,
                                      directiveTimes: [ScoreTime]) -> [WrittenPiece]? {
        guard let first = pieces.first,
              let place = first.tuplet,
              place.isFirst
        else { return nil }

        let group = pieces.prefix(place.count)

        guard let last = group.last,
              !directiveTimes.contains(where: { $0 > first.slice.start && $0 <= last.slice.start }),
              let tuplet = _tuplet(number: place.number,
                                   affectedCount: group.reduce(0) { $0 + ($1.slice.isTwoNoteTremolo ? 2 : 1) })
        else { return nil }

        var writtenPieces: [WrittenPiece] = []

        for piece in group {
            let slice = piece.slice
            let duration = (slice.end.numberValue - slice.start.numberValue) / (slice.isTwoNoteTremolo ? 2 : 1)

            guard let length = _length(duration, number: place.number)
            else { return nil }

            writtenPieces.append(WrittenPiece(duration: ScoreDuration(duration),
                                              length: length,
                                              slice: slice,
                                              tuplet: writtenPieces.isEmpty ? tuplet : nil))
        }

        return writtenPieces
    }

    // One piece with a marker of its own, if it needs one, and where it ends when it's written
    // from `position`.
    private static func _writtenPiece(_ slice: ExportSlice,
                                      from position: Number,
                                      report: (ExternWarning.Kind) -> Void) -> (WrittenPiece, end: Number) {
        let noteCount = Number(slice.isTwoNoteTremolo ? 2 : 1)
        let duration = (slice.end.numberValue - position) / noteCount
        let ownDuration = (slice.end.numberValue - slice.start.numberValue) / noteCount
        let exactPiece = _exactPiece(slice, duration)
        let ownPiece = _exactPiece(slice, ownDuration)

        func isSimple(_ writtenPiece: WrittenPiece?) -> Bool {
            writtenPiece?.length.map { $0.denominator <= simplestDenominator } ?? false
        }

        if let exactPiece, isSimple(exactPiece), duration == ownDuration || noteValueDurations.contains(duration) {
            return (exactPiece, slice.end.numberValue)
        }

        if let ownPiece, isSimple(ownPiece) {
            return (ownPiece, position + ownDuration * noteCount)
        }

        let nearby = _nearbyNoteValue(duration)

        if nearby == nil, let exactPiece, isSimple(exactPiece) || duration == ownDuration {
            return (exactPiece, slice.end.numberValue)
        }

        let shortest = slice.tones.isEmpty ? 0 : Number(numerator: 1, denominator: finestRounding)
        let rounded = nearby ?? max(shortest, _rounded(duration))

        if rounded != duration {
            report(.roundedNoteLength)
        }

        let writtenPiece = _exactPiece(slice, rounded) ?? WrittenPiece(duration: ScoreDuration(rounded),
                                                                       length: nil,
                                                                       slice: slice,
                                                                       tuplet: nil)

        return (writtenPiece, position + rounded * noteCount)
    }
}
