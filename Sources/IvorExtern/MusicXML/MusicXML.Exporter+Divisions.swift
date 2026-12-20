// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

private import XestiNumbers

// The divisions per quarter note that every duration of an exported score is
// written in.
extension MusicXML.Exporter {

    // MARK: Internal Type Methods

    // Computes the finest resolution (divisions per quarter note) needed to
    // land every attack, duration, tempo-change time, and barline in the
    // work, and every cut between the pieces they're written as, exactly on an integer division, as the least common multiple of
    // their rational denominators — capped at `maxDivisions`, past which
    // `convertToMusicXMLDivisions(_:_:)` rounds instead.
    internal static func makeDivisions(parts: [Part<BeatTime, Pitch>],
                                       pieces: [ExportPiece],
                                       tempoMap: TempoMap,
                                       bars: [ExportBar]) -> Int {
        var result = Number(1)

        // Each value is in whole notes, so four times it is in quarter
        // notes.
        func fold(_ value: Number) {
            guard value.isRational
            else { return }

            result = lcm(result, (value * 4).denominator)
        }

        for part in parts {
            for note in part.mergedNoteTable {
                fold(note.attack.numberValue)
                fold(note.duration.numberValue)

                // A two-note tremolo is written as two halves.
                if case .pitches? = note.ornamentation?.ornament?.partner {
                    fold(note.duration.numberValue / 2)
                }
            }

            for entry in part.harpPedals {
                fold(entry.time.numberValue)
            }

            for entry in part.harpMuffles {
                fold(entry.time.numberValue)
            }
        }

        for piece in pieces {
            fold(piece.slice.start.numberValue)
        }

        for entry in tempoMap {
            fold(entry.beatTime.numberValue)
        }

        for bar in bars {
            fold(bar.start.numberValue)
            fold(bar.length.numberValue)
        }

        return max(1, min(result.intValue, maxDivisions))
    }

    // MARK: Private Type Properties

    // `MXLPositiveDivisions` is a positive integer, so every onset and
    // duration in the work has to land on one exactly. This is the ceiling on
    // how fine that grid is allowed to get, matched to what
    // `MXLValidator`/most real-world readers expect (720 divisions per
    // quarter note is already finer than any conventional written rhythm
    // needs); past it, durations round to the nearest division instead of
    // enlarging the grid further.
    private static let maxDivisions = 30_240
}
