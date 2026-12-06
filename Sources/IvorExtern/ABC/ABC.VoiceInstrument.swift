// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorModel

extension ABC {

    // MARK: Internal Nested Types

    // The instrument a `%%MIDI voice` directive assigns (see
    // `convertToVoiceInstrument(_:)`). `program` counts from 1, and `bank`
    // from 0, as an instrument definition holds them; `name` is the
    // program's General MIDI name. `voiceID` is `nil` when the directive
    // names no voice.
    internal struct VoiceInstrument {

        // MARK: Internal Instance Properties

        internal let bank: Int?
        internal let name: String
        internal let program: Int
        internal let voiceID: ABC.Voice.ID?
    }
}

// MARK: - Sendable

extension ABC.VoiceInstrument: Sendable {
}
