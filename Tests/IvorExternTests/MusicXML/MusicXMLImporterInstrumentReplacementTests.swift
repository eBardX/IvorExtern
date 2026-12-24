// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import Testing

struct MusicXMLImporterInstrumentReplacementTests {
}

// MARK: -

extension MusicXMLImporterInstrumentReplacementTests {
    @Test
    func equality_comparesEveryValue() throws {
        let change = MXLInstrumentChange(id: "I1",
                                         virtualInstrumentData: MXLVirtualInstrumentData(instrumentSound: "wind.flutes.flute"))
        let program = try #require(MXLMidi128(uintValue: 74))
        let midiInstrument = MXLMidiInstrument(id: "I1", midiProgram: program)
        let plain = try #require(MusicXML.Importer.InstrumentReplacement(change, midiInstrument: nil))
        let programmed = try #require(MusicXML.Importer.InstrumentReplacement(change, midiInstrument: midiInstrument))

        #expect(plain == MusicXML.Importer.InstrumentReplacement(change, midiInstrument: nil))
        #expect(plain != programmed)
        #expect(Set([plain, plain, programmed]).count == 2)
    }

    // MusicXML counts a bank from 1.
    @Test
    func init_readsTheBankAndProgram() throws {
        let change = MXLInstrumentChange(id: "I1",
                                         virtualInstrumentData: MXLVirtualInstrumentData(instrumentSound: "wind.flutes.flute"))
        let bank = try #require(MXLMidi16384(uintValue: 1))
        let program = try #require(MXLMidi128(uintValue: 74))
        let midiInstrument = MXLMidiInstrument(id: "I1", midiBank: bank, midiProgram: program)
        let replacement = try #require(MusicXML.Importer.InstrumentReplacement(change, midiInstrument: midiInstrument))

        #expect(replacement.bank == 0)
        #expect(replacement.program == 74)
        #expect(replacement.sound == "wind.flutes.flute")
    }

    @Test
    func init_withoutAMIDIInstrument_hasOnlyTheSound() throws {
        let change = MXLInstrumentChange(id: "I1",
                                         virtualInstrumentData: MXLVirtualInstrumentData(instrumentSound: "wind.flutes.flute"))
        let replacement = try #require(MusicXML.Importer.InstrumentReplacement(change, midiInstrument: nil))

        #expect(replacement.bank == nil)
        #expect(replacement.program == nil)
        #expect(replacement.sound == "wind.flutes.flute")
    }

    @Test
    func init_withoutASound_isNil() throws {
        let program = try #require(MXLMidi128(uintValue: 74))
        let midiInstrument = MXLMidiInstrument(id: "I1", midiProgram: program)

        #expect(MusicXML.Importer.InstrumentReplacement(MXLInstrumentChange(id: "I1"),
                                                        midiInstrument: midiInstrument) == nil)
    }
}
