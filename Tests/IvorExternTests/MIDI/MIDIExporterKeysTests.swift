// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorSMF
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct MIDIExporterKeysTests {
}

// MARK: -

extension MIDIExporterKeysTests {
    @Test
    func keySignatureEvents_atonalKey_writesNoSharpsOrFlats() throws {
        let events = try MIDI.Exporter.keySignatureEvents(keyTable([(0, .atonal)]),
                                                          tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(midiKeySignatureSummary(events) == ["0 0 0"])
    }

    @Test
    func keySignatureEvents_customKey_writesNearestDiatonic() throws {
        let events = try MIDI.Exporter.keySignatureEvents(keyTable([(0, customKey([.fSharp, .gSharp]))]),
                                                          tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(midiKeySignatureSummary(events) == ["0 1 0"])
    }

    @Test
    func keySignatureEvents_emptyTable_writesNone() {
        let events = MIDI.Exporter.keySignatureEvents(KeyTable<ScoreTime>(),
                                                      tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(events.isEmpty)
    }

    @Test
    func keySignatureEvents_flatsAndSharps_writeSignedFifths() throws {
        let events = try MIDI.Exporter.keySignatureEvents(keyTable([(0, key(-7)),
                                                                    (1, key(7))]),
                                                          tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(midiKeySignatureSummary(events) == ["0 -7 0", "1920 7 0"])
    }

    @Test
    func keySignatureEvents_onlyMinorSetsMi() throws {
        let events = try MIDI.Exporter.keySignatureEvents(keyTable([(0, key(-3, .minor)),
                                                                    (1, key(1, .major)),
                                                                    (2, key(2, .dorian)),
                                                                    (3, key(0))]),
                                                          tickMap: MIDI.TickMap(tickRate: SMFTickRate(480)))

        #expect(midiKeySignatureSummary(events) == ["0 -3 1", "1920 1 0", "3840 2 0", "5760 0 0"])
    }

    @Test
    func keySignatureEvents_tickRate_placesEachEntryAtItsTick() throws {
        let events = try MIDI.Exporter.keySignatureEvents(keyTable([(0, key(2)),
                                                                    (Number(3) / 4, key(-1))]),
                                                          tickMap: MIDI.TickMap(tickRate: SMFTickRate(96)))

        #expect(midiKeySignatureSummary(events) == ["0 2 0", "288 -1 0"])
    }
}
