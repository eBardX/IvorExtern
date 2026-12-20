// © 2026 John Gary Pusey (see LICENSE.md)

internal import XestiNumbers

private import IvorModel

extension ExportSpeller {

    // MARK: Internal Nested Types

    // What's left to write of one slice: the stretch of it from `start` to
    // `end`, as positions in its bar (see `ExportBeatGrid`).
    internal struct Span {

        // MARK: Internal Instance Properties

        internal let end: Number
        internal let slice: ExportSlice
        internal let start: Number
    }
}

// MARK: -

extension ExportSpeller.Span {

    // MARK: Internal Instance Properties

    // Whether it must stay whole: a two-note tremolo on a note alone, which is
    // written as two halves of the note.
    internal var isIndivisible: Bool {
        slice.isTwoNoteTremolo
    }

    internal var isRest: Bool {
        slice.tones.isEmpty
    }

    internal var length: Number {
        end - start
    }

    // Whether a tremolo starts here, whose strokes are written only on a
    // note's first piece.
    internal var startsTremolo: Bool {
        slice.attackedTones.contains {
            if case .tremolo? = $0.ornamentation?.ornament?.sign { true } else { false }
        }
    }

    // MARK: Internal Instance Methods

    // The part of this span between two positions.
    internal func clipped(from lower: Number,
                          to upper: Number) -> Self {
        Self(end: min(end, upper),
             slice: slice,
             start: max(start, lower))
    }
}

// MARK: - Sendable

extension ExportSpeller.Span: Sendable {
}
