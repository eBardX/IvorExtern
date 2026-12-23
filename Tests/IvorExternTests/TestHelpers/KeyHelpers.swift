// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// The key a written signature gives, from its accidentals in any order:
// diatonic with no mode for a diatonic set, otherwise custom.
internal func customKey(_ accidentals: [PitchClass]) throws -> Key {
    try #require(Key(accidentals: accidentals))
}

// The diatonic key with `fifths` sharps (or flats, when negative), in
// `mode`, or with no mode.
internal func key(_ fifths: Int,
                  _ mode: Key.Mode? = nil) throws -> Key {
    try #require(Key.diatonic(fifths: fifths,
                              mode: mode))
}

// Each entry of a key table as `"<score time> <full name>"`, in ASCII:
// `"0 B minor"`, `"2 F# C#"`, `"4 Bb F#"`, `"6 Atonal"`.
internal func keySummary(_ table: KeyTable<ScoreTime>?) -> [String] {
    guard let table
    else { return ["no table"] }

    return table.map { entry in
        "\(simpleFraction(entry.time.numberValue)) \(String(entry.key.formatted(Key.FormatStyle(ascii: true)).characters))"
    }
}

// A key table with an entry at each score time.
internal func keyTable(_ entries: [(Number, Key)]) throws -> KeyTable<ScoreTime> {
    var table = KeyTable<ScoreTime>()

    for (time, key) in entries {
        try table.insert(time: #require(ScoreTime(numberValue: time)),
                         key: key)
    }

    return table
}

// A one-part keyboard-score-time work with the given key table: a C4
// on every beat for `beats` quarter notes.
internal func keyedKeyboardWork(_ table: KeyTable<ScoreTime>,
                                beats: Int = 8) -> Work {
    var noteTable = NoteTable<ScoreTime, NoteNumber>()

    for beat in 0..<beats {
        noteTable.insert(attack: ScoreTime.zero + .quarter * Number(beat),
                         duration: .quarter,
                         pitch: NoteNumber(60))
    }

    return Work(name: "Keyed",
                content: .keyboardScore([Part(name: "Piano", noteTable: noteTable)],
                                        TempoMap(),
                                        MeterTable(),
                                        table),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}

// A one-part standard-score work with the given key table and
// pitches, one per quarter note from 0.
internal func keyedStandardWork(_ table: KeyTable<ScoreTime>,
                                pitches: [Pitch],
                                meterTable: MeterTable = MeterTable()) -> Work {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for (index, pitch) in pitches.enumerated() {
        noteTable.insert(attack: ScoreTime.zero + .quarter * Number(index),
                         duration: .quarter,
                         pitch: pitch)
    }

    return Work(name: "Keyed",
                content: .standardScore([Part(name: "Piano", noteTable: noteTable)],
                                        TempoMap(),
                                        meterTable,
                                        table),
                instruments: testInstruments(),
                defaultInstrumentID: vanillaID)
}
