// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMIDI
internal import IvorModel
internal import IvorSMF
internal import IvorTuning

extension MIDI.Exporter {

    // MARK: Internal Type Methods

    // A key signature meta event for each entry, on the conductor track.
    // `sf` can only express a diatonic signature, so a custom key is written
    // as its nearest diatonic signature (see `Key.nearestDiatonicFifths`), and
    // an atonal one as no sharps or flats; `mi` is 1 for a minor key, and 0
    // otherwise, so other modes and no mode read back as major. An empty
    // table writes none.
    internal static func keySignatureEvents<TickMap: MIDI.ExportTimeMap>(_ keyTable: KeyTable<TickMap.TimeType>,
                                                                         tickMap: TickMap) -> [MIDI.Event] {
        keyTable.compactMap { entry in
            guard let smfKeySignature = SMFKeySignature(bytesValue: [UInt8(bitPattern: Int8(entry.key.nearestDiatonicFifths)),
                                                                     entry.key.mode == .minor ? 1 : 0]),
                  let eventTime = tickMap.eventTime(at: entry.time)
            else { return nil }

            return .meta(eventTime, .keySignature(smfKeySignature))
        }
    }
}
