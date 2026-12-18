// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

private import XestiTools

// What a dynamic map's entries say, for an exporter whose format writes
// marks and hairpins rather than entries, per the module-wide positional
// convention: entries at the *same* time are an instantaneous step, and
// two entries at *different* times and levels are a ramp.
internal enum DynamicShape {
    case mark(time: BeatTime, dynamic: Dynamic, mark: String?)
    case ramp(start: BeatTime, startDynamic: Dynamic, end: BeatTime, endDynamic: Dynamic)
}

// MARK: -

extension DynamicShape {

    // MARK: Internal Type Methods

    // Entries at one time are looked at together, and the last of them (a
    // chord's velocities may make more than two) is the level from then on.
    // It starts a ramp if the next entry is at another level; the ramp
    // carries the level at its start, so a step to that level is no mark of
    // its own. Otherwise it's a mark, unless it only repeats the level
    // already in effect. An entry's literal text is always a mark. A ramp's
    // end is looked at again, since a step or another ramp may start there.
    internal static func shapes(of dynamicMap: DynamicMap<BeatTime>) -> [Self] {
        let entries = Array(dynamicMap)
        var shapes: [Self] = []
        var level: Dynamic?

        for (index, entry) in entries.enumerated() {
            let next = index + 1 < entries.count ? entries[index + 1] : nil

            guard next?.time != entry.time
            else { continue }

            let mark = stringValue(entry.extras, .dynamicMark)
            let rampEnd = next.flatMap { $0.dynamic == entry.dynamic ? nil : $0 }

            if mark != nil || (rampEnd == nil && entry.dynamic != level) {
                shapes.append(.mark(time: entry.time, dynamic: entry.dynamic, mark: mark))
            }

            if let rampEnd {
                shapes.append(.ramp(start: entry.time,
                                    startDynamic: entry.dynamic,
                                    end: rampEnd.time,
                                    endDynamic: rampEnd.dynamic))
            }

            level = rampEnd?.dynamic ?? entry.dynamic
        }

        return shapes
    }
}
