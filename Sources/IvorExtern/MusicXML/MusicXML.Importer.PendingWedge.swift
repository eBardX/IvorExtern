// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorMXL
internal import IvorTiming

// An open `<wedge>`: where it started, the level it started from, which way
// it goes, and the `<staff>` its direction was on (`nil` for none), until
// its matching `stop`.
extension MusicXML.Importer {

    // MARK: Internal Nested Types

    internal struct PendingWedge {

        // MARK: Internal Instance Properties

        internal let beatTime: BeatTime
        internal let dynamic: Dynamic
        internal let kind: MXLWedge.Kind
        internal let staff: UInt?
    }
}

// MARK: - Sendable

extension MusicXML.Importer.PendingWedge: Sendable {
}
