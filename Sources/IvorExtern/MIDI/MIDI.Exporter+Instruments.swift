// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel

private import IvorInstrument
private import IvorMIDI
private import IvorSMF
private import XestiTools

extension MIDI.Exporter {

    // MARK: Internal Type Methods

    // Emits a Program Change at the part's initial instrument and at every
    // subsequent `instrumentTable` change point, as each entry's definition
    // sounds (see `Instrument.generalMIDIProgram`; an entry that returns to
    // the default reads the work's default): its default program, else the
    // General MIDI instrument its name matches. A definition with neither
    // omits the directive entirely rather than defaulting to program 0. A
    // definition's bank, and a `midiVolume` extra on the entry, emit a Bank
    // Select MSB/LSB pair and a Channel Volume event immediately before the
    // Program Change, MIDI convention order — the reverse of the combine
    // `MIDI.Importer.makeInstrumentTable` does on the way in. The
    // definition's name is also written as an Instrument Name (`FF 04`)
    // meta event immediately ahead of the Program Change, unconditionally —
    // the same "always write the resolved name" choice
    // `MusicXML.Exporter`'s own `<score-instrument name=…>` makes — so an
    // explicit name that doesn't match its program's generic General MIDI
    // name (see `MIDI.Importer.makeInstrumentTable`) round-trips rather than
    // silently degrading to that generic name.
    internal static func instrumentEvents<TickMap: MIDI.ExportTimeMap>(_ instrumentTable: InstrumentTable<TickMap.TimeType>,
                                                                       of work: Work,
                                                                       channel: MIDI.Channel,
                                                                       tickMap: TickMap) -> [MIDI.Event] {
        var events: [MIDI.Event] = []

        for entry in instrumentTable {
            let instrument = work.instrument(work.resolvedInstrumentID(entry.instrumentID)) ?? work.defaultInstrument

            if let eventTime = tickMap.eventTime(at: entry.time),
               let (program, bank) = instrument.generalMIDIProgram {
                if let bank {
                    events.append(.midi(eventTime, .controlChange(channel, .bankSelectMSB, bank.msb)))
                    events.append(.midi(eventTime, .controlChange(channel, .bankSelectLSB, bank.lsb)))
                }

                if let volume = doubleValue(entry.extras, .midiVolume),
                   let value = UInt(exactly: (volume / 100.0 * 127.0).rounded()).flatMap(MIDIData1Value.init(uintValue:)) {
                    events.append(.midi(eventTime, .controlChange(channel, .channelVolumeMSB, value)))
                }

                if let instrumentName = convertToMIDIText(instrument.name) {
                    events.append(.meta(eventTime, .instrumentName(instrumentName)))
                }

                events.append(.midi(eventTime, .programChange(channel, program)))
            }
        }

        return events
    }
}
