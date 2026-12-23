// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

// What every part of an exported work is laid onto: its bars, the
// divisions per quarter note, when its key signatures change (where a harp
// part restates its pedal diagram), and its tempo map (written by the first
// part only). Where each part's keys go depends on its transposition, so
// each part places its own.
extension MusicXML.Exporter {

    // MARK: Internal Nested Types

    internal struct WorkFrame {

        // MARK: Internal Instance Properties

        internal let bars: [ExportBar]
        internal let divisions: Int
        internal let keyTimes: [ScoreTime]
        internal let tempoMap: TempoMap
    }
}
