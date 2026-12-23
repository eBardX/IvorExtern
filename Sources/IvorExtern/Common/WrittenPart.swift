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
// bass clef: written an octave up as well, it would read an octave too high (see
// `_readingAtPitch(_:in:)`).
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
        let work = Self._readingAtPitch(part, in: work)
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

    // MARK: Internal Type Methods

    //
    // Whether a staff with the clef named `clef` (an `exportClef` name) reads at sounding pitch
    // for an instrument with `profile`, so that its part isn't written an octave up: for an
    // instrument that only sounds an octave lower than written, that's a treble clef with an 8
    // below it, and for a voice any clef but the treble. (A double bass's bass clef is the
    // ordinary one, read an octave up.)
    //
    internal static func readsAtPitch(_ clef: String,
                                      profile: Instrument.Profile) -> Bool {
        guard let transposition = profile.transposition,
              transpositionComponents(transposition) == (0, 0, -1)
        else { return false }

        return clef == "treble8vb" || (profile.family == .voice && clef != "treble")
    }

    // MARK: Private Type Methods

    //
    // `work` as `part` is written in it: an instrument doesn't transpose if the part's clef
    // hints all read at sounding pitch for it (see `readsAtPitch(_:profile:)`).
    //
    private static func _readingAtPitch(_ part: Part<ScoreTime, Pitch>,
                                        in work: Work) -> Work {
        let clefs = Set(part.strands.compactMap { stringValue($0.extras, .exportClef) })

        guard !clefs.isEmpty,
              clefs != ["treble"]
        else { return work }

        let tables = [part.instrumentTable] + part.strands.compactMap(\.instrumentTable)
        let instrumentIDs = Set(tables.flatMap(\.instrumentIDs) + [work.resolvedInstrumentID(nil)])
        var result = work

        result.isLocked = false

        for instrumentID in instrumentIDs {
            guard let profile = work.instrument(instrumentID)?.profile,
                  clefs.allSatisfy({ readsAtPitch($0, profile: profile) })
            else { continue }

            _ = try? result.modifyInstrument(instrumentID) { $0.profile.transposition = nil }
        }

        return result
    }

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
