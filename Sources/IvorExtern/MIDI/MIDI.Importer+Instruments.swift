// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorSMF

private import IvorMIDI
private import XestiTools

extension MIDI.Importer {

    // MARK: Internal Type Methods

    // Program Change events carry every `InstrumentTable` entry's own time, and
    // each entry's instrument definition takes the program. Bank Select (CC 0
    // MSB / CC 32 LSB) and Channel Volume events are stateful, not tied to any
    // one entry, so they're merged in tick order alongside the program changes:
    // the most recently seen MSB/LSB pair (if any) is combined into the
    // definition's 14-bit bank, and the most recent volume becomes the entry's
    // `midiVolume` extra. Instrument Name (`FF 04`) meta events are merged the
    // same stateful way: the most recently seen name, if any, names the
    // definition, else the program's General MIDI name does — the same
    // "explicit name beats a program-derived guess" priority the Guido and
    // MusicXML importers give their own named-vs-program instrument sources.
    // Bank Select and Instrument Name are both placed ahead of Program Change
    // in the merge so a coincident event (same tick) resolves in MIDI
    // convention order. `voiceName`, the part's own name, such as its track
    // name, is matched against the catalog when the definition's name isn't.
    internal static func makeInstrumentTable<TimeMap: MIDI.ImportTimeMap>(_ programChangeEvents: [SMFEvent],
                                                                          _ bankSelectEvents: [SMFEvent],
                                                                          _ volumeEvents: [SMFEvent],
                                                                          _ instrumentNameEvents: [SMFEvent],
                                                                          _ voiceName: String?,
                                                                          _ timeMap: TimeMap,
                                                                          _ instruments: InstrumentCollector) -> InstrumentTable<TimeMap.TimeType> {
        var instrumentTable = InstrumentTable<TimeMap.TimeType>()
        var bankMSB: MIDIData1Value?
        var bankLSB: MIDIData1Value?
        var volume: UInt?
        var instrumentName: String?

        let events = (instrumentNameEvents + bankSelectEvents + volumeEvents + programChangeEvents)
            .sorted { $0.eventTime < $1.eventTime }

        for event in events {
            switch event {
            case let .meta(_, .instrumentName(text)):
                instrumentName = text.stringValue.nilIfEmpty

            case let .midi(_, .controlChange(_, .bankSelectLSB, value)):
                bankLSB = value

            case let .midi(_, .controlChange(_, .bankSelectMSB, value)):
                bankMSB = value

            case let .midi(_, .controlChange(_, .channelVolumeMSB, value)):
                volume = value.uintValue

            case let .midi(eventTime, .programChange(_, program)):
                let time = timeMap.time(at: eventTime)
                let bank = bankMSB.flatMap { msb in bankLSB.map { MIDIBank(msb: msb, lsb: $0) } }
                let name = instrumentName.map { normalizeName($0) }?.nilIfEmpty ?? generalMIDIName(program)
                var elements: [Extra] = []

                if let volume {
                    elements.append(Extra(name: Extra.midiVolume.name,
                                          values: [.double(Double(volume) / 127.0 * 100.0)]))
                }

                instrumentTable.insert(time: time,
                                       instrumentID: instruments.instrumentID(name: name,
                                                                              program: Int(program.uintValue),
                                                                              bank: bank.map { Int($0.uintValue) },
                                                                              fallbackName: voiceName),
                                       extras: Extras(elements: elements))

            default:
                break
            }
        }

        return instrumentTable
    }
}
