// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

private import XestiTools

// MARK: Internal Functions

// A `\tuplet` around `body`, six notes and rests, with a 6 between its brackets.
internal func makeGuidoSextuplet(_ body: [GMNSymbol]) -> GMNTuplet {
    GMNTuplet(format: "-6-",
              body: body).require()
}
