// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// MARK: -

// The `exportBeam` of each note of `work`'s first part, in order: each beam as `exportBeams` writes
// it, `s` for a `single`, and `-` for a note with none.
internal func beamHints(_ work: Work) throws -> String {
    let part = try #require(standardScoreParts(of: work)?.first)

    return part.mergedNoteTable.sorted { $0.attack < $1.attack }.map { note in
        guard let beams = convertToExportBeams(note.extras)
        else { return "-" }

        return beams.isEmpty ? "s" : beams.map(beamLetter).joined()
    }
    .joined(separator: " ")
}

// `b`egin, `c`ontinue, `e`nd, or a hook `>` or `<`.
internal func beamLetter(_ beam: ExportBeam) -> String {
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

// The beams `letters` stands for (see `beamLetter(_:)`), none for `s` or `-`.
internal func beams(_ letters: String) -> [ExportBeam] {
    let all: [ExportBeam] = [.backwardHook, .begin, .continue, .end, .forwardHook]

    return letters.compactMap { letter in all.first { beamLetter($0) == String(letter) } }
}

// Whether `work` is written the same again once it's read back. Its hints can differ, since every
// beam in a bar with some is written, even those that had none.
internal func expectStableBeams(_ work: Work,
                                _ write: (Work) throws -> String,
                                _ read: (String) throws -> Work,
                                sourceLocation: SourceLocation = #_sourceLocation) throws {
    let text = try write(work)

    #expect(try write(read(text)) == text, sourceLocation: sourceLocation)
}

// An `exportBeam` with these values, valid or not.
internal func exportBeamExtras(_ values: [Extra.AssociatedValue]) -> Extras {
    Extras(elements: [Extra(name: Extra.exportBeam.name, values: values)])
}

// `exportBeams` for the same notes with these `hints`, as `beamHints(_:)` writes them, one for each
// note and rest.
internal func hintedBeams(_ plainMeter: String,
                          _ lengths: String,
                          hints: String,
                          eighthsInPairs: Bool = false) throws -> String {
    var noteTable = NoteTable<ScoreTime, Pitch>()
    var boundaries = [ScoreTime.zero]
    var end = ScoreTime.zero

    for (item, hint) in zip(lengths.split(separator: " "), hints.split(separator: " ")) {
        let duration = ScoreDuration(plain: String(item.drop { $0 == "r" })).require()

        if !item.hasPrefix("r") {
            noteTable.insert(attack: end,
                             duration: duration,
                             pitch: "C4",
                             extras: hint == "-" ? nil : Extras(elements: [convertToExtra(beams(String(hint)))]))
        }

        end += duration
        boundaries.append(end)
    }

    let bar = ExportBar(customPulse: nil,
                        extras: nil,
                        isMeterWritten: true,
                        isPickup: false,
                        length: ScoreDuration(end.numberValue),
                        meter: meter(plainMeter),
                        start: .zero)
    let pieces = ExportSpeller.pieces(of: ExportSlice.slices(of: ExportTone.tones(of: noteTable), at: boundaries),
                                      in: [bar],
                                      eighthsInPairs: eighthsInPairs)

    return pieces.map { $0.beams.isEmpty ? "-" : $0.beams.map(beamLetter).joined() }.joined(separator: " ")
}

// A score of one part whose bars hold these notes, each its length in 32nds, an `r` before a rest or
// an `&` before a chord's later note, and after a colon its beams as `beamLetter(_:)` writes them; a
// `~` at the end ties it to the next, and at the start to the one before.
internal func beamedMusicXML(_ beats: Int,
                             _ beatType: Int,
                             _ bars: String...) -> String {
    let names = ["b": "begin", "c": "continue", "e": "end", ">": "forward hook", "<": "backward hook"]
    let measures = bars.enumerated().map { index, bar in
        let notes = bar.split(separator: " ").map { item in
            let halves = item.replacingOccurrences(of: "~", with: "").split(separator: ":")
            let length = String(halves[0].filter(\.isNumber))
            let step = item.hasPrefix("&") ? "G" : "C"
            let pitch = (step == "G" ? "<chord/>" : "") + "<pitch><step>\(step)</step><octave>4</octave></pitch>"
            let ties = (item.hasPrefix("~") ? "<tie type=\"stop\"/>" : "") + (item.hasSuffix("~") ? "<tie type=\"start\"/>" : "")
            let beams = (halves.count > 1 ? String(halves[1]) : "").enumerated().map { level, letter in
                "<beam number=\"\(level + 1)\">\(names[String(letter)] ?? "")</beam>"
            }

            return "<note>\(item.hasPrefix("r") ? "<rest/>" : pitch)<duration>\(length)</duration>\(ties)<voice>1</voice>\(beams.joined())</note>"
        }
        let attributes = index > 0 ? "" : """
            <attributes><divisions>8</divisions><time><beats>\(beats)</beats><beat-type>\(beatType)</beat-type></time></attributes>
            """

        return "<measure number=\"\(index + 1)\">\(attributes)\(notes.joined())</measure>"
    }

    return """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
        <part-list><score-part id="P1"><part-name>Voice</part-name></score-part></part-list>
        <part id="P1">\(measures.joined())</part>
        </score-partwise>
        """
}
