// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming
internal import IvorTuning

extension WrittenPart {

    // MARK: Internal Nested Types

    //
    // A concert pitch with no written form, at the attack of its note.
    //
    internal struct UnwritablePitch {

        // MARK: Internal Instance Properties

        internal let pitch: Pitch
        internal let time: ScoreTime
    }
}

// MARK: - Error

extension WrittenPart.UnwritablePitch: Error {
}
