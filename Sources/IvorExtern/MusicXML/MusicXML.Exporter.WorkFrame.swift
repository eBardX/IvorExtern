// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

// What every part of an exported work is laid onto: its bars, the
// divisions per quarter note, where its key signatures go, and its tempo
// map (written by the first part only).
extension MusicXML.Exporter {

    // MARK: Internal Nested Types

    internal struct WorkFrame {

        // MARK: Internal Instance Properties

        internal let bars: [ExportBar]
        internal let divisions: Int
        internal let keys: MusicXMLKeyPlacement
        internal let tempoMap: TempoMap
    }
}
