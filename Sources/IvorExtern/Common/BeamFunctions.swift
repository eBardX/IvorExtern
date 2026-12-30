// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

// MARK: Internal Functions

//
// `noteTable`, a voice an importer has read, with an `exportBeam` on each note of the `groups` that
// the exporters would beam otherwise in `bars`. A group they'd beam the same way needs none, and
// one they couldn't write back gets none: one that crosses a bar line, or has a tied note, say.
//
internal func addingBeamHints(_ groups: [WrittenBeamGroup],
                              to noteTable: NoteTable<ScoreTime, Pitch>,
                              in bars: [ExportBar]) -> NoteTable<ScoreTime, Pitch> {
    let tones = ExportTone.tones(of: noteTable)

    guard !groups.isEmpty,
          let end = tones.map(\.end).max()
    else { return noteTable }

    let bars = bars.filter { $0.start < end }
    let boundaries = Set([.zero, end] + bars.map(\.start) + tones.flatMap { [$0.attack, $0.end] }).sorted()
    var beamsByAttack: [ScoreTime: [ExportBeam]] = [:]
    var groupIndex = 0
    let groups = groups.sorted { $0.start < $1.start }

    for (bar, pieces) in ExportSpeller.barPieces(of: ExportSlice.slices(of: tones, at: boundaries), in: bars) {
        let usualPieces = ExportBeamer.beamed(pieces, in: bar)
        let indices = Dictionary(uniqueKeysWithValues: pieces.indices.map { (pieces[$0].slice.start, $0) })

        while groupIndex < groups.count, groups[groupIndex].start < bar.end || bar.start == bars.last?.start {
            let hints = _hints(groups[groupIndex], pieces: usualPieces, indices: indices, in: bar)

            beamsByAttack.merge(hints) { $1 }
            groupIndex += 1
        }
    }

    var result = noteTable

    for note in noteTable {
        if let beams = beamsByAttack[note.attack] {
            result.updateExtras(noteID: note.noteID,
                                extras: Extras(elements: (note.extras?.elements ?? []) + [convertToExtra(beams)]))
        }
    }

    return result
}

// The beams of an `exportBeam` in `extras`: none for a `single`, and `nil` if there's no such extra
// or it isn't a valid one.
internal func convertToExportBeams(_ extras: Extras?) -> [ExportBeam]? {
    guard let extra = extras?.elements.first(where: { $0.name == Extra.exportBeam.name }),
          !extra.values.isEmpty
    else { return nil }

    if extra.values == [.string(singleName)] {
        return []
    }

    var beams: [ExportBeam] = []

    for value in extra.values {
        guard case let .string(name) = value,
              let beam = ExportBeam(rawValue: name)
        else { return nil }

        beams.append(beam)
    }

    return beams
}

// `beams` as an `exportBeam`, a `single` if there are none.
internal func convertToExtra(_ beams: [ExportBeam]) -> Extra {
    Extra(name: Extra.exportBeam.name,
          values: beams.isEmpty ? [.string(singleName)] : beams.prefix(8).map { .string($0.rawValue) })
}

// MARK: Private Constants

private let singleName = "single"

// MARK: Private Functions

// The beams to hint for the notes of `group`, by attack; empty if it needs or can have no hint.
// `pieces` have their usual beams.
private func _hints(_ group: WrittenBeamGroup,
                    pieces: [ExportPiece],
                    indices: [ScoreTime: Int],
                    in bar: ExportBar) -> [ScoreTime: [ExportBeam]] {
    var hints: [ScoreTime: [ExportBeam]] = [:]
    let members = group.attacks.compactMap { indices[$0] }

    guard members.count == group.attacks.count
    else { return [:] }

    let runs: [[Int]] = group.beams == nil ? ExportBeamer.flaggedRuns(members, of: pieces) : [members]

    for run in runs {
        let beams = group.beams ?? ExportBeamer.beams(joining: run, of: pieces, in: bar)

        if ExportBeamer.canBeam(run, of: pieces, as: beams),
           zip(run, beams).contains(where: { pieces[$0].beams != $1 }) {
            for (index, beams) in zip(run, beams) {
                hints[pieces[index].slice.start] = beams
            }
        }
    }

    return hints
}
