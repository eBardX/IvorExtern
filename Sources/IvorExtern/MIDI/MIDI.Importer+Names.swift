// © 2026 John Gary Pusey (see LICENSE.md)

internal import Foundation

private import IvorMIDI

extension MIDI.Importer {

    // MARK: Internal Type Methods

    // The part's and each strand's names from the names of the tracks that
    // share a channel: the words they all start with ("Piano RH" and "Piano
    // LH" give "Piano"), less any trailing comma or colon, and what follows
    // in each ("RH", "LH"; nothing leaves a strand unnamed). With no words in
    // common, the part takes the first track's name, and each strand its
    // own.
    internal static func groupNames(_ names: [String]) -> (part: String, strands: [String]) {
        let words = names.map { $0.split(whereSeparator: \.isWhitespace).map(String.init) }
        let shortest = words.map(\.count).min() ?? 0
        var common = 0

        while common < shortest, words.allSatisfy({ $0[common] == words[0][common] }) {
            common += 1
        }

        guard common > 0
        else { return (names.first ?? "", names) }

        let start = words[0].prefix(common).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",;:-"))

        return (start, words.map { $0.dropFirst(common).joined(separator: " ") })
    }

    // A track's own name is used as-is when it carries a single channel —
    // the common case, and the one-part-per-track convention
    // `MIDI.Exporter` itself writes — and disambiguated with the channel
    // number only when a track packs more than one channel into itself,
    // mirroring `MusicXML.Importer`'s own `_makePartName`. An unnamed
    // track's voices stay unnamed here, left for `_makeUnnamedPartName`
    // once their instrument tables are known.
    internal static func makeVoiceName(trackName: String?,
                                       channel: MIDI.Channel,
                                       isMultiChannel: Bool) -> String {
        guard let trackName, !trackName.isEmpty
        else { return "" }

        guard isMultiChannel
        else { return trackName }

        return "\(trackName), Channel \(channel.uintValue)"
    }
}
