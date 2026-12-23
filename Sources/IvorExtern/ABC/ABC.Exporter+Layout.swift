// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

private import XestiTools

// How a work's parts lay out as ABC voices: each voice's `V:` field and clef,
// and the `%%score` that groups them.
extension ABC.Exporter {

    // MARK: Internal Type Methods

    // A positional "Voice N" fallback name is left out: the voice's own
    // `V`-prefixed numeric id imports back as unnamed (see
    // `ABCFunctions.determinePartName`), so re-import regenerates the same
    // fallback from position. A voice whose instrument transposes writes
    // its `transpose=` (see `ABC.Exporter.WrittenVoice`) with its clef.
    internal static func makeVoice(part: Part<ScoreTime, Pitch>,
                                   index: Int,
                                   count: Int,
                                   clef: ABCClef?,
                                   transpose: Int?) -> ABCVoice {
        let clef = transpose.flatMap { transpose in
            ABCClef(name: clef?.name,
                    line: clef?.line,
                    ottava: clef?.ottava,
                    middle: clef?.middle,
                    transpose: transpose,
                    octave: clef?.octave ?? 0,
                    stafflines: clef?.stafflines ?? 5)
        } ?? clef
        var properties: [String: String] = [:]

        if !part.name.isEmpty,
           !isFallbackPartName(part.name, index: index, count: count) {
            properties["name"] = part.name
        }

        return ABCVoice(id: voiceID(index: index),
                        clef: clef,
                        properties: properties).require()
    }

    // The id of the voice at `index`: `V1`, `V2`, ….
    internal static func voiceID(index: Int) -> ABCVoice.ID {
        ABCVoice.ID(stringValue: "V\(index + 1)").require()
    }

    // Each voice's clef, and the `%%score` layout, for `_makeHeader`. Only a part of several
    // voices, or a strand with a clef hint, writes a clef; and only a work with a part of
    // several voices writes `%%score`: parentheses around the voices of a staff, and braces
    // around a part's staves.
    internal static func voiceLayout(parts: [Part<ScoreTime, Pitch>],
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

    // Each of `voices` as it's written, `clefs` giving the clef each one writes
    // and `hidesRests` whether it hides its rests.
    // A reader takes a `treble-8` clef's notes to sound an octave lower, so a
    // voice with one is written an octave up.
    internal static func writtenVoices(_ voices: [Part<ScoreTime, Pitch>],
                                       clefs: [ABCClef?],
                                       hidesRests: [Bool],
                                       in work: Work,
                                       concertKeyTable: KeyTable<ScoreTime>) throws(ABC.Error) -> [WrittenVoice] {
        var result: [WrittenVoice] = []

        for (index, voice) in voices.enumerated() {
            do {
                let written = try WrittenPart(voice,
                                              in: work,
                                              raisesOctave: clefs[index]?.ottava == .bassa)

                result.append(WrittenVoice(written, concertKeyTable: concertKeyTable, hidesRests: hidesRests[index]))
            } catch {
                throw ABC.Error.unrepresentablePitch("\(error.pitch) in voice \(index + 1) at score time \(error.time)")
            }
        }

        return result
    }
}
