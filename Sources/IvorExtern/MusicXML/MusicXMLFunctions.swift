// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

private import IvorGeneralMIDI
private import IvorMIDI
private import XestiNumbers

// MARK: Internal Functions

// A `MusicXML.Duration` is a fraction of a whole note (see
// `MusicXML.Importer.Rhythm.resolve(count:activeDivisions:context:)`), as
// beat times and durations are.
internal func convertToBeatDuration(_ duration: MusicXML.Duration) -> BeatDuration {
    BeatDuration(duration.numberValue)
}

internal func convertToBeatTime(_ duration: MusicXML.Duration) -> BeatTime {
    BeatTime(duration.numberValue)
}

// A `<direction>`'s notated dynamics mark, expressed as our own `Dynamic`
// scale — the first recognized `MXLDynamics.Item` across every
// `<direction-type><dynamics>` this direction carries, since a direction
// realistically states at most one dynamic level at a time.
internal func convertToDynamic(_ direction: MXLDirection) -> Dynamic? {
    for kind in direction.kind {
        guard case let .dynamics(marks) = kind.content
        else { continue }

        for mark in marks {
            for item in mark.items {
                if let dynamic = convertToDynamic(item) {
                    return dynamic
                }
            }
        }
    }

    return nil
}

// `Dynamic` only names the ten levels from `pppp` through `ffff`, so a mark
// beyond either end (`ffff`/`fffff`/`ffffff`, `pppp`/`ppppp`/`pppppp`)
// clamps to its nearest named level, and a compound accent-then-level mark
// (`fp`, `sfzp`, `pf`, …) converts to the level it settles on rather than
// its initial accent. `n` (niente, "fade to nothing") converts to silence.
// A momentary accent with no implied settled level (`sf`, `sfz`, `fz`,
// `rf`, `rfz`) and free-text `otherDynamics` (no fixed vocabulary to read a
// level from) are left unrecognized rather than guessed at.
internal func convertToDynamic(_ item: MXLDynamics.Item) -> Dynamic? {
    switch item {
    case .f,
         .pf:
        .f

    case .ff,
         .sffz:
        .ff

    case .fff:
        .fff

    case .ffff,
         .fffff,
         .ffffff:
        .ffff

    case .fp,
         .p,
         .sfp,
         .sfzp:
        .p

    case .fz,
         .otherDynamics,
         .rf,
         .rfz,
         .sf,
         .sfz:
        nil

    case .mf:
        .mf

    case .mp:
        .mp

    case .n:
        Dynamic(numberValue: 0)

    case .pp,
         .sfpp:
        .pp

    case .ppp:
        .ppp

    case .pppp,
         .ppppp,
         .pppppp:
        .pppp
    }
}

// A note's own `dynamics` attribute is a percentage of the default forte
// velocity (90, per the MIDI 1.0 convention the MusicXML spec cites), so it
// converts to an actual velocity the same way — `percent / 100 * 90` — and
// on to `Dynamic` exactly as `convertToDynamic(_ keyVelocity:)` in
// `MIDIFunctions.swift` does, keeping the two importers' scales consistent.
internal func convertToDynamic(_ note: MXLNote) -> Dynamic? {
    _convertToDynamic(percent: note.dynamics)
}

// A `<sound>`'s own `dynamics` attribute converts exactly like a note's own
// `dynamics` — see `convertToDynamic(_ note:)`. `<sound>` can appear nested
// in a `<direction>` alongside that direction's own notated `<dynamics>`
// mark, where it takes priority: a `<sound>` is itself a MIDI-style
// playback hint, the same kind of source a note's own velocity is, rather
// than the visual-only marking a `<direction>`'s `<dynamics>` element is.
internal func convertToDynamic(_ sound: MXLSound) -> Dynamic? {
    _convertToDynamic(percent: sound.dynamics)
}

