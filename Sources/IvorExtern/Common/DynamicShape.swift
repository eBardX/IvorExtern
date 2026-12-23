// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

private import XestiNumbers
private import XestiTools

// What a dynamic map's entries say, for an exporter whose format writes
// marks and hairpins rather than entries, per the module-wide positional
// convention: entries at the *same* time are an instantaneous step, and
// two entries at *different* times and levels are a ramp.
internal enum DynamicShape {
    case mark(time: ScoreTime, dynamic: Dynamic, mark: String?)
    case ramp(Ramp)
}

// MARK: -

extension DynamicShape {

    // MARK: Internal Type Properties

    // The levels that a mark names.
    internal static let namedLevels: [String: Dynamic] = ["f": .f,
                                                          "ff": .ff,
                                                          "fff": .fff,
                                                          "ffff": .ffff,
                                                          "mf": .mf,
                                                          "mp": .mp,
                                                          "p": .p,
                                                          "pp": .pp,
                                                          "ppp": .ppp,
                                                          "pppp": .pppp]

    // MARK: Internal Type Methods

    // Entries at one time are looked at together, and the last of them (a
    // chord's velocities may make more than two) is the level from then on.
    // It starts a ramp if the next entry is at another level; the ramp has
    // the mark for the level at its start, so a step to that level is no mark
    // of its own. Otherwise it's a mark, unless it only repeats the level
    // already written. An entry's literal text is always a mark, except the
    // name of a level (`p`) on an entry at one of the named levels: that
    // entry's level has been changed since, and says what to write. A ramp's
    // end is looked at again, since a step or another ramp may start there.
    //
    // An entry with an empty mark (see `DynamicMapBuilder`) is at a level the
    // score had no mark for. It's given one only if its level has been changed
    // since, and isn't the one that reading the score again would give it.
    //
    // Every literal text at one time is a mark (`sf` and `p` on one note), and
    // so is the level they're at, if it has an entry of its own there.
    //
    // A mark that names no level doesn't end a ramp it's in the middle of, as
    // long as its entry is still at the level the ramp has there.
    internal static func shapes(of dynamicMap: DynamicMap<ScoreTime>) -> [Self] {
        let entries = Array(dynamicMap)
        var shapes: [Self] = []
        var level = DynamicMap<ScoreTime>.defaultDynamic
        var isWritten = false
        var innerEnd: ScoreTime?

        for (index, entry) in entries.enumerated() {
            let mark = _markText(entry)

            guard index + 1 == entries.count || entries[index + 1].time != entry.time
            else {
                if let mark {
                    shapes.append(.mark(time: entry.time, dynamic: entry.dynamic, mark: mark))
                }

                continue
            }

            if let end = innerEnd, entry.time < end {
                shapes.append(.mark(time: entry.time, dynamic: entry.dynamic, mark: mark))
                continue
            }

            let next = _rampEnd(from: index, in: entries)
            let needsMark = entry.dynamic != level || (!isWritten && mark == nil && !_isUnmarked(entry))
            let rampEnd = next.flatMap { $0.dynamic == entry.dynamic ? nil : $0 }

            if mark != nil, needsMark, _hasMarkedLevel(at: index, in: entries) {
                shapes.append(.mark(time: entry.time, dynamic: entry.dynamic, mark: nil))
            }

            if mark != nil || (rampEnd == nil && needsMark) {
                shapes.append(.mark(time: entry.time, dynamic: entry.dynamic, mark: mark))
            }

            isWritten = isWritten || mark != nil || needsMark
            level = entry.dynamic

            if let rampEnd {
                let direction: DynamicEvent.Direction = rampEnd.dynamic > level ? .crescendo : .diminuendo
                let isBare = _isUnmarked(rampEnd)
                    && rampEnd.dynamic == DynamicMapBuilder.bareTarget(from: level, direction: direction)

                shapes.append(.ramp(Ramp(direction: direction,
                                         end: rampEnd.time,
                                         endMark: isBare ? nil : rampEnd.dynamic,
                                         start: entry.time,
                                         startMark: needsMark ? level : nil,
                                         words: _words(entry, direction: direction))))

                innerEnd = rampEnd.time
                isWritten = !isBare
                level = rampEnd.dynamic
            }
        }

        return shapes
    }

    // MARK: Private Type Methods

    // Whether the level of the entry at `index`, which has a literal text, was
    // marked just before it, at the same time.
    private static func _hasMarkedLevel(at index: Int,
                                        in entries: [DynamicMap<ScoreTime>.Entry]) -> Bool {
        guard index > 0
        else { return false }

        let previous = entries[index - 1]

        return previous.time == entries[index].time
            && previous.dynamic == entries[index].dynamic
            && _markText(previous) == nil
            && !_isUnmarked(previous)
    }

    private static func _isUnmarked(_ entry: DynamicMap<ScoreTime>.Entry) -> Bool {
        stringValue(entry.extras, .dynamicMark)?.isEmpty == true
    }

    private static func _markText(_ entry: DynamicMap<ScoreTime>.Entry) -> String? {
        guard let text = stringValue(entry.extras, .dynamicMark),
              !text.isEmpty
        else { return nil }

        return namedLevels[text] != nil && namedLevels.values.contains(entry.dynamic) ? nil : text
    }

    // The entry after the one at `index`, past any that only hold a mark in the middle of the
    // ramp to it.
    private static func _rampEnd(from index: Int,
                                 in entries: [DynamicMap<ScoreTime>.Entry]) -> DynamicMap<ScoreTime>.Entry? {
        guard index + 1 < entries.count
        else { return nil }

        let start = entries[index]
        var end = index + 1

        while end + 1 < entries.count,
              entries[end + 1].time > entries[end].time,
              _markText(entries[end]) != nil {
            end += 1
        }

        var ramp = DynamicMap<ScoreTime>()

        ramp.insert(time: start.time, dynamic: start.dynamic)
        ramp.insert(time: entries[end].time, dynamic: entries[end].dynamic)

        let isRamp = start.dynamic != entries[end].dynamic
            && entries[(index + 1)..<end].allSatisfy { abs(ramp[$0.time].doubleValue - $0.dynamic.doubleValue) < 0.005 }

        return isRamp ? entries[end] : entries[index + 1]
    }

    // The words `entry` starts a ramp with, unless they no longer say which way it goes.
    private static func _words(_ entry: DynamicMap<ScoreTime>.Entry,
                               direction: DynamicEvent.Direction) -> String? {
        stringValue(entry.extras, .dynamicWords).flatMap { DynamicWords($0)?.direction == direction ? $0 : nil }
    }
}
