// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning

private import XestiNumbers

// The `<direction>`s a part's voices carry besides their notes' own: pan,
// pedals, harp pedals and muffles, and instrument changes.
extension MusicXML.Exporter {

    // MARK: Internal Type Methods

    // The `<direction>` items scheduled inside `piece`, after its start: each
    // after a `<forward>` to its time, and a `<backup>` to the piece's start
    // after the last, so that the note or rest itself stays whole.
    internal static func makeInnerDirectionItems(_ piece: ExportPiece,
                                                 directionTimes: [ScoreTime],
                                                 divisions: Int,
                                                 makeItems: (ScoreTime) -> [MXLMusicItem]) -> [MXLMusicItem] {
        let start = piece.slice.start
        let end = piece.slice.end
        let length = convertToMusicXMLDivisions(ScoreDuration(end.numberValue - start.numberValue), divisions)?.intValue ?? 0
        var items: [MXLMusicItem] = []
        var position = 0

        for time in directionTimes where start < time && time < end {
            let offset = convertToMusicXMLDivisions(ScoreDuration(time.numberValue - start.numberValue), divisions)?.intValue ?? 0
            let next = min(offset, length)

            if let duration = MXLPositiveDivisions(intValue: next - position) {
                items.append(.forward(MXLForward(duration: duration)))
            }

            items += makeItems(time)
            position = next
        }

        if let duration = MXLPositiveDivisions(intValue: position) {
            items.append(.backup(MXLBackup(duration: duration)))
        }

        return items
    }

    // A `<direction>` requires at least one `<direction-type>` child even
    // when all it carries is a `<sound>` playback hint — an empty `<words>`
    // is the conventional, invisible placeholder for a direction with
    // nothing of its own to display.
    internal static func makeSoundDirection(_ sound: MXLSound) -> MXLDirection {
        MXLDirection(kind: [MXLDirection.Kind(content: .words(MXLFormattedTextID(value: "")))],
                     sound: sound)
    }

    // The `<direction>`s one of a part's voices carries, in time order: in
    // its first voice (`isFirst`), the part's pan, pedals, harp pedals and
    // harp muffles, in that order at any one time; and in a strand's first
    // voice, the strand's instrument changes (see `PartInstruments`). Harp
    // pedals and muffles go below the part's last staff, its bass staff when
    // it has several (see `makeMusicXMLHarpPedalDirections(_:keyTimes:staff:)`
    // and `makeMusicXMLHarpMuffleDirections(_:staff:)`).
    internal static func voiceDirections(_ part: Part<ScoreTime, Pitch>,
                                         voice: ExportLayout.Voice,
                                         isFirst: Bool,
                                         partInstruments: PartInstruments,
                                         hiddenPedals: Set<Pedal>,
                                         keyTimes: [ScoreTime],
                                         layout: ExportLayout) -> [(ScoreTime, MXLDirection)] {
        var directions: [(ScoreTime, MXLDirection)] = []

        if isFirst {
            let harpStaff = layout.staffCount > 1 ? MXLStaff(uintValue: UInt(layout.staffCount)) : nil

            directions += _panDirectives(part.panMap).map { ($0.0, makeSoundDirection(convertToMusicXMLSound(pan: $0.1))) }
            directions += makeMusicXMLPedalDirections(part.pedals,
                                                      hidden: hiddenPedals)
            directions += makeMusicXMLHarpPedalDirections(part.harpPedals,
                                                          keyTimes: keyTimes,
                                                          staff: harpStaff)
            directions += makeMusicXMLHarpMuffleDirections(part.harpMuffles,
                                                           staff: harpStaff)
        }

        if voice.isFirstOfStrand {
            directions += partInstruments.changes(forStrand: voice.strandIndex).map { ($0.0, makeSoundDirection($0.1)) }
        }

        return directions
            .enumerated()
            .sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }
            .map(\.element)
    }

    // MARK: Private Type Methods

    // Entries at the same time are a step, so only the last of them is the
    // pan from then on.
    private static func _panDirectives(_ panMap: PanMap<ScoreTime>) -> [(ScoreTime, Pan)] {
        var directives: [(ScoreTime, Pan)] = []

        for entry in panMap {
            if directives.last?.0 == entry.time {
                directives.removeLast()
            }

            directives.append((entry.time, entry.pan))
        }

        return directives
    }
}