// The `exportClef` name of a `<clef>`, or `nil` for one it has no name for
// (a soprano or baritone C clef, say, or tablature).
internal func convertToExportClef(_ clef: MXLClef.Content) -> String? {
    let line = clef.line?.intValue
    let octave = clef.octaveChange?.intValue ?? 0

    switch (clef.sign, line, octave) {
    case (.c, 3, 0):
        return "alto"

    case (.c, 4, 0):
        return "tenor"

    case (.f, 4, 0),
         (.f, nil, 0):
        return "bass"

    case (.g, 2, -1),
         (.g, nil, -1):
        return "treble8vb"

    case (.g, 2, 0),
         (.g, nil, 0):
        return "treble"

    case (.percussion, _, _):
        return "percussion"

    default:
        return nil
    }
}

// A part's own first `<score-instrument>` name wins — the same "first/
// default instrument only" reading `determinePartName` already gives a
// multi-instrument part elsewhere — falling back to its first `<midi-
// instrument>` (via `<score-part>`'s own `group2`, a MIDI device/instrument
// assignment made directly on the part rather than nested in a `<score-
// instrument>`) when no name was written. A `<midi-unpitched>` note number
// wins over `<midi-program>` in that fallback: it identifies a specific GM
// percussion voice (channel 10's own note-number convention, not Program
// Change), which is the more descriptive of the two whenever both are
// present. `nil` when none of a name, an unpitched note, or a program is
// present, leaving the part's `InstrumentTable` empty.
// `instrumentID` picks a `<score-instrument>` and its `<midi-instrument>`
// by id; `nil` (or an id the part doesn't declare) takes the first.
internal func convertToInstrumentName(_ scorePart: MusicXML.ScorePart,
                                      instrumentID: String? = nil) -> String? {
    let scoreInstrument = instrumentID.flatMap { id in scorePart.instrument.first { $0.id == id } } ?? scorePart.instrument.first

    if let name = scoreInstrument?.name.normalizingWhitespace().nilIfEmpty {
        return name
    }

    let midiInstruments = scorePart.group2.compactMap(\.midiInstrument)
    let midiInstrument = instrumentID.flatMap { id in midiInstruments.first { $0.id == id } } ?? midiInstruments.first

    if let unpitched = midiInstrument?.midiUnpitched {
        return generalMIDIPercussionName(note: Int(unpitched.uintValue) - 1)
    }

    return midiInstrument?.midiProgram.flatMap { MIDIProgram(uintValue: $0.uintValue) }.map(generalMIDIName)
}

// The `<clef>` for an `exportClef` name, or `nil` for a name it doesn't know.
internal func convertToMusicXMLClef(_ name: String) -> MXLClef.Content? {
    switch name {
    case "alto":
        MXLClef.Content(sign: .c, line: MXLStaffLinePosition(intValue: 3))

    case "bass":
        MXLClef.Content(sign: .f, line: MXLStaffLinePosition(intValue: 4))

    case "percussion":
        MXLClef.Content(sign: .percussion)

    case "tenor":
        MXLClef.Content(sign: .c, line: MXLStaffLinePosition(intValue: 4))

    case "treble":
        MXLClef.Content(sign: .g, line: MXLStaffLinePosition(intValue: 2))

    case "treble8vb":
        MXLClef.Content(sign: .g, line: MXLStaffLinePosition(intValue: 2), octaveChange: MXLOctaveChange(intValue: -1))

    default:
        nil
    }
}

// A `BeatDuration` (in whole notes) expressed in the work's own
// `<divisions>` resolution (divisions per quarter note), rounded to the
// nearest whole division and promoted up to `1` division if it would
// otherwise round to `0`, so a vanishingly short segment never disappears
// entirely.
internal func convertToMusicXMLDivisions(_ duration: BeatDuration,
                                         _ divisions: Int) -> MXLPositiveDivisions? {
    let raw = (duration.numberValue * 4 * Number(divisions)).doubleValue
    let rounded = max(1, Int(raw.rounded()))

    return MXLPositiveDivisions(intValue: rounded)
}

