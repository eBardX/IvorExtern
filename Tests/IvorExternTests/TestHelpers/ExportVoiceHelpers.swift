// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import XestiTools

// MARK: -

// Notes separated by commas, each `pitch attack length`, in 16ths, with `(` or
// `)` after it for a slur that starts or ends on it and the slur's number, if
// any, and `~` for a roll.
internal func exportVoiceNotes(_ text: String) throws -> NoteTable<ScoreTime, Pitch> {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for item in text.split(separator: ",") {
        let words = item.split(separator: " ").map(String.init)
        let marks = words.dropFirst(3)
        let extras = marks.filter { $0 != "~" }.map { mark in
            Extra(name: mark.hasPrefix("(") ? Extra.slurStart.name : Extra.slurEnd.name,
                  values: mark.count > 1 ? [.string(String(mark.dropFirst()))] : [])
        }

        try noteTable.insert(attack: scoreTime(Int(words[1]).require(), 16),
                             duration: dur(Int(words[2]).require(), 16),
                             pitch: Pitch(stringValue: words[0]),
                             extras: extras.isEmpty ? nil : Extras(elements: extras),
                             ornamentation: marks.contains("~") ? .init(arpeggio: .init(group: 1)) : nil)
    }

    return noteTable
}

// The pitches of each voice those notes are split into, in order of attack.
internal func exportVoices(_ text: String,
                           limit: Int = 4) throws -> String {
    let noteTable = try exportVoiceNotes(text)

    return ExportVoiceSplitter.voices(of: noteTable, limit: limit).map { voice in
        noteTable.filter { voice.contains($0.noteID) }
            .sorted { ($0.attack, $0.startPitch) < ($1.attack, $1.startPitch) }
            .map { $0.startPitch.stringValue(ascii: true) }
            .joined(separator: " ")
    }
    .joined(separator: " | ")
}
