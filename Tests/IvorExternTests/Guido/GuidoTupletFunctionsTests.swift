// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import Testing

struct GuidoTupletFunctionsTests {
}

// MARK: -

extension GuidoTupletFunctionsTests {
    @Test
    func makeGuidoSextuplet_isLabeledSix() {
        let sextuplet = makeGuidoSextuplet([.tag(.intensity(makeGuidoIntensity("p")))])

        #expect(sextuplet.format == "-6-")
        #expect(sextuplet.body.count == 1)
    }
}
