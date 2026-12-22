// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorSMF

private import IvorMIDI

extension MIDI.Importer {

    // MARK: Internal Type Methods

    // The balance each channel's strands take from its volume (CC 7), for
    // the channels with notes: the last volume at or before the channel's
    // first note, from any track, or else the default. A balance can't
    // follow a volume that changes later, so a channel whose volume does is
    // reported, once however often it changes.
    //
    // Balances are measured from the default volume, or from the loudest
    // channel's if that's louder. A balance scales velocity, which has a
    // ceiling, so raising a file whose channels are all at 127 would only
    // flatten its loud notes; this way the mix is kept and only its overall
    // level is lost.
    internal static func channelBalances(_ voices: [MIDI.Voice]) -> (balances: [MIDI.Channel: Int],
                                                                     warnings: [ExternWarning.Kind: Int]) {
        var volumes: [MIDI.Channel: UInt] = [:]
        var warnings: [ExternWarning.Kind: Int] = [:]

        for (channel, channelVoices) in Dictionary(grouping: voices, by: \.channel) {
            guard let firstAttack = channelVoices.flatMap(\.notes).map(\.startTime).min()
            else { continue }

            let events = channelVoices.flatMap(\.volumeEvents).sorted { $0.eventTime < $1.eventTime }
            var volume = UInt(defaultChannelVolume)
            var hasLaterChange = false

            for case let .midi(eventTime, .controlChange(_, _, value)) in events {
                if eventTime <= firstAttack {
                    volume = value.uintValue
                } else if value.uintValue != volume {
                    hasLaterChange = true
                }
            }

            volumes[channel] = volume

            if hasLaterChange {
                warnings[.ignoredVolumeChange, default: 0] += 1
            }
        }

        let reference = max(volumes.values.max() ?? 0, UInt(defaultChannelVolume))
        let balances = volumes.mapValues { volume in
            let (balance, isClamped) = importedBalance(volume: Double(volume),
                                                       reference: Double(reference))

            if isClamped {
                warnings[.clampedVolume, default: 0] += 1
            }

            return balance
        }

        return (balances, warnings)
    }
}
