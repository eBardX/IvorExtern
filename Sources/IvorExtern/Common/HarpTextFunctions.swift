// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorTiming

// MARK: Internal Functions

// The lines of text that write a harp pedal entry's changes, as harpists
// write them: the right foot's changes on the first line and the left foot's
// on the second (`E♭ F♯` over `C♮`), leaving out the line of a foot with no
// changes.
internal func harpPedalChangeLines(_ changes: HarpPedals.Changes) -> [String] {
    [HarpPedals.Foot.right, .left]
        .map { foot in
            changes.letters(on: foot)
                .compactMap { letter in changes[letter: letter].map { "\(letter)\($0.accidental)" } }
                .joined(separator: " ")
        }
        .filter { !$0.isEmpty }
}

// The text that writes a part's harp pedals and muffles in a format with no
// sign of its own for them (ABC, Guido), in time order, each as its lines:
// the full setting (`D♮ C♮ B♭ | E♭ F♮ G♮ A♮`, as `HarpPedals` describes it)
// at the table's first entry and at each key change after it where an entry
// is in force, as MusicXML writes a diagram there; every other entry's
// changes (see `harpPedalChangeLines(_:)`); and each muffle as `damp` and what
// it damps, in `HarpMuffle`'s text form (`damp all`, `damp bass`,
// `damp C2–G2`, `damp D3 A3`). At one time the pedals come before the
// muffles.
internal func makeHarpTextAnnotations(pedals: HarpPedalTable<ScoreTime>,
                                      muffles: HarpMuffleTable<ScoreTime>,
                                      keyTimes: [ScoreTime]) -> [(time: ScoreTime, lines: [String])] {
    var annotations: [(time: ScoreTime, lines: [String])] = []

    if let first = pedals.first {
        let settingTimes = Set(keyTimes.filter { $0 > first.time }).union([first.time])
        var times = Set(settingTimes)

        for index in pedals.indices {
            times.insert(pedals[index].time)
        }

        for time in times.sorted() {
            if settingTimes.contains(time) {
                if let setting = pedals[time] {
                    annotations.append((time, [setting.description]))
                }
            } else if let index = pedals.firstIndex(where: { $0.time == time }),
                      let changes = pedals.changes(at: index),
                      !changes.isEmpty {
                annotations.append((time, harpPedalChangeLines(changes)))
            }
        }
    }

    for entry in muffles {
        annotations.append((entry.time, ["damp \(entry.muffle)"]))
    }

    return annotations.enumerated()
        .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
        .map(\.element)
}
