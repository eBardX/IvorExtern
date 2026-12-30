// © 2026 John Gary Pusey (see LICENSE.md)

import IvorABC
@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import XestiNumbers
import XestiTools

// MARK: -

// A full bar of `plainMeter`, from `start`.
internal func exportBar(_ plainMeter: String,
                        start: ScoreTime = .zero) -> ExportBar {
    let barMeter = meter(plainMeter)

    return ExportBar(customPulse: nil,
                     extras: nil,
                     isMeterWritten: true,
                     isPickup: false,
                     length: barMeter.barLength.require(),
                     meter: barMeter,
                     start: start)
}

// The pieces of one bar of `plainMeter` holding these notes and rests (see
// `exportBarSlices(_:ornament:)`). The bar is as long as they are, and `pulse`
// is its beats set by hand, each a length such as `"3/8"`.
internal func exportBarPieces(_ plainMeter: String,
                              _ lengths: String,
                              pulse: String? = nil,
                              isPickup: Bool = false,
                              ornament: NoteTable<ScoreTime, Pitch>.Ornament? = nil,
                              eighthsInPairs: Bool = false) throws -> [ExportPiece] {
    let slices = try exportBarSlices(lengths, ornament: ornament)
    let customPulse = pulse.map { $0.split(separator: " ").map { ScoreDuration(plain: String($0)).require() } }
    let bar = ExportBar(customPulse: customPulse,
                        extras: nil,
                        isMeterWritten: true,
                        isPickup: isPickup,
                        length: ScoreDuration((slices.last?.end ?? .zero).numberValue),
                        meter: meter(plainMeter),
                        start: .zero)

    return ExportSpeller.pieces(of: slices, in: [bar], eighthsInPairs: eighthsInPairs)
}

// The beams of the same pieces: those of each note together, `b`egin,
// `c`ontinue, `e`nd, or a hook `>` or `<`, and `-` for none.
internal func exportBeams(_ plainMeter: String,
                          _ lengths: String,
                          pulse: String? = nil,
                          isPickup: Bool = false,
                          ornament: NoteTable<ScoreTime, Pitch>.Ornament? = nil,
                          eighthsInPairs: Bool = false) throws -> String {
    try exportBarPieces(plainMeter, lengths, pulse: pulse, isPickup: isPickup, ornament: ornament, eighthsInPairs: eighthsInPairs).map { piece in
        let beams = piece.beams.map { beam in
            switch beam {
            case .backwardHook:
                "<"

            case .begin:
                "b"

            case .continue:
                "c"

            case .end:
                "e"

            case .forwardHook:
                ">"
            }
        }

        return beams.isEmpty ? "-" : beams.joined()
    }
    .joined(separator: " ")
}

// The slices of these notes and rests, one after another from 0: each a length
// in whole notes, such as `"1/4"`, after an `r` for a rest.
internal func exportBarSlices(_ lengths: String,
                              ornament: NoteTable<ScoreTime, Pitch>.Ornament? = nil) throws -> [ExportSlice] {
    var noteTable = NoteTable<ScoreTime, Pitch>()
    var boundaries = [ScoreTime.zero]
    var end = ScoreTime.zero

    for item in lengths.split(separator: " ") {
        let duration = ScoreDuration(plain: String(item.drop { $0 == "r" })).require()

        if !item.hasPrefix("r") {
            try noteTable.insert(attack: end,
                                 duration: duration,
                                 pitch: "C4",
                                 ornamentation: ornament.map { .init(ornament: $0) })
        }

        end += duration
        boundaries.append(end)
    }

    return ExportSlice.slices(of: ExportTone.tones(of: noteTable), at: boundaries)
}

// The same slices as whole spans of a bar that starts at 0.
internal func exportSpans(_ lengths: String,
                          ornament: NoteTable<ScoreTime, Pitch>.Ornament? = nil) throws -> [ExportSpeller.Span] {
    try exportBarSlices(lengths, ornament: ornament).map {
        ExportSpeller.Span(end: $0.end.numberValue, slice: $0, start: $0.start.numberValue)
    }
}

// A measured tremolo of three strokes, on one note or with `partner`.
internal func measuredTremolo(_ partner: Pitch? = nil) -> NoteTable<ScoreTime, Pitch>.Ornament {
    let strokes = TremoloStrokes(uintValue: 3).require()

    return NoteTable<ScoreTime, Pitch>.Ornament(sign: .tremolo(.measured(strokes)),
                                                partner: partner.map { .pitches([$0]) } ?? .repeat).require()
}

