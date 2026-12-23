// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

private import IvorGMN
private import IvorModel
private import XestiNumbers
private import XestiTools

extension Guido.Importer {

    // MARK: Internal Nested Types

    // Makes a work's `TempoMap` from every voice's `\tempo` tags and gradual
    // changes.
    //
    // A numbered `\tempo` is an instant change, a step: the tempo before it is
    // inserted again at its time, or else the map would ramp to it. A gradual
    // change is a ramp: the tempo it starts from at its start, and its target
    // at its end. The target is the first of these that goes the change's way:
    //
    // 1. the next numbered `\tempo`, if no note is attacked between the
    //    change's end and it;
    // 2. the tempo the change's own `after` text names;
    // 3. three quarters of the starting tempo for a ritardando, or four thirds
    //    for an accelerando.
    //
    // One that goes the other way is where the music goes next: a `\tempo` of
    // ♩ = 120 after a ritardando from it is an "a tempo".
    //
    // The target holds until the next `\tempo`. One that's only words returns
    // to the tempo from before the change, or before the first of several in a
    // row, and means nothing with no change to return from.
    internal struct TempoMapBuilder {

        // MARK: Internal Initializers

        internal init(events: [TempoEvent],
                      changes: [TempoChange],
                      attacks: [ScoreTime]) {
            self.attacks = attacks
            self.changes = Self._separate(changes)
            self.events = events.enumerated()
                .sorted { ($0.element.scoreTime, $0.offset) < ($1.element.scoreTime, $1.offset) }
                .map(\.element)
        }

        // MARK: Private Instance Properties

        private let attacks: [ScoreTime]
        private let changes: [TempoChange]

        private var events: [TempoEvent]
        private var isMarked = true
        private var last: (scoreTime: ScoreTime, tempo: Tempo)?
        private var returnTempo: Tempo?
        private var tempo: Tempo = .default
        private var tempoMap = TempoMap()
    }
}

// MARK: -

extension Guido.Importer.TempoMapBuilder {

    // MARK: Internal Instance Methods

    internal mutating func build() -> TempoMap {
        for change in changes {
            while let event = events.first, event.scoreTime <= change.start {
                _step(events.removeFirst())
            }

            _ramp(change)
        }

        for event in events {
            _step(event)
        }

        return tempoMap
    }

    // MARK: Private Type Methods

    private static func _isTarget(_ tempo: Tempo,
                                  of direction: GMNTempoChange.Direction,
                                  from start: Tempo) -> Bool {
        switch direction {
        case .accelerando:
            tempo.numberValue > start.numberValue

        case .ritardando:
            tempo.numberValue < start.numberValue
        }
    }

    // The changes in time order, without empty ones and any that starts inside
    // another, such as the same change written in a second voice. Of those that
    // start together, the longest is kept, and one that names its target before
    // one that doesn't.
    private static func _separate(_ changes: [Guido.Importer.TempoChange]) -> [Guido.Importer.TempoChange] {
        var result: [Guido.Importer.TempoChange] = []
        let sorted = changes.filter { $0.start < $0.end }.sorted { lhs, rhs in
            guard lhs.start == rhs.start
            else { return lhs.start < rhs.start }

            guard lhs.end == rhs.end
            else { return lhs.end > rhs.end }

            return lhs.after != nil && rhs.after == nil
        }

        for change in sorted where result.last.map({ $0.end <= change.start }) ?? true {
            result.append(change)
        }

        return result
    }

    // MARK: Private Instance Methods

    private mutating func _insert(_ tempo: Tempo,
                                  at scoreTime: ScoreTime,
                                  text: String? = nil) {
        tempoMap.insert(scoreTime: scoreTime,
                        tempo: tempo,
                        extras: text.map { Extras(elements: [Extra(name: Extra.tempoText.name, values: [.string($0)])]) })

        last = (scoreTime, tempo)
        self.tempo = tempo
    }

    private mutating func _ramp(_ change: Guido.Importer.TempoChange) {
        let start = tempo

        // A numbered `\tempo` inside the span ends it there; words inside it
        // ("poco a poco") mean nothing here.
        let end = events.first { $0.tempo != nil && $0.scoreTime < change.end }?.scoreTime ?? change.end

        events.removeAll { $0.scoreTime < end }

        if isMarked || returnTempo == nil {
            returnTempo = start
        }

        _restate(at: change.start)

        if let next = events.first,
           let nextTempo = next.tempo,
           Self._isTarget(nextTempo, of: change.direction, from: start),
           !attacks.contains(where: { end <= $0 && $0 < next.scoreTime }) {
            let isAtEnd = next.scoreTime == end

            _insert(nextTempo, at: end, text: isAtEnd ? next.text : nil)

            if isAtEnd {
                events.removeFirst()
            }

            isMarked = true
        } else if let after = change.after,
                  Self._isTarget(after, of: change.direction, from: start) {
            _insert(after, at: end)

            isMarked = false
        } else {
            let factor = switch change.direction {
            case .accelerando:
                Number(numerator: 4, denominator: 3)

            case .ritardando:
                Number(numerator: 3, denominator: 4)
            }

            _insert(Tempo(rate: start.rate * factor, unit: start.unit) ?? start, at: end)

            isMarked = false
        }
    }

    // Inserts the tempo in force again at `scoreTime`, unless the map already
    // has it there, so that what follows starts from it.
    private mutating func _restate(at scoreTime: ScoreTime) {
        if last.map({ $0 != (scoreTime, tempo) }) ?? true {
            _insert(tempo, at: scoreTime)
        }
    }

    private mutating func _step(_ event: Guido.Importer.TempoEvent) {
        guard let next = event.tempo ?? returnTempo
        else { return }

        // A `\tempo` that only states where a change has just arrived still
        // has a tempo to return to.
        if event.tempo != tempo {
            returnTempo = nil
        }

        if event.scoreTime != .zero, next != tempo {
            _restate(at: event.scoreTime)
        }

        if event.text != nil || next != tempo || last == nil {
            _insert(next, at: event.scoreTime, text: event.text)
        }

        isMarked = true
    }
}