// The reverse of `convertToDynamic(_ item:)`: only the ten exact levels
// `Dynamic` names have a single unambiguous `<dynamics>` mark, so anything
// else (an arbitrary interpolated ramp midpoint, for instance) converts to
// `nil` rather than guessing at the nearest named mark.
internal func convertToMusicXMLDynamics(_ dynamic: Dynamic) -> MXLDynamics.Item? {
    switch dynamic {
    case .f:
        .f

    case .ff:
        .ff

    case .fff:
        .fff

    case .ffff:
        .ffff

    case .mf:
        .mf

    case .mp:
        .mp

    case .p:
        .p

    case .pp:
        .pp

    case .ppp:
        .ppp

    case .pppp:
        .pppp

    default:
        nil
    }
}

// A `dynamicMark` extra's literal text (see `Extra+DynamicMap.swift`),
// re-emitted as a `<dynamics>` item: the fixed no-payload cases
// (`sf`/`sfz`/`fz`/`rf`/`rfz`) round-trip to their exact same case when the
// text matches one case-insensitively, and anything else becomes
// `.otherDynamics` — the same free-text catch-all the importer read it from.
internal func convertToMusicXMLDynamics(mark: String) -> MXLDynamics.Item {
    switch mark.lowercased() {
    case "fz":
        .fz

    case "rf":
        .rf

    case "rfz":
        .rfz

    case "sf":
        .sf

    case "sfz":
        .sfz

    default:
        .otherDynamics(MXLOtherText(value: mark))
    }
}

// The reverse of `MusicXML.Importer.Walker._noteExtras(_:)`/
// `_articulationExtras(_:)`/`_ornamentExtra(_:)`/`_technicalExtras(_:)` (its
// turns; trills, mordents, tremolos and fermatas are ornamentation) —
// one Tier 1 flag/`fingering` converts to one `<notations>` item (position/
// font/color/placement all default), matching that side's own closed
// vocabulary case for case. The `articulation` catch-all round-trips
// through `otherArticulation` — the same free-text escape hatch its
// import side already reads — rather than being dropped the way Guido's
// narrower vocabulary has to drop it.
internal func convertToMusicXMLNotationItems(_ elements: [Extra]) -> [MXLNotations.Item] {
    elements.compactMap { _convertToMusicXMLNotationItem($0) }
}

// The reverse of `convertToStandardPitch(_:)`. Throws
// `MusicXML.Error.unrecognizedPitchOctave` for `Pitch.Octave`’s one value
// (`-1`) that has no `MXLOctave` equivalent (`0...9`) — the same
// export-direction reuse of an import-direction error case the Guido and ABC
// exporters already establish for their own out-of-range octaves.
internal func convertToMusicXMLPitch(_ pitch: Pitch) throws(MusicXML.Error) -> MusicXML.Pitch {
    try MusicXML.Pitch(step: convertToMusicXMLStep(pitch.pitchClass.letter),
                       alter: _convertToMusicXMLAlter(pitch.pitchClass.accidental),
                       octave: _convertToMusicXMLOctave(pitch.octave))
}

// `slurStart`/`slurEnd` always carry a `.string` id on export (this
// exporter never emits a bare-flag slur the way ABC's importer can read
// one), since MusicXML's own `<slur number="n">` always has a number — a
// missing or unparseable id contributes nothing. Split into a start-only
// and end-only half (rather than one function emitting both) so the
// caller can gate each independently by grid segment — see
// `MusicXML.Exporter._makeNoteItems`'s own first-segment/last-segment
// split.
internal func convertToMusicXMLSlurEndItems(_ elements: [Extra]) -> [MXLNotations.Item] {
    guard let element = elements.first(where: { $0.name == Extra.slurEnd.name }),
          case let .string(text)? = element.values.first,
          let number = UInt(text),
          let level = MXLNumberLevel(uintValue: number)
    else { return [] }

    return [.slur(MXLSlur(kind: .stop, number: level))]
}

