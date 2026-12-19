// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorTuning

// MARK: Internal Functions

//
// A name for an instrument known only by its transposition, after the pitch class its written C
// sounds as ("Instrument in B♭"); Vanilla's with no transposition, or one that takes C outside
// the representable octaves.
//
internal func instrumentName(transposition: Instrument.Transposition?) -> String {
    guard let transposition,
          let sounding = Pitch.c4.transposed(by: transposition.interval)
    else { return Instrument.vanilla.name }

    return "Instrument in " + sounding.pitchClass.stringValue(omitNatural: true)
}

//
// The transposition that moves pitches by `diatonic` steps and `chromatic` semitones, plus
// `octaves` whole octaves, as MusicXML's `<transpose>` gives them; `nil` when they don't move
// pitches, or don't make an interval (the steps and semitones going opposite ways, or a
// quality past quadruply augmented or diminished). Without `diatonic`, the interval comes from
// the semitones alone (see `makeTransposition(semitones:)`).
//
internal func makeTransposition(diatonic: Int?,
                                chromatic: Int,
                                octaves: Int = 0) -> Instrument.Transposition? {
    guard let diatonic
    else { return makeTransposition(semitones: chromatic + 12 * octaves) }

    let steps = diatonic + 7 * octaves
    let semitones = chromatic + 12 * octaves

    guard steps != 0 || semitones != 0
    else { return nil }

    guard steps == 0 || semitones == 0 || (steps > 0) == (semitones > 0)
    else { return nil }

    let isDescending = steps < 0 || (steps == 0 && semitones < 0)
    let size = abs(steps) + 1
    let degree = (size - 1) % 7
    let isPerfectType = [0, 3, 4].contains(degree)
    let offset = abs(semitones) - (12 * ((size - 1) / 7) + majorScaleSemitones[degree])
    let qualities = isPerfectType
        ? [-4: "dddd", -3: "ddd", -2: "dd", -1: "d", 0: "P", 1: "A", 2: "AA", 3: "AAA", 4: "AAAA"]
        : [-5: "dddd", -4: "ddd", -3: "dd", -2: "d", -1: "m", 0: "M", 1: "A", 2: "AA", 3: "AAA", 4: "AAAA"]

    guard let quality = qualities[offset]
    else { return nil }

    return try? Instrument.Transposition(stringValue: (isDescending ? "-" : "+") + quality + String(size))
}

//
// The transposition by a whole number of semitones, spelled from a fixed table within the
// octave (1 m2, 2 M2, 3 m3, 4 M3, 5 P4, 6 A4, 7 P5, 8 m6, 9 M6, 10 m7, 11 M7) plus whole
// octaves, in the semitones' direction; `nil` for none.
//
internal func makeTransposition(semitones: Int) -> Instrument.Transposition? {
    guard semitones != 0
    else { return nil }

    let simpleSizes = [1, 2, 2, 3, 3, 4, 4, 5, 6, 6, 7, 7]
    let magnitude = abs(semitones)
    let octaves = magnitude / 12
    let steps = simpleSizes[magnitude % 12] - 1 + 7 * octaves

    return makeTransposition(diatonic: semitones < 0 ? -steps : steps,
                             chromatic: semitones)
}

//
// The transposition by which written C sounds as `pitchClass`, downward within an octave, as
// Guido's `transp` gives it: B♭ is down a major second, and C♯ down a diminished octave; `nil`
// for C itself.
//
internal func makeTransposition(soundingPitchClass pitchClass: PitchClass) -> Instrument.Transposition? {
    guard pitchClass != Pitch.c4.pitchClass,
          let sameOctave = try? Pitch(stringValue: pitchClass.stringValue(ascii: true) + "4"),
          let octaveBelow = try? Pitch(stringValue: pitchClass.stringValue(ascii: true) + "3"),
          let interval = Pitch.c4.interval(to: sameOctave < .c4 ? sameOctave : octaveBelow)
    else { return nil }

    return Instrument.Transposition(interval)
}

//
// The pitch class written C sounds as under `transposition`, for Guido's `transp`, if the
// transposition goes down by less than an octave, and that pitch class has at most one
// accidental.
//
internal func soundingPitchClass(_ transposition: Instrument.Transposition) -> PitchClass? {
    guard transposition.semitones < 0,
          transposition.semitones > -12,
          transposition.interval.interval.size.intValue <= 8,
          let sounding = Pitch.c4.transposed(by: transposition.interval),
          [.flat, .natural, .sharp].contains(sounding.pitchClass.accidental)
    else { return nil }

    return sounding.pitchClass
}

//
// A transposition as MusicXML's `<transpose>` writes it: the simple interval's signed steps
// and semitones, and the whole octaves beyond it, all in the transposition's direction.
//
internal func transpositionComponents(_ transposition: Instrument.Transposition) -> (diatonic: Int, chromatic: Int, octaves: Int) {
    let size = transposition.interval.interval.size.intValue
    let octaves = (size - 1) / 7
    let sign = transposition.semitones < 0 || transposition.interval.direction == .descending ? -1 : 1

    return (sign * ((size - 1) % 7),
            transposition.semitones - sign * 12 * octaves,
            sign * octaves)
}

// MARK: Private Constants

private let majorScaleSemitones = [0, 2, 4, 5, 7, 9, 11]
