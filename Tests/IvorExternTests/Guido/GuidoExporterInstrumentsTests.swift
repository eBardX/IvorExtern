// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorModel
import IvorTiming
import Testing

struct GuidoExporterInstrumentsTests {
}

// MARK: -

extension GuidoExporterInstrumentsTests {
    @Test
    func instrumentDirectives_defaultProgram_isZeroBased() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Flute 1", program: 74))

        let directives = Guido.Exporter.instrumentDirectives(instrumentTable, work: testWork(), showsFirst: true)

        guard case let .instrument(instrument) = try #require(directives.first).1
        else { Issue.record("Expected an instrument tag"); return }

        #expect(directives.count == 1)
        #expect(instrument.instrumentName == "Flute 1")
        #expect(instrument.midi == 73)
    }

    @Test
    func instrumentDirectives_eachEntry_atItsTime() {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Flute 1", program: 74))
        instrumentTable.insert(time: scoreTime(1),
                               instrumentID: instrumentID("Oboe 1", program: 69))

        let directives = Guido.Exporter.instrumentDirectives(instrumentTable, work: testWork(), showsFirst: true)

        #expect(directives.map(\.0) == [.zero, scoreTime(1)])
    }

    @Test
    func instrumentDirectives_emptyTable_writesNothing() {
        #expect(Guido.Exporter.instrumentDirectives(InstrumentTable<ScoreTime>(), work: testWork(), showsFirst: true).isEmpty)
    }

    @Test
    func instrumentDirectives_nameMatch_usesTheGeneralMIDIProgram() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Violin"))

        let directives = Guido.Exporter.instrumentDirectives(instrumentTable, work: testWork(), showsFirst: true)

        guard case let .instrument(instrument) = try #require(directives.first).1
        else { Issue.record("Expected an instrument tag"); return }

        #expect(instrument.midi == 40)
    }

    @Test
    func instrumentDirectives_nilEntry_namesTheWorksDefault() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero, instrumentID: nil)

        let directives = Guido.Exporter.instrumentDirectives(instrumentTable, work: testWork(), showsFirst: true)

        guard case let .instrument(instrument) = try #require(directives.first).1
        else { Issue.record("Expected an instrument tag"); return }

        #expect(instrument.instrumentName == "Vanilla")
        #expect(instrument.midi == nil)
    }

    @Test
    func instrumentDirectives_noProgram_hasNoMIDI() throws {
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Theremin Ensemble"))

        let directives = Guido.Exporter.instrumentDirectives(instrumentTable, work: testWork(), showsFirst: true)

        guard case let .instrument(instrument) = try #require(directives.first).1
        else { Issue.record("Expected an instrument tag"); return }

        #expect(instrument.instrumentName == "Theremin Ensemble")
        #expect(instrument.midi == nil)
    }
}
