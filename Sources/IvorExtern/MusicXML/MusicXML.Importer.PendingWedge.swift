// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL
internal import IvorTiming

// An open `<wedge>`: where it started, which way it goes, and the `<staff>` its direction was on (`nil` for none), until
// its matching `stop`.
extension MusicXML.Importer {

    // MARK: Internal Nested Types

    internal struct PendingWedge {

        // MARK: Internal Instance Properties

        internal let kind: MXLWedge.Kind
        internal let scoreTime: ScoreTime
        internal let staff: UInt?
    }
}

// MARK: - Sendable

extension MusicXML.Importer.PendingWedge: Sendable {
}
