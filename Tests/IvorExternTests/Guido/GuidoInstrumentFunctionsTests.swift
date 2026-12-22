// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import Testing

struct GuidoInstrumentFunctionsTests {
}

// MARK: -

extension GuidoInstrumentFunctionsTests {
    @Test
    func makeGuidoStaffName_hidden_isTransparent() {
        let instrument = makeGuidoStaffName("Violin", midi: 40, isShown: false)

        #expect(instrument.instrumentName == "Violin")
        #expect(instrument.midi == 40)
        #expect(instrument.autopos == nil)
        #expect(instrument.appearance.color == "0x00000000")
    }

    @Test
    func makeGuidoStaffName_shown_isPositionedByGuido() {
        let instrument = makeGuidoStaffName("Violin", isShown: true)

        #expect(instrument.autopos == "on")
        #expect(instrument.appearance.color == nil)
    }
}
