// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

private import XestiNumbers

// Works out where in a measure a dynamics `<direction>` with an `<offset>` belongs. The offset
// says where the direction is drawn, relative to where it's written, which some programs put
// well after the note it's for. It's drawn near that note rather than exactly at it, so it goes
// to the nearest one: scores whose parts share their dynamics line up best that way.
extension MusicXML.Importer {

    // MARK: Internal Nested Types

    internal struct DirectionPlacer {

        // MARK: Internal Initializers

        internal init(_ items: [MXLMusicItem]) {
            let hasOffset = items.contains { item in
                guard case let .direction(direction) = item
                else { return false }

                return direction.offset.map { $0.value != 0 } ?? false
            }

            if hasOffset {
                items.forEach { _read($0) }
            }
        }

        // MARK: Private Type Aliases

        private typealias Onset = (time: Int, staff: UInt?)

        // MARK: Private Instance Properties

        // Every time is in divisions from the start of the measure, so nothing is moved in one
        // that changes them partway.
        private var cursor = 0
        private var end = 0
        private var hasMixedDivisions = false
        private var notes: [Onset] = []
        private var rests: [Onset] = []
    }
}

// MARK: -

extension MusicXML.Importer.DirectionPlacer {

    // MARK: Internal Instance Methods

    // Where `direction`, written at `cursor`, belongs: at the nearest note on its staff, or rest
    // if there are no notes, and the earlier of two as near. The end of a hairpin can also be at
    // any rest, or the end of the measure.
    internal func place(_ direction: MXLDirection,
                        writtenAt cursor: MusicXML.Duration,
                        divisions: Int?) -> MusicXML.Duration {
        guard let offset = direction.offset?.value,
              offset != 0,
              !hasMixedDivisions,
              let divisions,
              divisions > 0
        else { return cursor }

        let staff = direction.staff?.uintValue
        let noteTimes = _times(notes, on: staff)
        let restTimes = _times(rests, on: staff)
        let isStop = extractWedge(direction)?.kind == .stop
        let times = isStop ? noteTimes + restTimes + [end] : (noteTimes.isEmpty ? restTimes : noteTimes)
        let target = cursor.numberValue.doubleValue * Double(divisions * 4) + offset

        guard let time = times.min(by: { (abs(Double($0) - target), $0) < (abs(Double($1) - target), $1) })
        else { return cursor }

        return MusicXML.Duration(numberValue: Number(numerator: time,
                                                     denominator: divisions * 4))
    }

    // MARK: Private Instance Methods

    private mutating func _read(_ item: MXLMusicItem) {
        switch item {
        case let .attributes(attributes):
            hasMixedDivisions = hasMixedDivisions || (attributes.divisions != nil && end > 0)

        case let .backup(backup):
            // The walk stops at the start of the measure too.
            cursor = max(0, cursor - backup.duration.intValue)

        case let .forward(forward):
            cursor += forward.duration.intValue

        case let .note(note):
            _read(note)

        default:
            break
        }

        end = max(end, cursor)
    }

    // A note tied from the one before isn't where a mark goes.
    private mutating func _read(_ note: MXLNote) {
        let fullNote: MXLFullNote
        let duration: Int
        var isTiedFrom = false

        switch note.content {
        case .graceNote,
             .graceNoteCue:
            return

        case let .regularNote(content, count, tie):
            fullNote = content
            duration = count.intValue
            isTiedFrom = tie.contains { $0.kind == .stop }

        case let .regularNoteCue(content, count):
            fullNote = content
            duration = count.intValue
        }

        guard !fullNote.isChord
        else { return }

        if case .rest = fullNote.content {
            rests.append((cursor, note.staff?.uintValue))
        } else if !isTiedFrom {
            notes.append((cursor, note.staff?.uintValue))
        }

        cursor += duration
    }

    private func _times(_ onsets: [Onset],
                        on staff: UInt?) -> [Int] {
        onsets.filter { staff == nil || ($0.staff ?? 1) == staff }.map(\.time)
    }
}
