// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import Testing
import XestiNumbers

struct FlagFunctionsTests {
}

// MARK: -

extension FlagFunctionsTests {
    @Test(arguments: [(frac(1, 2), 0),
                      (frac(1, 4), 0),
                      (frac(3, 16), 1),
                      (frac(1, 16), 2),
                      (frac(1, 12), 1),
                      (frac(1, 20), 2),
                      (frac(5, 32), 1),
                      (frac(1, 17), 3)] as [(Number, UInt)])
    func convertToFlagCount_countsTheWrittenValue(length: Number,
                                                  count: UInt) {
        #expect(convertToFlagCount(ScoreDuration(length)) == count)
    }
}
