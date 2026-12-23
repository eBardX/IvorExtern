// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

private import XestiNumbers
private import XestiTools

//
// Finds the independent lines among a strand's notes, so that each can be written as a voice of
// its own, and not all of them as tied chords:
//
// - Notes with the same attack are one chord when they're released together, or nearly: a
//   performed chord's notes are seldom let go at once. So are the notes of a roll. Each chord or
//   lone note is a unit (see `Unit`), which is never split.
// - Units that overlap, one after another, make a passage, and a slur keeps the units under it in
//   one. Whatever overlaps nothing goes in the first voice, so a melody doesn't change voices.
// - Within a passage, each unit goes to a voice that's silent when it starts, or where it only
//   overlaps the note before as legato playing does; to the nearest in pitch, if there are
//   several; or else to a new voice. The voices are then in order of pitch, highest first.
// - A passage stays in the first voice, to be written as tied chords, if it would need more voices
//   than there's room for, or if a slur would start in one voice and end in another.
//
internal struct ExportVoiceSplitter {
}

// MARK: -

extension ExportVoiceSplitter {

    // MARK: Internal Type Methods

    // The notes of each voice, from the first: at most `limit` voices, and at least one.
    internal static func voices(of noteTable: NoteTable<ScoreTime, Pitch>,
                                limit: Int) -> [Set<NoteID>] {
        let units = Unit.units(of: noteTable)
        let slurStarts = _slurStarts(units)
        var voices: [Set<NoteID>] = [[]]

        for passage in _passages(units, slurStarts: slurStarts) {
            let lines = _lines(units, in: passage, slurStarts: slurStarts, limit: limit) ?? [Array(passage)]

            for (index, line) in lines.enumerated() {
                if index == voices.count {
                    voices.append([])
                }

                voices[index].formUnion(line.flatMap { units[$0].noteIDs })
            }
        }

        return voices
    }

    // MARK: Private Type Methods

    // How far `unit` is in pitch from the last unit of `line`.
    private static func _distance(_ unit: Unit,
                                  _ line: [Int],
                                  _ units: [Unit]) -> Double {
        line.last.map { abs(units[$0].height - unit.height) } ?? 0
    }

    // Whether `unit` can follow `earlier`, which still sounds when it starts, in one voice: each
    // outlasts the other at one end, and they share less than a quarter of the shorter, as
    // when a player holds a note slightly into the next. Written voices overlap by more.
    private static func _isLegato(_ unit: Unit,
                                  after earlier: Unit) -> Bool {
        guard earlier.attack < unit.attack,
              earlier.end < unit.end
        else { return false }

        let overlap = earlier.end.numberValue - unit.attack.numberValue

        return overlap * 4 < min(earlier.length, unit.length)
    }

    // The units of one passage, by index, divided into lines, highest first; `nil` if it has to
    // stay in one voice.
    private static func _lines(_ units: [Unit],
                               in passage: Range<Int>,
                               slurStarts: [Int: [Int]],
                               limit: Int) -> [[Int]]? {
        var lines: [[Int]] = []
        var sounding: [[Int]] = []
        var lineOfUnit: [Int: Int] = [:]

        for index in passage {
            let unit = units[index]

            for line in lines.indices {
                sounding[line].removeAll { units[$0].end <= unit.attack }
            }

            let free = lines.indices.filter { line in
                sounding[line].allSatisfy { _isLegato(unit, after: units[$0]) }
            }
            let starts = slurStarts[index] ?? []
            let line: Int

            if let slurLine = starts.first.flatMap({ lineOfUnit[$0] }), free.contains(slurLine) {
                line = slurLine
            } else if let nearest = free.min(by: { _distance(unit, lines[$0], units) < _distance(unit, lines[$1], units) }) {
                line = nearest
            } else if lines.count < limit {
                line = lines.count
                lines.append([])
                sounding.append([])
            } else {
                return nil
            }

            guard starts.allSatisfy({ lineOfUnit[$0] == line })
            else { return nil }

            lines[line].append(index)
            sounding[line].append(index)
            lineOfUnit[index] = line
        }

        let heights = lines.map { line in line.reduce(0) { $0 + units[$1].height } / Double(line.count) }

        return lines.indices.sorted { (-heights[$0], $0) < (-heights[$1], $1) }.map { lines[$0] }
    }

    // Runs of `units` with no moment between them where nothing sounds and no slur is open.
    private static func _passages(_ units: [Unit],
                                  slurStarts: [Int: [Int]]) -> [Range<Int>] {
        var lastUnderSlur: [Int: Int] = [:]

        for (end, starts) in slurStarts {
            for start in starts {
                lastUnderSlur[start] = max(lastUnderSlur[start] ?? end, end)
            }
        }

        var passages: [Range<Int>] = []
        var first = 0
        var end = ScoreTime.zero
        var last = 0

        for (index, unit) in units.enumerated() {
            if index > last, unit.attack >= end {
                passages.append(first..<index)
                first = index
            }

            end = max(end, unit.end)
            last = max(last, index, lastUnderSlur[index] ?? index)
        }

        return units.isEmpty ? [] : passages + [first..<units.count]
    }

    // The units each slur that ends on a unit starts on, by the index of the one it ends on. Slurs
    // with a number pair by it, and those without nest. Those ending at a time pair before any
    // that start there.
    private static func _slurStarts(_ units: [Unit]) -> [Int: [Int]] {
        var open: [String: [Int]] = [:]
        var starts: [Int: [Int]] = [:]
        var index = 0

        while index < units.count {
            let next = units[index...].firstIndex { $0.attack > units[index].attack } ?? units.count

            for end in index..<next {
                for slur in units[end].endingSlurs {
                    if let start = open[slur]?.popLast() {
                        starts[end, default: []].append(start)
                    }
                }
            }

            for start in index..<next {
                for slur in units[start].startingSlurs {
                    open[slur, default: []].append(start)
                }
            }

            index = next
        }

        return starts
    }
}

// MARK: - Sendable

extension ExportVoiceSplitter: Sendable {
}
