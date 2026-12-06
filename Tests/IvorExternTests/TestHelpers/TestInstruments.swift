// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorInstrument
import IvorModel
import Synchronization

// Instrument definitions for tests, each under an identity spelled from its data, so the same
// name, short name, program and bank always give the same `InstrumentID`. Each one asked for is
// remembered, so a work a test builds can be handed every definition its tables might refer to
// (`testInstruments()`), with Vanilla (`vanillaID`) its default, as an importer's would be.

internal let vanillaID = instrumentID("Vanilla")

// The definition `work` plays for an instrument table entry's identity: the entry's own, or
// the work's default for `nil`.
internal func instrument(_ instrumentID: InstrumentID?,
                         in work: Work) -> Instrument {
    work.instrument(work.resolvedInstrumentID(instrumentID)) ?? work.defaultInstrument
}

// The name of the definition `work` plays for each of a table's entries.
internal func instrumentNames(_ instrumentTable: InstrumentTable<some Any>,
                              in work: Work) -> [String] {
    instrumentTable.map { instrument($0.instrumentID, in: work).name }
}

// The identity of the definition with this name, short name, program (1–128) and bank, which
// must make a valid definition.
internal func instrumentID(_ name: String,
                           shortName: String? = nil,
                           program: Int? = nil,
                           bank: Int? = nil) -> InstrumentID {
    let instrument = testInstrument(name,
                                    shortName: shortName,
                                    program: program,
                                    bank: bank)
    let key = [name, shortName ?? "", program.map(String.init) ?? "", bank.map(String.init) ?? ""].joined(separator: "\u{0}")
    // swiftlint:disable:next force_unwrapping
    let instrumentID = InstrumentID(stringValue: "I$" + _base62(_fnv1a(key)).padding(toLength: 22, withPad: "0", startingAt: 0))!

    registry.withLock { $0[instrumentID] = instrument }

    return instrumentID
}

// The definition with this name, short name, program (1–128) and bank, which must make a valid
// definition; a bank needs a program.
internal func testInstrument(_ name: String,
                             shortName: String? = nil,
                             program: Int? = nil,
                             bank: Int? = nil) -> Instrument {
    precondition(bank == nil || program != nil, "a bank needs a program")

    let defaultProgram = program.map { Instrument.DefaultProgram(program: $0, bank: bank)! }  // swiftlint:disable:this force_unwrapping

    // swiftlint:disable:next force_unwrapping
    return Instrument(name: name, shortName: shortName, profile: Instrument.Profile(defaultProgram: defaultProgram))!
}

// Remembers every definition `work` holds, so a work a test builds from its parts (with
// `testInstruments()`) plays and writes them as `work` would.
internal func registerInstruments(of work: Work) {
    registry.withLock { $0.merge(work.instruments) { current, _ in current } }
}

// An empty work holding every definition asked for so far, with Vanilla its default, for code
// that reads a part's definitions through its work.
internal func testWork() -> Work {
    Work(instruments: testInstruments(),
         defaultInstrumentID: vanillaID)
}

// Every definition asked for so far, Vanilla's among them.
internal func testInstruments() -> [InstrumentID: Instrument] {
    _ = vanillaID

    return registry.withLock { $0 }
}

private let registry = Mutex<[InstrumentID: Instrument]>([:])

private func _base62(_ value: UInt64) -> String {
    let digits = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    var value = value
    var result = ""

    repeat {
        result.append(digits[Int(value % 62)])
        value /= 62
    } while value > 0

    return result
}

private func _fnv1a(_ text: String) -> UInt64 {
    var hash: UInt64 = 0xcbf29ce484222325

    for byte in text.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x00000100000001b3
    }

    return hash
}
