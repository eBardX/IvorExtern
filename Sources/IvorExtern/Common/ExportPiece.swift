// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

// One written note, chord or rest: a slice, or a part of one, that a single
// note value writes (see `ExportSpeller`). The parts of a slice are slices
// themselves, so its tones are tied from each into the next.
internal struct ExportPiece {

    // MARK: Internal Instance Properties

    // Whether this is a rest filling its whole bar, which a format may have a
    // sign of its own for. It has no note value.
    internal let isBarRest: Bool

    // The note value that writes it, or `nil` for a bar's rest, or if none
    // does.
    internal let noteValue: NoteValue?
    internal let slice: ExportSlice

    // Its place in a group of notes written as one tuplet, or `nil` if it's in
    // none. A note value can have a tuplet number with no group around it.
    internal let tuplet: Tuplet?

    // What each of its beams does, the first (the eighths') first (see
    // `ExportBeamer`); none if it isn't joined to another note.
    internal var beams: [ExportBeam] = []

    // Whether its beams, or its having none, come from its notes' `exportBeam`.
    internal var isBeamHinted = false
}

// MARK: - Sendable

extension ExportPiece: Sendable {
}
