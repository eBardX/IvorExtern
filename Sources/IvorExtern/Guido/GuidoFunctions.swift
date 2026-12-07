// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorModel
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

private import Foundation
private import IvorGeneralMIDI
private import IvorMIDI
private import XestiNumbers

// MARK: Internal Functions

// A Guido duration is a fraction of a whole note, as a beat duration is.
internal func convertToBeatDuration(_ duration: Guido.Duration) -> BeatDuration {
    BeatDuration(duration.numberValue)
}

// `\intensity`'s `type` is an open string, matched against guidolib's own
// symbol table only at render time (see `GMNIntensity`'s doc comment), so
// only the ten standard dynamic names — matched case-insensitively — convert;
// anything else (an expressive marking like `"cresc."`, a typo, a dialect
// this vocabulary doesn't cover) is left unrecognized rather than guessed at.
internal func convertToDynamic(_ type: String) -> Dynamic? {
    switch type.lowercased() {
    case "f":
        .f

    case "ff":
        .ff

    case "fff":
        .fff

    case "ffff":
        .ffff

    case "mf":
        .mf

    case "mp":
        .mp

    case "p":
        .p

    case "pp":
        .pp

    case "ppp":
        .ppp

    case "pppp":
        .pppp

    default:
        nil
    }
}

// The `exportClef` name of a `\clef` type, or `nil` for one it has no name
// for (a C clef on another line, say).
internal func convertToExportClef(guidoClef type: String) -> String? {
    switch type.lowercased().replacingOccurrences(of: " ", with: "") {
    case "alto",
         "c",
         "c3":
        "alto"

    case "bass",
         "f",
         "f4":
        "bass"

    case "perc":
        "percussion"

    case "c4",
         "tenor":
        "tenor"

    case "g",
         "g2",
         "treble",
         "violin":
        "treble"

    case "g-8",
         "g2-8",
         "treble-8":
        "treble8vb"

    default:
        nil
    }
}

// The `\clef` type for an `exportClef` name, or `nil` for a name it doesn't
// know.
internal func convertToGuidoClefType(_ name: String) -> String? {
    switch name {
    case "alto":
        "c3"

    case "bass":
        "f4"

    case "percussion":
        "perc"

    case "tenor":
        "c4"

    case "treble":
        "g2"

    case "treble8vb":
        "g2-8"

    default:
        nil
    }
}

// Reverse of `convertToBeatDuration(_:)`: a beat duration is already a
// fraction of a whole note. `GMNDuration.init?` accepts any
// non-zero rational and reduces it itself, so unlike ABC there is no
// power-of-2 constraint to work around — this only fails when `duration`
// isn’t rational at all or reduces to a non-positive numerator, neither of
// which a real note/rest duration produces.
internal func convertToGuidoDuration(_ duration: BeatDuration) -> GMNDuration? {
    let numberValue = duration.numberValue

    guard numberValue.isRational,
          numberValue.numerator > 0
    else { return nil }

    return GMNDuration(numerator: numberValue.numerator.uintValue,
                       denominator: numberValue.denominator.uintValue)
}

// Reverse of `convertToDynamic(_:)`: only the ten standard dynamic levels
// have a discrete `\intensity` type. A `Dynamic` produced by ramp
// interpolation — an intermediate rational that doesn’t exactly match one of
// the ten levels — has no type to convert to and is omitted rather than
// rounded to the nearest one.
internal func convertToGuidoIntensity(_ dynamic: Dynamic) -> GMNIntensity? {
    let type: String? = switch dynamic {
    case .f:
        "f"

    case .ff:
        "ff"

    case .fff:
        "fff"

    case .ffff:
        "ffff"

    case .mf:
        "mf"

    case .mp:
        "mp"

    case .p:
        "p"

    case .pp:
        "pp"

    case .ppp:
        "ppp"

    case .pppp:
        "pppp"

    default:
        nil
    }

    guard let type
    else { return nil }

    return GMNIntensity(type: type)
}

