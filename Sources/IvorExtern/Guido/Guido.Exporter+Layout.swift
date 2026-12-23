// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

// How a work's parts lay out as Guido sequences: each sequence's staff,
// accolade and clef tags.
extension Guido.Exporter {

    // MARK: Internal Type Methods

    // Each voice's `\staff`, `\clef` and `\accolade` tags, for `_makeBody`.
    // Only a work with a part of several voices places its voices on staves,
    // numbered through the work; a part of several staves puts a
    // `curlyBrace` accolade around them in its first voice; and only a part
    // of several voices, or a strand with a clef hint, writes a clef.
    internal static func layoutTags(parts: [Part<ScoreTime, Pitch>],
                                    in work: Work) -> [[GMNTag]] {
        let layouts = parts.map { ExportLayout(part: $0, in: work) }
        let placesStaves = layouts.contains { $0.voices.count > 1 }
        var tags: [[GMNTag]] = []
        var firstStaff = 1

        for (layout, part) in zip(layouts, parts) {
            for (index, voice) in layout.voices.enumerated() {
                var voiceTags: [GMNTag] = []

                if placesStaves {
                    voiceTags.append(.staff(GMNStaff(id: .number(firstStaff + voice.staff - 1))))
                }

                if index == 0, layout.staffCount > 1 {
                    voiceTags.append(.accolade(GMNAccolade(id: firstStaff,
                                                           range: "\(firstStaff)-\(firstStaff + layout.staffCount - 1)",
                                                           type: "curlyBrace")))
                }

                if layout.voices.count > 1 || stringValue(part.strands[voice.strandIndex].extras, .exportClef) != nil,
                   let type = convertToGuidoClefType(layout.clefs[voice.staff - 1]) {
                    voiceTags.append(.clef(GMNClef(type: type)))
                }

                tags.append(voiceTags)
            }

            firstStaff += layout.staffCount
        }

        return tags
    }
}
