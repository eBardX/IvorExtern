// © 2026 John Gary Pusey (see LICENSE.md)

private import Foundation

// MARK: Internal Functions

// The factor a strand's balance scales its notes' velocities by. Loudness
// follows velocity as 40·log₁₀(v/127) dB (the curve General MIDI's DLS
// recommends, and the built-in synth's), so a balance of `balance` dB
// multiplies velocity by 10^(balance/40): +12 dB about doubles it, and
// -12 dB about halves it.
internal func balanceFactor(_ balance: Int) -> Double {
    pow(10, Double(balance) / 40)
}
