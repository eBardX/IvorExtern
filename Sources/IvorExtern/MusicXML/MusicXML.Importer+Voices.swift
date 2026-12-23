// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

private import XestiTools

// Which kind of voice sings a part whose file says only that it's a voice, as
// most songs do (a part named "Voice", with the sound `voice.vocals`). The
// notes decide, so this runs once they've all been read.
extension MusicXML.Importer {

    // MARK: Internal Type Methods

    // Gives each part that plays a generic voice (see
    // `InstrumentCollector.genericVoiceIDs`) the voice its notes fit, if
    // there is one (see `voiceEntry(for:readsOctaveDown:)`), under the file's
    // labels. Parts that share a generic definition each get their own
    // choice. A definition no part plays any more is dropped.
    internal static func chooseVoices(in parts: inout [Part<ScoreTime, Pitch>],
                                      instruments: InstrumentCollector) {
        let genericIDs = instruments.genericVoiceIDs

        guard !genericIDs.isEmpty
        else { return }

        for index in parts.indices {
            for genericID in genericIDs {
                let part = parts[index]
                var pitches: [Pitch] = []
                var readsOctaveDown = false

                for strand in part.strands {
                    let table = part.instrumentTable(for: strand)
                    let sung = strand.noteTable.filter { table[$0.attack] == genericID }.map(\.startPitch)

                    if !sung.isEmpty, stringValue(strand.extras, .exportClef) == "treble8vb" {
                        readsOctaveDown = true
                    }

                    pitches += sung
                }

                guard let entry = voiceEntry(for: pitches, readsOctaveDown: readsOctaveDown),
                      let voiceID = instruments.instrumentID(copying: entry, labeledAs: genericID)
                else { continue }

                _replace(genericID, with: voiceID, in: &parts[index].instrumentTable)

                for strandID in part.strandIDs {
                    parts[index].modifyStrand(strandID) { strand in
                        guard var table = strand.instrumentTable
                        else { return }

                        _replace(genericID, with: voiceID, in: &table)

                        strand.instrumentTable = table
                    }
                }
            }
        }

        let usedIDs = Set(parts.flatMap { part in
            part.instrumentTable.instrumentIDs + part.strands.flatMap { $0.instrumentTable?.instrumentIDs ?? [] }
        })

        for genericID in genericIDs where !usedIDs.contains(genericID) {
            instruments.remove(genericID)
        }
    }

    // The catalog's voice whose professional range, as it sounds, holds the
    // most of the given sounding pitches; of several, the one whose range is
    // centered nearest their median. `nil` if there are no pitches, or none
    // holds more than half of them. A clef that reads an octave down
    // (`readsOctaveDown`) is a man's, so it rules out the treble voices.
    internal static func voiceEntry(for pitches: [Pitch],
                                    readsOctaveDown: Bool) -> InstrumentCatalog.Entry? {
        let heights = pitches.map(_height).sorted()
        let trebleIDs: Set<Instrument.CatalogID> = ["soprano", "mezzo-soprano", "alto"]
        var best: (entry: InstrumentCatalog.Entry, count: Int, distance: Int)?

        for entry in InstrumentCatalog.entries where entry.profile.family == .voice {
            guard !readsOctaveDown || !trebleIDs.contains(entry.catalogID),
                  let spans = entry.profile.ranges?.sounding(through: entry.profile.transposition)?.spans(for: .professional),
                  let lowest = spans.first?.lowest,
                  let highest = spans.last?.highest
            else { continue }

            let count = heights.count { height in
                spans.contains { _height($0.lowest) <= height && height <= _height($0.highest) }
            }

            guard count * 2 > heights.count
            else { continue }

            // Doubled, so that a range's center is whole.
            let distance = abs(2 * heights[heights.count / 2] - _height(lowest) - _height(highest))

            if best.map({ (-count, distance) < (-$0.count, $0.distance) }) ?? true {
                best = (entry, count, distance)
            }
        }

        return best?.entry
    }

    // MARK: Private Type Methods

    // Semitones above C0 in 12-tone equal temperament.
    private static func _height(_ pitch: Pitch) -> Int {
        let letterHeight = switch pitch.letter {
        case .a:
            9

        case .b:
            11

        case .c:
            0

        case .d:
            2

        case .e:
            4

        case .f:
            5

        case .g:
            7
        }

        return 12 * pitch.octave.intValue + letterHeight + pitch.accidental.order
    }

    private static func _replace(_ instrumentID: InstrumentID,
                                 with replacementID: InstrumentID,
                                 in table: inout InstrumentTable<ScoreTime>) {
        for entry in Array(table) where entry.instrumentID == instrumentID {
            table.update(entryID: entry.entryID,
                         instrumentID: replacementID,
                         extras: entry.extras)
        }
    }
}
