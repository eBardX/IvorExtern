// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorInstrument
internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

// The running resolution state threaded through one voice's walk, replacing
// upstream's own resolution scope (macros, key/bar accidentals, meter, unit
// note length, pending tuplet/broken-rhythm scaling) and its sounding-pitch
// pass's active-clef tracking, all in one place, since nothing here is
// voice-agnostic the way upstream's split across two passes was — each
// voice gets its own fresh `Context`.
//
// `pendingEvent`/`tieArmed` are this type's own addition: the walk defers
// committing a just-built note/chord/rest to `noteTable` until it knows
// whether the very next item is a broken-rhythm marker (which rescales it in
// place) or a tie continuation (which merges into it) — see
// `ABC.Importer.Walker`. `heldTies` holds each committed tone tied to
// whatever follows (`C-`, or the C of `[C-E]`), not yet in `noteTable` (see
// `HeldTies`). `tempoEvents` collects every `Q:` field's resolved
// beats-per-minute, in source order, for the importer to fold into a
// `TempoMap` once every voice has been walked.
//
// `dynamicEvents` collects both dynamics decorations (`!mf!`, `!ff!`, …) and
// the two endpoints of every crescendo/diminuendo hairpin, tagged by
// `DynamicEvent.Kind` so the importer's `DynamicMap` builder knows which
// points should read as an instant step (a decoration) and which should read
// as a smooth glide (a hairpin's two endpoints) — `Kind`'s own comment has
// the detail. `lastDynamic` is the dynamic level in effect as of the most
// recently processed mark or hairpin endpoint, used both as a hairpin's
// implicit starting level and as the level a hairpin shifts one step from
// when it has no explicit target dynamic written after it.
// `pendingCrescendo`/`pendingDiminuendo` hold an open hairpin's starting beat
// and level until its matching close — ABC decorations carry no identifier
// to pair by, so (unlike Guido's `\crescBegin`/`\crescEnd`) at most one
// hairpin of each direction can be open at a time.
//
// `shorthands` is the redefinable-symbol table (ABC 2.1 §4.16): it starts
// with the standard's default assignments, and every `U:` field (file
// header, tune header, body, or inline) assigns or — via `!nil!` —
// de-assigns one entry. File-header fields are replayed into each voice's
// fresh `Context` ahead of the tune's own, so file-wide definitions carry
// into every tune while a tune's own redefinitions die with it.
//
// `barlines` holds one entry per bar start while a meter is in force: one
// wherever an `M:` field sets the meter (with its `meterSymbol`), and one
// after every bar line — what `makeMeterTable(_:)` builds the work's meter
// table from. The importer drops the ones at or after the end of the music.
//
// `stagedOrnaments` collects the grace group, ornament, tremolo, roll and
// fermata decorations read since the last note, chord or rest, for the next one
// (see `ABC.Importer.Ornaments`); the pending event carries its own.
// `pendingTwoNoteTremolo` holds a `!tremN!` mark's stroke count until the note
// after it, which joins the note before it. `markTable` holds the fermatas on
// rests and before bar lines, and `lastEvent` the span of the last event
// committed, which a fermata before a bar line spans when no event is pending.
// `nextArpeggioGroup` numbers each rolled chord, across every voice of the
// tune.
//
// `&` overlays write further voices into a bar: `barStart` is where the
// current bar began, `overlayIndex` which of the bar's voices is being read
// (0 for the voice itself), `overlayMainEnd` where the voice's own notes
// for the bar ended, and `overlays` each overlay voice's notes and held
// ties (with the voice's own, while an overlay is read). An overlay voice
// becomes a voice of its own on its voice's staff (see `overlayNoteTables`).
//
// `keyEvents` holds each `K:` field (header or inline) as it's met, with
// the key `convertToKey(_:)` gives it — what `makeKeyTable(_:)` builds the
// work's key table from. A key it can't represent is left out.
extension ABC.Importer {

    // MARK: Internal Nested Types

    internal struct Context {

        // MARK: Internal Initializers

        internal init(unitNoteLength: (numerator: UInt, denominator: UInt) = (1, 8)) {
            self.unitNoteLength = unitNoteLength
        }

        // MARK: Internal Instance Properties

