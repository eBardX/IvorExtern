// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

//
// A part as a score writes it, for the formats that write one transposition per part (MusicXML)
// or voice (ABC): its pitches at written pitch through the part's own instrument table (see
// `Work.WrittenPitchMap`), each note's grace notes and ornament partners at its attack. A part
// that doesn't transpose is kept exactly as it is.
//
// `mismatchedStrandCount` counts the strands with a table of their own whose transposition
// differs from the part's at one of their notes: they're written at the part's transposition
// all the same.
//
internal struct WrittenPart {

    // MARK: Internal Initializers

    //
    // Throws `UnwritablePitch` for the first pitch with no written form.
    //
    internal init(_ part: Part<BeatTime, Pitch>,
                  in work: Work) throws(UnwritablePitch) {
        let map = work.writtenPitchMap(for: part)
        var mismatchedStrandCount = 0

        for strand in part.strands where strand.instrumentTable != nil {
            let strandMap = work.writtenPitchMap(for: part, strand: strand)

            if strand.noteTable.contains(where: { strandMap.transposition(at: $0.attack) != map.transposition(at: $0.attack) }) {
                mismatchedStrandCount += 1
            }
        }

        self.map = map
        self.mismatchedStrandCount = mismatchedStrandCount

        guard !map.isIdentity
        else { self.part = part; return }

        var written = part

        for strand in part.strands {
            let noteTable = try Self._written(strand.noteTable,
                                              map: map)

            written.modifyStrand(strand.strandID) { $0.noteTable = noteTable }
        }

        self.part = written
    }

    // MARK: Internal Instance Properties

    internal let map: Work.WrittenPitchMap<BeatTime>
    internal let mismatchedStrandCount: Int
    internal let part: Part<BeatTime, Pitch>
}

// MARK: -

extension WrittenPart {

    // MARK: Private Type Methods

    private static func _written(_ noteTable: NoteTable<BeatTime, Pitch>,
                                 map: Work.WrittenPitchMap<BeatTime>) throws(UnwritablePitch) -> NoteTable<BeatTime, Pitch> {
        var written = NoteTable<BeatTime, Pitch>()

        for note in noteTable {
            let attack = note.attack

            func write(_ pitch: Pitch) throws(UnwritablePitch) -> Pitch {
                guard let pitch = map.writtenPitch(forConcert: pitch, at: attack)
                else { throw UnwritablePitch(pitch: pitch, time: attack) }

                return pitch
            }

            let ornamentation: NoteTable<BeatTime, Pitch>.Ornamentation?

            do {
                ornamentation = try note.ornamentation?.mapPitches { try write($0) }
            } catch let error as UnwritablePitch {
                throw error
            } catch {
                throw UnwritablePitch(pitch: note.startPitch, time: attack)
            }

            let startPitch = try write(note.startPitch)
            let endPitch = try write(note.endPitch)

            //
            // Writing keeps every pitch's order (it moves them all the same way), so an ornament
            // partner stays on its side and the insertion can't fail.
            //
            _ = try? written.insert(attack: attack,
                                    duration: note.duration,
                                    startPitch: startPitch,
                                    endPitch: endPitch,
                                    extras: note.extras,
                                    ornamentation: ornamentation)
        }

        return written
    }
}