internal func convertToMusicXMLSlurStartItems(_ elements: [Extra]) -> [MXLNotations.Item] {
    guard let element = elements.first(where: { $0.name == Extra.slurStart.name }),
          case let .string(text)? = element.values.first,
          let number = UInt(text),
          let level = MXLNumberLevel(uintValue: number)
    else { return [] }

    return [.slur(MXLSlur(kind: .start, number: level))]
}

// A `<sound>`’s own `pan`, the same deprecated-but-simpler attribute
// `convertToPan(_:)` falls back to reading — writing through the newer
// midi-instrument `<pan>` element instead would require a `<score-instrument>`
// identity this call site has no reason to mint just for a pan change. Only
// the horizontal angle goes here: MusicXML declares elevation statically per
// part, so the vertical angle is written into `<score-part>` instead.
internal func convertToMusicXMLSound(pan: Pan) -> MXLSound {
    MXLSound(pan: pan.horizontal.doubleValue)
}

// The reverse of `convertToPitchLetter(_:)`.
internal func convertToMusicXMLStep(_ letter: Pitch.Letter) -> MusicXML.Step {
    switch letter {
    case .a:
        .a

    case .b:
        .b

    case .c:
        .c

    case .d:
        .d

    case .e:
        .e

    case .f:
        .f

    case .g:
        .g
    }
}

// A `<sound>`'s midi-instrument `<pan>` takes priority over the sound
// element's own `pan` attribute, which the MusicXML spec deprecated in favor
// of the midi-instrument element. Degrees run -180...180, with -90 hard left
// and 90 hard right (180/-180 sit directly behind the listener) — the same
// convention as `Pan`'s horizontal angle, so no scaling or clamping is
// needed. The result is level: a `<sound>` cannot declare elevation, which
// `MusicXML.Importer._makePanMap` applies from the part's `<score-part>`.
internal func convertToPan(_ sound: MXLSound) -> Pan? {
    _convertToPanDegree(sound).flatMap { convertToPan(horizontal: $0, vertical: nil) }
}

// Shared with `_makeDefaultPanEvent` in `MusicXML.Importer.swift`, which
// reads a part's static `<score-part><midi-instrument><pan>` degree rather
// than a `<sound>`'s, but converts it to `Pan` the same way.
internal func convertToPan(horizontal: Double?,
                           vertical: Double?) -> Pan? {
    guard let hangle = Pan.Angle(numberValue: Number(horizontal ?? 0)),
          let vangle = Pan.Angle(numberValue: Number(vertical ?? 0))
    else { return nil }

    return Pan(horizontal: hangle, vertical: vangle)
}

// A MusicXML step's letter.
internal func convertToPitchLetter(_ step: MusicXML.Step) -> Pitch.Letter {
    switch step {
    case .a:
        .a

    case .b:
        .b

    case .c:
        .c

    case .d:
        .d

    case .e:
        .e

    case .f:
        .f

    case .g:
        .g
    }
}

internal func convertToStandardPitch(_ pitch: MusicXML.Pitch) throws(MusicXML.Error) -> Pitch {
    try Pitch(pitchClass: _convertToStandardPitchClass(pitch.step,
                                                       pitch.alter),
              octave: _convertToStandardPitchOctave(pitch.octave))
}

