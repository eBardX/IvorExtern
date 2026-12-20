// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct ExportBeamTests {
}

// MARK: -

extension ExportBeamTests {
    @Test
    func equality() {
        let beams: [ExportBeam] = [.backwardHook, .begin, .continue, .end, .forwardHook]

        for (index, beam) in beams.enumerated() {
            #expect(beams.indices.filter { beams[$0] == beam } == [index])
        }
    }
}
