// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

// How each voice's items for a bar are put together into the part's measures.
extension MusicXML.Exporter {

    // MARK: Internal Type Methods

    // A part's measures: each voice's items for the bar, the voices after
    // the first each after a `<backup>` to the bar's start. The first
    // measure opens with `<attributes>` (divisions, the key signature in
    // `barKeys` for it, if any, the time signature, and — for a part with
    // several staves — the staves and their brace), per `MXLValidator`'s
    // `durationBeforeDivisions` check, and each staff's clef; any later
    // measure where the meter is written, or a key signature starts, opens
    // with `<attributes>` holding its `<key>` and `<time>`. A pickup is an
    // implicit measure numbered 0, and short measures are simply short.
    internal static func assembleMeasures(voiceBars: [[[MXLMusicItem]]],
                                          layout: ExportLayout,
                                          bars: [ExportBar],
                                          divisions: Int,
                                          barKeys: [Int: MXLKey],
                                          barTransposes: [Int: MXLTranspose],
                                          writer: OrnamentWriter?) -> [MusicXML.Score.Part.Measure] {
        var measures: [MusicXML.Score.Part.Measure] = []
        let firstNumber = bars.first?.isPickup == true ? 0 : 1

        for (index, bar) in bars.enumerated() {
            var items: [MXLMusicItem] = []

            if let attributes = makeMusicXMLMeasureAttributes(bar,
                                                              isFirst: index == 0,
                                                              divisions: divisions,
                                                              key: barKeys[index],
                                                              transpose: barTransposes[index],
                                                              clefs: layout.clefs) {
                items.append(.attributes(attributes))
            }

            for (voiceIndex, bodies) in voiceBars.enumerated() {
                if voiceIndex > 0,
                   let duration = MXLPositiveDivisions(intValue: _advance(of: voiceBars[voiceIndex - 1][index])) {
                    items.append(.backup(MXLBackup(duration: duration)))
                }

                items += bodies[index]
            }

            if let barline = writer?.barlineItem(at: bar.end) {
                items.append(barline)
            }

            measures.append(MusicXML.Score.Part.Measure(number: String(firstNumber + index),
                                                        isImplicit: bar.isPickup ? true : nil,
                                                        items: items))
        }

        return measures
    }

    // MARK: Private Type Methods

    // How far a voice's items for one bar move the musical position: the
    // durations of its notes and rests, chord tones and grace notes aside.
    private static func _advance(of items: [MXLMusicItem]) -> Int {
        items.reduce(0) { total, item in
            guard case let .note(note) = item,
                  case let .regularNote(fullNote, duration, _) = note.content,
                  !fullNote.isChord
            else { return total }

            return total + duration.intValue
        }
    }
}
