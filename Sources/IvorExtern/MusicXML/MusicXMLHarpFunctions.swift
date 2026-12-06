// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning

// MARK: Internal Functions

// The muffle a direction writes, if any: `<damp-all>` damps every string; a
// `<damp>` with `<words>` that are a range or strings in `HarpMuffle`'s text
// form (`C2–G2`, `D3 A3`) damps those; and any other `<damp>` the bass wire
// strings.
internal func convertToHarpMuffle(_ direction: MXLDirection) -> HarpMuffle? {
    var hasDamp = false
    var words: [String] = []

    for kind in direction.kind {
        switch kind.content {
        case .damp:
            hasDamp = true

        case .dampAll:
            return .all

        case let .words(text):
            words.append(text.value)

        default:
            break
        }
    }

    guard hasDamp
    else { return nil }

    switch try? HarpMuffle(parsing: words.joined(separator: " ")) {
    case let .some(muffle) where muffle != .all && muffle != .bassWire:
        return muffle

    default:
        return .bassWire
    }
}

// The pedals a `<harp-pedals>` diagram sets, by letter. A `<pedal-alter>` other
// than −1, 0 or 1 sets nothing, and a pedal listed twice takes its last
// position.
internal func convertToHarpPedalChanges(_ harpPedals: MXLHarpPedals) -> HarpPedals.Changes {
    var positions: [Pitch.Letter: HarpPedals.Position] = [:]

    for tuning in harpPedals.pedalTuning {
        let position: HarpPedals.Position? = switch tuning.pedalAlter {
        case -1:
            .flat

        case 0:
            .natural

        case 1:
            .sharp

        default:
            nil
        }

        if let position {
            positions[convertToPitchLetter(tuning.pedalStep)] = position
        }
    }

    return HarpPedals.Changes(positions)
}

// The harp pedal changes written in a direction's text (such as `E♭ F♯` over
// `C♮`), or `nil` if the text isn't changes. Every token must carry a sign: a
// letter alone is more likely a rehearsal letter than a natural, and it's
// what MuseScore writes for a change when it drops the sign on export.
internal func convertToHarpPedalChanges(text: String) -> HarpPedals.Changes? {
    let tokens = text.split { $0.isWhitespace || $0 == "," }

    guard !tokens.isEmpty,
          tokens.allSatisfy({ $0.count > 1 })
    else { return nil }

    return try? HarpPedals.Changes(parsing: text)
}

// A part's harp muffle table from the muffles read on import, in time order
// (and reading order at one time).
internal func makeHarpMuffleTable(_ events: [(beatTime: BeatTime, muffle: HarpMuffle)]) -> HarpMuffleTable<BeatTime> {
    var table = HarpMuffleTable<BeatTime>()

    for (_, event) in events.enumerated().sorted(by: { ($0.element.beatTime, $0.offset) < ($1.element.beatTime, $1.offset) }) {
        table.insert(time: event.beatTime,
                     muffle: event.muffle)
    }

    return table
}

// A part's harp pedal table from the diagrams and change text read on import,
// in time order (and reading order at one time). A diagram sets its pedals
// over the setting in force (every pedal natural before the first); change
// text sets its pedals over the setting in force too, but only once a diagram
// has given one. Each result is entered at its time, where a setting that
// repeats the one before folds away.
internal func makeHarpPedalTable(_ events: [(beatTime: BeatTime, changes: HarpPedals.Changes, isDiagram: Bool)]) -> HarpPedalTable<BeatTime> {
    var table = HarpPedalTable<BeatTime>()
    var current: HarpPedals?

    let sorted = events.enumerated().sorted { ($0.element.beatTime, $0.offset) < ($1.element.beatTime, $1.offset) }

    for (_, event) in sorted {
        guard let base = event.isDiagram ? (current ?? .allNatural) : current
        else { continue }

        let pedals = base.applying(event.changes)

        table.insert(time: event.beatTime,
                     pedals: pedals)

        current = pedals
    }

    return table
}

// The `<direction>`s that write a part's harp muffles, in time order, below
// the staff `staff` (or the part's only staff, when `nil`): `<damp-all>` for
// all strings, `<damp>` for the bass wire strings, and `<damp>` with
// `<words>` naming them for a range or strings, since MusicXML has no mark of
// its own for those.
internal func makeMusicXMLHarpMuffleDirections(_ table: HarpMuffleTable<BeatTime>,
                                               staff: MXLStaff?) -> [(BeatTime, MXLDirection)] {
    let mark = MXLEmptyPrintStyleAlignID(printStyleAlign: MXLPrintStyleAlign(printStyle: MXLPrintStyle()))

    return table.map { entry in
        let contents: [MXLDirection.Kind.Content] = switch entry.muffle {
        case .all:
            [.dampAll(mark)]

        case .bassWire:
            [.damp(mark)]

        case .range,
             .strings:
            [.damp(mark), .words(MXLFormattedTextID(value: entry.muffle.description))]
        }

        return (entry.time, MXLDirection(kind: contents.map { MXLDirection.Kind(content: $0) },
                                         staff: staff,
                                         placement: .below))
    }
}

// The `<direction>`s that write a part's harp pedal table, in time order: a
// `<harp-pedals>` diagram of the full setting for the first entry and at
// each key change after it (whether or not an entry falls there), and change
// text for every other entry, below the staff `staff` (or the part's only
// staff, when `nil`). The text has the right foot's changes on its first
// line and the left foot's on the second, as harpists write them, leaving
// out the line of a foot with no changes.
internal func makeMusicXMLHarpPedalDirections(_ table: HarpPedalTable<BeatTime>,
                                              keyTimes: [BeatTime],
                                              staff: MXLStaff?) -> [(BeatTime, MXLDirection)] {
    guard let first = table.first
    else { return [] }

    let diagramTimes = Set(keyTimes.filter { $0 > first.time }).union([first.time])
    var directions: [(BeatTime, MXLDirection)] = []

    for index in table.indices {
        let entry = table[index]

        if diagramTimes.contains(entry.time) {
            continue
        }

        if let changes = table.changes(at: index),
           !changes.isEmpty {
            directions.append((entry.time, _makeDirection(.words(MXLFormattedTextID(value: _changeText(changes))), staff)))
        }
    }

    for time in diagramTimes {
        if let pedals = table[time] {
            directions.append((time, _makeDirection(.harpPedals(_makeDiagram(pedals)), staff)))
        }
    }

    return directions.sorted { $0.0 < $1.0 }
}

// MARK: Private Functions

private func _changeText(_ changes: HarpPedals.Changes) -> String {
    [HarpPedals.Foot.right, .left]
        .map { foot in
            changes.letters(on: foot)
                .compactMap { letter in changes[letter: letter].map { "\(letter)\($0.accidental)" } }
                .joined(separator: " ")
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
}

private func _makeDiagram(_ pedals: HarpPedals) -> MXLHarpPedals {
    MXLHarpPedals(pedalTuning: HarpPedals.letters.map {
        MXLPedalTuning(pedalStep: convertToMusicXMLStep($0),
                       pedalAlter: MXLSemitones(pedals[letter: $0].accidental.order))
    })
}

private func _makeDirection(_ content: MXLDirection.Kind.Content,
                            _ staff: MXLStaff?) -> MXLDirection {
    MXLDirection(kind: [MXLDirection.Kind(content: content)],
                 staff: staff,
                 placement: .below)
}
