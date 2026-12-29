// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing
import XestiTools

struct ExtraExternTests {
}

// MARK: -

extension ExtraExternTests {
    @Test
    func harmonicStandIns_haveNamesOfTheirOwn() {
        let names: Set = [Extra.harmonic.name, Extra.harmonicAtSoundingPitch.name, Extra.harmonicAtStringPitch.name]

        #expect(names.count == 3)
    }

    @Test(arguments: [(Extra.harmonic, true),
                      (.harmonicAtSoundingPitch, true),
                      (.harmonicAtStringPitch, true),
                      (.staccato, false)])
    func isAnyHarmonic(extra: Extra,
                       expected: Bool) {
        #expect(extra.isAnyHarmonic == expected)
    }
}
