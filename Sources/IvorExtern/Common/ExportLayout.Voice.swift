// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

extension ExportLayout {

    // MARK: Internal Nested Types

    // One voice of an exported part: its number in the part, its staff, the strand it comes
    // from, and the notes of that strand it holds.
    internal struct Voice {

        // MARK: Internal Instance Properties

        // Whether this is its strand's first voice, which writes the strand's own dynamics.
        internal let isFirstOfStrand: Bool
        internal let noteTable: NoteTable<BeatTime, Pitch>
        internal let number: Int
        internal let staff: Int
        internal let strandIndex: Int
    }
}

// MARK: - Sendable

extension ExportLayout.Voice: Sendable {
}
