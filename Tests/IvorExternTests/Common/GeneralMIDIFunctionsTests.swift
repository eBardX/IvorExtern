// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMIDI
import Testing
import XestiTools

struct GeneralMIDIFunctionsTests {
}

// MARK: -

extension GeneralMIDIFunctionsTests {
    @Test
    func generalMIDIName_firstProgram() {
        #expect(generalMIDIName(MIDIProgram(1)) == "Acoustic Grand Piano")
    }

    @Test
    func generalMIDIName_lastProgram() {
        #expect(generalMIDIName(MIDIProgram(128)) == "Gunshot")
    }

    @Test
    func generalMIDIName_middleProgram() {
        #expect(generalMIDIName(MIDIProgram(41)) == "Violin")
    }
}
