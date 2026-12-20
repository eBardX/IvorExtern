// © 2026 John Gary Pusey (see LICENSE.md)

public import IvorGeneralMIDI
public import IvorInstrument
public import IvorMIDI

extension Instrument {

    // MARK: Public Instance Properties

    /// The General MIDI Level 1 instrument this definition’s name matches, or `nil` if it
    /// matches none.
    ///
    /// The name is matched as ``/IvorGeneralMIDI/GM1Instrument/init(name:)`` matches it.
    public var generalMIDIInstrument: GM1Instrument? {
        GM1Instrument(name: name)
    }

    /// The program, and bank if any, this definition sounds as when no realization assigns it a
    /// patch, or `nil` if it has no default program and its name matches no General MIDI
    /// instrument.
    ///
    /// The definition’s default program comes first, with its bank; failing that, the General
    /// MIDI Level 1 instrument its name matches (see ``generalMIDIInstrument``), with no bank.
    public var generalMIDIProgram: (program: MIDIProgram, bank: MIDIBank?)? {
        if let defaultProgram = profile.defaultProgram,
           let program = UInt(exactly: defaultProgram.program).flatMap(MIDIProgram.init(uintValue:)) {
            return (program, defaultProgram.bank.flatMap(UInt.init(exactly:)).flatMap(MIDIBank.init(uintValue:)))
        }

        return generalMIDIInstrument.map { ($0.program, nil) }
    }
}
