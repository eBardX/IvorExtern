// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

// Where one exported voice's items go: the voice and staff its notes say
// they're in, the instrument they name (for a strand with its own), and the
// staff its directions are placed on (for a strand's own dynamics). Anything
// `nil` is left as the item has it, and so is a direction already on a
// staff (a harp part's pedal diagrams and changes, on its last staff).
extension MusicXML.Exporter {

    // MARK: Internal Nested Types

    internal struct Placement {

        // MARK: Internal Instance Properties

        internal let directionStaff: MXLStaff?
        internal let instrument: MXLInstrument?
        internal let staff: MXLStaff?
        internal let voice: MXLVoice?
    }
}

// MARK: -

extension MusicXML.Exporter.Placement {

    // MARK: Internal Instance Methods

    internal func place(_ item: MXLMusicItem) -> MXLMusicItem {
        switch item {
        case let .direction(direction):
            direction.staff == nil
                ? directionStaff.map { .direction(direction.placed(staff: $0)) } ?? item
                : item

        case let .note(note):
            voice == nil && staff == nil && instrument == nil
                ? item
                : .note(note.placed(voice: voice, staff: staff, instrument: instrument))

        default:
            item
        }
    }
}

// MARK: - Sendable

extension MusicXML.Exporter.Placement: Sendable {
}
