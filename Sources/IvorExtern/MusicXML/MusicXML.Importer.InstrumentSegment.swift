// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

extension MusicXML.Importer {

    // MARK: Internal Nested Types

    // The instrument a strand plays from `time` on, until the next segment: the
    // `<score-instrument>` `id` names, the part's first if `nil`, as `replacement` if an
    // `<instrument-change>` has made something else of it by then.
    internal struct InstrumentSegment {

        // MARK: Internal Initializers

        internal init(time: ScoreTime,
                      id: String?,
                      replacement: InstrumentReplacement? = nil) {
            self.id = id
            self.replacement = replacement
            self.time = time
        }

        // MARK: Internal Instance Properties

        internal let id: String?
        internal let replacement: InstrumentReplacement?
        internal let time: ScoreTime
    }
}

// MARK: - Equatable

extension MusicXML.Importer.InstrumentSegment: Equatable {
}

// MARK: - Sendable

extension MusicXML.Importer.InstrumentSegment: Sendable {
}
