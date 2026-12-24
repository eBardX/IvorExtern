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
// A change written in words is a hairpin that ends at the next level, hairpin or words on its
// staff. A mark that names no level doesn't end it, or stop a hairpin: it's entered at the level
// the hairpin has reached by then. Words where there's a hairpin already say nothing more.
//
// A level that a hairpin starts from or ends at with no mark to say so is entered with an empty
// `dynamicMark`, so that an exporter needn't write a mark the score never had.
//
// The level in force is tracked per staff, a staff with no level of its own having the one
// marked for no staff in particular, and only marks on a hairpin's own staff can be its target.
internal struct DynamicMapBuilder {

    // MARK: Internal Initializers

    internal init(events: [DynamicEvent]) {
        self.events = Self.resolvingWords(events)
    }

    // MARK: Private Instance Properties

    private let events: [DynamicEvent]

    private var dynamicMap = DynamicMap<ScoreTime>()
    private var hairpins: [Hairpin] = []
    private var innerTexts: [(time: ScoreTime, text: String)] = []
    private var lastLevel: Dynamic = DynamicMap<ScoreTime>.defaultDynamic
    private var levels: [UInt?: Dynamic] = [:]
}

// MARK: -

extension DynamicMapBuilder {

    // MARK: Internal Type Properties

    // How long after a hairpin's stop a mark can still be its target: a quarter note.
    internal static let reach = ScoreDuration(Number(numerator: 1, denominator: 4))

    // MARK: Internal Type Methods

    // Where a hairpin from `level` ends with no mark to say. A level already beyond the last
    // standard one in its direction stays where it is.
    internal static func bareTarget(from level: Dynamic,
                                    direction: DynamicEvent.Direction) -> Dynamic {
        switch direction {
        case .crescendo:
            scale.first { _decibels(from: level, to: $0) >= minimumChange } ?? max(level, .ffff)

        case .diminuendo:
            scale.last { _decibels(from: $0, to: level) >= minimumChange } ?? min(level, .pppp)
        }
    }

    internal static func dynamicMap(of events: [DynamicEvent]) -> DynamicMap<ScoreTime> {
        var builder = Self(events: events)

        return builder._build()
    }

    // MARK: Private Type Properties

    // The least a bare hairpin changes the level by, in decibels.
    private static let minimumChange = 4.0

    // The ten standard levels, in rising order.
    private static let scale: [Dynamic] = [.pppp, .ppp, .pp, .p, .mp, .mf, .f, .ff, .fff, .ffff]

    // MARK: Private Type Methods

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

    private static func _markExtras(_ text: String) -> Extras {
        Extras(elements: [Extra(name: Extra.dynamicMark.name,
                                values: [.string(text)])])
    }

    // MARK: Private Instance Methods

    private mutating func _build() -> DynamicMap<ScoreTime> {
        var times: Set<ScoreTime> = []

        for event in events {
            times.insert(event.scoreTime)

            if case let .hairpin(_, end, _) = event.kind {
                times.insert(end)
            }
        }

        let eventsByTime = Dictionary(grouping: events, by: \.scoreTime)

        for time in times.sorted() {
            let events = eventsByTime[time] ?? []

            _endHairpins(at: time)

            events.forEach { _mark($0) }
            events.forEach { _startHairpin($0) }
        }

        for (time, text) in innerTexts {
            _insert(dynamicMap[time],
                    at: time,
                    extras: Self._markExtras(text))
        }

        return dynamicMap
    }

    // Every target is worked out before any is in force, so that a hairpin written twice, once
    // for each of two voices, isn't climbed twice.
    private mutating func _endHairpins(at time: ScoreTime) {
        let ended = hairpins.filter { $0.end == time }.map { (hairpin: $0, mark: _targetMark(of: $0)) }

        hairpins.removeAll { $0.end == time }

        for (hairpin, mark) in ended {
            let target = mark ?? Self.bareTarget(from: hairpin.level, direction: hairpin.direction)

            _insert(target,
                    at: time,
                    extras: mark == nil ? Self._markExtras("") : nil)

            levels[hairpin.staff] = target
        }
    }

