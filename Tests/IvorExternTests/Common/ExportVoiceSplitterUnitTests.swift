// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTiming
import Testing

struct ExportVoiceSplitterUnitTests {
}

// MARK: -

extension ExportVoiceSplitterUnitTests {
    @Test
    func units_joinChordsAndRolls_highestFirst() throws {
        let units = try ExportVoiceSplitter.Unit.units(of: exportVoiceNotes("C4 0 4, E4 0 4, C5 0 8, D4 4 2 ~, F4 4 6 ~, G4 12 2 ("))

        #expect(units.map(\.noteIDs.count) == [1, 2, 2, 1])
        #expect(units.map(\.attack) == [.zero, .zero, beat(1, 4), beat(3, 4)])
        #expect(units[2].end == beat(5, 8))
        #expect(units[3].startingSlurs == [""])
        #expect(units[3].endingSlurs.isEmpty)
    }
}
