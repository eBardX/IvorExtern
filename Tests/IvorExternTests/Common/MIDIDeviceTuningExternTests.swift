// © 2026 John Gary Pusey (see LICENSE.md)

import IvorExtern
import IvorMIDI
import IvorTuning
import Testing
import XestiTools

struct MIDIDeviceTuningExternTests {
}

// MARK: -

extension MIDIDeviceTuningExternTests {
    @Test
    func initConverter_equalTemperament_tunesEachKeyToItsSemitone() {
        let tuning = MIDIDeviceTuning(converter: KeyboardToAbsolutePitchConverter(), name: "12-TET")

        #expect(tuning.name == "12-TET")
        #expect(tuning.frequencies.map(\.uintValue) == (UInt(0)...127).map { $0 * 16_384 })
    }

    @Test
    func initConverter_outOfRange_isClamped() {
        let tuning = MIDIDeviceTuning(converter: StubKeyConverter(hertz: [0: 1, 127: 20_000]))

        #expect(tuning.frequencies[0].uintValue == 0)
        #expect(tuning.frequencies[127].uintValue == 2_097_150)
    }

    @Test
    func initConverter_unmappedKey_isNoChange() {
        let tuning = MIDIDeviceTuning(converter: StubKeyConverter(hertz: [69: 440]))

        #expect(tuning.frequencies[69].uintValue == 69 * 16_384)
        #expect(tuning.frequencies[60] == .noChange)
    }
}
