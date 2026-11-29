// © 2026 John Gary Pusey (see LICENSE.md)

extension ABC.ScoreLayout {

    // MARK: Internal Nested Types

    // One element of a `%%score` layout: a voice (on a staff of its own, or
    // floating, `*M`, onto the staff before it), voices sharing a staff in
    // parentheses, or a brace or bracket around staves.
    internal indirect enum Item {
        case brace([Self])
        case bracket([Self])
        case staff([String])
        case voice(String, isFloating: Bool)
    }
}

// MARK: -

extension ABC.ScoreLayout.Item {

    // MARK: Internal Instance Properties

    // Every voice ID in this item, in order.
    internal var voiceIDs: [String] {
        switch self {
        case let .brace(items),
             let .bracket(items):
            items.flatMap(\.voiceIDs)

        case let .staff(ids):
            ids

        case let .voice(id, _):
            [id]
        }
    }
}

// MARK: - Equatable

extension ABC.ScoreLayout.Item: Equatable {
}

// MARK: - Sendable

extension ABC.ScoreLayout.Item: Sendable {
}
