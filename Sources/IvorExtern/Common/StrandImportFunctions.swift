// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

// MARK: Internal Functions

// `noteTable` with `extra` added to every note's extras.
internal func addingNoteExtra<T, P>(_ extra: Extra,
                                    to noteTable: NoteTable<T, P>) -> NoteTable<T, P> {
    var result = noteTable

    for note in noteTable {
        result.updateExtras(noteID: note.noteID,
                            extras: Extras(elements: (note.extras?.elements ?? []) + [extra]))
    }

    return result
}

// The dynamic maps an importer read for a part and its strands, collapsed so that a strand
// keeps a map of its own only where it differs from the part's. A strand map of `nil` follows
// the part's.
//
// 1. Where the part has no dynamics of its own (every one the file wrote belonged to a staff
//    or voice), the first strand map becomes the part's, so that a staff with no dynamics
//    written for it — a piano's left hand, under marks written once between the staves —
//    follows the first staff's, as a player reads them.
// 2. A part's one strand never needs a map of its own: its map, if any, becomes the part's.
// 3. A strand map with the same entries as the part's is dropped.
internal func collapsedDynamicMaps<T>(partMap: DynamicMap<T>,
                                      strandMaps: [DynamicMap<T>?]) -> (partMap: DynamicMap<T>, strandMaps: [DynamicMap<T>?]) {
    var partMap = partMap

    if strandMaps.count == 1, let only = strandMaps[0] {
        return (only, [nil])
    }

    if partMap.isEmpty,
       let first = strandMaps.lazy.compactMap(\.self).first {
        partMap = first
    }

    let strandMaps = strandMaps.map { map in
        map.flatMap { hasSameEntries($0, partMap) ? nil : $0 }
    }

    return (partMap, strandMaps)
}

// `work` without its empty strands, for the `dropEmptyStavesAndVoices` import option. A
// part keeps one strand, even an empty one.
internal func droppingEmptyStrands(_ work: Work) throws -> Work {
    var work = work

    _ = try work.removeEmptyStrands()

    return work
}

// Whether two dynamic maps have the same entries, in order, apart from their identities.
internal func hasSameEntries<T>(_ lhs: DynamicMap<T>,
                                _ rhs: DynamicMap<T>) -> Bool {
    lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { lhsEntry, rhsEntry in
        lhsEntry.time == rhsEntry.time && lhsEntry.dynamic == rhsEntry.dynamic && lhsEntry.extras == rhsEntry.extras
    }
}

// Whether two instrument tables have the same entries, in order, apart from their identities.
internal func hasSameEntries<T>(_ lhs: InstrumentTable<T>,
                                _ rhs: InstrumentTable<T>) -> Bool {
    lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { lhsEntry, rhsEntry in
        lhsEntry.time == rhsEntry.time && lhsEntry.instrumentID == rhsEntry.instrumentID && lhsEntry.extras == rhsEntry.extras
    }
}

