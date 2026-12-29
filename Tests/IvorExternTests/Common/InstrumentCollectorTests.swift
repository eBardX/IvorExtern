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
    func instrumentID_library_beatsTheCatalogOnTheFallbackName() throws {
        let serpent = try #require(Instrument(name: "Serpent", profile: Instrument.Profile(family: .brass)))
        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: [libraryEntry(serpent)]))
        let instrumentID = try #require(collector.instrumentID(name: "Tuba", program: 59, fallbackName: "Serpent"))

        #expect(collector.instruments[instrumentID]?.name == "Tuba")
        #expect(collector.instruments[instrumentID]?.profile.family == .brass)
        #expect(collector.instruments[instrumentID]?.origin?.libraryID == "library-1")
        #expect(collector.instruments[instrumentID]?.origin?.catalogID == nil)
        #expect(collector.instruments[instrumentID]?.isEdited == true)
    }

    @Test
    func instrumentID_library_beatsTheCatalogUnderTheFilesLabels() throws {
        var violin = InstrumentCatalog.Entry.violin.instrument()

        violin.profile.defaultProgram = Instrument.DefaultProgram(program: 111)

        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: [libraryEntry(violin)]))
        let plainID = try #require(collector.instrumentID(name: "Violin 1", shortName: "V. 1"))
        let programID = try #require(collector.instrumentID(name: "Violin 1", program: 41))
        let plain = try #require(collector.instruments[plainID])

        #expect(plain.name == "Violin 1")
        #expect(plain.shortName == "V. 1")
        #expect(plain.profile == violin.profile)
        #expect(plain.origin == libraryEntry(violin).instrument().origin)
        #expect(plain.origin?.catalogID == "violin")
        #expect(!plain.isEdited)
        #expect(collector.instruments[programID]?.profile.defaultProgram?.program == 41)
    }

    @Test
    func instrumentID_library_meetsRequiresMatch() throws {
        let serpent = try #require(Instrument(name: "Serpent"))

        let options = ImportOptions(libraryInstruments: [libraryEntry(serpent)])

        #expect(InstrumentCollector(options: options).instrumentID(name: "Serpent", requiresMatch: true) != nil)
        #expect(InstrumentCollector().instrumentID(name: "Serpent", requiresMatch: true) == nil)
    }

    @Test
    func instrumentID_library_namedByProgram_keepsItsLabels() throws {
        let serpent = try #require(Instrument(name: "Serpent", shortName: "Srp."))
        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: [libraryEntry(serpent)]))
        let instrumentID = try #require(collector.instrumentID(name: "Tuba",
                                                               program: 59,
                                                               fallbackName: "Serpent",
                                                               isNamedByProgram: true))
        let instrument = try #require(collector.instruments[instrumentID])

        #expect(instrument.name == "Serpent")
        #expect(instrument.shortName == "Srp.")
        #expect(instrument.profile.defaultProgram?.program == 59)
    }

    @Test
    func instrumentID_library_namedByProgram_takesTheFilesShortName() throws {
        let serpent = try #require(Instrument(name: "Serpent", shortName: "Srp."))
        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: [libraryEntry(serpent)]))
        let instrumentID = try #require(collector.instrumentID(name: "Tuba",
                                                               shortName: "Tba.",
                                                               fallbackName: "Serpent",
                                                               isNamedByProgram: true))

        #expect(collector.instruments[instrumentID]?.name == "Serpent")
        #expect(collector.instruments[instrumentID]?.shortName == "Tba.")
    }

    @Test
    func instrumentID_libraryTie_choiceNotAmongTheMatches_isIgnored() throws {
        let library = try clarinetLibrary()
        let warnings = WarningCollector()

        _ = InstrumentCollector(options: ImportOptions(libraryInstruments: library), warnings: warnings).instrumentID(name: "Clarinet")

        let lookup = try #require(warnings.ambiguousInstruments.first?.lookup)
        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: library,
                                                                   instrumentChoices: [lookup: "gone"]))
        let instrumentID = try #require(collector.instrumentID(name: "Clarinet"))

        #expect(collector.instruments[instrumentID]?.origin?.libraryID == nil)
        #expect(collector.instruments[instrumentID]?.origin?.catalogID == InstrumentCatalog.Entry.clarinetInBFlat.catalogID)
    }

    @Test
    func instrumentID_libraryTie_goesOnToTheCatalog() throws {
        let library = try ["Clarinet in A", "Clarinet in D"].map { try #require(Instrument(name: $0)) }
        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: library.map { libraryEntry($0) }))
        let instrumentID = try #require(collector.instrumentID(name: "Clarinet"))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID == InstrumentCatalog.Entry.clarinetInBFlat.catalogID)
    }

    @Test
    func instrumentID_libraryTie_isReportedOnce_andTakesTheChoice() throws {
        let library = try clarinetLibrary()
        let warnings = WarningCollector()
        let asking = InstrumentCollector(options: ImportOptions(libraryInstruments: library), warnings: warnings)

        _ = asking.instrumentID(name: "Clarinet")
        _ = asking.instrumentID(name: "Clarinet", program: 72)
        _ = asking.instrumentID(name: "Clarinet in D")

        let ambiguous = try #require(warnings.ambiguousInstruments.first)

        #expect(warnings.ambiguousInstruments.count == 1)
        #expect(ambiguous.lookup.names == ["Clarinet"])
        #expect(ambiguous.candidates == library)

        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: library,
                                                                   instrumentChoices: [ambiguous.lookup: library[1].libraryID]))
        let instrumentID = try #require(collector.instrumentID(name: "Clarinet"))

        #expect(collector.instruments[instrumentID]?.name == "Clarinet")
        #expect(collector.instruments[instrumentID]?.origin?.libraryID == library[1].libraryID)
    }

    @Test
    func instrumentID_libraryVoice_isNotGeneric() throws {
        let vocals = try #require(Instrument.SoundID(stringValue: "voice.vocals"))
        let voice = try #require(Instrument(name: "Voice", profile: Instrument.Profile(family: .voice, soundID: vocals)))
        let collector = InstrumentCollector(options: ImportOptions(libraryInstruments: [libraryEntry(voice)]))
        let libraryID = try #require(collector.instrumentID(name: "Voice", soundID: vocals))
        let genericID = try #require(collector.instrumentID(name: "Singer", soundID: vocals))

        #expect(collector.instruments[libraryID] == libraryEntry(voice).instrument())
        #expect(collector.genericVoiceIDs == [genericID])
    }

    @Test
    func instrumentID_matched_byFallbackName() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Choir Aahs",
                                                               fallbackName: "Oboe"))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID == "oboe")
        #expect(collector.instruments[instrumentID]?.name == "Choir Aahs")
    }

    @Test(arguments: [("Guitar", "pluck.guitar.steel-string", "pluck.guitar.steel-string"),
                      ("Guitar", "pluck.guitar.nylon-string.alto", "pluck.guitar.nylon-string.alto"),
                      ("Guitar", "pluck.guitar", "pluck.guitar.nylon-string"),
                      ("Guitar", "pluck", "pluck.guitar.nylon-string"),
                      ("Trumpet in C", "brass.trumpet", "brass.trumpet.c"),
                      ("Flute", "brass.kazoo", "wind.flutes.flute")])
    func instrumentID_matched_byName_keepsACloserSoundID(name: String,
                                                         soundID: String,
                                                         expected: String) throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: name,
                                                               soundID: Instrument.SoundID(stringValue: soundID)))
        let instrument = try #require(collector.instruments[instrumentID])
        let origin = try #require(instrument.origin)

        #expect(instrument.profile.soundID?.stringValue == expected)
        #expect(instrument.isEdited == (instrument.profile.soundID != origin.snapshot.soundID))
        #expect(InstrumentCatalog.pendingUpdate(for: instrument) == nil)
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

    @Test
    func instrumentID_matched_namedByProgram_takesTheProgramsName() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "New Age Pad",
                                                               program: 89,
                                                               fallbackName: "Violin",
                                                               isNamedByProgram: true))

        #expect(collector.instruments[instrumentID]?.name == "New Age Pad")
        #expect(collector.instruments[instrumentID]?.origin?.catalogID == InstrumentCatalog.Entry.violin.catalogID)
    }

    @Test(arguments: [(false, nil),
                      (true, "soprano")])
    func instrumentID_matched_voiceByNameOnlyWhenChoral(isChoral: Bool,
                                                        expected: String?) throws {
        let collector = InstrumentCollector(isChoral: isChoral)
        let instrumentID = try #require(collector.instrumentID(name: "Choir Aahs",
                                                               fallbackName: "Soprano"))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID?.stringValue == expected)
    }

    @Test
    func instrumentID_programOutOfRange_isLeftOut() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Kazoo",
                                                               program: 129))

        #expect(collector.instruments[instrumentID]?.profile.defaultProgram == nil)
    }

    @Test
    func instrumentID_requiresMatch_matched_copiesTheEntry() throws {
        let collector = InstrumentCollector()
        let instrumentID = try #require(collector.instrumentID(name: "Flute",
                                                               requiresMatch: true))

        #expect(collector.instruments[instrumentID]?.origin?.catalogID == "flute")
    }

    @Test
    func instrumentID_requiresMatch_unmatched_makesNoDefinition() {
        let collector = InstrumentCollector()

        #expect(collector.instrumentID(name: "Melody", requiresMatch: true) == nil)
        #expect(collector.instruments.count == 1)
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
