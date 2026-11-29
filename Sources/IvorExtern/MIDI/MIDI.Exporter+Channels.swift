// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

extension MIDI.Exporter {

    // MARK: Internal Type Methods

    // Who needs a channel, one name per channel group: the part's name for
    // its shared strands, and the part's and the strand's names for a
    // strand on a channel of its own. An unnamed part or strand is named by
    // its position.
    internal static func channelUsers(_ partGroups: PartGroups<some Any>) -> [String] {
        partGroups.enumerated().flatMap { index, entry in
            let partName = entry.part.name.isEmpty ? "Part \(index + 1)" : entry.part.name

            return entry.groups.map { group in
                guard group.strandIndices.count == 1,
                      let strandIndex = group.strandIndices.first,
                      entry.part.strands[strandIndex].dynamicMap != nil || entry.part.strands[strandIndex].instrumentTable != nil
                else { return partName }

                let strandName = entry.part.strands[strandIndex].name

                return partName + " (" + (strandName.isEmpty ? "strand \(strandIndex + 1)" : strandName) + ")"
            }
        }
    }
}
