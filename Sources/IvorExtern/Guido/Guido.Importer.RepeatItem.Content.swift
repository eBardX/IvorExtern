// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

extension Guido.Importer.RepeatItem {

    // MARK: Internal Nested Types

    internal enum Content {
        case mark(Mark)
        case symbol(GMNSymbol)
    }
}

// MARK: - Sendable

extension Guido.Importer.RepeatItem.Content: Sendable {
}
