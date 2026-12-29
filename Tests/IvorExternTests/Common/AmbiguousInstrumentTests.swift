// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct AmbiguousInstrumentTests {
}

// MARK: -

extension AmbiguousInstrumentTests {
    @Test
    func hashable_comparesLookupAndCandidates() throws {
        let library = try clarinetLibrary()
        let ambiguous = AmbiguousInstrument(lookup: nameLookup("Clarinet"), candidates: library)
        let instruments: Set = [ambiguous,
                                AmbiguousInstrument(lookup: nameLookup("Clarinet"), candidates: library),
                                AmbiguousInstrument(lookup: nameLookup("Clarinet 1"), candidates: library),
                                AmbiguousInstrument(lookup: nameLookup("Clarinet"), candidates: library.reversed())]

        #expect(instruments.count == 3)
        #expect(instruments.contains(ambiguous))
    }

    @Test
    func init_storesItsValues() throws {
        let library = try clarinetLibrary()
        let ambiguous = AmbiguousInstrument(lookup: nameLookup("Clarinet"), candidates: library)

        #expect(ambiguous.lookup == nameLookup("Clarinet"))
        #expect(ambiguous.candidates == library)
    }
}
