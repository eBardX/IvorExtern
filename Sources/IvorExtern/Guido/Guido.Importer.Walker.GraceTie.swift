// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

extension Guido.Importer.Walker {

    // MARK: Internal Nested Types

    // Whether a grace figure is tied to its main note: by a `\tieBegin` in it whose `\tieEnd` comes
    // after that note, or by a bare `\tieEnd` after its last note.
    internal struct GraceTie {

        // MARK: Internal Instance Properties

        internal var isTied = false
        internal var open: [GMNTag.Ident?] = []
    }
}

// MARK: - Sendable

extension Guido.Importer.Walker.GraceTie: Sendable {
}
