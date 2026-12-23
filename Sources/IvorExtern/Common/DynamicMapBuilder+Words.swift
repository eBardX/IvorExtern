// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

private import XestiNumbers

extension DynamicMapBuilder {

    // MARK: Internal Type Methods

    // `events` with each change written in words as a hairpin.
    internal static func resolvingWords(_ events: [DynamicEvent]) -> [DynamicEvent] {
        var result: [DynamicEvent] = []

        for (index, event) in events.enumerated() {
            guard case let .words(words, direction) = event.kind
            else {
                result.append(event)
                continue
            }

            guard !_isRedundant(event, at: index, in: events)
            else { continue }

            let end = events.filter { _endsWords($0, of: event) }.map(\.scoreTime).min()

            result.append(DynamicEvent(scoreTime: event.scoreTime,
                                       kind: .hairpin(direction: direction,
                                                      end: end ?? event.scoreTime + unendedDuration,
                                                      words: words),
                                       staff: event.staff))
        }

        return result
    }

    // MARK: Private Type Properties

    // How long a change with nothing after it to end it lasts: a whole note.
    private static let unendedDuration = ScoreDuration(Number(1))

    // MARK: Private Type Methods

    private static func _endsWords(_ event: DynamicEvent,
                                   of words: DynamicEvent) -> Bool {
        guard event.scoreTime > words.scoreTime,
              event.staff == words.staff || event.staff == nil
        else { return false }

        return switch event.kind {
        case .hairpin,
             .mark,
             .words:
            true

        case .text:
            false
        }
    }

    // Whether a hairpin, or the same words in another voice, already covers where `words` is.
    private static func _isRedundant(_ words: DynamicEvent,
                                     at index: Int,
                                     in events: [DynamicEvent]) -> Bool {
        events.enumerated().contains { otherIndex, other in
            guard other.staff == words.staff
            else { return false }

            return switch other.kind {
            case let .hairpin(_, end, _):
                other.scoreTime <= words.scoreTime && end > words.scoreTime

            case .mark,
                 .text:
                false

            case .words:
                otherIndex < index && other.scoreTime == words.scoreTime
            }
        }
    }
}
