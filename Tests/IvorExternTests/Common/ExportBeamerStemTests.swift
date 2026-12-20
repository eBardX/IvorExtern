// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct ExportBeamerStemTests {
}

// MARK: -

extension ExportBeamerStemTests {
    @Test
    func init_storesValues() {
        let stem = ExportBeamer.Stem(flagCount: 3, breaksInnerBeams: true, pointsForward: true)

        #expect(stem.flagCount == 3)
        #expect(stem.breaksInnerBeams)
        #expect(stem.pointsForward)
        #expect(ExportBeamer.Stem(flagCount: 3) != stem)
    }
}
