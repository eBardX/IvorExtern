// © 2026 John Gary Pusey (see LICENSE.md)

import IvorExtern
import IvorGeneralMIDI
import IvorInstrument
import IvorMIDI
import Testing
import XestiTools

struct InstrumentGeneralMIDITests {
}

// MARK: -

extension InstrumentGeneralMIDITests {
    @Test
    func generalMIDIInstrument_matchingName() throws {
        let gmInstrument = try #require(testInstrument("Church Organ").generalMIDIInstrument)

        #expect(gmInstrument.program == 20)
        #expect(gmInstrument.name == "Church Organ")
    }

    @Test
    func generalMIDIInstrument_unmatchedName_isNil() {
        #expect(testInstrument("Theremin Ensemble").generalMIDIInstrument == nil)
    }

    @Test
    func generalMIDIProgram_catalogEntries_takeTheirOwnDefault() throws {
        for entry in InstrumentCatalog.entries {
            let defaultProgram = try #require(entry.profile.defaultProgram, "\(entry.catalogID) has no default program")
            let sound = try #require(entry.instrument().generalMIDIProgram)

            #expect(Int(sound.program.uintValue) == defaultProgram.program, "\(entry.catalogID)")
            #expect(sound.bank.map { Int($0.uintValue) } == defaultProgram.bank, "\(entry.catalogID)")
        }
    }

    @Test
    func generalMIDIProgram_defaultProgram_winsOverName() throws {
        let sound = try #require(testInstrument("Church Organ", program: 74).generalMIDIProgram)

        #expect(sound.program == 74)
        #expect(sound.bank == nil)
    }

    @Test
    func generalMIDIProgram_defaultProgramWithBank() throws {
        let sound = try #require(testInstrument("Strings 1", program: 49, bank: 300).generalMIDIProgram)

        #expect(sound.program == 49)
        #expect(sound.bank == MIDIBank(msb: 2, lsb: 44))
    }

    @Test
    func generalMIDIProgram_matchingName_hasNoBank() throws {
        let sound = try #require(testInstrument("Church Organ").generalMIDIProgram)

        #expect(sound.program == 20)
        #expect(sound.bank == nil)
    }

    @Test
    func generalMIDIProgram_neither_isNil() {
        #expect(testInstrument("Theremin Ensemble").generalMIDIProgram == nil)
    }
}
