// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import Testing
import XestiTools

struct ImportOptionsTests {
}

// MARK: -

extension ImportOptionsTests {
    @Test
    func default_changesNothing() {
        #expect(ImportOptions.default.pedalSimplification == nil)
        #expect(ImportOptions.default.playsRepeats == nil)
        #expect(ImportOptions.default.instrumentChoices.isEmpty)
        #expect(ImportOptions.default.libraryInstruments.isEmpty)
        #expect(ImportOptions.default == ImportOptions())
    }

    @Test
    func equatable_comparesInstrumentChoices() {
        let options = ImportOptions(instrumentChoices: [nameLookup("Clarinet"): "clarinet-a"])

        #expect(options != ImportOptions())
        #expect(options != ImportOptions(instrumentChoices: [nameLookup("Clarinet"): "clarinet-d"]))
    }

    @Test
    func equatable_comparesLibraryInstruments() throws {
        let serpent = try #require(Instrument(name: "Serpent"))

        #expect(ImportOptions(libraryInstruments: [libraryEntry(serpent)]) != ImportOptions())
    }

    @Test
    func equatable_comparesPedalSimplification() {
        #expect(ImportOptions(pedalSimplification: .snap) == ImportOptions(pedalSimplification: .snap)) // swiftlint:disable:this identical_operands
        #expect(ImportOptions(pedalSimplification: .snap) != ImportOptions())
    }

    @Test
    func equatable_comparesPlaysRepeats() {
        #expect(ImportOptions(playsRepeats: false) != ImportOptions())
        #expect(ImportOptions(playsRepeats: false) != ImportOptions(playsRepeats: true))
    }

    @Test(arguments: ImportOptions.Key.allCases.filter { $0 != .pedalSimplification })
    func isOn_leftNil_takesTheDefault(key: ImportOptions.Key) {
        #expect(ImportOptions().isOn(key, defaults: [key: true]))
        #expect(!ImportOptions().isOn(key, defaults: [key: false]))
        #expect(!ImportOptions().isOn(key, defaults: [:]))
    }

    @Test
    func isOn_pedalSimplification_isNeverOnByItsMode() {
        #expect(!ImportOptions(pedalSimplification: .snap).isOn(.pedalSimplification, defaults: [:]))
    }

    @Test(arguments: [(ImportOptions(dropEmptyStavesAndVoices: true), ImportOptions.Key.dropEmptyStavesAndVoices),
                      (ImportOptions(joinBracedParts: true), .joinBracedParts),
                      (ImportOptions(joinTracksSharingChannel: true), .joinTracksSharingChannel),
                      (ImportOptions(playsRepeats: true), .playsRepeats),
                      (ImportOptions(strandsFromVoices: true), .strandsFromVoices)])
    func isOn_readsOnlyItsOwnOption(options: ImportOptions,
                                    key: ImportOptions.Key) {
        #expect(ImportOptions.Key.allCases.filter { options.isOn($0, defaults: [:]) } == [key])
    }

    @Test
    func isOn_valueBeatsTheDefault() {
        #expect(!ImportOptions(playsRepeats: false).isOn(.playsRepeats, defaults: [.playsRepeats: true]))
    }
}
