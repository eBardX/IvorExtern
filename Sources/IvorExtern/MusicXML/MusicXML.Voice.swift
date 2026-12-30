// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

// A single voice within a walked `Part`, already fully resolved: ties and
// chord folding happen inline during the walk (see `Importer.Walker`), so a
// voice carries its finished note table directly rather than an intermediate
// event stream to coalesce afterward. `noteDynamicEvents` — each of this
// voice's own notes that carried an explicit `dynamics` (velocity)
// attribute — is similarly pre-resolved to this voice, unlike the part-wide
// `tempoEvents`/`panEvents`/direction-dynamics `Importer.Walker.WalkResult`
// carries alongside it, and so is `markTable`, its fermatas on rests and
// bar lines and its caesuras. `homeStaff` is the staff most of its notes
// are on, and `instrumentEvents` holds each of its pitched notes' attack
// and the `<instrument>` it names, by its id, if any.
extension MusicXML {

    // MARK: Internal Nested Types

    internal struct Voice {

        // MARK: Internal Initializers

        internal init(id: String?,
                      beamGroups: [WrittenBeamGroup] = [],
                      noteDynamicEvents: [(scoreTime: ScoreTime, dynamic: Dynamic)] = [],
                      noteTable: NoteTable<ScoreTime, IvorTuning.Pitch>,
                      markTable: MarkTable<ScoreTime> = MarkTable(),
                      homeStaff: UInt = 1,
                      instrumentEvents: [(scoreTime: ScoreTime, id: String?)] = []) {
            self.beamGroups = beamGroups
            self.homeStaff = homeStaff
            self.id = id
            self.instrumentEvents = instrumentEvents
            self.markTable = markTable
            self.noteDynamicEvents = noteDynamicEvents
            self.noteTable = noteTable
        }

        // MARK: Internal Instance Properties

        internal let beamGroups: [WrittenBeamGroup]
        internal let homeStaff: UInt

        // The `<voice>` identifier, or `nil` for the implicit single voice of
        // a part that never declares one.
        internal let id: String?
        internal let instrumentEvents: [(scoreTime: ScoreTime, id: String?)]
        internal let markTable: MarkTable<ScoreTime>
        internal let noteDynamicEvents: [(scoreTime: ScoreTime, dynamic: Dynamic)]
        internal let noteTable: NoteTable<ScoreTime, IvorTuning.Pitch>
    }
}

// MARK: - Sendable

extension MusicXML.Voice: Sendable {
}