// Some notation software (MuseScore, at least) writes the literal string
// "MusicXML Part" into `<part-name>` — marked non-printing — for a
// single-instrument score whose user never set a real part name; the
// element only exists because the schema requires one, not to identify the
// part. That placeholder, or an outright empty name, is worth trading for
// the first `<score-instrument>`'s own `instrument-name` when one is
// present — a real, human-meaningful label the placeholder never is.
//
// A part whose own `<part-name>` is just digits and whitespace ("1 2",
// "3 4", "3") is a different case entirely, not covered by either fallback
// above: standard engraving practice for a numbered staff inside a
// braced/bracketed instrument-family group, which is labeled once at the
// group and left for each staff underneath to carry only its number (see
// `ActorPreludeSample.mxl`'s horns and trombones). `<score-instrument>`
// doesn't help here either — its `instrument-name` is typically a sample-
// library patch label ("Hn. (V2k)") no more specific than the bare
// numerals — so `groupName`, the caller-supplied name of that enclosing
// group (see `MusicXML.Importer._groupNames(_:)`), is combined with the
// numerals instead: "Horns in F (1, 2)".
//
// Every name read here passes through `normalizeName` first, so a line
// break meant only to stack a long label on the page ("Violin\nI") comes
// back as one line.
internal func determinePartName(_ scorePart: MusicXML.ScorePart,
                                groupName: String?) -> String {
    let name = normalizeName(scorePart.name.value)

    if let groupName = groupName.map(normalizeName)?.nilIfEmpty, !name.isEmpty, !name.contains(where: \.isLetter) {
        let numerals = name.split(whereSeparator: \.isWhitespace).joined(separator: ", ")

        return "\(groupName) (\(numerals))"
    }

    guard name.isEmpty || name == "MusicXML Part"
    else { return name }

    return scorePart.instrument.first.map { normalizeName($0.name) }?.nilIfEmpty ?? name
}

internal func determineWorkName(_ score: MusicXML.Score) -> String {
    let movementNumber = score.movementNumber?.nilIfEmpty
    let movementTitle = score.movementTitle?.nilIfEmpty
    let workNumber = score.work?.number?.nilIfEmpty
    let workTitle = score.work?.title?.nilIfEmpty

    let combinedWorkTitle: String? = if let workTitle,
                                        let workNumber {
        workTitle + ", " + workNumber
    } else if let workTitle {
        workTitle
    } else if let workNumber {
        workNumber
    } else {
        nil
    }

    let combinedMovementTitle: String? = if let movementTitle,
                                            let movementNumber {
        movementTitle + ", " + movementNumber
    } else if let movementTitle {
        movementTitle
    } else if let movementNumber {
        movementNumber
    } else {
        nil
    }

    if let combinedWorkTitle,
       let combinedMovementTitle {
        return combinedWorkTitle + ": " + combinedMovementTitle
    }

    return combinedWorkTitle ?? combinedMovementTitle ?? ""
}

// The literal text of a `<direction>`'s notated dynamics mark, for the case
// `convertToDynamic(_ direction:)` above finds none of its items recognized
// — the `dynamicMark` fallback (see `Extra+DynamicMap.swift`). Mirrors that
// function's own iteration, returning the first unrecognized item's own
// text instead of giving up entirely.
internal func dynamicMarkText(_ direction: MXLDirection) -> String? {
    for kind in direction.kind {
        guard case let .dynamics(marks) = kind.content
        else { continue }

        for mark in marks {
            for item in mark.items {
                if let text = dynamicMarkText(item) {
                    return text
                }
            }
        }
    }

    return nil
}

// The literal text an unrecognized `MXLDynamics.Item` should carry as a
// `dynamicMark`. `nil` for every item `convertToDynamic(_ item:)` already
// converts to a `Dynamic` level.
internal func dynamicMarkText(_ item: MXLDynamics.Item) -> String? {
    switch item {
    case .fz:
        "fz"

    case let .otherDynamics(text):
        text.value

    case .rf:
        "rf"

    case .rfz:
        "rfz"

    case .sf:
        "sf"

    case .sfz:
        "sfz"

    default:
        nil
    }
}

// The first `<metronome>` a `<direction>` carries, if any — a direction
// realistically carries at most one metronome mark.
internal func extractMetronome(_ direction: MXLDirection) -> MXLMetronome? {
    for kind in direction.kind {
        if case let .metronome(metronome) = kind.content {
            return metronome
        }
    }

    return nil
}

// The first `<wedge>` a `<direction>` carries, if any — a direction
// realistically carries at most one crescendo/diminuendo hairpin marking.
internal func extractWedge(_ direction: MXLDirection) -> MXLWedge? {
    for kind in direction.kind {
        if case let .wedge(wedge) = kind.content {
            return wedge
        }
    }

    return nil
}

