// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

// How a work's parts lay out as ABC voices: each voice's clef, and the
// `%%score` that groups them.
extension ABC.Exporter {

    // MARK: Internal Type Methods

    // Each voice's clef, and the `%%score` layout, for `_makeHeader`. Only a part of several
    // voices, or a strand with a clef hint, writes a clef; and only a work with a part of
    // several voices writes `%%score`: parentheses around the voices of a staff, and braces
    // around a part's staves.
    internal static func voiceLayout(parts: [Part<BeatTime, Pitch>],
                                     in work: Work) -> (clefs: [ABCClef?], score: String?) {
        let layouts = parts.map { ExportLayout(part: $0, in: work) }
        var clefs: [ABCClef?] = []
        var groups: [String] = []
        var voiceIndex = 0

        for (layout, part) in zip(layouts, parts) {
            var staves: [[String]] = Array(repeating: [], count: layout.staffCount)

            for voice in layout.voices {
                let hinted = stringValue(part.strands[voice.strandIndex].extras, .exportClef) != nil

                clefs.append(layout.voices.count > 1 || hinted ? convertToABCClef(layout.clefs[voice.staff - 1]) : nil)
                staves[voice.staff - 1].append("V\(voiceIndex + 1)")
                voiceIndex += 1
            }

            let written = staves.filter { !$0.isEmpty }.map { $0.count > 1 ? "(" + $0.joined(separator: " ") + ")" : $0[0] }

            groups.append(written.count > 1 ? "{" + written.joined(separator: " | ") + "}" : written.joined())
        }

        return (clefs, layouts.contains { $0.voices.count > 1 } ? groups.joined(separator: " ") : nil)
    }
}
