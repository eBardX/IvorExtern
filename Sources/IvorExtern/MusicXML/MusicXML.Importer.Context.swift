// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

// The running resolution scope threaded through one part's walk, across every
// measure the `Plan` visits (a measure may be visited more than once, for a
// repeat). `activeDivisions`/`times`/`transposes` mirror `<attributes>`
// inheritance, replayed live as `<attributes>` items are encountered — the
// same values every time a given measure is (re-)visited, since a repeat
// replays that measure's own `<attributes>` items verbatim. `cursor` is
// relative to `measureStart` and resets every measure visit; `lastDuration`
// is the previous non-chord note's (or rest's) length, used to back-date a
// folded chord tone's onset to its lead note's; `measureAdvance` is the
// furthest position any voice reached during the current measure visit.
//
// `noteTables`/`pendingTies`/`voiceIDs` are keyed by the MusicXML `<voice>`
// identifier (`nil` for a part's implicit, undeclared voice), in
// first-appearance order; the importer makes them into the part's strands
// (see `MusicXML.Importer._convert(_:groupName:strandsFromVoices:warnings:)`).
// A tied note is not inserted
// immediately: its entry in `pendingTies` accumulates duration until a
// matching (by sounding pitch) tie-stop note closes it, or the voice ends,
// mirroring the walker shape used by every other format's importer.
//
// `noteDynamicEvents`, keyed the same way, collects each note's own
// `dynamics` attribute (a MIDI-style velocity), while `directionDynamicEvents`
// collects each `<direction>`'s and bare `<sound>`'s own dynamic — a
// `<sound>`'s own `dynamics` attribute (also MIDI-style) when present,
// falling back to that direction's notated, visual-only `<dynamics>` mark or
// a `<wedge>` hairpin endpoint — those aren't tied to any one voice, so
// they're part-wide like `tempoEvents`/`panEvents`. Each event's own `Kind`
// says whether it should read as an instant step or, for a wedge endpoint,
// glide smoothly to the next — see `DynamicEvent.Kind`'s own comment. The
// importer prefers a voice's own `noteDynamicEvents` when it has any and
// falls back to `directionDynamicEvents` otherwise — see
// `MusicXML.Importer._makeDynamicMap`.
//
// `barlines` holds one entry per measure visit with a meter in force: where
// the measure starts, the meter of its `<time>`, and the `meterSymbol` of a
// `<time>` written in that measure — what `makeMeterTable(_:)` builds the
// work's meter table from.
//
// `harpPedalEvents` holds the part's harp pedal diagrams and change text, and
// `harpMuffleEvents` its harp muffles, in reading order, for
// `makeHarpPedalTable(_:)` and `makeHarpMuffleTable(_:)`.
//
// `keyEvents` holds each `<key>` for the part's first staff (or all
// its staves) as it's met, along the play order, with the key
// `convertToKey(_:)` gives it — what `makeKeyTable(_:)` builds the work's
// key table from. A key it can't represent is left out.
//
// `transpositionEvents` holds the part's transposition each time it changes, along the play
// order: the part-wide (`number`-less) `<transpose>` in force, else staff 1's, or, in a
// concert score (`isConcertScore`), the `<for-part>` one. In a concert score `transposes` stays
// empty, since its notes are written at sounding pitch.
//
// `staffCount` is the most `<staves>` any `<attributes>` declared (1 if
// none did), and `clefs` the first `<clef>` of each staff (by its `number`,
// 1 if absent): what the importer lays the part's strands out by.
// `voiceStaffCounts` counts, for each voice, its notes and rests on each
// staff, so that a voice can be given the staff most of its notes are on
// (its home staff); `voiceInstrumentEvents` holds, for each of its pitched
// notes, its attack and the `<instrument>` it names, if any; and
// `instrumentChangeEvents` holds each `<instrument-change>` in a `<sound>`,
// by the `<score-instrument>` it names, whatever voice it's in.
//
// `lastDirectionDynamics` is the dynamic level in effect, per `<staff>`
// (`nil` for directions with none), as of the most recently recorded
// `directionDynamicEvents` entry, used as a wedge's
// implicit starting level and as the level a wedge shifts one step from
// when it has no explicit target dynamic written after it — `<wedge>`
// carries only a crescendo/diminuendo direction, not a level.
// `pendingWedges`, keyed by a wedge's optional `number` exactly as
// MusicXML itself distinguishes concurrent wedges, holds an open wedge's
// starting beat, level, and kind (`.crescendo`/`.diminuendo`) until its
// matching `.stop`.
//
// The ornamentation state is per voice too. `graceRuns` holds the grace
// notes read since a voice's last regular note (see `GraceRun`);
// `lastChords` the duration and tones of its last regular note or chord,
// which a figure after a note follows; `lastEvents` the span of its last
// note, chord or rest, which a fermata on a bar line spans;
// `pendingTremolos` the first note of an open two-note tremolo; `wavyLines`
// the trill of each open wavy line, by number; and `markTables` its
// fermatas on rests and bar lines and its caesuras. `arpeggioGroups` gives
// each `<arpeggiate>` number at each attack its group, shared by every
// voice of the part, and `nextArpeggioGroup` numbers them across the
// score. `nonArpeggiateAttacks` and `warningCounts` count what's dropped.
extension MusicXML.Importer {

