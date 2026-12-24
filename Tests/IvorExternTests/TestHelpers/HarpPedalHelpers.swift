// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorABC
@testable import IvorExtern
import IvorGMN
import IvorInstrument
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// A harp pedal table from `(time, plain setting)` pairs (see `HarpPedals.plain`).
internal func harpPedalTable(_ entries: [(ScoreTime, String)]) throws -> HarpPedalTable<ScoreTime> {
    var table = HarpPedalTable<ScoreTime>()

    for (time, plain) in entries {
        try table.insert(time: time, pedals: #require(HarpPedals(plain: plain)))
    }

    return table
}

// A harp pedal table's entries as `"<time> <plain setting>"`.
internal func harpPedalSummary(_ table: HarpPedalTable<ScoreTime>) -> [String] {
    table.map { "\($0.time.plain) \($0.pedals.plain)" }
}

// A harp direction as `"<time> diagram <plain setting>"` or `"<time> text <text>"`.
internal func harpPedalDirectionSummary(_ time: ScoreTime,
                                        _ direction: MXLDirection) -> String {
    for kind in direction.kind {
        switch kind.content {
        case let .harpPedals(harpPedals):
            let pedals = HarpPedals.allNatural.applying(convertToHarpPedalChanges(harpPedals))

            return "\(time.plain) diagram \(pedals.plain)"

        case .words:
            return "\(time.plain) text \(direction.joinedWords)"

        default:
            continue
        }
    }

    return "\(time.plain) ?"
}

// A part of eight quarter notes on C4 with `harpPedals`, in a 4/4 work with
// `keyTable`; with `twoStaves`, a second strand of quarter notes on C3 on a
// second staff.
internal func harpWork(_ harpPedals: HarpPedalTable<ScoreTime>,
                       keyTable: KeyTable<ScoreTime> = KeyTable(),
                       twoStaves: Bool = false) -> Work {
    func strand(_ pitch: Pitch, staff: Int) -> Strand<ScoreTime, Pitch> {
        var noteTable = NoteTable<ScoreTime, Pitch>()

        for index in 0..<8 {
            noteTable.insert(attack: ScoreTime.zero + .quarter * Number(index), duration: .quarter, pitch: pitch)
        }

        return Strand(noteTable: noteTable,
                      extras: twoStaves ? Extras(elements: [Extra(name: Extra.exportStaff.name, values: [.int(staff)])]) : nil)
    }

    let strands = twoStaves ? [strand(.c4, staff: 1), strand(.c3, staff: 2)] : [strand(.c4, staff: 1)]
    var meterTable = MeterTable()

    _ = try? meterTable.insert(scoreTime: .zero, meter: Meter(plain: "4/4").require())

    return Work(name: "Harp",
                content: .standardScore([Part(name: "Harp", strands: strands, harpPedals: harpPedals)],
                                        TempoMap(),
                                        meterTable,
                                        keyTable),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}

// The harp `<direction>`s an exported score writes.
internal func harpPedalDirections(in score: MusicXML.Score) -> [MXLDirection] {
    directions(in: score).filter { direction in
        direction.kind.contains {
            switch $0.content {
            case .harpPedals:
                true

            case .words:
                !direction.joinedWords.isEmpty

            default:
                false
            }
        }
    }
}

// The harp pedal table of a one-part document whose measure holds `items`, at
// four divisions per quarter.
internal func musicXMLImportedHarpPedals(_ items: [String]) throws -> HarpPedalTable<ScoreTime> {
    try musicXMLImportedPart(items).harpPedals
}

// A `<direction>` with a `<harp-pedals>` diagram of the plain setting `plain`.
internal func harpPedalsDirectionXML(_ plain: String) throws -> String {
    let pedals = try #require(HarpPedals(plain: plain))
    let tunings = HarpPedals.letters.map { letter in
        "<pedal-tuning><pedal-step>\(letter)</pedal-step><pedal-alter>\(pedals[letter: letter].accidental.order)</pedal-alter></pedal-tuning>"
    }

    return "<direction><direction-type><harp-pedals>\(tunings.joined())</harp-pedals></direction-type></direction>"
}

internal func wordsDirectionXML(_ text: String) -> String {
    "<direction><direction-type><words>\(text)</words></direction-type></direction>"
}

internal let quarterNoteXML = "<note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>"

// A harp pedal table from each entry's changes over the setting before it, from all naturals.
internal func harpPedalTable(changes entries: [(ScoreTime, String)]) throws -> HarpPedalTable<ScoreTime> {
    var table = HarpPedalTable<ScoreTime>()
    var pedals = HarpPedals.allNatural

    for (time, changes) in entries {
        if !changes.isEmpty {
            pedals = try pedals.applying(HarpPedals.Changes(parsing: changes))
        }

        table.insert(time: time, pedals: pedals)
    }

    return table
}

// Every text annotation an exported tune writes, in order.
internal func annotations(in tune: ABCTune) -> [ABCAnnotation] {
    symbols(in: tune).compactMap { symbol in
        guard case let .annotation(annotation) = symbol
        else { return nil }

        return annotation
    }
}

// The text of every plain `\text` tag an exported score writes, in order.
internal func textTags(in score: Guido.Score) -> [String] {
    symbols(in: score).compactMap { symbol in
        guard case let .tag(.text(text)) = symbol,
              text.kind == .text
        else { return nil }

        return text.text
    }
}
