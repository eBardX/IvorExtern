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

// MARK: -

extension ExportLayout.Voice {

    // MARK: Internal Instance Properties

    // Whether its rests are hidden. A strand's first voice shows where the strand rests; its later
    // voices only come in where its lines overlap, so their rests say nothing.
    internal var hidesRests: Bool {
        !isFirstOfStrand
    }

    // MARK: Internal Instance Methods

    // The marks of `part` this voice writes: all but those in its hidden rests, which would put a
    // fermata where there's no rest to see.
    internal func markTable(of part: Part<BeatTime, Pitch>) -> MarkTable<BeatTime> {
        guard hidesRests
        else { return part.markTable }

        var markTable = part.markTable

        for entry in part.markTable where !_sounds(at: entry.time) {
            markTable.remove(entryID: entry.entryID)
        }

        return markTable
    }

    // MARK: Private Instance Methods

    private func _sounds(at time: BeatTime) -> Bool {
        noteTable.contains { $0.attack <= time && time < $0.attack + $0.duration }
    }
}

// MARK: - Sendable

extension ExportLayout.Voice: Sendable {
}
