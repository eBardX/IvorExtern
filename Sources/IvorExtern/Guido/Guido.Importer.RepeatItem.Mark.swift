// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

extension Guido.Importer.RepeatItem {

    // MARK: Internal Nested Types

    internal enum Mark {
        // `\repeatEnd`.
        case close

        // The end of a `\volta`.
        case endingEnd

        // The start of a `\volta`, played on these passes; on all of them, if it names none.
        case endingStart(Set<Int>)

        // `\daCapo`, `\segno`, `\fine` and the like.
        case jump(GMNJump.Kind)

        // `\repeatBegin`.
        case open
    }
}

// MARK: -

extension Guido.Importer.RepeatItem.Mark {

    // MARK: Internal Type Methods

    // The passes a `\volta`'s text names: `1.`, `1, 2`, `1-3`. The text can say anything, so what
    // isn't a number is passed over.
    internal static func endingNumbers(in text: String) -> Set<Int> {
        var isRange = false
        var numbers: Set<Int> = []
        var previous: Int?

        for part in text.split(whereSeparator: { !$0.isWholeNumber && !"-–".contains($0) }) {
            for piece in Self._pieces(part) {
                guard let number = Int(piece)
                else { isRange = previous != nil; continue }

                if number > 0 {
                    if isRange, let previous, previous < number, number - previous < maximumRangeCount {
                        numbers.formUnion(previous...number)
                    }

                    numbers.insert(number)
                    previous = number
                }

                isRange = false
            }
        }

        return numbers
    }

    // MARK: Internal Instance Properties

    // Whether this acts on what comes before it, rather than on what follows.
    internal var isEnd: Bool {
        switch self {
        case .close,
             .endingEnd:
            true

        case .endingStart,
             .open:
            false

        case let .jump(kind):
            kind != .coda && kind != .segno
        }
    }

    // MARK: Private Type Properties

    private static let maximumRangeCount = 100

    // MARK: Private Type Methods

    // `1-3` as `1`, `-` and `3`.
    private static func _pieces(_ text: Substring) -> [String] {
        var pieces: [String] = []

        for character in text {
            if character.isWholeNumber, let last = pieces.last, Int(last) != nil {
                pieces[pieces.count - 1].append(character)
            } else {
                pieces.append(String(character))
            }
        }

        return pieces
    }
}

// MARK: - Equatable

extension Guido.Importer.RepeatItem.Mark: Equatable {
}

// MARK: - Sendable

extension Guido.Importer.RepeatItem.Mark: Sendable {
}
