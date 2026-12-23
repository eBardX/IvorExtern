// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorTiming

private import IvorModel

extension Guido.Exporter {

    // MARK: Internal Type Methods

    // The stem directions of each voice of `layout`. guidolib picks a stem's direction by its
    // pitch alone, which can run one voice's stems through another's notes, so in each bar where
    // several voices of a staff have notes, the first one's stems go up and the others' down.
    // Everywhere else, the choice is left to guidolib.
    internal static func stemDirectives(_ layout: ExportLayout,
                                        bars: [ExportBar]) -> [[(ScoreTime, GMNTag)]] {
        let soundingBars = layout.voices.map { voice in
            Set(bars.indices.filter { index in
                voice.noteTable.contains { $0.attack < bars[index].end && $0.release > bars[index].start }
            })
        }

        return layout.voices.indices.map { index in
            let staffMates = layout.voices.indices.filter { $0 != index && layout.voices[$0].staff == layout.voices[index].staff }
            let sharedBars = staffMates.reduce(into: Set<Int>()) { $0.formUnion(soundingBars[$1]) }
            let ownKind: GMNStemDirection.Kind = staffMates.contains { $0 < index } ? .down : .up
            var kind = GMNStemDirection.Kind.auto
            var directives: [(ScoreTime, GMNTag)] = []

            for bar in soundingBars[index].sorted() {
                let barKind = sharedBars.contains(bar) ? ownKind : .auto

                if barKind != kind {
                    directives.append((bars[bar].start, .stemDirection(GMNStemDirection(kind: barKind))))
                    kind = barKind
                }
            }

            return directives
        }
    }
}
