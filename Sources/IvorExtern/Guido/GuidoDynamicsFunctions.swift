// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

private import XestiTools

// MARK: Internal Functions

// A `\crescendo` or `\diminuendo` around `body`, placed with the levels at its ends (see
// `appearance`).
internal func makeGuidoDynamicRamp(_ direction: GMNDynamicRamp.Direction,
                                   body: [GMNSymbol]) -> GMNDynamicRamp {
    GMNDynamicRamp(direction: direction,
                   appearance: appearance,
                   body: body).require()
}

// An `\intensity` mark of `type`, such as `p` or `sfz`.
internal func makeGuidoIntensity(_ type: String) -> GMNIntensity {
    GMNIntensity(type: type,
                 appearance: appearance)
}

// MARK: Private Constants

// guidolib draws dynamics at a set height, where they run into notes below the staff. This is two
// staff spaces lower. Its `autopos` would only move the ones that need it, but places levels and
// hairpins by different rules, so they'd be out of line.
private let appearance = GMNTag.Appearance(dy: GMNLength(-4, unit: .hs))
