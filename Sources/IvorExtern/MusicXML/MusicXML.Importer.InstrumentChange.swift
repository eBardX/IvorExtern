// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

extension MusicXML.Importer {

    // MARK: Internal Nested Types

    // An `<instrument-change>`: from `scoreTime`, the `<score-instrument>` `id` names plays, as
    // `replacement` if the change says what it now is.
    internal struct InstrumentChange {

        // MARK: Internal Initializers

        internal init(scoreTime: ScoreTime,
                      id: String,
                      replacement: InstrumentReplacement? = nil) {
            self.id = id
            self.replacement = replacement
            self.scoreTime = scoreTime
        }

        // MARK: Internal Instance Properties

        internal let id: String
        internal let replacement: InstrumentReplacement?
        internal let scoreTime: ScoreTime
    }
}

// MARK: - Equatable

extension MusicXML.Importer.InstrumentChange: Equatable {
}

// MARK: - Sendable

extension MusicXML.Importer.InstrumentChange: Sendable {
}
