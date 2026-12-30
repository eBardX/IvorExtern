// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiTools

struct ExportBarTests {
}

// MARK: -

extension ExportBarTests {
    @Test
    func end_isStartPlusLength() {
        let bar = ExportBar(customPulse: nil,
                            extras: nil,
                            isMeterWritten: true,
                            isPickup: false,
                            length: dur(3, 4),
                            meter: meter("3/4"),
                            start: scoreTime(2))

        #expect(bar.end == scoreTime(11, 4))
    }

    @Test
    func end_pickupBar() {
        let bar = ExportBar(customPulse: nil,
                            extras: nil,
                            isMeterWritten: true,
                            isPickup: true,
                            length: dur(1, 4),
                            meter: meter("4/4"),
                            start: .zero)

        #expect(bar.end == scoreTime(1, 4))
    }

    // Beats that only divide the meter's further don't shape the notation.
    @Test(arguments: [("6/8", "1/8 1/8 1/8 1/8 1/8 1/8", false),
                      ("3/8", "1/8 1/8 1/8", false),
                      ("2+2+3/8", "1/8 1/8 1/8 1/8 1/8 1/8 1/8", false),
                      ("3/4", "1/4 1/4 1/4", false),
                      ("7/8", "1/4 1/4 3/8", true),
                      ("4/4", "3/8 3/8 1/4", true),
                      ("3/4", "3/4", true),
                      ("3/4+3/8", "3/4 3/8", true)])
    func shapingPulse(meter plain: String,
                      pulse: String,
                      shapes: Bool) {
        let customPulse = pulse.split(separator: " ").map { ScoreDuration(plain: String($0)).require() }
        let bar = ExportBar(customPulse: customPulse,
                            extras: nil,
                            isMeterWritten: true,
                            isPickup: false,
                            length: meter(plain).barLength.require(),
                            meter: meter(plain),
                            start: .zero)

        #expect(bar.shapingPulse == (shapes ? customPulse : nil))
        #expect(bar.notatedPulse == (shapes ? customPulse : meter(plain).pulse))
    }
}
