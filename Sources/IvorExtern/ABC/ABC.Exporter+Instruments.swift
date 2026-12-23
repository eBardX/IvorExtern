// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorABC
internal import IvorModel
internal import IvorTiming
internal import IvorTuning

private import IvorInstrument
private import IvorMIDI
private import XestiTools

extension ABC.Exporter {

    // MARK: Internal Type Methods

    // An instrument table entry whose definition sounds as a program (see
    // `Instrument.generalMIDIProgram`; an entry that returns to the default
    // reads the work's default) emits `%%MIDI program [c] n`, written in the
    // voice's own body, where abc2midi applies it to that voice. `n` is the
    // 1–128 General MIDI number, so the header
    // says `%%MIDI programbase 1` (see `_makeHeader`); abc2midi otherwise
    // counts from 0. The part's own `midiChannel` extra, if any, goes in
    // each `program` directive's channel token; a part with no resolvable
    // program writes it as a standalone `%%MIDI channel n` at the start
    // instead of dropping the channel entirely.
    //
    // `program` has no room for a bank, so a definition with a bank also
    // writes ABC 2.1's `%%MIDI voice instrument=n bank=m`, `m`
    // counting from 1 (see `convertToVoiceInstrument(_:)`). abc2midi
    // ignores it, which is why `program` is still written; the importer
    // prefers it. It names no voice, so it applies to the voice whose body
    // it's written in.
    //
    // A voice of a strand with a balance starts with abc2midi's `%%MIDI
    // control 7 v`, channel volume (CC 7) scaled from
    // `defaultChannelVolume` by the balance (see `balanceFactor(_:)`) and
    // kept to 127, so a balance above about +4 dB loses its top.
    internal static func instrumentDirectives(_ part: Part<ScoreTime, Pitch>,
                                              work: Work) -> [(ScoreTime, ABCDirective)] {
        var directives: [(ScoreTime, ABCDirective)] = []
        let channel = intValue(part.extras, .midiChannel)

        for entry in part.instrumentTable {
            let instrument = work.instrument(work.resolvedInstrumentID(entry.instrumentID)) ?? work.defaultInstrument

            if let sound = instrument.generalMIDIProgram {
                let program = Int(sound.program.uintValue)
                let value = if let channel {
                    "\(programKeyword) \(channel) \(program)"
                } else {
                    "\(programKeyword) \(program)"
                }

                directives.append((entry.time, ABCDirective(name: midiDirectiveName, value: value)))

                if let bank = sound.bank {
                    directives.append((entry.time, ABCDirective(name: midiDirectiveName,
                                                                value: "voice instrument=\(program) bank=\(bank.uintValue + 1)")))
                }
            }
        }

        if directives.isEmpty, let channel {
            directives.append((.zero, ABCDirective(name: midiDirectiveName, value: "channel \(channel)")))
        }

        if let balance = part.strands.first?.balance, balance != 0 {
            let volume = min(Int((Double(defaultChannelVolume) * balanceFactor(balance)).rounded()), 127)

            directives.append((.zero, ABCDirective(name: midiDirectiveName, value: "control 7 \(volume)")))
        }

        return directives
    }
}