    // MARK: Internal Nested Types

    internal struct Context {

        // MARK: Internal Instance Properties

        internal var activeDivisions: Int?
        internal var arpeggioGroups: [BeatTime: [UInt: ArpeggioGroup]] = [:]
        internal var barlines: [(beatTime: BeatTime, meter: Meter, extras: Extras?)] = []
        internal var clefs: [UInt: MXLClef.Content] = [:]
        internal var cursor: MusicXML.Duration = .zero
        internal var directionDynamicEvents: [DynamicEvent] = []
        internal var graceRuns: [String?: GraceRun] = [:]
        internal var harpMuffleEvents: [(beatTime: BeatTime, muffle: HarpMuffle)] = []
        internal var harpPedalEvents: [(beatTime: BeatTime, changes: HarpPedals.Changes, isDiagram: Bool)] = []
        internal var instrumentChangeEvents: [(beatTime: BeatTime, id: String)] = []
        internal var isConcertScore = false
        internal var keyEvents: [(beatTime: BeatTime, key: Key)] = []
        internal var lastChords: [String?: (duration: BeatDuration, tones: [ToneRef])] = [:]
        internal var lastDirectionDynamics: [UInt?: Dynamic] = [:]
        internal var lastDuration: MusicXML.Duration = .zero
        internal var lastEvents: [String?: (attack: BeatTime, duration: BeatDuration)] = [:]
        internal var markTables: [String?: MarkTable<BeatTime>] = [:]
        internal var measureAdvance: MusicXML.Duration = .zero
        internal var measureStart: MusicXML.Duration = .zero
        internal var nextArpeggioGroup: UInt = 1
        internal var nonArpeggiateAttacks: Set<BeatTime> = []
        internal var noteDynamicEvents: [String?: [(beatTime: BeatTime, dynamic: Dynamic)]] = [:]
        internal var noteTables: [String?: NoteTable<BeatTime, IvorTuning.Pitch>] = [:]
        internal var openPedals: [UInt: Pedal] = [:]
        internal var panEvents: [(beatTime: BeatTime, pan: Pan)] = []
        internal var pedalEvents: [(beatTime: BeatTime, pedal: Pedal, level: Pedal.Level)] = []
        internal var pendingTies: [String?: [IvorTuning.Pitch: PendingTie]] = [:]
        internal var pendingTremolos: [String?: PendingTremolo] = [:]
        internal var pendingWedges: [MXLNumberLevel?: MusicXML.Importer.PendingWedge] = [:]
        internal var staffCount = 1
        internal var tempoEvents: [(beatTime: BeatTime, tempo: Tempo)] = []
        internal var times: [UInt?: MXLTime] = [:]
        internal var transposes: [UInt?: MXLTranspose] = [:]
        internal var transpositionEvents: [(beatTime: BeatTime, transpose: MXLTranspose.Content)] = []
        internal var voiceIDs: [String?] = []
        internal var voiceInstrumentEvents: [String?: [(beatTime: BeatTime, id: String?)]] = [:]
        internal var voiceStaffCounts: [String?: [UInt: Int]] = [:]
        internal var warningCounts: [ExternWarning.Kind: Int] = [:]
        internal var wavyLines: [String?: [UInt: NoteTable<BeatTime, IvorTuning.Pitch>.Ornament]] = [:]
    }
}

// MARK: -

extension MusicXML.Importer.Context {

    // MARK: Internal Instance Methods

