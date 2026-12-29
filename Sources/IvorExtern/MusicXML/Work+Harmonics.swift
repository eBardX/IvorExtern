// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

extension Work {

    // MARK: Internal Instance Methods

    //
    // This work as read, with each `Extra.harmonicAtSoundingPitch` made a plain harmonic. A harp's is
    // kept at its string's pitch, an octave below where it sounds, so its note moves down, with its
    // ornament but not its grace notes. One too low for that is left where it is.
    //
    internal func settlingHarmonics() throws -> Self {
        try _replacing(.harmonicAtSoundingPitch, with: .harmonic) { noteTable, noteID in
            guard let note = noteTable.first(where: { $0.noteID == noteID }),
                  (try? noteTable.transpose(by: DirectedInterval(interval: .perfect8, direction: .descending),
                                            noteIDs: [noteID])) != nil,
                  let moved = noteTable.first(where: { $0.noteID == noteID })?.ornamentation
            else { return }

            _ = try? noteTable.updateOrnamentation(noteID: noteID,
                                                   ornamentation: .init(graceBefore: note.ornamentation?.graceBefore,
                                                                        graceAfter: note.ornamentation?.graceAfter,
                                                                        ornament: moved.ornament,
                                                                        arpeggio: moved.arpeggio,
                                                                        fermata: moved.fermata))
        }
    }

    //
    // This work with each harp note's harmonic saying it's at its string's pitch, to be written.
    //
    internal func statingHarpHarmonics() throws -> Self {
        try _replacing(.harmonic, with: .harmonicAtStringPitch, onlyOnHarps: true) { _, _ in }
    }

    // MARK: Private Instance Methods

    //
    // This work, unlocked, with one bare flag in place of another, and what `changeHarpNote` does to
    // each harp note that had it.
    //
    private func _replacing(_ flag: Extra,
                            with newFlag: Extra,
                            onlyOnHarps: Bool = false,
                            changeHarpNote: (inout NoteTable<ScoreTime, Pitch>, NoteID) -> Void) throws -> Self {
        guard case let .standardScore(parts, _, _, _) = content.cases
        else { return self }

        var work = self

        work.isLocked = false

        for part in parts {
            let flagged = part.strands.map { strand in strand.noteTable.filter { hasFlag($0.extras, flag) } }

            guard flagged.contains(where: { !$0.isEmpty })
            else { continue }

            let harpNoteIDs = harpNoteIDs(partID: part.partID)

            try work.modifyPart(part.partID, as: Part<ScoreTime, Pitch>.self) { part in
                for (strandID, notes) in zip(part.strands.map(\.strandID), flagged) {
                    part.modifyStrand(strandID) { strand in
                        for note in notes where !onlyOnHarps || harpNoteIDs.contains(note.noteID) {
                            let others = (note.extras?.elements ?? []).filter { $0.name != flag.name }

                            strand.noteTable.updateExtras(noteID: note.noteID,
                                                          extras: Extras(elements: others + [newFlag]))

                            if harpNoteIDs.contains(note.noteID) {
                                changeHarpNote(&strand.noteTable, note.noteID)
                            }
                        }
                    }
                }
            }
        }

        return work
    }
}
