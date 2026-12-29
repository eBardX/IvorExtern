// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import Testing

struct InstrumentLookupTests {
}

// MARK: -

extension InstrumentLookupTests {
    @Test
    func hashable_comparesEveryProperty() throws {
        let soundID = try #require(Instrument.SoundID(stringValue: "wind.reed.clarinet"))
        let lookup = InstrumentLookup(names: ["Clarinet"], soundID: nil, transposition: nil, isChoral: false)
        let lookups: Set = [lookup,
                            InstrumentLookup(names: ["Clarinet"], soundID: nil, transposition: nil, isChoral: false),
                            InstrumentLookup(names: ["Clarinet", "Winds"], soundID: nil, transposition: nil, isChoral: false),
                            InstrumentLookup(names: ["Clarinet"], soundID: soundID, transposition: nil, isChoral: false),
                            InstrumentLookup(names: ["Clarinet"], soundID: nil, transposition: .exact(nil), isChoral: false),
                            InstrumentLookup(names: ["Clarinet"], soundID: nil, transposition: nil, isChoral: true)]

        #expect(lookups.count == 5)
        #expect(lookups.contains(lookup))
    }

    @Test
    func init_storesItsValues() throws {
        let soundID = try #require(Instrument.SoundID(stringValue: "wind.reed.clarinet"))
        let lookup = InstrumentLookup(names: ["Clarinet", "Winds"], soundID: soundID, transposition: .exact(nil), isChoral: true)

        #expect(lookup.names == ["Clarinet", "Winds"])
        #expect(lookup.soundID == soundID)
        #expect(lookup.transposition == .exact(nil))
        #expect(lookup.isChoral)
    }
}
