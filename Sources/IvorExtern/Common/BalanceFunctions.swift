// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel

private import Foundation
private import IvorTiming
private import IvorTuning

// MARK: Internal Constants

// The channel volume (CC 7) a General MIDI synth starts at, which a score
// export's volumes are scaled from when it has none of its own.
internal let defaultChannelVolume = 100

// MARK: Internal Functions

// The balance, in whole decibels, that scaling channel volume (CC 7) from
// `reference` to `volume` gives (see `balanceFactor(_:)`), or `nil` if
// either isn't positive. It's left for `Strand` to clamp.
internal func balance(volume: Double,
                      reference: Double) -> Int? {
    guard volume > 0, reference > 0
    else { return nil }

    return Int((40 * log10(volume / reference)).rounded())
}

// The factor a strand's balance scales its notes' velocities by. Loudness
// follows velocity as 40·log₁₀(v/127) dB (the curve General MIDI's DLS
// recommends, and the built-in synth's), so a balance of `balance` dB
// multiplies velocity by 10^(balance/40): +12 dB about doubles it, and
// -12 dB about halves it. Channel volume (CC 7) follows the same curve, so
// the same factor scales it.
internal func balanceFactor(_ balance: Int) -> Double {
    pow(10, Double(balance) / 40)
}

// The balance a strand takes for an imported `volume`, measured from
// `reference`, and whether it had to be raised to the lowest there is, as
// silence always is.
internal func importedBalance(volume: Double,
                              reference: Double) -> (balance: Int, isClamped: Bool) {
    let range = Strand<ScoreTime, Pitch>.balanceRange

    guard let balance = balance(volume: volume, reference: reference),
          balance >= range.lowerBound
    else { return (range.lowerBound, true) }

    return (min(balance, range.upperBound), false)
}
