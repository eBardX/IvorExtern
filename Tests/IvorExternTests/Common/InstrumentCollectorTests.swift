// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorTuning
import Testing
import XestiTools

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
    func instrumentID_matched_byFallbackName() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Choir Aahs",
                                                               fallbackName: "Oboe"))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID == "oboe")
        #expect(collector.instruments[instrumentID]?.name == "Choir Aahs")
    }

    @Test
    func instrumentID_matched_bySoundID() throws {
        let collector = InstrumentCollector()
        let soundID = try #require(Instrument.SoundID(stringValue: "brass.trumpet.c"))
        let instrumentID = try #require(collector.instrumentID(name: "Solo",
                                                               soundID: soundID))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID == "trumpet-in-c")
    }

    @Test
    func instrumentID_matched_copiesTheEntryUnderTheFileLabels() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Clarinet 1",
                                                               shortName: "Cl. 1"))
        let instrument = try #require(collector.instruments[instrumentID])

        #expect(instrument.name == "Clarinet 1")
        #expect(instrument.shortName == "Cl. 1")
        #expect(instrument.origin?.catalogID == "clarinet-in-b-flat")
        #expect(instrument.profile == InstrumentCatalog.Entry.clarinetInBFlat.profile)
        #expect(!instrument.isEdited)
    }

    @Test
    func instrumentID_matched_fileProgramMakesAnEditedCopy() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Horn",
                                                               program: 70))
        let instrument = try #require(collector.instruments[instrumentID])

        #expect(instrument.origin?.catalogID == "horn-in-f")
        #expect(instrument.profile.defaultProgram?.program == 70)
        #expect(instrument.isEdited)
    }

    @Test
    func instrumentID_matched_filteredByHint() throws {
        let collector = InstrumentCollector()
        let aClarinet = try Instrument.Transposition(stringValue: "-m3")
        let instrumentID = try #require(collector.instrumentID(name: "Clarinet",
                                                               hint: .exact(aClarinet),
                                                               transposition: aClarinet))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID == "clarinet-in-a")
    }

    @Test(arguments: [(false, nil),
                      (true, "soprano")])
    func instrumentID_matched_voiceByNameOnlyWhenChoral(isChoral: Bool,
                                                        expected: String?) throws {
        let collector = InstrumentCollector(isChoral: isChoral)
        let instrumentID = try #require(collector.instrumentID(name: "Choir Aahs",
                                                               fallbackName: "Soprano"))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID.stringValue == expected)
    }

    @Test
    func instrumentID_programOutOfRange_isLeftOut() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Kazoo",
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
    func instrumentID_unmatched_holdsTheFileTranspositionAndSoundID() throws {
        let collector = InstrumentCollector()
        let soundID = try #require(Instrument.SoundID(stringValue: "wind.reed.kazoo"))
        let transposition = try Instrument.Transposition(stringValue: "-M2")
        let instrumentID = try #require(collector.instrumentID(name: "Kazoo in B♭",
                                                               soundID: soundID,
                                                               hint: .exact(transposition),
                                                               transposition: transposition))
        let instrument = try #require(collector.instruments[instrumentID])

        #expect(instrument.origin == nil)
        #expect(instrument.profile.soundID == soundID)
        #expect(instrument.profile.transposition == transposition)
    }

    @Test
    func instrumentID_unmatchedHint_givesAPlainDefinition() throws {
        let collector = InstrumentCollector()
        let transposition = try Instrument.Transposition(stringValue: "-M2")
        let instrumentID = try #require(collector.instrumentID(name: "Violin",
                                                               hint: .exact(transposition),
                                                               transposition: transposition))
        let instrument = try #require(collector.instruments[instrumentID])

        #expect(instrument.origin == nil)
        #expect(instrument.profile.transposition == transposition)
    }

    @Test
    func instrumentID_vanilla_isTheDefault() {
        let collector = InstrumentCollector()

        #expect(collector.instrumentID(name: "Vanilla") == collector.defaultInstrumentID)
        #expect(collector.instruments.count == 1)
    }
}
