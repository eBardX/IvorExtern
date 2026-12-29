// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct PlayersFunctionsTests {
}

// MARK: -

extension PlayersFunctionsTests {
    @Test
    func markingSections_choralVoicesOnly() {
        let instruments = InstrumentCollector(isChoral: true)

        let parts = markingSections(["Soprano", "Alto", "Piano"].map { instrumentPart($0, instruments: instruments) },
                                    instruments: instruments)

        #expect(parts.map(\.players) == [.section, .section, .one])
    }

    @Test
    func markingSections_keepsPlayersTheFileGave() throws {
        let two = try #require(Players(count: 2))
        var part = Part<ScoreTime, Pitch>(name: "Oboes")

        part.players = two

        #expect(markingSections([part], instruments: InstrumentCollector()).map(\.players) == [two])
    }

    @Test
    func markingSections_marksNamedSections() {
        let parts = ["Violins I", "Viola"].map { Part<ScoreTime, Pitch>(name: $0) }

        #expect(markingSections(parts, instruments: InstrumentCollector()).map(\.players) == [.section, .one])
    }

    @Test(arguments: ["",
                      "Violin I",
                      "Flute",
                      "Oboe 2",
                      "Clarinet in B♭ 1",
                      "Bass",
                      "Double Bass",
                      "Contrabass",
                      "Cantus",
                      "Cantus 2 and Tenor",
                      "Horn 1 in F 2",
                      "Piano (4 hands)",
                      "Voice 1",
                      "violoncello"])
    func namesSeveralPlayers_false(name: String) {
        #expect(!namesSeveralPlayers(name))
    }

    @Test(arguments: ["Violins I",
                      "Flutes",
                      "Vlns.",
                      "Clarinets in B♭",
                      "Oboe 1 & 2",
                      "Oboe 1 and 2",
                      "Horn 1.2",
                      "Horn I/II",
                      "Trumpets in C 1 2",
                      "Basses",
                      "Violini I",
                      "Hörner",
                      "Corni in F",
                      "Fl. 1-2 (V2k)",
                      "Choir",
                      "Ensemble"])
    func namesSeveralPlayers_true(name: String) {
        #expect(namesSeveralPlayers(name))
    }
}
