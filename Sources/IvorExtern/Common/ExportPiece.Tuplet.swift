// © 2026 John Gary Pusey (see LICENSE.md)

extension ExportPiece {

    // MARK: Internal Nested Types

    // A piece's place in a tuplet: the `index`th, from 0, of the `count`
    // pieces written `number` in the time of `normalNumber`.
    internal struct Tuplet {

        // MARK: Internal Instance Properties

        internal let count: Int
        internal let index: Int
        internal let normalNumber: Int
        internal let number: Int
    }
}

// MARK: -

extension ExportPiece.Tuplet {

    // MARK: Internal Instance Properties

    internal var isFirst: Bool {
        index == 0
    }

    internal var isLast: Bool {
        index == count - 1
    }
}

// MARK: - Equatable

extension ExportPiece.Tuplet: Equatable {
}

// MARK: - Sendable

extension ExportPiece.Tuplet: Sendable {
}