// A meter as a `\meter` tag: `"C"` or `"C/"` if a `meterSymbol` extra asks
// for it and matches the meter (4/4 or 2/2), since a transform can scale
// the meter without touching its extras; an empty type if it's free (Guido
// has no free meter, and guidolib draws no meter for a type it can't read);
// otherwise its plain form, which guidolib reads for any denominator
// (`"2+2+3/8"`, `"4/3"`).
internal func convertToGuidoMeter(_ meter: Meter,
                                  _ extras: Extras?) -> GMNMeter {
    let type = switch (stringValue(extras, .meterSymbol), meter.plain) {
    case ("common", "4/4"):
        "C"

    case ("cut", "2/2"):
        "C/"

    default:
        meter.isFree ? "" : meter.plain
    }

    return GMNMeter(type: type)
}

// The model has no field to store pitch spelling other than through
// `pitchClass`, so this reads it directly rather than inventing an
// enharmonic choice. `Guido.Pitch.Name`’s German/solfège spellings (`cis`,
// `re`, …) are import-direction aliases only — export always uses the plain
// letter names `a`...`g`.
internal func convertToGuidoPitch(_ pitch: Pitch) throws(Guido.Error) -> GMNPitch {
    let octaveValue = pitch.octave.intValue - 3

    guard let octave = GMNPitch.Octave(intValue: octaveValue)
    else { throw Guido.Error.unrecognizedPitchOctave(octaveValue) }

    return GMNPitch(name: _convertToGuidoPitchName(pitch.pitchClass.letter),
                    accidental: _convertToGuidoPitchAccidental(pitch.pitchClass.accidental),
                    octave: octave)
}

// A pitch as Guido writes it inside a tag parameter: `\trill<note="b&">`
// takes only the letter and accidental, `\tremolo<pitch="g#1">` the octave
// too. A natural has no sign.
internal func convertToGuidoPitchText(_ pitch: Pitch,
                                      includesOctave: Bool) -> String {
    let accidental = switch pitch.pitchClass.accidental {
    case .doubleFlat:
        "&&"

    case .doubleSharp:
        "##"

    case .flat:
        "&"

    case .natural:
        ""

    case .sharp:
        "#"
    }

    let octave = includesOctave ? "\(pitch.octave.intValue - 3)" : ""

    return "\(pitch.pitchClass.letter)".lowercased() + accidental + octave
}

// The reverse of `Guido.Importer.Walker._articulationExtra(_:)`/
// `_slurExtra(_:_:)` and its `\turn` — one Tier 1 flag converts to one Guido
// tag, scoped over `body` (the note/chord symbol(s) it covers). Every
// `GMNArticulation`/ `GMNOrnament` kind but `\stacc` only has guidolib's
// bracketing `.whole` form — no open-span `Begin`/`End` alternative — so
// `body:` (not a sibling `Begin`/`End` pair) is this vocabulary's one uniform
// wrapping shape; `\breathMark`/`\fingering` take the same shape for
// consistency, even though guidolib's own template doesn't require it of them.
// Guido has no free-text escape hatch the way ABC's open decoration names or
// MusicXML's `other…` cases do, so the `articulation` catch-all extra has
// nothing to convert to here and is silently dropped on export — a real,
// documented asymmetry, not a bug: Guido's own closed vocabulary is simply
// narrower than what this vocabulary's catch-all needs to hold. The one
// exception is a pizzicato variant the importer put there (see
// `convertToPizzicatoExtra(_:)`), which goes back to `\pizz<type=…>`.
internal func convertToGuidoTag(_ extra: Extra, body: [GMNSymbol]) -> GMNTag? {
    switch extra.name {
    case Extra.accent.name:
        GMNArticulation(kind: .accent, body: body).map { GMNTag.articulation($0) }

    case Extra.articulation.name:
        _convertToPizzicatoType(extra).flatMap {
            GMNArticulation(kind: .pizzicato, type: $0, body: body).map { GMNTag.articulation($0) }
        }

    case Extra.breathMark.name:
        .breathMark(GMNBreathMark(body: body))

    case Extra.downBow.name:
        GMNArticulation(kind: .bow, type: "down", body: body).map { GMNTag.articulation($0) }

    case Extra.fingering.name:
        if case let .string(text)? = extra.values.first {
            GMNTag.fingering(GMNFingering(text: text, body: body))
        } else {
            nil
        }

    case Extra.harmonic.name:
        GMNArticulation(kind: .harmonic, body: body).map { GMNTag.articulation($0) }

    case Extra.marcato.name:
        GMNArticulation(kind: .marcato, body: body).map { GMNTag.articulation($0) }

    case Extra.pizzicato.name:
        GMNArticulation(kind: .pizzicato, body: body).map { GMNTag.articulation($0) }

    case Extra.staccato.name:
        GMNArticulation(kind: .staccato, body: body).map { GMNTag.articulation($0) }

    case Extra.tenuto.name:
        GMNArticulation(kind: .tenuto, body: body).map { GMNTag.articulation($0) }

    case Extra.turn.name:
        GMNOrnament(kind: .turn, body: body).map { GMNTag.ornament($0) }

    case Extra.upBow.name:
        GMNArticulation(kind: .bow, type: "up", body: body).map { GMNTag.articulation($0) }

    default:
        nil
    }
}

