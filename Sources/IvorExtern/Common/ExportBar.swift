// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import XestiTools

// One bar of a work as an exporter writes it (see `exportBars(_:through:)`):
// where it starts, how long it actually is, the meter it's in, and whether
// that meter is written at its start. `extras` are those of the meter entry
// that governs the bar, for a `meterSymbol`, and `customPulse` its beats, if
// they were set by hand. A pickup bar is the opening
// part-bar, shorter than its meter's bar length.
internal struct ExportBar {

    // MARK: Internal Instance Properties

    internal let customPulse: [ScoreDuration]?
    internal let extras: Extras?
    internal let isMeterWritten: Bool
    internal let isPickup: Bool
    internal let length: ScoreDuration
    internal let meter: Meter
    internal let start: ScoreTime
}

// MARK: -

extension ExportBar {

    // MARK: Internal Instance Properties

    internal var end: ScoreTime {
        start + length
    }

    // The beats of a full bar that notes are cut and joined at: those set by
    // hand if they shape the notation, or else the meter's.
    internal var notatedPulse: [ScoreDuration] {
        shapingPulse ?? meter.pulse
    }

    // The beats set by hand, unless they only divide the meter's own further:
    // a 6/8 felt in six is still written in two, since pairs of eighths would
    // look like 3/4.
    internal var shapingPulse: [ScoreDuration]? {
        customPulse.flatMap { pulse in
            Set(Self._beatEnds(meter.pulse)).isSubset(of: Self._beatEnds(pulse)) ? nil : pulse
        }
    }

    // MARK: Private Type Methods

    private static func _beatEnds(_ pulse: [ScoreDuration]) -> [ScoreDuration] {
        var end = ScoreDuration.zero

        return pulse.map { length in
            end += length

            return end
        }
    }
}

// MARK: - Sendable

extension ExportBar: Sendable {
}
