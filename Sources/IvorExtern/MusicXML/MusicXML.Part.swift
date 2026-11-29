// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

// A single walked part: its retained `<score-part>` metadata plus the voices
// resolved from its measures, sorted by voice ID (see
// `Importer.Walker._voices(from:)`), how many staves it has, and each
// staff's first clef.
extension MusicXML {

    // MARK: Internal Nested Types

    internal struct Part {

        // MARK: Internal Initializers

        internal init(part: MusicXML.ScorePart,
                      voices: [Voice],
                      staffCount: Int = 1,
                      clefs: [UInt: MXLClef.Content] = [:]) {
            self.clefs = clefs
            self.part = part
            self.staffCount = staffCount
            self.voices = voices
        }

        // MARK: Internal Instance Properties

        internal let clefs: [UInt: MXLClef.Content]
        internal let part: MusicXML.ScorePart
        internal let staffCount: Int
        internal let voices: [Voice]
    }
}

// MARK: - Sendable

extension MusicXML.Part: Sendable {
}