// The `bpm` metronome specification takes any fraction of a whole note as
// its beat unit, so the tempo's own unit is written as is (`3/8` for ♩.).
// Its rate must be a whole number, so a fractional rate is rounded (see
// `roundedTempoRate(_:)`).
internal func convertToGuidoTempo(_ tempo: Tempo, text: String? = nil) -> GMNTempo? {
    let unitValue = tempo.unit.numberValue

    guard unitValue.isRational,
          let unit = GMNTempo.Metronome.BeatUnit(unitValue.numerator.intValue,
                                                 unitValue.denominator.intValue)
    else { return nil }

    let beats = Int(roundedTempoRate(tempo))

    return GMNTempo(tempo: text ?? "\(beats)",
                    metronome: .rate(unit: unit,
                                     beats: beats))
}

// An `\instrument` tag's `transp`: the pitch class written C sounds as, by the
// key name guidolib reads it as (an uppercase letter, then `&` for a flat or
// `#` for a sharp: "B&", "A", "F#").
internal func convertToGuidoTransp(_ pitchClass: PitchClass) -> String {
    pitchClass.letter.description + (pitchClass.accidental == .flat ? "&" : pitchClass.accidental == .sharp ? "#" : "")
}

// `\instrument`'s own name always wins over its `MIDI` program-number hint —
// the name is what a listener actually recognizes, and guidolib treats it as
// the tag's one non-omissible parameter. `MIDI` only stands in when a name
// was never written, which the required-parameter promotion rule (see
// `GMNInstrument`'s doc comment) makes impossible in a well-formed score, but
// this still degrades gracefully rather than assuming it. `MIDI` is the raw
// 0–127 program-change value, so a value outside that range has no GM name
// and also gives `nil`, as does a tag with neither.
internal func convertToInstrumentName(_ instrument: GMNInstrument) -> String? {
    if let name = instrument.instrumentName.normalizingWhitespace().nilIfEmpty {
        return name
    }

    return instrument.midi.flatMap { UInt(exactly: $0) }.flatMap { MIDIProgram(uintValue: $0 + 1) }.map(generalMIDIName)
}

// A `\meter` tag's meter: `C` is 4/4 and `C/` is 2/2 (each with a
// `meterSymbol`, see `convertToMeterExtras(_:)`), an empty type (or
// `none`/`free`) is free, and anything else is read in plain form, groups
// and all (`"2+2+3/8"`). `nil` for a type that's none of these.
internal func convertToMeter(_ meter: GMNMeter) -> Meter? {
    let type = meter.type.trimmingCharacters(in: .whitespaces)

    switch type.lowercased() {
    case "",
         "free",
         "none":
        return .free

    case "c":
        return Meter(numerators: [4],
                     denominator: 4)

    case "c/":
        return Meter(numerators: [2],
                     denominator: 2)

    default:
        return Meter(plain: type)
    }
}

