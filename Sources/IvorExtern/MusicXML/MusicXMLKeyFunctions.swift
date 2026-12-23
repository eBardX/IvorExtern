// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

// MARK: Internal Functions

// A `<key>`'s key. A traditional key is diatonic, with its `<fifths>`
// folded into −7…+7 and its `<mode>` kept if `Key.Mode(name:)` reads it (no
// `<mode>`, or one it doesn't read, gives no mode); `<mode>none</mode>` is an
// atonal key. A non-traditional key is the key its `<key-step>`/`<key-alter>`
// pairs make: diatonic with no mode if they happen to form a diatonic
// signature, otherwise custom. `nil` if a pair alters a letter by anything
// but −1, 0 or +1 (double and microtonal alterations), or alters one letter
// twice. `<key-octave>` is ignored.
internal func convertToKey(_ key: MXLKey) -> Key? {
    switch key.content {
    case let .nonTraditionalKey(groups):
        var accidentals: [PitchClass] = []

        for group in groups {
            let accidental: Pitch.Accidental

            switch group.alter {
            case -1:
                accidental = .flat

            case 0:
                accidental = .natural

            case 1:
                accidental = .sharp

            default:
                return nil
            }

            accidentals.append(PitchClass(letter: convertToPitchLetter(group.step),
                                          accidental: accidental))
        }

        return Key(accidentals: accidentals)

    case let .traditionalKey(traditionalKey):
        if traditionalKey.mode?.lowercased() == atonalModeName {
            return .atonal
        }

        return Key.diatonic(fifths: foldedFifths(traditionalKey.fifths.intValue),
                            mode: traditionalKey.mode.flatMap(Key.Mode.init(name:)))
    }
}

// The `<key>` for a key: a traditional key for a diatonic one, with a
// `<mode>` when it has one; `<fifths>0</fifths>` with `<mode>none</mode>`
// for an atonal one; and for a custom one, a non-traditional key with a
// `<key-step>`/`<key-alter>` pair for each accidental, in canonical order
// (flats, then sharps).
internal func convertToMusicXMLKey(_ key: Key) -> MXLKey? {
    switch key {
    case .atonal:
        guard let mxlFifths = MXLFifths(intValue: 0)
        else { return nil }

        return MXLKey(content: .traditionalKey(MXLTraditionalKey(fifths: mxlFifths,
                                                                 mode: atonalModeName)))

    case let .custom(signature):
        let groups = signature.accidentals.map {
            MXLNonTraditionalKey(step: convertToMusicXMLStep($0.letter),
                                 alter: MXLSemitones($0.accidental.order))
        }

        return MXLKey(content: .nonTraditionalKey(groups))

    case let .diatonic(diatonic):
        guard let mxlFifths = MXLFifths(intValue: diatonic.fifths)
        else { return nil }

        return MXLKey(content: .traditionalKey(MXLTraditionalKey(fifths: mxlFifths,
                                                                 mode: diatonic.mode?.rawValue)))
    }
}

// The `<transpose>` for a transposition: its simple interval's steps and
// semitones, and the whole octaves beyond it as `<octave-change>`, all
// signed by its direction; `nil` (no transposition) is all zeros.
internal func convertToMusicXMLTranspose(_ transposition: Instrument.Transposition?) -> MXLTranspose? {
    let (diatonic, chromatic, octaves) = transposition.map(transpositionComponents) ?? (0, 0, 0)

    guard let mxlDiatonic = MXLDiatonicSteps(intValue: diatonic)
    else { return nil }

    return MXLTranspose(content: MXLTranspose.Content(diatonic: mxlDiatonic,
                                                      chromatic: MXLSemitones(chromatic),
                                                      octaveChange: octaves == 0 ? nil : MXLOctaveChange(intValue: octaves)))
}

// Whether a `<transpose>` moves nothing but, perhaps, by `<double>`.
internal func isZeroMusicXMLTransposition(_ transpose: MXLTranspose.Content) -> Bool {
    (transpose.diatonic?.intValue ?? 0) == 0 && transpose.chromatic == 0 && (transpose.octaveChange?.intValue ?? 0) == 0
}

// The transposition a `<transpose>` gives the instrument: its steps and
// whole semitones, and `<octave-change>`; `nil` when it doesn't move
// pitches, or its semitones aren't whole, or it makes no interval.
// `<double>` isn't a transposition of the instrument, so it's left out.
internal func musicXMLTransposition(_ transpose: MXLTranspose.Content) -> Instrument.Transposition? {
    guard let chromatic = Int(exactly: transpose.chromatic)
    else { return nil }

    return makeTransposition(diatonic: transpose.diatonic?.intValue,
                             chromatic: chromatic,
                             octaves: transpose.octaveChange?.intValue ?? 0)
}

// Where each of a part's written keys and transpositions goes among the
// measures of `bars` (see `exportBars(_:through:)`), as a `<key>` (see
// `convertToMusicXMLKey(_:)`) and a `<transpose>` (see
// `convertToMusicXMLTranspose(_:)`). One at a bar's start goes in that bar's
// opening `<attributes>`, by bar index; one in the middle of a bar gets
// `<attributes>` of its own there, by score time. A part that starts with no
// transposition writes no `<transpose>` until it changes; with no key, no
// `<key>` is written at all.
internal func placeMusicXMLKeys(_ map: Work.WrittenPitchMap<ScoreTime>,
                                in bars: [ExportBar]) -> MusicXMLKeyPlacement {
    var barKeys: [Int: MXLKey] = [:]
    var barTransposes: [Int: MXLTranspose] = [:]
    var midBarKeys: [ScoreTime: MXLKey] = [:]
    var midBarTransposes: [ScoreTime: MXLTranspose] = [:]

    for change in map.writtenKeyChanges {
        guard let key = change.key.flatMap(convertToMusicXMLKey)
        else { continue }

        if let barIndex = bars.firstIndex(where: { $0.start == change.time }) {
            barKeys[barIndex] = key
        } else {
            midBarKeys[change.time] = key
        }
    }

    for (index, change) in map.transpositionChanges.enumerated() where index > 0 || change.transposition != nil {
        guard let transpose = convertToMusicXMLTranspose(change.transposition)
        else { continue }

        if let barIndex = bars.firstIndex(where: { $0.start == change.time }) {
            barTransposes[barIndex] = transpose
        } else {
            midBarTransposes[change.time] = transpose
        }
    }

    var midBarItems: [ScoreTime: MXLMusicItem] = [:]

    for time in Set(midBarKeys.keys).union(midBarTransposes.keys) {
        midBarItems[time] = .attributes(MXLAttributes(key: midBarKeys[time].map { [$0] } ?? [],
                                                      content: .transpose(midBarTransposes[time].map { [$0] } ?? [])))
    }

    return (barKeys, barTransposes, midBarItems)
}

// MARK: Private Constants

// The `<mode>` an atonal key is written with, and read from.
private let atonalModeName = "none"
