// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import Testing

struct InstrumentCollectorTests {
}

// MARK: -

extension InstrumentCollectorTests {
    @Test
    func init_holdsOnlyVanillaAsTheDefault() {
        let collector = InstrumentCollector()

        #expect(collector.instruments == [collector.defaultInstrumentID: .vanilla])
    }

    @Test
    func instrumentID_bankOutOfRange_isLeftOut() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Strings 1",
                                                               program: 49,
                                                               bank: 16_384))

        #expect(collector.instruments[instrumentID]?.profile.defaultProgram?.program == 49)
        #expect(collector.instruments[instrumentID]?.profile.defaultProgram?.bank == nil)
    }

    @Test
    func instrumentID_bankWithoutProgram_isLeftOut() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Strings 1",
                                                               bank: 130))

        #expect(collector.instruments[instrumentID]?.profile.defaultProgram == nil)
    }

    @Test
    func instrumentID_differentPrograms_giveTwoDefinitions() {
        let collector = InstrumentCollector()
        let first = collector.instrumentID(name: "Flute 1", program: 74)
        let second = collector.instrumentID(name: "Flute 1", program: 73)

        #expect(first != second)
        #expect(collector.instruments.count == 3)
    }

    @Test
    func instrumentID_emptyName_isNil() {
        let collector = InstrumentCollector()

        #expect(collector.instrumentID(name: " \t ") == nil)
        #expect(collector.instruments.count == 1)
    }

    @Test
    func instrumentID_fullData_makesTheDefinition() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Flute 1",
                                                               shortName: "Fl. 1",
                                                               program: 74,
                                                               bank: 2))
        let instrument = try #require(collector.instruments[instrumentID])

        #expect(instrument.name == "Flute 1")
        #expect(instrument.shortName == "Fl. 1")
        #expect(instrument.profile.defaultProgram?.program == 74)
        #expect(instrument.profile.defaultProgram?.bank == 2)
    }

    @Test
    func instrumentID_programOutOfRange_isLeftOut() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Flute 1",
                                                               program: 129))

        #expect(collector.instruments[instrumentID]?.profile.defaultProgram == nil)
    }

    @Test
    func instrumentID_sameData_sharesADefinition() {
        let collector = InstrumentCollector()
        let first = collector.instrumentID(name: "Flute 1", program: 74)
        let second = collector.instrumentID(name: "Flute 1", program: 74)

        #expect(first != nil)
        #expect(first == second)
        #expect(collector.instruments.count == 2)
    }

    @Test
    func instrumentID_vanilla_isTheDefault() {
        let collector = InstrumentCollector()

        #expect(collector.instrumentID(name: "Vanilla") == collector.defaultInstrumentID)
        #expect(collector.instruments.count == 1)
    }
}
