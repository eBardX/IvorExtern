// © 2026 John Gary Pusey (see LICENSE.md)

// How one strand of an imported part is made: the staff it's written on, the
// voices whose notes it holds, and the number, within its staff, of each
// voice on a staff that has more than one (its notes' `exportVoice`).
extension MusicXML.Importer {

    // MARK: Internal Nested Types

    internal struct StrandLayout {

        // MARK: Internal Instance Properties

        internal let staff: UInt
        internal let voiceNumbers: [String?: Int]
        internal let voices: [MusicXML.Voice]
    }
}

// MARK: - Sendable

extension MusicXML.Importer.StrandLayout: Sendable {
}
