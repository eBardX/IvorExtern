// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorModel
internal import IvorTiming

private import IvorInstrument
private import IvorMIDI
private import XestiTools

extension Guido.Exporter {

    // MARK: Internal Type Methods

    // Each entry's `\instrument` tag: its definition's name (the work's default for an entry
    // that returns to it), the program it sounds as, 0–127 (see
    // `Instrument.generalMIDIProgram`), and its transposition as `transp`, where Guido can
    // write it (see `soundingPitchClass(_:)`). Guido has no bank. Pitches stay at concert
    // pitch, since guidolib transposes them for display itself. One at the start shows its name
    // beside the staff if `showsFirst`, and otherwise hides it; a later one shows where it falls.
    internal static func instrumentDirectives(_ instrumentTable: InstrumentTable<ScoreTime>,
                                              work: Work,
                                              showsFirst: Bool) -> [(ScoreTime, GMNTag)] {
        var directives: [(ScoreTime, GMNTag)] = []

        for entry in instrumentTable {
            let instrument = work.instrument(work.resolvedInstrumentID(entry.instrumentID)) ?? work.defaultInstrument
            let midi = instrument.generalMIDIProgram.map { Int($0.program.uintValue) - 1 }

            let transp = instrument.profile.transposition.flatMap(soundingPitchClass).map(convertToGuidoTransp)

            let tag = entry.time == .zero
                ? makeGuidoStaffName(instrument.name, transp: transp, midi: midi, isShown: showsFirst)
                : GMNInstrument(name: instrument.name, transp: transp, midi: midi)

            directives.append((entry.time, .instrument(tag)))
        }

        return directives
    }
}