    // A mark in a voice's mark table.
    internal mutating func addMark(_ mark: Mark<BeatTime>,
                                   at time: BeatTime,
                                   voiceID: String?) {
        markTables[voiceID, default: MarkTable()].insert(time: time, mark: mark)
    }

    internal mutating func advance(_ duration: MusicXML.Duration) {
        cursor += duration

        if measureAdvance < cursor {
            measureAdvance = cursor
        }
    }

    // An `<attributes>`' transposition: in a concert score, its part-wide (or first staff's)
    // `<for-part>`, and any `<transpose>` is ignored, with a warning, since the notes already
    // sound as written; otherwise its `<transpose>`s, by staff, recording the part-wide (or
    // first staff's) one.
    internal mutating func applyTranspositions(_ content: MXLAttributes.Content) {
        switch content {
        case let .forPart(forParts):
            guard isConcertScore,
                  let forPart = forParts.first(where: { $0.number == nil }) ?? forParts.first(where: { $0.number?.uintValue == 1 })
            else { break }

            recordTransposition(forPart.transpose)

        case let .transpose(elements):
            guard !elements.isEmpty
            else { break }

            guard !isConcertScore
            else { report(.ignoredConcertTranspose); break }

            for transpose in elements {
                transposes[transpose.number?.uintValue] = transpose
            }

            if let transpose = transposes[nil] ?? transposes[1] {
                recordTransposition(transpose.content)
            }
        }
    }

    // The level in effect on `staff` as of the last dynamic recorded there,
    // or else as of the last one without a staff.
    internal func lastDirectionDynamic(on staff: UInt?) -> Dynamic {
        lastDirectionDynamics[staff] ?? lastDirectionDynamics[nil] ?? .mp
    }

    // Registers `id` as a voice this part carries, in first-appearance order,
    // and returns its note table for mutation.
    internal mutating func noteTable(forVoice id: String?) -> NoteTable<BeatTime, IvorTuning.Pitch> {
        if !voiceIDs.contains(id) {
            voiceIDs.append(id)
        }

        return noteTables[id] ?? NoteTable()
    }

    // A direction's harp pedal diagrams and change text (see
    // `harpPedalEvents`), or its muffle (see `harpMuffleEvents`): each
    // `<harp-pedals>`; a damping mark, with its `<words>` naming the strings
    // (see `convertToHarpMuffle(_:)`); or else its `<words>`, joined, when
    // they're changes (see `convertToHarpPedalChanges(text:)`).
    internal mutating func recordHarpPedals(_ direction: MXLDirection,
                                            at beatTime: BeatTime) {
        let muffle = convertToHarpMuffle(direction)

        if let muffle {
            harpMuffleEvents.append((beatTime: beatTime,
                                     muffle: muffle))
        }

        var words: [String] = []

        for kind in direction.kind {
            switch kind.content {
            case let .harpPedals(harpPedals):
                harpPedalEvents.append((beatTime: beatTime,
                                        changes: convertToHarpPedalChanges(harpPedals),
                                        isDiagram: true))

            case let .words(text):
                words.append(text.value)

            default:
                break
            }
        }

        if muffle == nil,
           let changes = convertToHarpPedalChanges(text: words.joined(separator: " ")) {
            harpPedalEvents.append((beatTime: beatTime,
                                    changes: changes,
                                    isDiagram: false))
        }
    }

    // Records each `<instrument-change>` in `sound`, as taking effect at
    // `beatTime`.
    internal mutating func recordInstrumentChanges(_ sound: MXLSound,
                                                   at beatTime: BeatTime) {
        for case let change? in sound.group.map(\.instrumentChange) {
            instrumentChangeEvents.append((beatTime: beatTime, id: change.id))
        }
    }

    // Records the key of each `<key>` here (see `keyEvents`), at concert
    // pitch: a key written for a transposing instrument (under the part's
    // `<transpose>`, part-wide or staff 1's) is read back through its
    // transposition. Only the first staff's key counts, or one for every
    // staff; a part whose staves differ keeps its first staff's.
    internal mutating func recordKeys(_ mxlKeys: [MXLKey]) {
        for mxlKey in mxlKeys where (mxlKey.number?.uintValue ?? 1) == 1 {
            guard let written = convertToKey(mxlKey)
            else { continue }

            let key = (transposes[nil] ?? transposes[1]).flatMap { musicXMLTransposition($0.content) }.map { transposition in
                transposition.concertKey(forWritten: written) ?? written
            } ?? written

            keyEvents.append((beatTime: convertToBeatTime(measureStart + cursor),
                              key: key))
        }
    }

