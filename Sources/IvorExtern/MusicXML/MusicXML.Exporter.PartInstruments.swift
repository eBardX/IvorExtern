// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL
internal import IvorTiming

// The `<score-instrument>`s a part's strands play, as `makeScorePart`
// declares them: for each strand, by index, the id in force from each time
// on, the first from the start. A note names the one in force at its time
// (see `instrument(forStrand:at:)`), and each later one is changed to with
// an `<instrument-change>` (see `changes(forStrand:)`) carrying its
// `<midi-instrument>`, if it has one.
extension MusicXML.Exporter {

    // MARK: Internal Nested Types

    internal struct PartInstruments {

        // MARK: Internal Instance Properties

        internal let firstID: String?
        internal let midiInstruments: [String: MXLMidiInstrument]
        internal let strandTimelines: [[(time: ScoreTime, id: String)]]
    }
}

// MARK: -

extension MusicXML.Exporter.PartInstruments {

    // MARK: Internal Instance Methods

    // Each change of a strand's instrument after the start, as the `<sound>`
    // that makes it.
    internal func changes(forStrand index: Int) -> [(ScoreTime, MXLSound)] {
        guard strandTimelines.indices.contains(index)
        else { return [] }

        return strandTimelines[index].dropFirst().map { change in
            let group = MXLSound.Group(instrumentChange: MXLInstrumentChange(id: change.id),
                                       midiInstrument: midiInstruments[change.id])

            return (change.time, MXLSound(group: [group]))
        }
    }

    // The `<instrument>` a strand's note at `time` names: the one in force
    // there, or none if that's the part's first, which a note naming none
    // plays.
    internal func instrument(forStrand index: Int,
                             at time: ScoreTime) -> MXLInstrument? {
        guard strandTimelines.indices.contains(index),
              let id = strandTimelines[index].last(where: { $0.time <= time })?.id ?? strandTimelines[index].first?.id,
              id != firstID
        else { return nil }

        return MXLInstrument(id: id)
    }
}

// MARK: - Sendable

extension MusicXML.Exporter.PartInstruments: Sendable {
}
