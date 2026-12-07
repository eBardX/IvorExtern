// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorInstrument
internal import IvorModel
internal import IvorTuning

extension ABC.Importer.Walker {

    // MARK: Internal Instance Methods

    //
    // The sounding pitch of a resolved written pitch. Under a transposing instrument (see
    // `activeTransposition`), `octave=` and any ottava fold in first, then the pitch is read back
    // the way a written score writes it (see `Instrument.Transposition`'s
    // `concertPitch(forWritten:concertKey:)`), in the concert key in force; otherwise the whole
    // clef folds in (see `PitchFolder`).
    //
    internal func soundingPitch(_ writtenPitch: ABCPitch,
                                _ context: ABC.Importer.Context) throws(ABC.Error) -> ABCPitch {
        guard let transposition = context.activeTransposition,
              let clef = context.activeClef,
              let octaveClef = ABCClef(name: clef.name,
                                       line: clef.line,
                                       ottava: clef.ottava,
                                       octave: clef.octave,
                                       stafflines: clef.stafflines),
              let written = try? convertToStandardPitch(pitchFolder.foldedPitch(writtenPitch, octaveClef)),
              let concert = transposition.concertPitch(forWritten: written,
                                                       concertKey: context.keyEvents.last?.key),
              let sounding = try? convertToABCPitch(concert)
        else { return try pitchFolder.foldedPitch(writtenPitch, context.activeClef) }

        return sounding
    }
}
