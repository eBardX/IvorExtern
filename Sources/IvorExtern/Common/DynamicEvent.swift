// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorTiming

// A dynamics mark or hairpin that an importer's walk read, for `DynamicMapBuilder` to make a
// `DynamicMap` of once every event is known. `staff` is the staff a MusicXML direction was
// written on; it's `nil` for one that named none, and in the other formats.
internal struct DynamicEvent {

    // MARK: Internal Initializers

    internal init(scoreTime: ScoreTime,
                  kind: Kind,
                  staff: UInt? = nil) {
        self.kind = kind
        self.scoreTime = scoreTime
        self.staff = staff
    }

    // MARK: Internal Instance Properties

    internal let kind: Kind
    internal let scoreTime: ScoreTime
    internal let staff: UInt?
}

// MARK: - Equatable

extension DynamicEvent: Equatable {
}

// MARK: - Sendable

extension DynamicEvent: Sendable {
}
