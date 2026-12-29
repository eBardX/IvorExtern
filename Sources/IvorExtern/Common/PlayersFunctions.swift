// © 2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorInstrument
internal import IvorModel

// MARK: Internal Functions

// Imported parts with those written for several players marked as sections: a part named for
// more than one (see `namesSeveralPlayers(_:)`), and a voice's part in a choral work. A part
// whose players the file gave is left alone.
internal func markingSections<T, P>(_ parts: [Part<T, P>],
                                    instruments: InstrumentCollector) -> [Part<T, P>] {
    parts.map { part in
        guard part.players == .one,
              namesSeveralPlayers(part.name) || (instruments.isChoral && _isSung(part, instruments: instruments))
        else { return part }

        var part = part

        part.players = .section

        return part
    }
}

// Whether a part's name is for more than one player: it has a plural word ("Violins I",
// "Corni in F") or one for a group ("Choir"), or two or more part numbers together ("Oboe 1 & 2", "Horn I/II"). Anything in
// parentheses is ignored.
internal func namesSeveralPlayers(_ name: String) -> Bool {
    let words = name.folding(options: [.caseInsensitive, .diacriticInsensitive],
                             locale: nil)
        .replacingOccurrences(of: #"\([^)]*\)"#,
                              with: " ",
                              options: .regularExpression)
        .split { !$0.isLetter && !$0.isNumber }
        .map(String.init)
        .filter { !conjunctions.contains($0) }

    return words.contains { groupNames.contains($0) || _isPlural($0) }
        || zip(words, words.dropFirst()).contains { _isPartNumber($0) && _isPartNumber($1) }
}

// MARK: Private Constants

// The words that join two part numbers.
private let conjunctions: Set<String> = ["and", "e", "et", "und", "y"]

// Italian and German plurals, without diacritics.
private let foreignPlurals: Set<String> = ["bratschen",
                                           "celli",
                                           "clarinetti",
                                           "contrabbassi",
                                           "corni",
                                           "fagotte",
                                           "fagotti",
                                           "flauti",
                                           "floten",
                                           "horner",
                                           "klarinetten",
                                           "kontrabasse",
                                           "oboen",
                                           "oboi",
                                           "posaunen",
                                           "trombe",
                                           "tromboni",
                                           "trompeten",
                                           "viole",
                                           "violinen",
                                           "violini",
                                           "violoncelli"]

// Words for a group of players.
private let groupNames: Set<String> = ["choir", "chorus", "ensemble", "orchestra", "section", "tutti"]

private let romanNumbers: Set<String> = ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii"]

// MARK: Private Functions

private func _isPartNumber(_ word: String) -> Bool {
    romanNumbers.contains(word) || (word.count <= 2 && word.allSatisfy { $0.isASCII && $0.isNumber })
}

// An English plural in "s", but not a word that only ends like one ("bass", "cantus"), or a
// plural other languages' scores use.
private func _isPlural(_ word: String) -> Bool {
    if foreignPlurals.contains(word) {
        return true
    }

    return word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") && !word.hasSuffix("us")
}

private func _isSung(_ part: Part<some Any, some Any>,
                     instruments: InstrumentCollector) -> Bool {
    let tables = part.strands.map { part.instrumentTable(for: $0) }

    return tables.contains { table in
        table.compactMap(\.instrumentID).contains { instruments.instruments[$0]?.profile.family == .voice }
    }
}
