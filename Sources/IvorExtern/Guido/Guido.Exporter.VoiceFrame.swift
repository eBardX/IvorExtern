// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

extension Guido.Exporter {

    // MARK: Internal Nested Types

    // One voice to write: its notes as a part of their own, and what its place on its staff
    // says about how it looks.
    internal struct VoiceFrame {

        // MARK: Internal Instance Properties

        internal let hidesRests: Bool
        internal let part: Part<ScoreTime, Pitch>
        internal let showsInstrument: Bool
        internal let stemDirectives: [(ScoreTime, GMNTag)]
    }
}
