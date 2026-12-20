// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

//
// One voice as the ABC exporter writes it (see `WrittenPart`): its part at written pitch, the
// keys it's written in, and its transpositions as the whole semitones `transpose=` gives. A
// voice that doesn't transpose keeps the work's concert keys and has no transpositions to write.
//
// ABC always writes a key, and no key is written `K:C`, which a reader takes as C major. So
// where a transposing voice has no concert key, it's written in the key C major writes as, which
// reads back as C major too.
//
extension ABC.Exporter {

    // MARK: Internal Nested Types

    internal struct WrittenVoice {

        // MARK: Internal Initializers

        internal init(_ written: WrittenPart,
                      concertKeyTable: KeyTable<BeatTime>,
                      restGaps: ExportRestGaps = ExportRestGaps()) {
            let map = written.map

            self.part = written.part
            self.restGaps = restGaps

            guard !map.isIdentity
            else {
                self.firstTranspose = nil
                self.keyTable = concertKeyTable
                self.laterTransposes = [:]
                return
            }

            let times = Set(map.writtenKeyChanges.map(\.time) + map.transpositionChanges.map(\.time)).sorted()
            var keyTable = KeyTable<BeatTime>()
            var previous: Key?

            for time in times {
                guard let key = map.writtenKey(at: time) ?? Self._writtenCMajor(map.transposition(at: time)),
                      key != previous
                else { continue }

                _ = try? keyTable.insert(time: time, key: key)

                previous = key
            }

            var laterTransposes: [BeatTime: Int] = [:]

            for change in map.transpositionChanges.dropFirst() {
                laterTransposes[change.time] = change.transposition?.semitones ?? 0
            }

            self.firstTranspose = map.transpositionChanges.first?.transposition?.semitones
            self.keyTable = keyTable
            self.laterTransposes = laterTransposes
        }

        // MARK: Internal Instance Properties

        internal let firstTranspose: Int?
        internal let keyTable: KeyTable<BeatTime>
        internal let laterTransposes: [BeatTime: Int]
        internal let part: Part<BeatTime, Pitch>
        internal let restGaps: ExportRestGaps
    }
}

// MARK: -

extension ABC.Exporter.WrittenVoice {

    // MARK: Internal Instance Properties

    internal var firstKey: Key? {
        keyTable.first.flatMap { $0.time == .zero ? $0.key : nil }
    }

    // MARK: Private Type Methods

    private static func _writtenCMajor(_ transposition: Instrument.Transposition?) -> Key? {
        guard let cMajor = Key.diatonic(fifths: 0, mode: nil)
        else { return nil }

        return transposition.map { $0.writtenKey(forConcert: cMajor) } ?? cMajor
    }
}
