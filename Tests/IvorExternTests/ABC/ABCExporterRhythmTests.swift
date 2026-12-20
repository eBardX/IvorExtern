// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct ABCExporterRhythmTests {
}

// MARK: -

extension ABCExporterRhythmTests {
    // A dynamic mark in the middle of a tied note leaves the tie and its slur alone.
    @Test
    func read_markInsideATiedNote_keepsItsSlurEnd() throws {
        let part = try #require(standardBeatParts(of: readABC("""
            X:1
            T:Tune
            L:1/4
            K:C
            (CD-!p!D/) z3/2|
            """))?.first)
        let names = part.mergedNoteTable.map { $0.extras?.elements.map(\.name) ?? [] }

        #expect(part.mergedNoteTable.map(\.duration) == [beats(frac(1, 4)), beats(frac(3, 8))])
        #expect(names == [[Extra.slurStart.name], [Extra.slurEnd.name]])
    }

    @Test
    func roundTrip_twoNoteTremoloInATuplet() throws {
        let work = try readABC("""
            X:1
            T:Tune
            M:2/4
            L:1/8
            K:C
            (3:2:4C/2!trem2!E/2 G A c2|
            """)
        let text = try writeABC(work)
        let again = try readABC(text)
        let attacks = [work, again].map { standardBeatParts(of: $0)?.first?.mergedNoteTable.map(\.attack) }

        #expect(text.contains("(3:2:4"))
        #expect(text.contains("!trem2!"))
        #expect(try firstPartOrnamentations(again) == firstPartOrnamentations(work))
        #expect(attacks[0] == attacks[1])
    }

    @Test
    func write_roundedLength_isReported() throws {
        var part = Part<BeatTime, Pitch>(name: "P")

        part.strandNoteTable.insert(attack: 0, duration: beats(frac(1, 17)), pitch: .c4)
        part.strandNoteTable.insert(attack: beatTime(frac(1, 4)), duration: beats(frac(1, 4)), pitch: .d4)

        let work = standardBeatWork(parts: [part])
        let again = try #require(standardBeatParts(of: readABC(writeABC(work)))?.first)

        #expect(again.mergedNoteTable.map(\.attack) == [.zero, beatTime(frac(1, 4))])
        #expect(again.mergedNoteTable.first?.duration == beats(frac(1, 16)))
        #expect(try abcExportWarnings(work) == [ExternWarning(kind: .roundedNoteLength, count: 1, workIndex: 0)])
    }

    @Test
    func writtenPieces_directiveInsideATuplet_marksEachPiece() throws {
        let pieces = try exportBarPieces("1/4", "1/12 1/12 1/12")

        #expect(abcRhythm(pieces, directiveTimes: [.zero]).text == "(3:2:3 C1/2 C1/2 C1/2")
        #expect(abcRhythm(pieces, directiveTimes: [beatTime(frac(1, 12))]).text == "(3:2:1 C1/2 (3:2:1 C1/2 (3:2:1 C1/2")
    }

    @Test(arguments: [("4/4", "5/8 r3/8", "C2- C1/2 z1/2 z1"),
                      ("6/8", "1/2 1/4", "C3/2- C1/2 C1"),
                      ("2/4", "1/12 1/12 1/12 1/4", "(3:2:3 C1/2 C1/2 C1/2 C1"),
                      ("2/4", "1/6 r1/12 1/4", "(3:2:2 C1 z1/2 C1"),
                      ("1/4", "1/20 1/20 r1/20 1/10", "(5:4:4 C1/4 C1/4 z1/4 C1/2"),
                      ("free", "1/12 1/12", "(3:2:1 C1/2 (3:2:1 C1/2"),
                      ("3/4", "r3/4", "z3")])
    func writtenPieces_exactLengths(meter: String,
                                    lengths: String,
                                    expected: String) throws {
        let (text, warnings) = try abcRhythm(exportBarPieces(meter, lengths))

        #expect(text == expected)
        #expect(warnings.isEmpty)
    }

    // A later piece makes up the difference, so the bar keeps its length, and one whose own length
    // ABC can write keeps it until then. A length almost a note value becomes that value.
    @Test(arguments: [("4/4", "1/17 16/17", "C1/4 C15/4", 1),
                      ("free", "1/17 1/4 1/12 r31/51", "C1/4 C1 (3:2:1 C1/2 (3:2:1 z29/8", 1),
                      ("1/4",
                       "1/44 1/44 1/44 1/44 1/44 1/44 1/44 1/44 1/44 1/44 1/44",
                       "C3/32 C3/32 C3/32 C3/32 C3/32 C1/16 C3/32 C3/32 C3/32 C3/32 C3/32",
                       10),
                      ("1/4", "341/4096 341/4096 171/2048", "(3:2:1 C1/2 (3:2:1 C1/2 (3:2:1 C1/2", 2),
                      ("1/4", "171/2048 r341/2048", "(3:2:1 C1/2 (3:2:1 z1", 1),
                      ("4/4", "1/5000 r4999/5000", "C1/512 z4", 2),
                      ("4/4", "1/10000 r1/20000 r19997/20000", "C1/512 z4", 3)])
    func writtenPieces_roundedLengths(meter: String,
                                      lengths: String,
                                      expected: String,
                                      count: Int) throws {
        let (text, warnings) = try abcRhythm(exportBarPieces(meter, lengths))

        #expect(text == expected)
        #expect(warnings == Array(repeating: .roundedNoteLength, count: count))
    }
}
