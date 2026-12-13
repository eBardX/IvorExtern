// © 2026 John Gary Pusey (see LICENSE.md)

// What says which instrument a voice plays from some moment: a `%%MIDI voice`
// directive, or a `%%MIDI program` directive's General MIDI name and program
// (counting from 1).
extension ABC.Importer {

    // MARK: Internal Nested Types

    internal enum InstrumentSource {
        case program(name: String, program: Int)
        case voice(ABC.VoiceInstrument)
    }
}

// MARK: - Sendable

extension ABC.Importer.InstrumentSource: Sendable {
}