// One part from the per-voice parts an importer read, laid out on `staves` (each the indices,
// into `voices`, of the voices written on it, in order), for the formats that read voices one
// at a time (ABC, Guido): several staves give a strand per staff, its voices' notes merged,
// and one staff (or `strandsFromVoices`) a strand per voice. A note on a staff of several
// voices keeps its voice there (`exportVoice`); each strand records its staff (`exportStaff`,
// when the part has more than one strand or staff) and the clef in `clefs` of its first
// voice that has one (`exportClef`).
//
// The part takes the first voice's name and its instrument table, pan, extras and
// interpretation rules, each pedal's first table, and every voice's marks, coinciding marks
// once. A strand takes its first voice's balance. A strand made from one voice, in a part of
// several strands, takes that voice's name
// in `strandNames` (its part name, if none is given); others are unnamed. Dynamic maps are collapsed (see `collapsedDynamicMaps`), a voice with
// no dynamics following the part's; a strand whose voice has an instrument table unlike the
// part's keeps it as its own.
internal func joinedVoiceParts<T, P>(_ voices: [Part<T, P>],
                                     staves: [[Int]],
                                     clefs: [String?],
                                     strandNames: [String]? = nil,
                                     strandsFromVoices: Bool) -> Part<T, P> {
    let first = voices[staves[0][0]]
    let staffOfVoice = Dictionary(uniqueKeysWithValues: staves.enumerated().flatMap { staff, indices in
        indices.map { ($0, staff + 1) }
    })
    let strandVoices: [[Int]] = staves.count > 1 && !strandsFromVoices ? staves : staves.flatMap { $0.map { [$0] } }
    let writesStaff = staves.count > 1 || strandVoices.count > 1
    var strands: [Strand<T, P>] = []
    var strandMaps: [DynamicMap<T>?] = []

    for indices in strandVoices {
        let staff = staffOfVoice[indices[0]] ?? 1
        let onStaff = staves[staff - 1]
        var noteTable = NoteTable<T, P>()

        for index in indices {
            let voiceNotes = voices[index].mergedNoteTable

            if onStaff.count > 1, let number = onStaff.firstIndex(of: index) {
                noteTable.merge(with: addingNoteExtra(Extra(name: Extra.exportVoice.name, values: [.int(number + 1)]),
                                                      to: voiceNotes))
            } else {
                noteTable.merge(with: voiceNotes)
            }
        }

        var elements: [Extra] = []

        if writesStaff {
            elements.append(Extra(name: Extra.exportStaff.name, values: [.int(staff)]))
        }

        if let clef = indices.lazy.compactMap({ clefs[$0] }).first {
            elements.append(Extra(name: Extra.exportClef.name, values: [.string(clef)]))
        }

        let instrumentTable = voices[indices[0]].instrumentTable

        strandMaps.append(indices.lazy.map { voices[$0].dynamicMap }.first { !$0.isEmpty })
        let voiceName = strandNames?[indices[0]] ?? voices[indices[0]].name

        strands.append(Strand(name: indices.count == 1 && strandVoices.count > 1 ? voiceName : "",
                              noteTable: noteTable,
                              instrumentTable: hasSameEntries(instrumentTable, first.instrumentTable) ? nil : instrumentTable,
                              balance: voices[indices[0]].strands.first?.balance ?? 0,
                              extras: elements.isEmpty ? nil : Extras(elements: elements)))
    }

    let ordered = staves.flatMap(\.self).map { voices[$0] }
    let (partMap, collapsedMaps) = collapsedDynamicMaps(partMap: DynamicMap(), strandMaps: strandMaps)
    var pedals: [Pedal: PedalTable<T>] = [:]

    for voice in ordered {
        for (pedal, table) in voice.pedals where pedals[pedal] == nil && !table.isEmpty {
            pedals[pedal] = table
        }
    }

    for index in strands.indices {
        strands[index].dynamicMap = collapsedMaps[index]
    }

    return Part(name: first.name,
                strands: strands,
                dynamicMap: partMap,
                instrumentTable: first.instrumentTable,
                panMap: ordered.lazy.map(\.panMap).first { !$0.isEmpty } ?? first.panMap,
                pedals: pedals,
                markTable: mergedMarkTables(ordered.map(\.markTable)),
                interpretationRules: first.interpretationRules,
                extras: first.extras)
}

// Mark tables read per voice or per staff, merged into one, keeping a single copy of marks
// that coincide (a fermata written over both staves of a piano chord).
internal func mergedMarkTables<T>(_ tables: [MarkTable<T>]) -> MarkTable<T> {
    var merged = MarkTable<T>()

    for table in tables {
        for entry in table where !merged.contains(where: { $0.time == entry.time && $0.mark == entry.mark }) {
            merged.insert(time: entry.time, mark: entry.mark)
        }
    }

    return merged
}
