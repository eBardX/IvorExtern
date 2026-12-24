// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

private import IvorTiming

// Laying a voice out for a `RepeatPlan`, and walking it in the plan's order.
extension Guido.Importer.Walker {

    // MARK: Internal Instance Methods

    // Whether `voice` has a repeat mark that `repeatItems(_:)` reads.
    internal func hasRepeatMark(_ voice: Guido.Voice) -> Bool {
        Self._hasMark(_contents(voice.symbols, inProgressVariableNames: []))
    }

    // `voice` laid out flat, as far as its repeat marks need: the body of a tag, or a `$variable`,
    // that holds one is laid out in its place, if the tag means nothing for its notes. A mark in
    // the body of any other tag isn't read. The body of a `\repeatEnd` is played before it closes.
    internal func repeatItems(_ voice: Guido.Voice) throws(Guido.Error) -> [Guido.Importer.RepeatItem] {
        var context = Guido.Importer.Context()
        var items: [Guido.Importer.RepeatItem] = []

        for content in _contents(voice.symbols, inProgressVariableNames: []) {
            let start = context.currentScoreTime
            let lastDuration = context.lastDuration
            let lastOctave = context.lastOctave

            if case let .symbol(symbol) = content {
                try walk([symbol], &context)
            }

            items.append(Guido.Importer.RepeatItem(content: content,
                                                   start: start,
                                                   hasLength: context.currentScoreTime > start,
                                                   lastDuration: lastDuration,
                                                   lastOctave: lastOctave))
        }

        return items
    }

    // Walks a voice's `items` in `plan`'s order. One that's shorter than the others in a region
    // waits for them.
    internal func walk(_ items: [Guido.Importer.RepeatItem],
                       plan: Guido.Importer.RepeatPlan,
                       _ context: inout Guido.Importer.Context) throws(Guido.Error) {
        let ranges = plan.ranges(in: items)

        for (index, region) in plan.order.enumerated() {
            let range = ranges[region]
            let start = context.currentScoreTime

            if let first = items[range].first {
                context.lastDuration = first.lastDuration
                context.lastOctave = first.lastOctave
            }

            for item in items[range] {
                switch item.content {
                case .mark(.close),
                     .mark(.open):
                    Self.startBar(&context)

                case .mark:
                    break

                case let .symbol(symbol):
                    try walk([symbol], &context)
                }
            }

            guard index + 1 < plan.order.count,
                  region < plan.regionStarts.count
            else { continue }

            let regionStart = region == 0 ? .zero : plan.regionStarts[region - 1]
            let end = start + (plan.regionStarts[region] - regionStart)

            context.currentScoreTime = max(context.currentScoreTime, end)

            if plan.leaps.contains(index) {
                Self.startBar(&context)
            }
        }
    }

    // MARK: Private Type Methods

    private static func _hasMark(_ contents: [Guido.Importer.RepeatItem.Content]) -> Bool {
        contents.contains {
            if case .mark = $0 { true } else { false }
        }
    }

    // Whether the walk reads a tag's body as if the tag weren't there.
    private static func _isWrapper(_ tag: GMNTag) -> Bool {
        switch tag {
        case .accolade,
             .arpeggio,
             .articulation,
             .breathMark,
             .clef,
             .cue,
             .dynamicRamp,
             .fingering,
             .grace,
             .ornament,
             .pedal,
             .slur,
             .staff,
             .tempo,
             .tempoChange,
             .text,
             .tie,
             .tremolo:
            false

        default:
            true
        }
    }

    // MARK: Private Instance Methods

    private func _contents(_ symbols: [GMNSymbol],
                           inProgressVariableNames: Set<GMNVariable.Name>) -> [Guido.Importer.RepeatItem.Content] {
        symbols.flatMap { symbol -> [Guido.Importer.RepeatItem.Content] in
            switch symbol {
            case let .tag(.jump(jump)):
                return [.mark(.jump(jump.kind))]

            case let .tag(.repeatMark(mark)):
                return mark.kind == .begin
                    ? [.mark(.open)]
                    : _contents(mark.body, inProgressVariableNames: inProgressVariableNames) + [.mark(.close)]

            case let .tag(.volta(volta)):
                let start: Guido.Importer.RepeatItem.Content = .mark(.endingStart(Guido.Importer.RepeatItem.Mark.endingNumbers(in: volta.mark)))

                return switch volta.span {
                case .begin:
                    [start]

                case .end:
                    [.mark(.endingEnd)]

                case .whole:
                    [start] + _contents(volta.body, inProgressVariableNames: inProgressVariableNames) + [.mark(.endingEnd)]
                }

            case let .tag(tag) where !tag.body.isEmpty && Self._isWrapper(tag):
                let contents = _contents(tag.body, inProgressVariableNames: inProgressVariableNames)

                return Self._hasMark(contents) ? contents : [.symbol(symbol)]

            case let .variable(name) where !inProgressVariableNames.contains(name):
                let contents = _contents(expandedSymbols(name), inProgressVariableNames: inProgressVariableNames.union([name]))

                return Self._hasMark(contents) ? contents : [.symbol(symbol)]

            default:
                return [.symbol(symbol)]
            }
        }
    }
}
