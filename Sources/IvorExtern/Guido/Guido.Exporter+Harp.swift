// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

extension Guido.Exporter {

    // MARK: Internal Type Methods

    // Guido has no sign for harp pedals and muffles, so each is written as a
    // `\text` tag ahead of the note or rest at its time, its lines joined by
    // ` / ` (see `makeHarpTextAnnotations(pedals:muffles:keyTimes:)`).
    internal static func harpDirectives(_ part: Part<ScoreTime, Pitch>,
                                        keyTimes: [ScoreTime]) -> [(ScoreTime, GMNTag)] {
        makeHarpTextAnnotations(pedals: part.harpPedals,
                                muffles: part.harpMuffles,
                                keyTimes: keyTimes).map { annotation in
            (annotation.time, .text(GMNText(kind: .text,
                                            text: annotation.lines.joined(separator: " / "))))
        }
    }
}
