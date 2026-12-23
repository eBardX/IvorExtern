// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel

private import IvorMIDI
private import XestiTools

// MARK: Internal Functions

// `work` with one more realization, named `name`, that plays each part on
// the channel the file gave it (its `midiChannel` extra): every instrument
// the part plays is assigned that channel, with the patch it plays as
// without an assignment, the program and bank of
// `Instrument.generalMIDIProgram` or else program 1. Choosing it changes
// the channels and nothing else. A work none of whose parts has a channel
// is returned as it is.
internal func addingChannelRealization(_ work: Work,
                                       name: String) -> Work {
    var partTables: [PartID: PatchTable] = [:]

    func addTables(_ parts: [Part<some Any, some Any>]) {
        for part in parts {
            guard let channel = intValue(part.extras, .midiChannel)
            else { continue }

            var assignments: [InstrumentID: PatchTable.Assignment] = [:]

            for instrumentID in work.instrumentIDs(playedBy: part) {
                let sound = work.instrument(instrumentID)?.generalMIDIProgram
                let program = sound.map { Int($0.program.uintValue) } ?? 1
                let kind: Patch.Kind = if let bank = sound?.bank {
                    .custom(program: program, bank: Int(bank.uintValue), name: nil)
                } else {
                    .generalMIDI1(program: program)
                }

                if let patch = Patch(kind) {
                    assignments[instrumentID] = PatchTable.Assignment(patch: patch, channel: channel)
                }
            }

            partTables[part.partID] = PatchTable(assignments)
        }
    }

    switch work.content.cases {
    case let .absoluteScore(parts, _, _, _):
        addTables(parts)

    case let .absoluteWall(parts, _):
        addTables(parts)

    case let .keyboardScore(parts, _, _, _):
        addTables(parts)

    case let .keyboardWall(parts, _):
        addTables(parts)

    case let .standardScore(parts, _, _, _):
        addTables(parts)

    case let .standardWall(parts, _):
        addTables(parts)
    }

    guard !partTables.isEmpty
    else { return work }

    var result = work

    do {
        try result.replaceRealizations(with: work.realizations + [Realization(name: name, partTables: partTables)])
    } catch {
        return work
    }

    return result
}
