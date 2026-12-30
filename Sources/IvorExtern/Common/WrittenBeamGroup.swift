// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

//
// The notes and chords a source joins with a beam, or one it writes with flags, as an importer reads
// them (see `addingBeamHints(_:to:in:)`). `attacks` are where each is written, in order, including
// each of several tied together. Longer notes, which have neither, may be among them.
//
internal struct WrittenBeamGroup {

    // MARK: Internal Instance Properties

    internal let attacks: [ScoreTime]

    // The beams of each, none for one with flags, or `nil` if the source says only what's joined.
    internal let beams: [[ExportBeam]]?
}

// MARK: -

extension WrittenBeamGroup {

    // MARK: Internal Type Methods

    // The groups of a voice's `notes`, in order, each with its beams. Beams that don't close are
    // left out. There are none if no note has a beam, since much software leaves them all out, and
    // then their absence says nothing.
    internal static func groups(of notes: [(attack: ScoreTime, beams: [ExportBeam])]) -> [Self] {
        guard notes.contains(where: { !$0.beams.isEmpty })
        else { return [] }

        var groups: [Self] = []
        var open: [(attack: ScoreTime, beams: [ExportBeam])] = []

        for note in notes {
            switch note.beams.first {
            case .begin:
                open = [note]

            case .continue where !open.isEmpty:
                open.append(note)

            case .end where !open.isEmpty:
                open.append(note)
                groups.append(Self(attacks: open.map(\.attack), beams: open.map(\.beams)))
                open = []

            case nil:
                open = []
                groups.append(Self(attacks: [note.attack], beams: [[]]))

            default:
                open = []
            }
        }

        return groups
    }

    // MARK: Internal Instance Properties

    internal var start: ScoreTime {
        attacks.first ?? .zero
    }
}

// MARK: - Sendable

extension WrittenBeamGroup: Sendable {
}
