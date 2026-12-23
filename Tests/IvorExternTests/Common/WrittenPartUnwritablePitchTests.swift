// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import IvorTuning
import Testing

struct WrittenPartUnwritablePitchTests {
}

// MARK: -

extension WrittenPartUnwritablePitchTests {
    @Test
    func error() {
        let error: any Error = WrittenPart.UnwritablePitch(pitch: "Ex4",
                                                           time: .zero)

        #expect(error is WrittenPart.UnwritablePitch)
    }

    @Test
    func init_storesPitchAndTime() {
        let unwritable = WrittenPart.UnwritablePitch(pitch: "Ex4",
                                                     time: ScoreTime.zero + .quarter)

        #expect(unwritable.pitch == "Ex4")
        #expect(unwritable.time == ScoreTime.zero + .quarter)
    }
}