    // A direction's `<pedal>` marks, and its `<sound>`'s pedal attributes.
    // The `<sound>` values are the playback values, so they win over a
    // `<pedal>` mark for the same pedal, and come first. Each `<pedal>` mark
    // is tracked by its `number` (default 1), so a `stop` lets up whichever
    // pedal the matching opener put down — the damper if none is open — and
    // `change` lets it up and puts it down again at one instant (Up then
    // Down). Per the MusicXML 4.0 `pedal-type` definitions, `continue`,
    // `discontinue` and `resume` only shape the drawn pedal line:
    // `discontinue` ends a line *without* the lift `stop` represents, and
    // `resume` starts one *without* the downstroke `start` represents, so
    // none of the three changes the level.
    internal mutating func recordPedals(_ direction: MXLDirection,
                                        at beatTime: BeatTime) {
        let soundPedals = direction.sound.map { recordPedals($0, at: beatTime) } ?? []

        for kind in direction.kind {
            guard case let .pedal(mark) = kind.content
            else { continue }

            let number = mark.number?.uintValue ?? 1
            let pedal: Pedal
            let levels: [Pedal.Level]

            switch mark.kind {
            case .change:
                pedal = openPedals[number] ?? .sustain
                levels = [.up, .down]

                openPedals[number] = pedal

            case .continue,
                 .discontinue,
                 .resume:
                continue

            case .sostenuto:
                pedal = .sostenuto
                levels = [.down]

                openPedals[number] = pedal

            case .start:
                pedal = .sustain
                levels = [.down]

                openPedals[number] = pedal

            case .stop:
                pedal = openPedals.removeValue(forKey: number) ?? .sustain
                levels = [.up]
            }

            guard !soundPedals.contains(pedal)
            else { continue }

            for level in levels {
                pedalEvents.append((beatTime: beatTime, pedal: pedal, level: level))
            }
        }
    }

    // A `<sound>`'s `damper-pedal`, `sostenuto-pedal` and `soft-pedal`
    // attributes: `yes` is all the way down, `no` all the way up, and a
    // number is a level on the 0–100 scale, for half-pedaling. Returns the
    // pedals it set.
    @discardableResult
    internal mutating func recordPedals(_ sound: MXLSound,
                                        at beatTime: BeatTime) -> Set<Pedal> {
        var pedals: Set<Pedal> = []

        for (pedal, value) in [(Pedal.sustain, sound.damperPedal),
                               (Pedal.sostenuto, sound.sostenutoPedal),
                               (Pedal.soft, sound.softPedal)] {
            guard let value
            else { continue }

            pedalEvents.append((beatTime: beatTime, pedal: pedal, level: Self._pedalLevel(value)))
            pedals.insert(pedal)
        }

        return pedals
    }

    // Counts a sounding note or rest of `voiceID` toward its home staff, and
    // records, for a pitched note (one with an `attack`), the instrument it
    // names, if any.
    internal mutating func recordPlacement(of note: MXLNote,
                                           voiceID: String?,
                                           attack: BeatTime?) {
        voiceStaffCounts[voiceID, default: [:]][note.staff?.uintValue ?? 1, default: 0] += 1

        if let attack {
            voiceInstrumentEvents[voiceID, default: []].append((beatTime: attack, id: note.instrument.first?.id))
        }
    }

    // Records the transposition of the part's instrument here (see `transpositionEvents`), when
    // it differs from the last one recorded.
    internal mutating func recordTransposition(_ transpose: MXLTranspose.Content) {
        guard transpositionEvents.last?.transpose != transpose
        else { return }

        transpositionEvents.append((beatTime: convertToBeatTime(measureStart + cursor),
                                    transpose: transpose))
    }

    internal mutating func report(_ kind: ExternWarning.Kind) {
        warningCounts[kind, default: 0] += 1
    }

    // MARK: Private Type Methods

    private static func _pedalLevel(_ value: MXLYesNoNumber) -> Pedal.Level {
        switch value {
        case .no:
            .up

        case let .number(percent):
            convertToPedalLevel(percent: percent)

        case .yes:
            .down
        }
    }
}

// MARK: - Sendable

extension MusicXML.Importer.Context: Sendable {
}
