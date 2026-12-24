// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel

private import XestiTools

// A gradual change of level written in words: `cresc.`, `poco dim.`, `p cresc.`.
internal struct DynamicWords {

    // MARK: Internal Initializers

    // `nil` if `text` isn't one. A word split across the music (`cre - scen - do`) isn't, and
    // neither is one that's told not to happen (`senza cresc.`).
    internal init?(_ text: String) {
        let words = text.normalizingWhitespace().split(separator: " ").map(String.init)
        let level = words.first.flatMap { DynamicShape.namedLevels[$0] }
        let plainWords = words.map { $0.lowercased().filter(\.isLetter) }

        guard Set(plainWords).isDisjoint(with: Self.negations),
              let direction = plainWords.lazy.compactMap(Self._direction).first
        else { return nil }

        self.direction = direction
        self.level = level
        self.text = words.dropFirst(level == nil ? 0 : 1).joined(separator: " ")
    }

    // MARK: Internal Instance Properties

    internal let direction: DynamicEvent.Direction

    // The level named ahead of the words, which the change starts from.
    internal let level: Dynamic?

    // The words as written, without the level.
    internal let text: String
}

// MARK: -

extension DynamicWords {

    // MARK: Private Type Properties

    private static let crescendos: Set<String> = ["cres", "cresc", "crescendo"]

    //
    // The words for dying away mean slowing down too, but only the change of level is read.
    //
    private static let diminuendos: Set<String> = ["calando",
                                                   "decr",
                                                   "decres",
                                                   "decresc",
                                                   "decrescendo",
                                                   "dim",
                                                   "dimin",
                                                   "diminuendo",
                                                   "morendo",
                                                   "perdendo",
                                                   "perdendosi",
                                                   "smorz",
                                                   "smorzando"]

    private static let negations: Set<String> = ["non", "senza"]

    // MARK: Private Type Methods

    private static func _direction(_ word: String) -> DynamicEvent.Direction? {
        if crescendos.contains(word) {
            .crescendo
        } else if diminuendos.contains(word) {
            .diminuendo
        } else {
            nil
        }
    }
}
