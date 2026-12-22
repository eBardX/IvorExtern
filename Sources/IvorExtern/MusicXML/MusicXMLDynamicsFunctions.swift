// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

// MARK: Internal Functions

// A `dynamicMark` extra's literal text (see `Extra+DynamicMap.swift`),
// re-emitted as a `<dynamics>` item: the fixed no-payload cases (`p`,
// `sfz`, …) round-trip to their exact same case when the
// text matches one case-insensitively, and anything else becomes
// `.otherDynamics` — the same free-text catch-all the importer read it from.
internal func convertToMusicXMLDynamics(mark: String) -> MXLDynamics.Item {
    fixedDynamics[mark.lowercased()] ?? .otherDynamics(MXLOtherText(value: mark))
}

// The gradual change that a `<direction>`'s words ask for, if any.
internal func dynamicWords(_ direction: MXLDirection) -> DynamicWords? {
    let texts = direction.kind.compactMap { kind -> String? in
        guard case let .words(text) = kind.content
        else { return nil }

        return text.value
    }

    return DynamicWords(texts.joined(separator: " "))
}

// The text of a `<direction>`'s first notated dynamics mark, whether or not
// `convertToDynamic(_ direction:)` recognizes it as a level.
internal func notatedDynamicsText(_ direction: MXLDirection) -> String? {
    for kind in direction.kind {
        guard case let .dynamics(marks) = kind.content,
              let item = marks.first(where: { !$0.items.isEmpty })?.items.first
        else { continue }

        if case let .otherDynamics(text) = item {
            return text.value
        }

        return fixedDynamics.first { $0.value == item }?.key
    }

    return nil
}

// MARK: Private Constants

// Every `<dynamics>` item with no text of its own, by its element name.
private let fixedDynamics: [String: MXLDynamics.Item] = ["f": .f,
                                                         "ff": .ff,
                                                         "fff": .fff,
                                                         "ffff": .ffff,
                                                         "fffff": .fffff,
                                                         "ffffff": .ffffff,
                                                         "fp": .fp,
                                                         "fz": .fz,
                                                         "mf": .mf,
                                                         "mp": .mp,
                                                         "n": .n,
                                                         "p": .p,
                                                         "pf": .pf,
                                                         "pp": .pp,
                                                         "ppp": .ppp,
                                                         "pppp": .pppp,
                                                         "ppppp": .ppppp,
                                                         "pppppp": .pppppp,
                                                         "rf": .rf,
                                                         "rfz": .rfz,
                                                         "sf": .sf,
                                                         "sffz": .sffz,
                                                         "sfp": .sfp,
                                                         "sfpp": .sfpp,
                                                         "sfz": .sfz,
                                                         "sfzp": .sfzp]
