// © 2026 John Gary Pusey (see LICENSE.md)

extension ExportBeamer {

    // MARK: Internal Nested Types

    // One of the notes a beam joins.
    internal struct Stem {

        // MARK: Internal Initializers

        internal init(flagCount: Int,
                      breaksInnerBeams: Bool = false,
                      pointsForward: Bool = false) {
            self.breaksInnerBeams = breaksInnerBeams
            self.flagCount = flagCount
            self.pointsForward = pointsForward
        }

        // MARK: Internal Instance Properties

        // Whether only the first beam joins it to the note before.
        internal let breaksInnerBeams: Bool

        // Its flags if it weren't joined to any other note.
        internal let flagCount: Int

        // Which way a hook on it points, if there are notes on both sides.
        internal let pointsForward: Bool
    }
}

// MARK: - Equatable

extension ExportBeamer.Stem: Equatable {
}

// MARK: - Sendable

extension ExportBeamer.Stem: Sendable {
}
