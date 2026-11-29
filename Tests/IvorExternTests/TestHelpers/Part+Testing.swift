// © 2026 John Gary Pusey (see LICENSE.md)

import IvorModel

extension Part {

    // MARK: Internal Instance Properties

    //
    // The note table of a part's first strand — all of a one-strand part's notes — read and
    // written in place, for building fixtures.
    //
    internal var strandNoteTable: NoteTable<TimeType, PitchType> {
        get { strands[0].noteTable }
        set { modifyStrand(strandIDs[0]) { $0.noteTable = newValue } }
    }
}
