// © 2026 John Gary Pusey (see LICENSE.md)

import IvorExtern
import IvorModel
import Testing

struct ExportOptionsTests {
}

// MARK: -

extension ExportOptionsTests {
    @Test
    func default_changesNothing() {
        #expect(!ExportOptions.default.beamsEighthsInPairs)
        #expect(ExportOptions.default.fermataMode == .tempoChanges)
        #expect(ExportOptions.default.midi == MIDIExportOptions())
        #expect(ExportOptions.default == ExportOptions())
    }

    @Test
    func equatable_comparesEighthBeaming() {
        #expect(ExportOptions(beamsEighthsInPairs: true) != ExportOptions())
    }

    @Test
    func equatable_comparesFermataModes() {
        #expect(ExportOptions(fermataMode: .notRealized) != ExportOptions())
    }

    @Test
    func equatable_comparesMIDIOptions() {
        #expect(ExportOptions(midi: MIDIExportOptions(ticksPerQuarterNote: 960)) != ExportOptions())
    }
}
