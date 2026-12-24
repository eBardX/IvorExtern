// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

extension MusicXML.Importer {

    // MARK: Internal Nested Types

    // What an `<instrument-change>` turns the `<score-instrument>` it names into: an instrument
    // with another `<instrument-sound>`, and the MIDI program and bank given with it, if any. The
    // program the part list gives belongs to the instrument it was.
    internal struct InstrumentReplacement {

        // MARK: Internal Initializers

        // `nil` if `change` gives no sound, and so only says which instrument plays.
        internal init?(_ change: MXLInstrumentChange,
                       midiInstrument: MXLMidiInstrument?) {
            guard let sound = change.virtualInstrumentData.instrumentSound
            else { return nil }

            self.bank = midiInstrument?.midiBank.map { Int($0.uintValue) - 1 }
            self.program = midiInstrument?.midiProgram.map { Int($0.uintValue) }
            self.sound = sound
        }

        // MARK: Internal Instance Properties

        // Counted from 0, as a definition's bank is.
        internal let bank: Int?

        // Counted from 1.
        internal let program: Int?
        internal let sound: String
    }
}

// MARK: - Hashable

extension MusicXML.Importer.InstrumentReplacement: Hashable {
}

// MARK: - Sendable

extension MusicXML.Importer.InstrumentReplacement: Sendable {
}
