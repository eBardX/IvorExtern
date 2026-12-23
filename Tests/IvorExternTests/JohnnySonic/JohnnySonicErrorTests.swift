// © 2025–2026 John Gary Pusey (see LICENSE.md)

import IvorDKM
@testable import IvorExtern
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct JohnnySonicErrorTests {
}

// MARK: -

extension JohnnySonicErrorTests {
    @Test
    func category() {
        #expect(JohnnySonic.Error.noWorksToExport.category?.stringValue == "IvorExtern")
    }

    @Test
    func cause_otherCase() {
        #expect(JohnnySonic.Error.noWorksToExport.cause == nil)
    }

    @Test
    func cause_withoutUnderlyingError() {
        #expect(JohnnySonic.Error.parseFailure(nil).cause == nil)
    }

    @Test
    func cause_wrapsUnderlyingError() {
        let underlying = JohnnySonic.Error.noWorksToExport

        #expect(JohnnySonic.Error.convertFailure(underlying).cause?.message == underlying.message)
        #expect(JohnnySonic.Error.formatFailure(underlying).cause?.message == underlying.message)
        #expect(JohnnySonic.Error.parseFailure(underlying).cause?.message == underlying.message)
    }

    @Test
    func convertFailure_message() {
        let error = JohnnySonic.Error.convertFailure(nil)

        #expect(error.message == "Unable to convert Ivor work to JohnnySonic score")
    }

    @Test
    func formatFailure_message() {
        let error = JohnnySonic.Error.formatFailure(nil)

        #expect(error.message == "Unable to format JohnnySonic score")
    }

    @Test
    func inconsistentPitchNotation_message() {
        let error = JohnnySonic.Error.inconsistentPitchNotation

        #expect(error.message == "Score contains both absolute and keyboard pitch notations")
    }

    @Test
    func multipleWorksNotSupported_message() {
        let error = JohnnySonic.Error.multipleWorksNotSupported

        #expect(error.message == "Multiple works are not supported")
    }

    @Test
    func noWorksToExport_message() {
        let error = JohnnySonic.Error.noWorksToExport

        #expect(error.message == "No works to export")
    }

    @Test
    func parseFailure_message() {
        let error = JohnnySonic.Error.parseFailure(nil)

        #expect(error.message == "Unable to parse JohnnySonic score")
    }

    @Test
    func unsupportedFileFormat_message() {
        let error = JohnnySonic.Error.unsupportedFileFormat("dkm")

        #expect(error.message == "Unsupported file format: \u{2018}dkm\u{2019}")
    }

    @Test
    func unsupportedPitchNotation_message() {
        let error = JohnnySonic.Error.unsupportedPitchNotation(.absolute)

        #expect(error.message.hasPrefix("Unsupported pitch notation:"))
    }

    @Test
    func unsupportedTimeBasis_message() {
        let error = JohnnySonic.Error.unsupportedTimeBasis(.score)

        #expect(error.message == "Unsupported time basis: score")
    }

    @Test
    func validationFailure_message() {
        let error = JohnnySonic.Error.validationFailure([.nonFiniteParameter(commandIndex: 0, parameter: "a"),
                                                         .nonPositiveTempo(commandIndex: 1, tempo: 0)])
        let expected = "JohnnySonic score failed validation: Command 0 has a non-finite value for a; " +
            "Command 1 has a non-positive tempo (0.0)"

        #expect(error.message == expected)
    }
}
