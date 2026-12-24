// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import IvorModel
import IvorTuning
import Testing

// The letters of each part's notes, in time order.
internal func playedLetters(_ work: Work) throws -> [String] {
    try #require(standardScoreParts(of: work)).map { part in
        part.mergedNoteTable.sorted { $0.attack < $1.attack }.map { "\($0.startPitch.letter)".lowercased() }.joined()
    }
}

// The first voice of the GMN score `gmn`.
internal func guidoVoice(_ gmn: String,
                         sourceLocation: SourceLocation = #_sourceLocation) throws -> Guido.Voice {
    try #require(Guido.Parser().parse(Data(gmn.utf8)).voices.first,
                 sourceLocation: sourceLocation)
}

// What each item is: a mark, a note or some other symbol.
internal func repeatItemSummary(_ items: [Guido.Importer.RepeatItem]) -> [String] {
    items.map { item in
        switch item.content {
        case .mark(.close):
            "close"

        case .mark(.endingEnd):
            "endingEnd"

        case let .mark(.endingStart(numbers)):
            "ending " + numbers.sorted().map(String.init).joined(separator: ",")

        case .mark(.jump):
            "jump"

        case .mark(.open):
            "open"

        case .symbol(.note):
            "note"

        case .symbol:
            "other"
        }
    }
}
