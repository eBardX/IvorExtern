// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

private import IvorGeneralMIDI
private import IvorInstrument
private import IvorMIDI

//
// How the formats that write staves lay out one part: how many staves it has, each staff's
// clef, and its voices, each on a staff, holding some of one strand's notes.
//
// The layout comes from the strands' hints where they have them (`exportStaff`, `exportClef`,
// and each note's `exportVoice`), and is worked out where they don't:
//
// - **Staves:** a strand's `exportStaff`. Without one, a part of one strand has one staff; a
//   part of several strands has a staff per strand when its instrument is a keyboard or harp
//   (General MIDI pianos 1–8, celesta 9, organs 17–24, harp 47), and otherwise one staff. A
//   strand without a hint in a part whose other strands have one goes on a staff of its own
//   after theirs if the part is a keyboard's, and otherwise on the first.
// - **Clefs:** the `exportClef` of the first strand on a staff that has one; otherwise treble
//   when most of the staff's notes are at or above middle C, and bass otherwise. An exporter
//   first gives each staff without a hint its instrument's clef as one (see
//   `statingClefs(of:in:)`), so this fallback is for instruments with no clefs.
// - **Voices:** a strand's notes, split by their `exportVoice`. A strand whose notes have none
//   is split where its lines overlap (see `ExportVoiceSplitter`), as long as its staff has no
//   more than four voices, and a note without one in a strand whose other notes have one goes in
//   the strand's first voice. An empty strand is one voice too, of rests, so that it keeps its
//   staff.
// - **Hidden rests:** those of a strand's later voices, and of a strand whose notes say they
//   were a later voice than an earlier strand's on the same staff, as when a staff of two
//   voices is imported as two strands. Other strands sharing a staff, such as two players,
//   show their rests.
//
// Voices are numbered from 1 through the part, staff by staff, then strand by strand.
//
internal struct ExportLayout {

    // MARK: Internal Initializers

    internal init(part: Part<ScoreTime, Pitch>,
                  in work: Work) {
        let staffOfStrand = Self._staves(of: part,
                                         in: work)
        let staffCount = staffOfStrand.max() ?? 1
        var voices: [Voice] = []

        for staff in 1...staffCount {
            let strandIndices = part.strands.indices.filter { staffOfStrand[$0] == staff }
            let tables = Self._voiceTables(of: strandIndices.map { part.strands[$0].noteTable })

            var firstNumber: Int?

            for (strandIndex, strandTables) in zip(strandIndices, tables) {
                let number = strandTables.first.flatMap { $0.lazy.compactMap { intValue($0.extras, .exportVoice) }.min() }
                let isLaterVoice = number.flatMap { number in firstNumber.map { $0 < number } } ?? false

                firstNumber = [firstNumber, number].compactMap(\.self).min()

                for (index, noteTable) in strandTables.enumerated() {
                    voices.append(Voice(hidesRests: index > 0 || isLaterVoice,
                                        isFirstOfStrand: index == 0,
                                        noteTable: noteTable,
                                        number: voices.count + 1,
                                        staff: staff,
                                        strandIndex: strandIndex))
                }
            }
        }

        self.clefs = (1...staffCount).map { staff in
            let strands = part.strands.indices.filter { staffOfStrand[$0] == staff }.map { part.strands[$0] }

            return strands.lazy.compactMap { stringValue($0.extras, .exportClef) }.first
                ?? Self._clef(for: strands.flatMap { $0.noteTable.map(\.startPitch) })
        }
        self.staffCount = staffCount
        self.voices = voices
    }

    // MARK: Internal Instance Properties

    //
    // Each staff's clef, by its `exportClef` name, from the first staff.
    //
    internal let clefs: [String]

    internal let staffCount: Int

    internal let voices: [Voice]
}

// MARK: -

extension ExportLayout {

    // MARK: Internal Type Methods

