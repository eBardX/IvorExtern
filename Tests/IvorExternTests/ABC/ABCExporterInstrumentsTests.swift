// © 2026 John Gary Pusey (see LICENSE.md)

import IvorABC
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct ABCExporterInstrumentsTests {
}

// MARK: -

extension ABCExporterInstrumentsTests {
    @Test
    func instrumentDirectives_bank_addsVoiceInstrumentDirective() {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Church Organ", program: 20, bank: 8))

        let part = Part<ScoreTime, Pitch>(name: "", instrumentTable: instrumentTable)
        let directives = ABC.Exporter.instrumentDirectives(part, work: testWork())

        #expect(directives.map(\.1.value) == ["program 20", "voice instrument=20 bank=9"])
        #expect(directives.allSatisfy { $0.1.name.stringValue == "MIDI" })
    }

    @Test
    func instrumentDirectives_channelExtra_goesInProgramToken() {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Acoustic Grand Piano"))

        let part = Part<ScoreTime, Pitch>(name: "",
                                          instrumentTable: instrumentTable,
                                          extras: channelExtras(5))
        let directives = ABC.Exporter.instrumentDirectives(part, work: testWork())

        #expect(directives.map(\.1.value) == ["program 5 1"])
    }

    @Test
    func instrumentDirectives_eachEntry_atItsTime() {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Flute 1", program: 74))
        instrumentTable.insert(time: scoreTime(1),
                               instrumentID: instrumentID("Oboe 1", program: 69))

        let part = Part<ScoreTime, Pitch>(name: "", instrumentTable: instrumentTable)
        let directives = ABC.Exporter.instrumentDirectives(part, work: testWork())

        #expect(directives.map(\.0) == [.zero, scoreTime(1)])
        #expect(directives.map(\.1.value) == ["program 74", "program 69"])
    }

    @Test
    func instrumentDirectives_emptyTableWithoutChannel_writesNothing() {
        let part = Part<ScoreTime, Pitch>(name: "")

        #expect(ABC.Exporter.instrumentDirectives(part, work: testWork()).isEmpty)
    }

    @Test
    func instrumentDirectives_nilEntry_readsTheWorksDefault() {
        let flute = instrumentID("Flute 1", program: 74)
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero, instrumentID: nil)

        let part = Part<ScoreTime, Pitch>(name: "", instrumentTable: instrumentTable)
        let work = Work(instruments: testInstruments(),
                        defaultInstrumentID: flute)

        #expect(ABC.Exporter.instrumentDirectives(part, work: work).map(\.1.value) == ["program 74"])
    }

    @Test
    func instrumentDirectives_noProgram_writesAStandaloneChannel() {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Theremin Ensemble"))

        let part = Part<ScoreTime, Pitch>(name: "",
                                          instrumentTable: instrumentTable,
                                          extras: channelExtras(3))
        let directives = ABC.Exporter.instrumentDirectives(part, work: testWork())

        #expect(directives.map(\.0) == [.zero])
        #expect(directives.map(\.1.value) == ["channel 3"])
    }

    @Test
    func instrumentDirectives_noProgramWithoutChannel_writesNothing() {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Theremin Ensemble"))

        let part = Part<ScoreTime, Pitch>(name: "", instrumentTable: instrumentTable)

        #expect(ABC.Exporter.instrumentDirectives(part, work: testWork()).isEmpty)
    }
}
