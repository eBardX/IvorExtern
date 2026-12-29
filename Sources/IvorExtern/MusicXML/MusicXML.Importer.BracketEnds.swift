// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTuning

extension MusicXML.Importer {

    // MARK: Internal Nested Types

    // The sounding pitches of the notes a `<non-arpeggiate>` bracket starts
    // and ends at, as they're read: it's a bracket only once it has both.
    internal struct BracketEnds {

        // MARK: Internal Instance Properties

        internal var bottom: Pitch?
        internal var top: Pitch?
    }
}

// MARK: -

extension MusicXML.Importer.BracketEnds {

    // MARK: Internal Instance Properties

    internal var range: ClosedRange<Pitch>? {
        guard let bottom, let top
        else { return nil }

        return min(bottom, top)...max(bottom, top)
    }
}

// MARK: - Sendable

extension MusicXML.Importer.BracketEnds: Sendable {
}
