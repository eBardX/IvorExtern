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
        #expect(units.map(\.attack) == [.zero, .zero, scoreTime(1, 4), scoreTime(3, 4)])
        #expect(units[2].end == scoreTime(5, 8))
        #expect(units[3].startingSlurs == [""])
        #expect(units[3].endingSlurs.isEmpty)
    }

    // Notes struck together join a chord when released less than a quarter of the shortest
    // one's length after it, and start another when held longer.
    @Test
    func units_raggedReleases_joinUpToAQuarterOfTheShortest() throws {
        let units = try ExportVoiceSplitter.Unit.units(of: exportVoiceNotes("C4 0 16, E4 0 19, G4 0 20, C5 0 32"))

        // Highest first: C5 alone, G4 alone (four 16ths after C4 is a full quarter of it), then
        // C4 with E4.
        #expect(units.map(\.noteIDs.count) == [1, 1, 2])
        #expect(units.map(\.end) == [scoreTime(2, 1), scoreTime(5, 4), scoreTime(19, 16)])
    }
}