// A `\meter` tag's symbol, as a `meterSymbol` extra: `common` for `C` and
// `cut` for `C/`; `nil` for any other type.
internal func convertToMeterExtras(_ meter: GMNMeter) -> Extras? {
    let symbol = switch meter.type.trimmingCharacters(in: .whitespaces).lowercased() {
    case "c":
        "common"

    case "c/":
        "cut"

    default:
        String?.none
    }

    return symbol.map {
        Extras(elements: [Extra(name: Extra.meterSymbol.name,
                                values: [.string($0)])])
    }
}

// The pitch class an `\instrument` tag's `transp` names, read as guidolib
// reads it: its first character as a letter in either case, then `&` for a
// flat or `#` for a sharp. `nil` for one that doesn't start with a letter,
// such as a number, which guidolib also accepts but this doesn't read.
internal func convertToPitchClass(transp: String) -> PitchClass? {
    let text = transp.trimmingCharacters(in: .whitespaces)

    guard let first = text.first,
          let letter = try? Pitch.Letter(stringValue: String(first))
    else { return nil }

    let accidental: Pitch.Accidental = switch text.dropFirst().first {
    case "&":
        .flat

    case "#":
        .sharp

    default:
        .natural
    }

    return PitchClass(letter: letter,
                      accidental: accidental)
}

// guidolib's `\pizz` draws a left-hand pizzicato (a `+`) by default, and
// that or an unrecognized `type` reads as the plain `pizzicato` flag. Its
// four other types have no flag of their own, so each goes to the
// `articulation` catch-all as `<type>Pizzicato` (`"snapPizzicato"`, say),
// where `convertToGuidoTag(_:body:)` finds it again on export.
internal func convertToPizzicatoExtra(_ type: String?) -> Extra {
    guard let type = type?.lowercased(),
          pizzicatoTypes.contains(type)
    else { return .pizzicato }

    return Extra(name: Extra.articulation.name,
                 values: [.string(type + pizzicatoSuffix)])
}

internal func convertToStandardPitch(_ pitch: Guido.Pitch) throws(Guido.Error) -> Pitch {
    try Pitch(pitchClass: _convertToStandardPitchClass(pitch.name,
                                                       pitch.accidental),
              octave: _convertToStandardPitchOctave(pitch.octave.intValue))
}

// The `.equivalence` form (`1/4=1/8.`) states a note-equivalence with no
// absolute rate; nothing here can turn that into a rate, so it — and a
// non-positive rate or unit — contribute nothing. A `bpm` rate keeps its
// own unit (`3/8=80` is ♩. = 80).
internal func convertToTempo(_ metronome: GMNTempo.Metronome) -> Tempo? {
    guard case let .rate(unit, beats) = metronome,
          unit.denominator != 0,
          beats > 0
    else { return nil }

    return Tempo(rate: Number(beats),
                 unit: BeatDuration(Number(numerator: unit.numerator,
                                           denominator: unit.denominator)))
}

internal func determinePartName(_ voice: Guido.Voice) -> String {
    for tag in _findTags(voice.symbols) {
        if case let .instrument(instrument) = tag {
            return instrument.instrumentName
        }
    }

    return ""
}

// Guido's metadata is presentational — tags saying what to print where —
// and the spec puts `\title` and `\composer` at the start of the first
// voice (§2.7.21), so that voice is where the work's info is read
// from. The first `\title` is the title and any later one a subtitle (GMN
// has no subtitle tag). A `\composer` tag is the only creator role GMN
// has. A `\footer` is where a copyright line goes by convention, so one
// that reads like a rights notice is kept as one and any other as a
// remark. A `\label` with no body ahead of the voice's first event labels
// the whole piece (§2.7.22); one later on, or with a body, marks a point
// or a passage instead and isn't read.
internal func determineWorkInfo(_ score: Guido.Score) -> Work.Info {
    var info = Work.Info()

    guard let voice = score.voices.first
    else { return info }

    for tag in _findTags(voice.symbols) {
        if case let .titleBlock(block) = tag {
            _addTitleBlock(block, to: &info)
        }
    }

    // A bodied tag wraps the notes it covers, so it ends the run of leading
    // tags as surely as a bare note does.
    for symbol in voice.symbols {
        guard case let .tag(tag) = symbol,
              tag.body.isEmpty
        else { break }

        if case let .text(text) = tag,
           text.kind == .label,
           let remark = Remark(text: text.text, label: RemarkLabel.label) {
            info.remarks.append(remark)
        }
    }

    return info
}

