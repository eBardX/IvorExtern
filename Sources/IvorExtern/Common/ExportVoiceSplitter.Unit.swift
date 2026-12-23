// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiNumbers
internal import XestiTools

extension ExportVoiceSplitter {

    // MARK: Internal Nested Types

    // Notes that are always written in one voice: one note, a chord, or a rolled chord. The notes
    // of a chord can end at slightly different times, and a rolled chord's at any.
    internal struct Unit {

        // MARK: Internal Instance Properties

        internal let attack: ScoreTime
        internal let end: ScoreTime

        // The slurs that end and start here, each by its number, or an empty string if it has none.
        internal let endingSlurs: Set<String>

        // Its average place on the staff, in steps.
        internal let height: Double
        internal let noteIDs: [NoteID]
        internal let startingSlurs: Set<String>

        // MARK: Private Type Aliases

        private typealias Note = NoteTable<ScoreTime, Pitch>.Note

        // MARK: Private Nested Types

        private struct RollKey: Hashable {

            // MARK: Fileprivate Instance Properties

            fileprivate let attack: ScoreTime
            fileprivate let roll: ArpeggioGroup
        }
    }
}

// MARK: -

extension ExportVoiceSplitter.Unit {

    // MARK: Internal Type Methods

    // The units of `noteTable`, in order of attack, then highest first.
    internal static func units(of noteTable: NoteTable<ScoreTime, Pitch>) -> [Self] {
        var rolls: [RollKey: [Note]] = [:]
        var struck: [ScoreTime: [Note]] = [:]

        for note in noteTable {
            if let roll = note.ornamentation?.arpeggio?.group {
                rolls[RollKey(attack: note.attack, roll: roll), default: []].append(note)
            } else {
                struck[note.attack, default: []].append(note)
            }
        }

        let groups = Array(rolls.values) + struck.values.flatMap(_chords)

        return groups.map(Self.init).sorted {
            ($0.attack, -$0.height, $0.end) < ($1.attack, -$1.height, $1.end)
        }
    }

    // MARK: Internal Instance Properties

    internal var length: Number {
        end.numberValue - attack.numberValue
    }

    // MARK: Private Type Methods

    //
    // Notes struck together, as chords. A chord takes, besides its shortest note, each note
    // released less than a quarter of that note's length after it, as a hand lets go of a chord
    // unevenly; the allowance is the one `ExportVoiceSplitter` gives legato playing. A note held
    // longer than that starts a chord of its own. Notes of equal length always join, even zero
    // length ones.
    //
    private static func _chords(_ notes: [Note]) -> [[Note]] {
        var chords: [[Note]] = []

        for note in notes.sorted(by: { $0.duration < $1.duration }) {
            let length = note.duration.numberValue

            if let shortest = chords.last?.first?.duration.numberValue,
               length == shortest || (length - shortest) * 4 < shortest {
                chords[chords.count - 1].append(note)
            } else {
                chords.append([note])
            }
        }

        return chords
    }

    private static func _height(_ pitch: Pitch) -> Double {
        let step = switch pitch.letter {
        case .a:
            5

        case .b:
            6

        case .c:
            0

        case .d:
            1

        case .e:
            2

        case .f:
            3

        case .g:
            4
        }

        return Double(pitch.octave.intValue * 7 + step)
    }

    private static func _slurs(_ notes: [Note],
                               _ name: Extra.Name) -> Set<String> {
        let elements = notes.flatMap { $0.extras?.elements ?? [] }.filter { $0.name == name }

        return Set(elements.map { element in
            if case let .string(number)? = element.values.first { number } else { "" }
        })
    }

    // MARK: Private Initializers

    private init(_ notes: [Note]) {
        self.attack = notes[0].attack
        self.end = notes.map { $0.attack + $0.duration }.max() ?? notes[0].attack
        self.endingSlurs = Self._slurs(notes, Extra.slurEnd.name)
        self.height = notes.reduce(0) { $0 + Self._height($1.startPitch) } / Double(notes.count)
        self.noteIDs = notes.map(\.noteID)
        self.startingSlurs = Self._slurs(notes, Extra.slurStart.name)
    }
}

// MARK: - Sendable

extension ExportVoiceSplitter.Unit: Sendable {
}
