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

        // Which of its rests are hidden.
        internal let restGaps: ExportRestGaps
        internal let staff: Int
        internal let strandIndex: Int
    }
}

// MARK: -

extension ExportLayout.Voice {

    // MARK: Internal Instance Methods

    // The marks of `part` this voice writes: all but those in its hidden rests, which would put a
    // fermata where there's no rest to see.
    internal func markTable(of part: Part<BeatTime, Pitch>) -> MarkTable<BeatTime> {
        var markTable = part.markTable

        for entry in part.markTable where restGaps.hidesRest(at: entry.time) {
            markTable.remove(entryID: entry.entryID)
        }

        return markTable
    }
}

// MARK: - Sendable

extension ExportLayout.Voice: Sendable {
}
