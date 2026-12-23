// © 2026 John Gary Pusey (see LICENSE.md)

import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning

// MARK: -

// One entry of a dynamic map.
internal struct DynamicLevel {
    internal let time: ScoreTime
    internal let dynamic: Dynamic
}

// One exported MusicXML `<direction>` that writes a pedal: its `<pedal>`
// marks and its `<sound>`.
internal struct ExportedPedalDirection {
    internal let pedals: [MXLPedal]
    internal let sound: MXLSound?

    internal var damper: MXLYesNoNumber? {
        sound?.damperPedal
    }

    internal var marks: [MXLPedal.Kind] {
        pedals.map(\.kind)
    }

    internal var soft: MXLYesNoNumber? {
        sound?.softPedal
    }
}

// One regular `<note>` an exporter wrote: its duration in divisions,
// whether it continues a chord, its pitch step (or `"rest"`), and the kinds
// of its ties.
internal struct ExportedMXLNote {
    internal let duration: Int
    internal let isChord: Bool
    internal let step: String
    internal let ties: [MXLStartStop]
}

// A format that writes hairpins without levels.
internal enum HairpinFormat {
    case abc
    case guido
    case musicXML
}

// One item of a line of music. `open` and `close` are a crescendo's; a note is a quarter note.
internal enum HairpinItem {
    case close
    case mark(String)
    case note
    case open
}

// One fermata marker meta event in an exported Standard MIDI File's
// conductor track: its tick and text.
internal struct MIDIFermataMarker {
    internal let tick: UInt
    internal let text: String
}

// A pitch converter that tunes only the keys it's given, to the frequencies
// given, in hertz.
internal struct StubKeyConverter: PitchConverter {
    internal let hertz: [UInt: UInt]

    internal func convert(_ noteNumber: NoteNumber) -> Frequency? {
        hertz[noteNumber.uintValue].flatMap { Frequency(uintValue: $0 * 1_000_000) }
    }
}

// MARK: - CaseIterable

extension HairpinFormat: CaseIterable {
}

// MARK: - Equatable

extension DynamicLevel: Equatable {
}

// MARK: - Equatable

extension MIDIFermataMarker: Equatable {
}

// MARK: - Sendable

extension HairpinFormat: Sendable {
}
