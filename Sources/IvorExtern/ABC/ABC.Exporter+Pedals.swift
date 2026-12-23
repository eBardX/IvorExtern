// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorInstrument
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

extension ABC.Exporter {

    // MARK: Internal Type Methods

    // A part's harp pedals and muffles, which ABC has no sign for, as text
    // (see `makeHarpTextAnnotations(pedals:muffles:keyTimes:)`).
    internal static func harpAnnotations(_ part: Part<ScoreTime, Pitch>,
                                         keyTable: KeyTable<ScoreTime>) -> [(time: ScoreTime, lines: [String])] {
        makeHarpTextAnnotations(pedals: part.harpPedals,
                                muffles: part.harpMuffles,
                                keyTimes: keyTable.map(\.time))
    }

    // The `harpAnnotations` from `index` on at or before `start`, written
    // below the staff, one annotation per line; `index` moves past them.
    internal static func harpAnnotationSymbols(_ harpAnnotations: [(time: ScoreTime, lines: [String])],
                                               through start: ScoreTime,
                                               index: inout Int) -> [ABCSymbol] {
        var symbols: [ABCSymbol] = []

        while index < harpAnnotations.count,
              harpAnnotations[index].time <= start {
            symbols += harpAnnotations[index].lines.compactMap { line in
                ABCAnnotation(placement: .below, text: line).map(ABCSymbol.annotation)
            }

            index += 1
        }

        return symbols
    }

    // The sustain pedal thresholded at `Pedal.Level.isDown`: `!ped!` where it
    // goes down, `!ped-up!` where it comes up, and `!ped-up!!ped!` for a
    // re-pedal. ABC has no other pedal, so the other tables are dropped, and
    // so is a change after the last note, since there is no note to carry it.
    internal static func pedalDecorations(_ table: PedalTable<ScoreTime>?) -> [(ScoreTime, ABCDecoration)] {
        var decorations: [(ScoreTime, ABCDecoration)] = []
        var previous: Pedal.Level = .up

        for (time, levels) in groupedByTime(table ?? PedalTable()) {
            for isDown in pedalSwitches(after: previous, levels) {
                if let name = ABCDecoration.Name(stringValue: isDown ? "ped" : "ped-up"),
                   let decoration = ABCDecoration(name: name) {
                    decorations.append((time, decoration))
                }
            }

            previous = levels.last ?? previous
        }

        return decorations
    }

    // The `decorations` from `index` on at or before `start`; `index` moves
    // past them.
    internal static func pedalSymbols(_ decorations: [(ScoreTime, ABCDecoration)],
                                      through start: ScoreTime,
                                      index: inout Int) -> [ABCSymbol] {
        let symbols = decorations[index...].prefix { $0.0 <= start }.map { ABCSymbol.decoration($0.1) }

        index += symbols.count

        return symbols
    }
}
