// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

private import Foundation
private import XestiNumbers
private import XestiTools

// Makes a `DynamicMap` of the marks and hairpins an importer read, for every format.
//
// A hairpin says which way to go, but not how far. Where it ends is worked out here, with every
// event known, rather than as the walk reaches its stop:
//
// 1. An explicit mark wins, if it's the first one at the stop or within a quarter note after it
//    and lies in the hairpin's direction. The ramp reaches that level at the stop and holds it.
//    The quarter note is for engravers who stop a hairpin just short of the mark it leads to; it
//    doesn't reach past the start of the next hairpin, which such a mark belongs to.
// 2. Otherwise the hairpin is bare, and ends at the nearest standard level at least
//    `minimumChange` away in its direction, or at the last one.
//
// At one beat, hairpins end first, then marks take effect, then hairpins start, whatever order
// the file has them in: files put a mark on either side of the hairpin it goes with.
//
// The level in force is tracked per staff, a staff with no level of its own having the one
// marked for no staff in particular, and only marks on a hairpin's own staff can be its target.
internal struct DynamicMapBuilder {

    // MARK: Internal Initializers

    internal init(events: [DynamicEvent]) {
        self.events = events
    }

    // MARK: Private Instance Properties

    private let events: [DynamicEvent]

    private var dynamicMap = DynamicMap<BeatTime>()
    private var hairpins: [Hairpin] = []
    private var lastLevel: Dynamic = DynamicMap<BeatTime>.defaultDynamic
    private var levels: [UInt?: Dynamic] = [:]
}

// MARK: -

extension DynamicMapBuilder {

    // MARK: Internal Type Methods

    internal static func dynamicMap(of events: [DynamicEvent]) -> DynamicMap<BeatTime> {
        var builder = Self(events: events)

        return builder._build()
    }

    // MARK: Private Type Properties

    // The least a bare hairpin changes the level by, in decibels.
    private static let minimumChange = 4.0

    // How long after a hairpin's stop a mark can still be its target: a quarter note.
    private static let reach = BeatDuration(Number(numerator: 1, denominator: 4))

    // The ten standard levels, in rising order.
    private static let scale: [Dynamic] = [.pppp, .ppp, .pp, .p, .mp, .mf, .f, .ff, .fff, .ffff]

    // MARK: Private Type Methods

    // Where a hairpin from `level` ends with no mark to say. A level already beyond the last
    // standard one in its direction stays where it is.
    private static func _bareTarget(from level: Dynamic,
                                    direction: DynamicEvent.Direction) -> Dynamic {
        switch direction {
        case .crescendo:
            scale.first { _decibels(from: level, to: $0) >= minimumChange } ?? max(level, .ffff)

        case .diminuendo:
            scale.last { _decibels(from: $0, to: level) >= minimumChange } ?? min(level, .pppp)
        }
    }

    // As velocity and expression are played: 40·log₁₀ of the ratio between the levels.
    private static func _decibels(from start: Dynamic,
                                  to end: Dynamic) -> Double {
        guard start != end
        else { return 0 }

        return 40 * log10(end.doubleValue / start.doubleValue)
    }

    private static func _isTarget(_ dynamic: Dynamic,
                                  of hairpin: Hairpin) -> Bool {
        switch hairpin.direction {
        case .crescendo:
            dynamic > hairpin.level

        case .diminuendo:
            dynamic < hairpin.level
        }
    }

    // MARK: Private Instance Methods

    private mutating func _build() -> DynamicMap<BeatTime> {
        var times: Set<BeatTime> = []

        for event in events {
            times.insert(event.beatTime)

            if case let .hairpin(_, end) = event.kind {
                times.insert(end)
            }
        }

        let eventsByTime = Dictionary(grouping: events, by: \.beatTime)

        for time in times.sorted() {
            let events = eventsByTime[time] ?? []

            _endHairpins(at: time)

            events.forEach { _mark($0) }
            events.forEach { _startHairpin($0) }
        }

        return dynamicMap
    }

    // Every target is worked out before any is in force, so that a hairpin written twice, once
    // for each of two voices, isn't climbed twice.
    private mutating func _endHairpins(at time: BeatTime) {
        let ended = hairpins.filter { $0.end == time }.map { (staff: $0.staff, target: _target(of: $0)) }

        hairpins.removeAll { $0.end == time }

        for (staff, target) in ended {
            _insert(target, at: time)
            levels[staff] = target
        }
    }

    // Whether a mark on `markedStaff` sets the level in force on `staff`.
    private func _follows(_ markedStaff: UInt?,
                          staff: UInt?) -> Bool {
        markedStaff == staff || (markedStaff == nil && levels[staff] == nil)
    }

    private mutating func _insert(_ dynamic: Dynamic,
                                  at time: BeatTime,
                                  extras: Extras? = nil) {
        dynamicMap.insert(time: time,
                          dynamic: dynamic,
                          extras: extras)

        lastLevel = dynamic
    }

    private func _level(on staff: UInt?) -> Dynamic {
        levels[staff] ?? levels[nil] ?? DynamicMap<BeatTime>.defaultDynamic
    }

    private mutating func _mark(_ event: DynamicEvent) {
        switch event.kind {
        case .hairpin:
            break

        case let .mark(dynamic):
            _step(to: dynamic, at: event.beatTime)

            levels[event.staff] = dynamic

            for index in hairpins.indices where _follows(event.staff, staff: hairpins[index].staff) {
                hairpins[index].level = dynamic
            }

        case let .text(text):
            _insert(lastLevel,
                    at: event.beatTime,
                    extras: Extras(elements: [Extra(name: Extra.dynamicMark.name,
                                                    values: [.string(text)])]))
        }
    }

    private mutating func _startHairpin(_ event: DynamicEvent) {
        guard case let .hairpin(direction, end) = event.kind,
              end > event.beatTime
        else { return }

        let level = _level(on: event.staff)

        if level != lastLevel {
            _step(to: level, at: event.beatTime)
        } else if dynamicMap.last?.time != event.beatTime {
            _insert(level, at: event.beatTime)
        }

        hairpins.append(Hairpin(direction: direction,
                                end: end,
                                staff: event.staff,
                                level: level))
    }

    // An instant change: the level before it, then the new one, so that the map doesn't glide
    // there from the last entry.
    private mutating func _step(to dynamic: Dynamic,
                                at time: BeatTime) {
        if time != .zero {
            _insert(lastLevel, at: time)
        }

        _insert(dynamic, at: time)
    }

    private func _target(of hairpin: Hairpin) -> Dynamic {
        let staffEvents = events.filter { $0.staff == hairpin.staff && $0.beatTime >= hairpin.end }
        var limit = hairpin.end + Self.reach
        var marks: [(time: BeatTime, dynamic: Dynamic)] = []

        for event in staffEvents {
            switch event.kind {
            case let .hairpin(_, end):
                if end > event.beatTime {
                    limit = min(limit, event.beatTime)
                }

            case let .mark(dynamic):
                marks.append((event.beatTime, dynamic))

            case .text:
                break
            }
        }

        if let first = marks.map(\.time).min(),
           first <= limit,
           let mark = marks.first(where: { $0.time == first && Self._isTarget($0.dynamic, of: hairpin) }) {
            return mark.dynamic
        }

        return Self._bareTarget(from: hairpin.level,
                                direction: hairpin.direction)
    }
}