        internal var activeClef: ABCClef?
        internal var barAccidentals: [ABCPitch.Letter: ABCPitch.Accidental] = [:]
        internal var barlines: [(beatTime: BeatTime, meter: Meter, extras: Extras?)] = []
        internal var barStart: BeatTime = .zero
        internal var currentBeatTime: BeatTime = .zero
        internal var dynamicEvents: [DynamicEvent] = []
        internal var hasExplicitUnitNoteLength = false
        internal var heldTies = HeldTies()
        internal var instrumentDirectives: [(beatTime: BeatTime, directive: ABCDirective)] = []
        internal var keyAccidentals: [ABCPitch.Letter: ABCPitch.Accidental] = [:]
        internal var keyEvents: [(beatTime: BeatTime, key: Key)] = []
        internal var lastDynamic: Dynamic = .mp
        internal var lastEvent: (attack: BeatTime, duration: BeatDuration)?
        internal var macros: [ABCMacro] = []
        internal var markTable = MarkTable<BeatTime>()
        internal var meter: ABCTimeSignature?
        internal var nextArpeggioGroup: UInt = 1
        internal var noteTable: NoteTable<BeatTime, Pitch> = NoteTable()
        internal var overlayIndex = 0
        internal var overlayMainEnd: BeatTime?
        internal var overlays: [Int: (noteTable: NoteTable<BeatTime, Pitch>, heldTies: HeldTies, tieArmed: Bool)] = [:]
        internal var pendingBrokenRhythmRight: (numerator: UInt, denominator: UInt)?
        internal var pendingCrescendo: (beatTime: BeatTime, dynamic: Dynamic)?
        internal var pendingDiminuendo: (beatTime: BeatTime, dynamic: Dynamic)?
        internal var pendingEvent: ABC.Importer.PendingEvent?
        internal var pendingNoteExtras: [Extra] = []
        internal var pendingTuplet: (beatCount: UInt, noteCount: UInt, remainingCount: UInt)?
        internal var pendingTwoNoteTremolo: UInt?
        internal var shorthands: [ABCShorthand: ABCUserSymbol.Definition] = Self.defaultShorthands
        internal var stagedOrnaments = ABC.Importer.Ornaments()
        internal var sustainTable: PedalTable<BeatTime> = PedalTable()
        internal var tempoEvents: [(beatTime: BeatTime, tempo: Tempo, text: String?)] = []
        internal var tieArmed = false
        internal var transpositionEvents: [(beatTime: BeatTime, transposition: Instrument.Transposition?)] = []
        internal var unitNoteLength: (numerator: UInt, denominator: UInt)
    }
}

// MARK: -

extension ABC.Importer.Context {

    // MARK: Internal Instance Properties

    //
    // The transposition of the voice's instrument under the active clef: its `transpose=`, as an
    // interval (see `makeTransposition(semitones:)`), unless the same field sets `middle=`, where
    // `transpose=` makes up for the clef and folds into pitch instead.
    //
    internal var activeTransposition: Instrument.Transposition? {
        guard let activeClef,
              activeClef.middle == nil
        else { return nil }

        return makeTransposition(semitones: activeClef.transpose)
    }

    // The notes of each `&` overlay voice, in order, once the walk is done.
    internal var overlayNoteTables: [NoteTable<BeatTime, Pitch>] {
        overlays.keys.filter { $0 > 0 }.sorted().compactMap { overlays[$0]?.noteTable }
    }

    // MARK: Internal Instance Methods

    internal mutating func advance(_ duration: BeatDuration) {
        currentBeatTime += duration
    }

    //
    // A `K:` field, taking effect at `beatTime`: a new key signature, a fresh start for the
    // bar's accidentals, and any clef it carries (see `ABC.Importer.PitchFolder.clef(from:)`),
    // with its transposition. A key written for a transposing instrument is read back at
    // concert pitch (see `Instrument.Transposition`'s `concertKey(forWritten:)`).
    //
    internal mutating func applyKey(_ keySignature: ABCKeySignature,
                                    clef: ABCClef?,
                                    at beatTime: BeatTime) {
        barAccidentals = [:]
        keyAccidentals = keySignature.accidentals

        if let clef {
            activeClef = clef

            recordTransposition(at: beatTime)
        }

        if let written = convertToKey(keySignature) {
            let key = activeTransposition.flatMap { $0.concertKey(forWritten: written) } ?? written

            keyEvents.append((beatTime: beatTime,
                              key: key))
        }
    }

    //
    // Records the transposition under the active clef as taking effect at `beatTime`, if it
    // differs from the one in force (see `transpositionEvents`); a voice that never transposes
    // records none.
    //
    internal mutating func recordTransposition(at beatTime: BeatTime) {
        let transposition = activeTransposition

        guard transposition != transpositionEvents.last?.transposition
        else { return }

        transpositionEvents.append((beatTime: beatTime,
                                    transposition: transposition))
    }

    // Switches the notes being read to overlay `index` (0 for the voice's
    // own), keeping each one's notes and held ties apart.
    internal mutating func switchOverlay(to index: Int) {
        overlays[overlayIndex] = (noteTable, heldTies, tieArmed)

        let next = overlays[index] ?? (NoteTable(), HeldTies(), false)

        noteTable = next.noteTable
        heldTies = next.heldTies
        tieArmed = next.tieArmed
        overlayIndex = index
    }

    // MARK: Private Type Properties

    private static let defaultShorthands: [ABCShorthand: ABCUserSymbol.Definition] = [.hUpper: _decoration("fermata"),
                                                                                      .lUpper: _decoration("accent"),
                                                                                      .mUpper: _decoration("lowermordent"),
                                                                                      .oUpper: _decoration("coda"),
                                                                                      .pUpper: _decoration("uppermordent"),
                                                                                      .sUpper: _decoration("segno"),
                                                                                      .tilde: _decoration("roll"),
                                                                                      .tUpper: _decoration("trill"),
                                                                                      .uLower: _decoration("upbow"),
                                                                                      .vLower: _decoration("downbow")]

    // MARK: Private Type Methods

    private static func _decoration(_ name: String) -> ABCUserSymbol.Definition {
        .decoration(ABCDecoration(name: ABCDecoration.Name(stringValue: name).require()).require())
    }
}

// MARK: - Sendable

extension ABC.Importer.Context: Sendable {
}
