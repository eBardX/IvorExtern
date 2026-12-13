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

        internal let barlines: [(beatTime: BeatTime, meter: Meter, extras: Extras?)]
        internal let directionDynamicEvents: [MusicXML.Importer.Context.DynamicEvent]
        internal let harpMuffleEvents: [(beatTime: BeatTime, muffle: HarpMuffle)]
        internal let harpPedalEvents: [(beatTime: BeatTime, changes: HarpPedals.Changes, isDiagram: Bool)]
        internal let instrumentChangeEvents: [(beatTime: BeatTime, id: String)]
        internal let keyEvents: [(beatTime: BeatTime, key: Key)]
        internal let panEvents: [(beatTime: BeatTime, pan: Pan)]
        internal let part: MusicXML.Part
        internal let pedalEvents: [(beatTime: BeatTime, pedal: Pedal, level: Pedal.Level)]
        internal let tempoEvents: [(beatTime: BeatTime, tempo: Tempo)]
        internal let transpositionEvents: [(beatTime: BeatTime, transpose: MXLTranspose.Content)]
        internal let warningCounts: [ExternWarning.Kind: Int]
    }
}
