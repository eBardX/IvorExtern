// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiNumbers
internal import XestiTools

extension ExportVoiceSplitter {

    // MARK: Internal Nested Types

    // Notes that are always written in one voice: one note, a chord, or a rolled chord, whose
    // notes can end at different times.
    internal struct Unit {

        // MARK: Internal Instance Properties

        internal let attack: BeatTime
        internal let end: BeatTime

        // The slurs that end and start here, each by its number, or an empty string if it has none.
        internal let endingSlurs: Set<String>

        // Its average place on the staff, in steps.
        internal let height: Double
        internal let noteIDs: [NoteID]
        internal let startingSlurs: Set<String>
    }
}

// MARK: -

extension ExportVoiceSplitter.Unit {

    // MARK: Internal Type Methods

    // The units of `noteTable`, in order of attack, then highest first.
    internal static func units(of noteTable: NoteTable<BeatTime, Pitch>) -> [Self] {
        var groups: [Key: [NoteTable<BeatTime, Pitch>.Note]] = [:]

        for note in noteTable {
            let roll = note.ornamentation?.arpeggio?.group

            groups[Key(attack: note.attack, duration: roll == nil ? note.duration : nil, roll: roll), default: []].append(note)
        }

        return groups.values.map(Self.init).sorted {
            ($0.attack, -$0.height, $0.end) < ($1.attack, -$1.height, $1.end)
        }
    }

    // MARK: Internal Instance Properties

    internal var length: Number {
        end.numberValue - attack.numberValue
    }

    // MARK: Private Nested Types

    private struct Key: Hashable {

        // MARK: Fileprivate Instance Properties

        fileprivate let attack: BeatTime
        fileprivate let duration: BeatDuration?
        fileprivate let roll: ArpeggioGroup?
    }

    // MARK: Private Type Methods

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

    private static func _slurs(_ notes: [NoteTable<BeatTime, Pitch>.Note],
                               _ name: Extra.Name) -> Set<String> {
        let elements = notes.flatMap { $0.extras?.elements ?? [] }.filter { $0.name == name }

        return Set(elements.map { element in
            if case let .string(number)? = element.values.first { number } else { "" }
        })
    }

    // MARK: Private Initializers

    private init(_ notes: [NoteTable<BeatTime, Pitch>.Note]) {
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
