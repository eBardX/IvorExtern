// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning
internal import XestiTools

extension MusicXML.Importer.Walker {

    // MARK: Internal Nested Types

    // The barlines a part's measures drew (see `Context.barlines`), its keys
    // (see `Context.keyEvents`), its harp pedal diagrams and change text and
    // its harp muffles (see `Context.harpPedalEvents`), and the
    // pan, pedal, tempo, and notated-dynamics events its `<sound>`/
    // `<direction>` elements produced, gathered alongside the part's
    // resolved voices — one instance per MusicXML part. Each voice's own
    // note-level dynamics travel with it instead, as `MusicXML.Voice`'s own
    // `noteDynamicEvents` — see that type's doc comment. A struct, not a
    // plain tuple, purely to stay under SwiftLint's `large_tuple` limit.
    internal struct WalkResult {

        // MARK: Internal Instance Properties

        internal let barlines: [(scoreTime: ScoreTime, meter: Meter, extras: Extras?)]
        internal let directionDynamicEvents: [DynamicEvent]
        internal let harpMuffleEvents: [(scoreTime: ScoreTime, muffle: HarpMuffle)]
        internal let harpPedalEvents: [(scoreTime: ScoreTime, changes: HarpPedals.Changes, isDiagram: Bool)]
        internal let instrumentChangeEvents: [MusicXML.Importer.InstrumentChange]
        internal let keyEvents: [(scoreTime: ScoreTime, key: Key)]
        internal let panEvents: [(scoreTime: ScoreTime, pan: Pan)]
        internal let part: MusicXML.Part
        internal let pedalEvents: [(scoreTime: ScoreTime, pedal: Pedal, level: Pedal.Level)]
        internal let tempoEvents: [(scoreTime: ScoreTime, tempo: Tempo)]
        internal let transpositionEvents: [(scoreTime: ScoreTime, transpose: MXLTranspose.Content)]
        internal let warningCounts: [ExternWarning.Kind: Int]
    }
}