// The `<attributes>` a measure opens with, if any. The first measure's
// hold the divisions, the key signature and transposition that start there
// (if any) and the time signature, per `MXLValidator`'s
// `durationBeforeDivisions` check. A later measure's hold the key signature
// and transposition that start there, if any, and the time signature, if its
// meter is written (see `exportBars(_:through:)`); it has none if none is.
//
// The first measure also declares the part's staves, braced, when it has
// more than one, and each staff's clef (by `exportClef` name; see
// `ExportLayout`), numbered when there are several.
internal func makeMusicXMLMeasureAttributes(_ bar: ExportBar,
                                            isFirst: Bool,
                                            divisions: Int,
                                            key: MXLKey?,
                                            transpose: MXLTranspose? = nil,
                                            clefs: [String] = []) -> MXLAttributes? {
    guard isFirst || bar.isMeterWritten || key != nil || transpose != nil
    else { return nil }

    let staffCount = clefs.count
    let mxlClefs = isFirst ? clefs.enumerated().compactMap { index, name in
        convertToMusicXMLClef(name).map { MXLClef(content: $0, number: staffCount > 1 ? MXLStaffNumber(uintValue: UInt(index + 1)) : nil) }
    } : []

    return MXLAttributes(divisions: isFirst ? MXLPositiveDivisions(intValue: divisions).require() : nil,
                         key: key.map { [$0] } ?? [],
                         time: isFirst || bar.isMeterWritten ? [convertToMusicXMLTime(bar.meter, bar.extras)] : [],
                         staves: isFirst && staffCount > 1 ? staffCount : nil,
                         partSymbol: isFirst && staffCount > 1 ? MXLPartSymbol(value: .brace) : nil,
                         clef: mxlClefs,
                         content: .transpose(transpose.map { [$0] } ?? []))
}

// MARK: Private Functions

// Shared by `convertToDynamic(_ note:)` and `convertToDynamic(_ sound:)`:
// a percentage of the default forte velocity (90, per the MIDI 1.0
// convention the MusicXML spec cites) converts to an actual velocity —
// `percent / 100 * 90` — and on to `Dynamic` exactly as
// `convertToDynamic(_ keyVelocity:)` in `MIDIFunctions.swift` does, keeping
// every importer's scale consistent.
private func _convertToDynamic(percent: MXLNonNegativeDecimal?) -> Dynamic? {
    guard let percent,
          percent > 0
    else { return nil }

    let velocity = percent / 100 * 90

    return Dynamic(numberValue: Number(min(1, velocity / 127)))
}

// The reverse of `_convertToStandardPitchClass(_:_:)`'s accidental leg.
// `.natural` converts to `nil` rather than an explicit `0` — the common,
// unadorned MusicXML spelling — while every other accidental converts to its
// signed semitone count.
private func _convertToMusicXMLAlter(_ accidental: Pitch.Accidental) -> MusicXML.Semitones? {
    switch accidental {
    case .doubleFlat:
        -2

    case .doubleSharp:
        2

    case .flat:
        -1

    case .natural:
        nil

    case .sharp:
        1
    }
}

