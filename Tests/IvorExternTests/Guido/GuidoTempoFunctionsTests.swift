// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct GuidoTempoFunctionsTests {
}

// MARK: -

extension GuidoTempoFunctionsTests {
    @Test
    func convertToGuidoTempoTags_equalAsWritten_isNoRamp() throws {
        let tags = try convertToGuidoTempoTags(quarterTempoMap([(0, "1/4=90"), (2, "1/4=90.25")]))

        #expect(tags.count == 2)
    }

    @Test(arguments: [("Moderato [1/4] = 90", "1/4=90", "Moderato"),
                      ("[ 3/8 ]=100", "3/8=100", ""),
                      ("[1/8] = [1/4]", "1/8=1/4", "")])
    func convertToMetronome_text(text: String,
                                 metronome: String,
                                 rest: String) throws {
        let mark = try #require(convertToMetronome(text: text))

        #expect(mark.metronome.stringValue == metronome)
        #expect(mark.text == rest)
    }

    @Test(arguments: ["a tempo", "1/4 = 90", "[1/0] = 90", "[1/4] = fast", ""])
    func convertToMetronome_text_none(text: String) {
        #expect(convertToMetronome(text: text) == nil)
    }

    // Ramps, a ramp then a step, a ramp to the end of the music, and steps.
    @Test(arguments: [[(0, "1/4=120"), (2, "1/4=60")],
                      [(0, "1/4=60"), (1, "1/4=60"), (3, "1/4=90"), (3, "1/4=120")],
                      [(0, "1/4=120"), (2, "1/4=120"), (4, "1/4=60")],
                      [(0, "1/4=120"), (1, "1/4=80"), (2, "1/4=100"), (3, "1/4=50")],
                      [(0, "1/4=120"), (2, "1/4=120"), (2, "1/4=60")]] as [[(Int, String)]])
    func roundTrip_tempoMap(entries: [(Int, String)]) throws {
        let tempoMap = try quarterTempoMap(entries)
        let work = Work(name: "Tempo",
                        content: .standardScore([Part(name: "Flute", noteTable: quarterNotes([.c4, .d4, .e4, .f4]))],
                                                tempoMap,
                                                MeterTable(),
                                                KeyTable()),
                        info: Work.Info())
        let gmn = try writeGuido(work)
        let back = try readGuido(gmn)

        #expect(try tempoSummary(back).map { $0.split(separator: " ").prefix(2).joined(separator: " ") } == tempoSummary(work))
        #expect(gmn.contains("Begin") == (entries.count != 3 || entries[1].0 != entries[2].0))
    }
}