    //
    // `part` with each staff that no strand gives a clef hint given its instrument's clef, as
    // an `exportClef` hint on each of its strands, so that everything that follows the hints
    // follows it too: whether a format writes the clef, and whether the part reads at sounding
    // pitch (see `WrittenPart`). An exporter calls this on each concert part before anything
    // else.
    //
    // The instrument is the one the staff's first strand starts on. A staff takes the first of
    // its clefs that keeps most of the staff's notes within `maximumLedgerLines` of the staff,
    // judged as the clef would show them (written pitch, or sounding pitch for a clef that
    // reads at pitch), or failing that the one that keeps the most. A part of several staves
    // tries its second staff's instrument's second clef first, and so on, so that a piano's
    // staves land on treble and bass; an empty staff takes the clef it would try first. A staff
    // whose instrument has no clefs is left as it is.
    //
    internal static func statingClefs(of part: Part<ScoreTime, Pitch>,
                                      in work: Work) -> Part<ScoreTime, Pitch> {
        let staffOfStrand = _staves(of: part,
                                    in: work)
        let staffCount = staffOfStrand.max() ?? 1
        var result = part

        for staff in 1...staffCount {
            let strands = part.strands.indices.filter { staffOfStrand[$0] == staff }.map { part.strands[$0] }

            guard !strands.contains(where: { stringValue($0.extras, .exportClef) != nil }),
                  let clef = _instrumentClef(of: strands,
                                             staff: staff,
                                             staffCount: staffCount,
                                             part: part,
                                             in: work)
            else { continue }

            let hint = Extra(name: Extra.exportClef.name,
                             values: [.string(clef.rawValue)])

            for strand in strands {
                result.modifyStrand(strand.strandID) { $0.extras = Extras(elements: ($0.extras?.elements ?? []) + [hint]) }
            }
        }

        return result
    }

    // MARK: Internal Instance Properties

    //
    // Whether notes must say which voice and staff they're in: whenever there's more than one
    // of either.
    //
    internal var writesVoices: Bool {
        voices.count > 1 || staffCount > 1
    }

    // MARK: Internal Instance Methods

    //
    // For the formats that write each voice on its own (ABC, Guido): `part` as one part of one
    // strand per voice of this layout, in order. Each voice part follows its strand's
    // instrument table; the part's dynamics go to the first voice of the first strand that
    // follows them, and a strand's own to its first voice; every voice keeps its strand's
    // balance, and its staff's clef if that's a hint; the part's pan, pedals and extras go
    // to the first voice only; its harp pedals and muffles to the last, on the last staff, as
    // MusicXML writes them below it; and every voice keeps the part's marks, but for those in its hidden rests. The first voice takes
    // the part's name, and a strand's first voice after it the strand's.
    //
    internal func voiceParts(of part: Part<ScoreTime, Pitch>) -> [Part<ScoreTime, Pitch>] {
        let partDynamicsVoice = voices.firstIndex { part.strands[$0.strandIndex].dynamicMap == nil && $0.isFirstOfStrand }

        return voices.enumerated().map { index, voice in
            let strand = part.strands[voice.strandIndex]
            let ownMap = voice.isFirstOfStrand ? strand.dynamicMap : nil
            let name = index == 0 ? part.name : (voice.isFirstOfStrand ? strand.name : "")
            let isHinted = voices.contains { $0.staff == voice.staff && stringValue(part.strands[$0.strandIndex].extras, .exportClef) != nil }
            let clef = Extra(name: Extra.exportClef.name, values: [.string(clefs[voice.staff - 1])])

            return Part(name: name,
                        strands: [Strand(noteTable: voice.noteTable, balance: strand.balance, extras: isHinted ? Extras(elements: [clef]) : nil)],
                        dynamicMap: ownMap ?? (index == partDynamicsVoice ? part.dynamicMap : DynamicMap()),
                        instrumentTable: part.instrumentTable(for: strand),
                        panMap: index == 0 ? part.panMap : PanMap(),
                        pedals: index == 0 ? part.pedals : [:],
                        harpPedals: index == voices.count - 1 ? part.harpPedals : HarpPedalTable(),
                        harpMuffles: index == voices.count - 1 ? part.harpMuffles : HarpMuffleTable(),
                        markTable: voice.markTable(of: part),
                        interpretationRules: part.interpretationRules,
                        extras: index == 0 ? part.extras : nil)
        }
    }

    // MARK: Private Type Properties

    private static let keyboardPrograms: Set<Int> = Set(1...9).union(17...24).union([47])

    // How far outside its staff a note can lie and still suit a clef.
    private static let maximumLedgerLines = 3

    // The most voices a staff is split into: two with stems up and two with stems down.
    private static let maximumVoicesPerStaff = 4

    // MARK: Private Type Methods

    private static func _clef(for pitches: [Pitch]) -> String {
        let high = pitches.filter { $0 >= .c4 }.count

        return pitches.isEmpty || high * 2 >= pitches.count ? "treble" : "bass"
    }

    //
    // A strand's notes split by their `exportVoice`, in voice order, or all of them as one voice
    // when none has one. A strand of no notes is one empty voice.
    //
    private static func _hintedVoiceTables(of noteTable: NoteTable<ScoreTime, Pitch>) -> [NoteTable<ScoreTime, Pitch>] {
        let numbers = noteTable.map { intValue($0.extras, .exportVoice) }
        let distinct = Set(numbers.compactMap(\.self)).sorted()

        guard distinct.count > 1
        else { return [noteTable] }

        let first = distinct[0]

        return distinct.map { number in
            var table = noteTable

            for (note, noteNumber) in zip(noteTable, numbers) where (noteNumber ?? first) != number {
                table.remove(noteID: note.noteID)
            }

            return table
        }
    }