    // Whether a mark on `markedStaff` sets the level in force on `staff`.
    private func _follows(_ markedStaff: UInt?,
                          staff: UInt?) -> Bool {
        markedStaff == staff || (markedStaff == nil && levels[staff] == nil)
    }

    private mutating func _insert(_ dynamic: Dynamic,
                                  at time: ScoreTime,
                                  extras: Extras? = nil) {
        dynamicMap.insert(time: time,
                          dynamic: dynamic,
                          extras: extras)

        lastLevel = dynamic
    }

    private func _level(on staff: UInt?) -> Dynamic {
        levels[staff] ?? levels[nil] ?? DynamicMap<ScoreTime>.defaultDynamic
    }

    private mutating func _mark(_ event: DynamicEvent) {
        switch event.kind {
        case .hairpin,
             .words:
            break

        case let .mark(dynamic, text):
            _step(to: dynamic,
                  at: event.scoreTime,
                  extras: text.map(Self._markExtras))

            levels[event.staff] = dynamic

            for index in hairpins.indices where _follows(event.staff, staff: hairpins[index].staff) {
                hairpins[index].level = dynamic
            }

        case let .text(text):
            if hairpins.isEmpty {
                _insert(lastLevel,
                        at: event.scoreTime,
                        extras: Self._markExtras(text))
            } else {
                innerTexts.append((event.scoreTime, text))
            }
        }
    }

    private mutating func _startHairpin(_ event: DynamicEvent) {
        guard case let .hairpin(direction, end, words) = event.kind,
              end > event.scoreTime
        else { return }

        let level = _level(on: event.staff)

        if level != lastLevel {
            _step(to: level, at: event.scoreTime)
        } else if dynamicMap.last?.time != event.scoreTime {
            _insert(level,
                    at: event.scoreTime,
                    extras: Self._markExtras(""))
        }

        if let words {
            _writeWords(words)
        }

        hairpins.append(Hairpin(direction: direction,
                                end: end,
                                staff: event.staff,
                                level: level))
    }

    // An instant change: the level before it, then the new one, so that the map doesn't glide
    // there from the last entry. An entry already there has the level before it.
    private mutating func _step(to dynamic: Dynamic,
                                at time: ScoreTime,
                                extras: Extras? = nil) {
        if time != .zero, dynamicMap.last?.time != time {
            _insert(lastLevel, at: time)
        }

        _insert(dynamic,
                at: time,
                extras: extras)
    }

    // The level of the mark that `hairpin` leads to, or `nil` if it's bare.
    private func _targetMark(of hairpin: Hairpin) -> Dynamic? {
        let staffEvents = events.filter { $0.staff == hairpin.staff && $0.scoreTime >= hairpin.end }
        var limit = hairpin.end + Self.reach
        var marks: [(time: ScoreTime, dynamic: Dynamic)] = []

        for event in staffEvents {
            switch event.kind {
            case let .hairpin(_, end, _):
                if end > event.scoreTime {
                    limit = min(limit, event.scoreTime)
                }

            case let .mark(dynamic, _):
                marks.append((event.scoreTime, dynamic))

            case .text,
                 .words:
                break
            }
        }

        guard let first = marks.map(\.time).min(),
              first <= limit
        else { return nil }

        return marks.first { $0.time == first && Self._isTarget($0.dynamic, of: hairpin) }?.dynamic
    }

    // Adds the words of a hairpin that starts at the last entry to it.
    private mutating func _writeWords(_ words: String) {
        guard let entry = dynamicMap.last
        else { return }

        let elements = (entry.extras?.elements ?? []).filter { $0.name != Extra.dynamicWords.name }

        dynamicMap.update(entryID: entry.entryID,
                          dynamic: entry.dynamic,
                          extras: Extras(elements: elements + [Extra(name: Extra.dynamicWords.name,
                                                                     values: [.string(words)])]))
    }
}
