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
    // that returns to it) and the program it sounds as, 0–127 (see
    // `Instrument.generalMIDIProgram`). Guido has no bank.
    internal static func instrumentDirectives(_ instrumentTable: InstrumentTable<BeatTime>,
                                              work: Work) -> [(BeatTime, GMNTag)] {
        var directives: [(BeatTime, GMNTag)] = []

        for entry in instrumentTable {
            let instrument = work.instrument(work.resolvedInstrumentID(entry.instrumentID)) ?? work.defaultInstrument
            let midi = instrument.generalMIDIProgram.map { Int($0.program.uintValue) - 1 }

            directives.append((entry.time, .instrument(GMNInstrument(name: instrument.name, midi: midi))))
        }

        return directives
    }
}