internal func determineWorkName(_ score: Guido.Score) -> String {
    guard let voice = score.voices.first
    else { return "" }

    let titles: [String] = _findTags(voice.symbols).compactMap {
        guard case let .titleBlock(block) = $0,
              block.kind == .title
        else { return nil }

        return block.text
    }

    return titles.joined(separator: ": ")
}

// MARK: Private Constants

private let pizzicatoSuffix = "Pizzicato"
private let pizzicatoTypes: Set<String> = ["bartok", "buzz", "fingernail", "snap"]

// MARK: Private Functions

private func _addTitleBlock(_ block: GMNTitleBlock,
                            to info: inout Work.Info) {
    switch block.kind {
    case .composer:
        if let credit = Credit(name: block.text, role: .composer) {
            info.credits.append(credit)
        }

    case .footer:
        if isRightsNoticeText(block.text) {
            if let notice = RightsNotice(text: block.text) {
                info.rights.append(notice)
            }
        } else if let remark = Remark(text: block.text, label: RemarkLabel.footer) {
            info.remarks.append(remark)
        }

    case .title:
        if info.title == nil {
            info.title = block.text
        } else {
            info.subtitles.append(block.text)
        }
    }
}

// Guido Music Notation has no explicit natural sign, so a natural pitch
// converts to `.omitted` rather than to some notated-but-inert form — an
// omitted accidental already means the unmodified pitch (see
// `GMNPitch.Accidental.omitted`).
private func _convertToGuidoPitchAccidental(_ accidental: Pitch.Accidental) -> GMNPitch.Accidental {
    switch accidental {
    case .doubleFlat:
        .doubleFlat

    case .doubleSharp:
        .doubleSharp

    case .flat:
        .flat

    case .natural:
        .omitted

    case .sharp:
        .sharp
    }
}

private func _convertToGuidoPitchName(_ letter: Pitch.Letter) -> GMNPitch.Name {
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

private func _convertToPizzicatoType(_ extra: Extra) -> String? {
    guard case let .string(text)? = extra.values.first,
          text.hasSuffix(pizzicatoSuffix)
    else { return nil }

    let type = String(text.dropLast(pizzicatoSuffix.count))

    return pizzicatoTypes.contains(type) ? type : nil
}

private func _convertToStandardPitchClass(_ gpName: Guido.Pitch.Name,
                                          _ gpAccidental: Guido.Pitch.Accidental) throws(Guido.Error) -> PitchClass {
    let letter: Pitch.Letter = switch gpName {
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

    case .empty:
        throw Guido.Error.unrecognizedPitchName(gpName)

    case .f:
        .f

    case .g:
        .g
    }

    let accidental: Pitch.Accidental = switch gpAccidental {
    case .doubleFlat:
        .doubleFlat

    case .doubleSharp:
        .doubleSharp

    case .flat:
        .flat

    case .natural:
        .natural

    case .sharp:
        .sharp
    }

    return PitchClass(letter: letter,
                      accidental: accidental)
}

private func _convertToStandardPitchOctave(_ gpOctave: Int) throws(Guido.Error) -> Pitch.Octave {
    guard let octave = Pitch.Octave(intValue: gpOctave + 3)
    else { throw Guido.Error.unrecognizedPitchOctave(gpOctave) }

    return octave
}

// Recursively collects every tag in `symbols`, including those nested
// inside a chord segment or another tag's body. Used only to determine work
// and part names — metadata the walk never surfaces on its own (it builds a
// note table, not a tag stream), so it is read from the validated,
// pre-walk AST instead.
private func _findTags(_ symbols: [Guido.Symbol]) -> [Guido.Tag] {
    var tags: [Guido.Tag] = []

    for symbol in symbols {
        switch symbol {
        case let .chord(chord):
            for segment in chord.segments {
                tags += _findTags(segment.symbols)
            }

        case let .tag(tag):
            tags.append(tag)
            tags += _findTags(tag.body)

        default:
            break
        }
    }

    return tags
}
