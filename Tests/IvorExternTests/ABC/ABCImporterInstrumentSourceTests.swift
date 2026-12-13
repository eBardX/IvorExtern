// © 2026 John Gary Pusey (see LICENSE.md)

import IvorABC
@testable import IvorExtern
import Testing

struct ABCImporterInstrumentSourceTests {
}

// MARK: -

extension ABCImporterInstrumentSourceTests {
    @Test
    func program_carriesNameAndProgram() {
        let source = ABC.Importer.InstrumentSource.program(name: "Flute", program: 74)

        guard case let .program(name, program) = source
        else { Issue.record("Expected a program source"); return }

        #expect(name == "Flute")
        #expect(program == 74)
    }

    @Test
    func voice_carriesTheVoiceInstrument() throws {
        let voiceID = try #require(ABCVoice.ID(stringValue: "T1"))
        let voiceInstrument = ABC.VoiceInstrument(bank: 2,
                                                  name: "Oboe",
                                                  program: 69,
                                                  voiceID: voiceID)
        let source = ABC.Importer.InstrumentSource.voice(voiceInstrument)

        guard case let .voice(carried) = source
        else { Issue.record("Expected a voice source"); return }

        #expect(carried.bank == 2)
        #expect(carried.name == "Oboe")
        #expect(carried.program == 69)
        #expect(carried.voiceID == voiceID)
    }
}