// The same pieces, each as 1/n of a whole note and its dots (`4.`), after an
// `r` for a rest and before a `~` if it's tied into the next; `bar` for a
// bar's rest and `?` for no note value. Tuplets are in brackets after their
// number, and a piece with a tuplet number but no group has it and a colon.
internal func exportSpelling(_ plainMeter: String,
                             _ lengths: String,
                             pulse: String? = nil,
                             isPickup: Bool = false,
                             ornament: NoteTable<ScoreTime, Pitch>.Ornament? = nil) throws -> String {
    try exportBarPieces(plainMeter, lengths, pulse: pulse, isPickup: isPickup, ornament: ornament).map { piece in
        let rest = piece.slice.tones.isEmpty ? "r" : ""
        let tie = piece.slice.isWhollyTied ? "~" : ""
        let value = piece.noteValue.map {
            ($0.exponent > 0 ? "breve" : String(1 << -$0.exponent)) + String(repeating: ".", count: $0.dots)
        } ?? (piece.isBarRest ? "bar" : "?")
        let ungrouped = piece.tuplet == nil ? piece.noteValue?.tuplet.map { "\($0):" } ?? "" : ""
        let opening = piece.tuplet.map { $0.isFirst ? "\($0.number)[" : "" } ?? ""
        let closing = piece.tuplet?.isLast == true ? "]" : ""

        return opening + ungrouped + rest + value + tie + closing
    }
    .joined(separator: " ")
}

// A slice as one piece with no note value.
internal func exportPiece(_ slice: ExportSlice) -> ExportPiece {
    ExportPiece(isBarRest: false, noteValue: nil, slice: slice, tuplet: nil)
}

// Each `<note>` among `items` as it's written: `rest` if it is one, its type
// and dots (`quarter.`), its ratio and any bracket it starts or stops;
// `bar rest`, or `none` for a note with no type.
internal func mxlNoteValues(_ items: [MXLMusicItem]) -> [String] {
    items.compactMap { item in
        guard case let .note(note) = item,
              case let .regularNote(fullNote, _, _) = note.content
        else { return nil }

        var words: [String] = []

        if case let .rest(rest) = fullNote.content {
            if rest.measure == true {
                return "bar rest"
            }

            words.append("rest")
        }

        words.append((note.kind.map { "\($0.value)" } ?? "none") + String(repeating: ".", count: note.dot.count))
        words += note.timeModification.map { ["\($0.actualNotes):\($0.normalNotes)"] } ?? []

        for case let .tuplet(tuplet) in note.notations.flatMap(\.items) {
            words.append("\(tuplet.kind)")
        }

        return words.joined(separator: " ")
    }
}

// The marks of every tremolo among `items`.
internal func mxlTremoloMarks(_ items: [MXLMusicItem]) -> [UInt] {
    items.flatMap { item -> [UInt] in
        guard case let .note(note) = item
        else { return [] }

        return note.notations.flatMap(\.items).flatMap { notation -> [UInt] in
            guard case let .ornaments(ornaments) = notation
            else { return [] }

            return ornaments.entries.compactMap {
                if case let .tremolo(tremolo) = $0.content { tremolo.value.uintValue } else { nil }
            }
        }
    }
}

// `pieces` as ABC writes their rhythm, every note a C with its length spelled
// out, and what's reported.
internal func abcRhythm(_ pieces: [ExportPiece],
                        directiveTimes: [ScoreTime] = []) -> (text: String, warnings: [ExternWarning.Kind]) {
    var warnings: [ExternWarning.Kind] = []
    let writtenPieces = ABC.Exporter.writtenPieces(pieces, directiveTimes: directiveTimes) { warnings.append($0) }
    let words = writtenPieces.flatMap { piece -> [String] in
        guard let length = piece.length
        else { return [] }

        let marker = piece.tuplet.map { ["(\($0.noteCount):\($0.beatCount ?? 0):\($0.affectedCount ?? 0)"] } ?? []
        let letter = piece.slice.tones.isEmpty ? "z" : "C"
        let tie = piece.slice.isWhollyTied ? "-" : ""

        return marker + [letter + "\(length.numerator)" + (length.denominator == 1 ? "" : "/\(length.denominator)") + tie]
    }

    return (words.joined(separator: " "), warnings)
}
