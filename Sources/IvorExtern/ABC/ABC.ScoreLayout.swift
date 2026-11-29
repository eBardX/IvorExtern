// © 2026 John Gary Pusey (see LICENSE.md)

// A tune's `%%score` (or `%%staves`) layout, as ABC 2.1 §11.1 has it:
// voice IDs in score order, parentheses around voices sharing a staff,
// braces around a keyboard's staves, brackets around a section's, and `|`
// (bar lines drawn through, which say nothing about parts) ignored.
extension ABC {

    // MARK: Internal Nested Types

    internal struct ScoreLayout {

        // MARK: Internal Initializers

        // The layout `value` describes, or `nil` if it names no voice.
        internal init?(_ value: String) {
            var tokens = Self._tokens(value)[...]
            let items = Self._items(&tokens, closer: nil)

            guard !items.isEmpty
            else { return nil }

            self.items = items
        }

        // MARK: Internal Instance Properties

        internal let items: [Item]
    }
}

// MARK: -

extension ABC.ScoreLayout {

    // MARK: Internal Instance Methods

    // The parts the layout makes, each as its staves, each as the IDs of
    // the voices on it. A brace at the top level is one part (when
    // `joinsBraces`), but not one inside a bracket, and a bracket never
    // joins; voices in parentheses share a staff, so are one part; every
    // other voice is a part of its own. A floating voice joins the staff
    // before it.
    internal func parts(joinsBraces: Bool) -> [[[String]]] {
        var parts: [[[String]]] = []

        func add(_ items: [Item],
                 insideBracket: Bool) {
            for item in items {
                switch item {
                case let .brace(children) where joinsBraces && !insideBracket:
                    let staves = Self._staves(of: children)

                    if !staves.isEmpty {
                        parts.append(staves)
                    }

                case let .brace(children):
                    add(children, insideBracket: insideBracket)

                case let .bracket(children):
                    add(children, insideBracket: true)

                case let .staff(ids):
                    parts.append([ids])

                case let .voice(id, isFloating):
                    if isFloating, !parts.isEmpty {
                        parts[parts.count - 1][parts[parts.count - 1].count - 1].append(id)
                    } else {
                        parts.append([[id]])
                    }
                }
            }
        }

        add(items, insideBracket: false)

        return parts
    }

    // MARK: Private Type Methods

    // The tokens up to `closer` (or the end), as items.
    private static func _items(_ tokens: inout ArraySlice<String>,
                               closer: String?) -> [Item] {
        var items: [Item] = []
        var isFloating = false

        while let token = tokens.popFirst() {
            switch token {
            case closer:
                return items

            case "(":
                let staff = _items(&tokens, closer: ")").flatMap(\.voiceIDs)

                if !staff.isEmpty {
                    items.append(.staff(staff))
                }

            case "{":
                items.append(.brace(_items(&tokens, closer: "}")))

            case "[":
                items.append(.bracket(_items(&tokens, closer: "]")))

            case "*":
                isFloating = true
                continue

            case ")",
                 "]",
                 "}",
                 "|":
                break

            default:
                items.append(.voice(token, isFloating: isFloating))
            }

            isFloating = false
        }

        return items
    }

    // A brace's children as staves: a voice on a staff of its own (or the
    // one before, if floating), parentheses as one staff, and a nested
    // group's own staves.
    private static func _staves(of items: [Item]) -> [[String]] {
        var staves: [[String]] = []

        for item in items {
            switch item {
            case let .brace(children),
                 let .bracket(children):
                staves += _staves(of: children)

            case let .staff(ids):
                staves.append(ids)

            case let .voice(id, isFloating):
                if isFloating, !staves.isEmpty {
                    staves[staves.count - 1].append(id)
                } else {
                    staves.append([id])
                }
            }
        }

        return staves
    }

    private static func _tokens(_ value: String) -> [String] {
        var tokens: [String] = []
        var current = ""

        for character in value {
            if "(){}[]|*".contains(character) || character.isWhitespace {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }

                if !character.isWhitespace {
                    tokens.append(String(character))
                }
            } else {
                current.append(character)
            }
        }

        if !current.isEmpty {
            tokens.append(current)
        }

        return tokens
    }
}

// MARK: - Sendable

extension ABC.ScoreLayout: Sendable {
}
