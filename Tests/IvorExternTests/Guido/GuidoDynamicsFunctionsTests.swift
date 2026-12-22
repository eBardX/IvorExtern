// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import Testing

struct GuidoDynamicsFunctionsTests {
}

// MARK: -

extension GuidoDynamicsFunctionsTests {
    @Test
    func levelsAndRamps_areAtTheSameHeight() {
        let ramp = makeGuidoDynamicRamp(.crescendo, body: [.tag(.intensity(makeGuidoIntensity("p")))])

        #expect(ramp.direction == .crescendo)
        #expect(ramp.body.count == 1)
        #expect(ramp.appearance.dy == GMNLength(-4, unit: .hs))
        #expect(makeGuidoIntensity("sfz").type == "sfz")
        #expect(makeGuidoIntensity("sfz").appearance.dy == ramp.appearance.dy)
    }
}
