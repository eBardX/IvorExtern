// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

extension ABC.Exporter {

    // MARK: Internal Nested Types

    // What a reader takes a bare note to be at a point in a voice: the
    // signature of the key in force, overridden by any accidental written
    // earlier in the bar. It starts in the key the `K:` header field writes
    // (the table's entry at time 0, or none, for `K:C`), and hands out an
    // inline `[K:…]` field for each later entry as the voice reaches it, and
    // for each later change of `transposes` (semitones, by time), with its
    // `transpose=` (see `convertToABCKeySignature(_:transpose:clefName:)`,
    // which `clefName` is passed to).
    //
    // ABC 2.1 (§4.6) carries a written accidental to later notes of the same
    // pitch in the bar, while some readers — `ABC.Importer` among them —
    // carry it to every octave of the letter. So a note is written
    // bare only when both readings already give its accidental, and with an
    // explicit accidental (`=` for a natural) otherwise, which both readings
    // then carry.
    internal struct AccidentalState {

        // MARK: Internal Initializers

        internal init(keyTable: KeyTable<ScoreTime>,
                      transposes: [ScoreTime: Int] = [:],
                      clefName: ABCClef.Name? = nil) {
            let first = keyTable.first.flatMap { $0.time == .zero ? $0 : nil }
            let times = Set(keyTable.map(\.time)).union(transposes.keys).filter { $0 > .zero }.sorted()

            self.keyChanges = times.map { (time: $0, key: keyTable.key(at: $0), transpose: transposes[$0]) }
            self.clefName = clefName
            self.key = first?.key
        }

        // MARK: Private Instance Properties

        private let clefName: ABCClef.Name?
        private var byLetter: [Pitch.Letter: Pitch.Accidental] = [:]
        private var byPitch: [Pitch.Letter: [Int: Pitch.Accidental]] = [:]     // by octave
        private var key: Key?
        private var keyChanges: [(time: ScoreTime, key: Key?, transpose: Int?)]
    }
}

// MARK: -

extension ABC.Exporter.AccidentalState {

    // MARK: Internal Instance Methods

    // `pitch` as a note writes it here: bare if a reader would already take
    // it to have its accidental, otherwise with that accidental, which is
    // then carried through the rest of the bar.
    internal mutating func abcPitch(for pitch: Pitch) throws(ABC.Error) -> ABCPitch {
        let written = try convertToABCPitch(pitch)
        let keyAccidental = accidental(for: pitch.letter,
                                       in: key)
        let octave = pitch.octave.intValue

        if (byLetter[pitch.letter] ?? keyAccidental) == pitch.accidental,
           (byPitch[pitch.letter]?[octave] ?? keyAccidental) == pitch.accidental {
            return ABCPitch(letter: written.letter,
                            accidental: .omitted,
                            octave: written.octave)
        }

        byLetter[pitch.letter] = pitch.accidental
        byPitch[pitch.letter, default: [:]][octave] = pitch.accidental

        return written
    }

    // The inline `[K:…]` field for each key change at or before `scoreTime`
    // not yet written. Each brings a new key signature and, as
    // `ABC.Importer` reads it, a fresh start for the bar's accidentals.
    internal mutating func keyChangeSymbols(through scoreTime: ScoreTime) -> [ABCSymbol] {
        var symbols: [ABCSymbol] = []

        while let entry = keyChanges.first,
              entry.time <= scoreTime {
            symbols += convertToABCKeySignature(entry.key,
                                                transpose: entry.transpose,
                                                clefName: clefName).map { .inlineField(.key($0)) }
            keyChanges.removeFirst()
            key = entry.key

            startBar()
        }

        return symbols
    }

    // A bar line: accidentals written in the bar no longer carry.
    internal mutating func startBar() {
        byLetter = [:]
        byPitch = [:]
    }
}