    //
    // The clef a staff of `strands` takes from its instrument, or `nil` if the instrument has
    // no clefs (see `statingClefs(of:in:)`).
    //
    private static func _instrumentClef(of strands: [Strand<ScoreTime, Pitch>],
                                        staff: Int,
                                        staffCount: Int,
                                        part: Part<ScoreTime, Pitch>,
                                        in work: Work) -> Instrument.Clef? {
        guard let first = strands.first
        else { return nil }

        let instrumentID = work.resolvedInstrumentID(part.instrumentTable(for: first).first?.instrumentID)

        guard let profile = work.instrument(instrumentID)?.profile,
              !profile.clefs.isEmpty
        else { return nil }

        let lead = profile.clefs[staffCount > 1 ? min(staff - 1, profile.clefs.count - 1) : 0]
        var concert: [Pitch] = []
        var written: [Pitch] = []

        for strand in strands {
            let map = work.writtenPitchMap(for: part,
                                           strand: strand)

            for note in strand.noteTable {
                concert.append(note.startPitch)
                written.append(map.writtenPitch(forConcert: note.startPitch, at: note.attack) ?? note.startPitch)
            }
        }

        guard !concert.isEmpty
        else { return lead }

        let positions = -2 * maximumLedgerLines...8 + (2 * maximumLedgerLines)
        var best = (clef: lead, count: -1)

        for clef in [lead] + profile.clefs.filter({ $0 != lead }) {
            let pitches = WrittenPart.readsAtPitch(clef.rawValue, profile: profile) ? concert : written
            let count = pitches.count { positions.contains(clef.staffPosition(of: $0)) }

            if count * 2 > pitches.count {
                return clef
            }

            if count > best.count {
                best = (clef, count)
            }
        }

        return best.clef
    }

    //
    // Whether the part's first instrument (its table's first entry, or the work's default if
    // the table is empty or that entry returns to it) sounds as a keyboard.
    //
    private static func _isKeyboard(_ part: Part<ScoreTime, Pitch>,
                                    in work: Work) -> Bool {
        let instrumentID = work.resolvedInstrumentID(part.instrumentTable.first?.instrumentID)
        let program = work.instrument(instrumentID)?.generalMIDIProgram.map { Int($0.program.uintValue) }

        return program.map(keyboardPrograms.contains) ?? false
    }

    //
    // Each strand's staff, from 1, numbered without gaps in the order the hints give.
    //
    private static func _staves(of part: Part<ScoreTime, Pitch>,
                                in work: Work) -> [Int] {
        let hints = part.strands.map { intValue($0.extras, .exportStaff).flatMap { $0 >= 1 ? $0 : nil } }
        let isKeyboard = _isKeyboard(part,
                                     in: work)

        guard hints.contains(where: { $0 != nil })
        else {
            return isKeyboard ? Array(1...part.strands.count) : Array(repeating: 1, count: part.strands.count)
        }

        let ranks = Dictionary(uniqueKeysWithValues: Set(hints.compactMap(\.self)).sorted().enumerated().map { ($1, $0 + 1) })
        var nextStaff = ranks.count

        return hints.map { hint in
            if let hint, let rank = ranks[hint] {
                return rank
            }

            guard isKeyboard
            else { return 1 }

            nextStaff += 1

            return nextStaff
        }
    }

    //
    // The voices of each strand on one staff: its hinted ones, or, if it has no hints, its
    // overlapping lines, as far as the staff has room for them.
    //
    private static func _voiceTables(of noteTables: [NoteTable<ScoreTime, Pitch>]) -> [[NoteTable<ScoreTime, Pitch>]] {
        var tables = noteTables.map(_hintedVoiceTables)

        for (index, noteTable) in noteTables.enumerated() where noteTable.allSatisfy({ intValue($0.extras, .exportVoice) == nil }) {
            let otherCount = tables.reduce(0) { $0 + $1.count } - 1
            let voices = ExportVoiceSplitter.voices(of: noteTable,
                                                    limit: max(1, maximumVoicesPerStaff - otherCount))

            guard voices.count > 1
            else { continue }

            tables[index] = voices.map { voice in
                var table = noteTable

                for note in noteTable where !voice.contains(note.noteID) {
                    table.remove(noteID: note.noteID)
                }

                return table
            }
        }

        return tables
    }
}

// MARK: - Sendable

extension ExportLayout: Sendable {
}