// The reverse of `MusicXML.Importer.Walker._noteExtras(_:)`/
// `_articulationExtras(_:)`/`_ornamentExtra(_:)`/`_technicalExtras(_:)` (its
// turns; trills, mordents, tremolos and fermatas are ornamentation) —
// one Tier 1 flag/`fingering` converts to one `<notations>` item (position/
// font/color/placement all default), matching that side's own closed
// vocabulary case for case. The `articulation` catch-all round-trips
// through `otherArticulation` — the same free-text escape hatch its
// import side already reads — rather than being dropped the way Guido's
// narrower vocabulary has to drop it.
private func _convertToMusicXMLNotationItem(_ element: Extra) -> MXLNotations.Item? {
    switch element.name {
    case Extra.accent.name:
        .articulations(MXLArticulations(items: [.accent(position: MXLPosition(), font: MXLFont(), color: nil, placement: nil)]))

    case Extra.articulation.name:
        if case let .string(text)? = element.values.first {
            .articulations(MXLArticulations(items: [.otherArticulation(MXLOtherPlacementText(value: text,
                                                                                             printStyle: MXLPrintStyle()))]))
        } else {
            nil
        }

    case Extra.breathMark.name:
        .articulations(MXLArticulations(items: [.breathMark(MXLBreathMark(value: .empty))]))

    case Extra.downBow.name:
        .technical(MXLTechnical(items: [.downBow(position: MXLPosition(), font: MXLFont(), color: nil, placement: nil)]))

    case Extra.fingering.name:
        if case let .string(text)? = element.values.first {
            .technical(MXLTechnical(items: [.fingering(MXLFingering(value: text))]))
        } else {
            nil
        }

    case Extra.harmonic.name:
        .technical(MXLTechnical(items: [.harmonic(MXLHarmonic())]))

    case Extra.marcato.name:
        .articulations(MXLArticulations(items: [.strongAccent(MXLStrongAccent())]))

    case Extra.pizzicato.name:
        .technical(MXLTechnical(items: [.snapPizzicato(position: MXLPosition(), font: MXLFont(), color: nil, placement: nil)]))

    case Extra.staccato.name:
        .articulations(MXLArticulations(items: [.staccato(position: MXLPosition(), font: MXLFont(), color: nil, placement: nil)]))

    case Extra.tenuto.name:
        .articulations(MXLArticulations(items: [.tenuto(position: MXLPosition(), font: MXLFont(), color: nil, placement: nil)]))

    case Extra.turn.name:
        .ornaments(MXLOrnaments(entries: [.init(content: .turn(MXLHorizontalTurn()))]))

    case Extra.upBow.name:
        .technical(MXLTechnical(items: [.upBow(position: MXLPosition(), font: MXLFont(), color: nil, placement: nil)]))

    default:
        nil
    }
}

// The reverse of `_convertToStandardPitchOctave(_:)`. `Pitch.Octave`'s range
// (`-1...9`) has exactly one value `MXLOctave` (`0...9`) cannot represent.
private func _convertToMusicXMLOctave(_ octave: Pitch.Octave) throws(MusicXML.Error) -> MusicXML.Octave {
    guard octave.intValue >= 0,
          let mpOctave = MusicXML.Octave(uintValue: UInt(octave.intValue))
    else { throw MusicXML.Error.unrecognizedPitchOctave(octave.intValue) }

    return mpOctave
}

private func _convertToPanDegree(_ sound: MXLSound) -> Double? {
    sound.group.lazy.compactMap(\.midiInstrument?.pan).first ?? sound.pan
}

// Maps MusicXML's step + chromatic-alteration representation to our own
// letter + accidental model. `mpAlter` is `nil` or `0` for a natural pitch;
// a fractional (microtonal) value has no representation in `Pitch.Accidental`
// and is rejected.
private func _convertToStandardPitchClass(_ mpStep: MusicXML.Step,
                                          _ mpAlter: MusicXML.Semitones?) throws(MusicXML.Error) -> PitchClass {
    let letter = convertToPitchLetter(mpStep)

    let accidental: Pitch.Accidental = switch mpAlter ?? 0 {
    case -2:
        .doubleFlat

    case -1:
        .flat

    case 0:
        .natural

    case 1:
        .sharp

    case 2:
        .doubleSharp

    default:
        throw MusicXML.Error.unrecognizedPitchAccidental(mpAlter ?? 0)
    }

    return PitchClass(letter: letter,
                      accidental: accidental)
}

private func _convertToStandardPitchOctave(_ mpOctave: MusicXML.Octave) throws(MusicXML.Error) -> Pitch.Octave {
    guard let octave = Pitch.Octave(intValue: Int(mpOctave.uintValue))
    else { throw MusicXML.Error.unrecognizedPitchOctave(Int(mpOctave.uintValue)) }

    return octave
}
