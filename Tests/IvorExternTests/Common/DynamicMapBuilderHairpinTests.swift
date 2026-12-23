// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing

struct DynamicMapBuilderHairpinTests {
}

// MARK: -

extension DynamicMapBuilderHairpinTests {
    @Test
    func init_storesValues() {
        let hairpin = DynamicMapBuilder.Hairpin(direction: .diminuendo, end: scoreTime(1, 2), staff: 2, level: .f)

        #expect(hairpin.direction == .diminuendo)
        #expect(hairpin.end == scoreTime(1, 2))
        #expect(hairpin.staff == 2)
        #expect(hairpin.level == .f)
    }

    @Test
    func level_canFollowALaterMark() {
        var hairpin = DynamicMapBuilder.Hairpin(direction: .crescendo, end: scoreTime(1, 2), staff: nil, level: .p)

        hairpin.level = .mf

        #expect(hairpin.level == .mf)
    }
}
