// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

//
// A part as a score writes it, for the formats that write one transposition per part (MusicXML)
// or voice (ABC): its pitches at written pitch through the part's own instrument table (see
// `Work.WrittenPitchMap`), each note's grace notes and ornament partners at its attack. A part
// that doesn't transpose is kept exactly as it is. So is one whose clef hint already says the
// octave its instrument transposes by, such as a tenor's treble clef with an 8 below it or
// bass clef: written an octave up as well, it would read an octave too high.
//
// `mismatchedStrandCount` counts the strands with a table of their own whose transposition
// differs from the part's at one of their notes: they're written at the part's transposition
// all the same.
//
internal struct WrittenPart {

    // MARK: Internal Initializers

    //
    // With `raisesOctave`, everything is written an octave higher than it otherwise would be, for
    // a clef that a format reads as sounding an octave lower (ABC's `treble-8`).
    //
    // Throws `UnwritablePitch` for the first pitch with no written form.
    //
    internal init(_ part: Part<ScoreTime, Pitch>,
                  in work: Work,
                  raisesOctave: Bool = false) throws(UnwritablePitch) {
        let map = work.writtenPitchMap(for: part)
        var mismatchedStrandCount = 0

        for strand in part.strands where strand.instrumentTable != nil {
            //
            // As if the whole part played it, so that the clefs count for both alike.
            //
            var strandPart = part

            strandPart.instrumentTable = part.instrumentTable(for: strand)

            let strandMap = work.writtenPitchMap(for: strandPart)

            if strand.noteTable.contains(where: { strandMap.transposition(at: $0.attack) != map.transposition(at: $0.attack) }) {
                mismatchedStrandCount += 1
            }
        }

        self.map = map
        self.mismatchedStrandCount = mismatchedStrandCount

        guard !map.isIdentity || raisesOctave
        else { self.part = part; return }

        var written = part

        for strand in part.strands {
            let noteTable = try Self._written(strand.noteTable,
                                              map: map,
                                              raisesOctave: raisesOctave)

            written.modifyStrand(strand.strandID) { $0.noteTable = noteTable }
        }

        self.part = written
    }

    // MARK: Internal Instance Properties

    internal let map: Work.WrittenPitchMap<ScoreTime>
    internal let mismatchedStrandCount: Int
    internal let part: Part<ScoreTime, Pitch>
}

// MARK: -

extension WrittenPart {

    // MARK: Private Type Methods

    private static func _written(_ noteTable: NoteTable<ScoreTime, Pitch>,
                                 map: Work.WrittenPitchMap<ScoreTime>,
                                 raisesOctave: Bool) throws(UnwritablePitch) -> NoteTable<ScoreTime, Pitch> {
        let octave = raisesOctave ? makeTransposition(semitones: 12)?.interval : nil
        var written = NoteTable<ScoreTime, Pitch>()

        for note in noteTable {
            let attack = note.attack

            func write(_ pitch: Pitch) throws(UnwritablePitch) -> Pitch {
                guard let mapped = map.writtenPitch(forConcert: pitch, at: attack),
                      let raised = octave.map({ mapped.transposed(by: $0) }) ?? mapped
                else { throw UnwritablePitch(pitch: pitch, time: attack) }

                return raised
            }

            let ornamentation: NoteTable<ScoreTime, Pitch>.Ornamentation?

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
