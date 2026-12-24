// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct GuidoImporterRepeatPlanTests {
}

// MARK: -

extension GuidoImporterRepeatPlanTests {
    // A jump ends the bar it's made in, so that a pickup it goes back to has a bar of its own.
    @Test
    func read_jump_startsABar() throws {
        let work = try readGuido("[ \\meter<\"2/4\"> g/4 | c d | e \\daCapo | f g ]")

        #expect(try playedLetters(work) == ["gcdegcdefg"])
        #expect(meterSummary(work.meterTable) == ["pickup 1/4", "0 2/4", "1 2/4", "5/4 2/4", "2 2/4"])
    }

    // A jump in one voice is made by them all.
    @Test
    func read_jumpInOneVoice_isPlayedInAll() throws {
        let work = try readGuido("{ [ \\staff<1> c/4 d \\fine e \\daCapo ], [ \\staff<2> g/2 a/4 ] }")

        #expect(try playedLetters(work) == ["cdecd", "gag"])
    }

    // Each score with the pitches it's played as.
    @Test(arguments: [("[ c d \\daCapo e ]", "cdcde"),
                      ("[ c \\fine d \\daCapo e ]", "cdc"),
                      ("[ c d \\daCapoAlFine e ]", "cdcde"),
                      ("[ c \\segno d e \\dalSegno f ]", "cdedef"),
                      ("[ c \\segno d \\fine e \\dalSegnoAlFine ]", "cded"),
                      ("[ c \\segno d \\segno e \\dalSegno ]", "cdee"),
                      ("[ c d \\daCoda e \\daCapo f \\coda g ]", "cdecdg"),
                      ("[ \\segno c \\daCoda d \\coda e \\dalSegno f ]", "cdecef"),
                      ("[ c \\daCoda d \\coda e ]", "cde"),
                      ("[ c \\daCoda d \\daCapo ]", "cdcd"),
                      ("[ c d \\dalSegno e ]", "cde"),
                      ("[ c d \\dalSegno \\repeatEnd e ]", "cdcde"),
                      ("[ c \\dalSegno d \\segno e ]", "cde"),
                      ("[ \\daCapo c d \\daCapo e ]", "cdcde"),
                      ("[ \\fine c d \\daCapo ]", "cdcd"),
                      ("[ c \\daCapo d \\daCapo ]", "ccdcd"),
                      ("[ c d \\daCapo \\repeatBegin e \\repeatEnd f ]", "cdcdeef"),
                      ("[ \\repeatBegin c \\repeatEnd d \\daCoda e \\daCapo \\coda \\repeatBegin f \\repeatEnd ]", "ccdecdff"),
                      ("[ c \\volta<\"1\">( d ) \\repeatEnd \\volta<\"2\">( e ) f \\daCapo ]", "cdcefcef"),
                      ("[ c \\volta<\"1\">( d ) \\repeatEnd e \\daCapo ]", "cdcece"),
                      ("[ c \\volta<\"1\">( d ) \\repeatEnd \\volta<\"2\">( e \\daCapo f ) g ]", "cdcecefg"),
                      ("$j = \"\\daCapo\"; [ c d $j e ]", "cdcde"),
                      ("[ \\beam( c \\segno d ) e \\dalSegno ]", "cdede")])
    func read_playsJumps(gmn: String,
                         expected: String) throws {
        #expect(try playedLetters(readGuido(gmn)) == [expected])
    }

    // Each score with the pitches it's played as.
    @Test(arguments: [("[ c \\repeatBegin d e \\repeatEnd f ]", "cdedef"),
                      ("[ c d \\repeatEnd e \\repeatEnd f ]", "cdcdeef"),
                      ("[ c \\repeatBegin d \\volta<\"1.\">( e ) \\repeatEnd \\volta<\"2.\">( f ) g ]", "cdedfg"),
                      ("[ c \\volta<\"1\">( d ) \\volta<\"2\">( e ) \\repeatEnd f ]", "cdcef"),
                      ("[ c \\volta<\"1, 2\">( d ) \\repeatEnd \\volta<\"3\">( e ) f ]", "cdcdcef"),
                      ("[ c \\volta<\"1\">( d ) \\repeatEnd \\volta<\"2\">( e ) \\repeatEnd \\volta<\"3\">( f ) g ]", "cdcecfg"),
                      ("[ c \\volta<\"1\">( d ) \\repeatEnd \\volta<\"2\">( e ) f g \\repeatEnd a ]", "cdcefgfga"),
                      ("[ c \\voltaBegin<\"1\"> d \\voltaEnd \\repeatEnd \\voltaBegin<\"2\"> e \\voltaEnd f ]", "cdcef"),
                      ("[ c \\volta<\"ok\">( d ) e ]", "cde"),
                      ("[ \\beam( c \\repeatBegin d ) e \\repeatEnd f ]", "cdedef"),
                      ("$r = \"\\repeatBegin d e \\repeatEnd\"; [ c $r f ]", "cdedef"),
                      ("[ c \\repeatEnd( d e ) f ]", "cdecdef"),
                      ("[ c d \\fine e \\daCapoAlFine \\repeatEnd ]", "cdecd"),
                      ("[ c \\repeatBegin d e \\repeatEnd \\daCapo ]", "cdedecde"),
                      ("[ c d e ]", "cde")])
    func read_playsRepeats(gmn: String,
                           expected: String) throws {
        #expect(try playedLetters(readGuido(gmn)) == [expected])
    }

    // The first note of a repeat takes its length and octave from what's written before it, not
    // from what was played before it.
    @Test
    func read_repeatedNotes_keepTheirWrittenLengthAndOctave() throws {
        let part = try #require(standardScoreParts(of: readGuido("[ c1/8 \\repeatBegin d e2/2 \\repeatEnd ]"))?.first)
        let notes = part.mergedNoteTable.sorted { $0.attack < $1.attack }

        #expect(notes.map(\.startPitch) == [.c4, .d4, .e5, .d4, .e5])
        #expect(notes.map(\.attack) == [scoreTime(0, 1), scoreTime(1, 8), scoreTime(2, 8), scoreTime(6, 8), scoreTime(7, 8)])
    }

    @Test
    func read_tooManyPasses_throws() {
        #expect(throws: (any Error).self) {
            try readGuido("[ c \\volta<\"5000\">( d ) \\repeatEnd ]")
        }
    }

    @Test
    func read_voicesWithoutTheMarks_stayInStep() throws {
        let work = try readGuido("""
            { [ \\meter<"2/4"> c1/4 d | \\repeatBegin e f \\repeatEnd g a ], \
              [ \\meter<"2/4"> c1/2 | d | e ], \
              [ \\meter<"2/4"> c1/2 d1/4 ] }
            """)

        #expect(try playedLetters(work) == ["cdefefga", "cdde", "cdd"])
        #expect(try #require(standardScoreParts(of: work)).map { $0.mergedNoteTable.map(\.attack).max() }
            == [scoreTime(7, 4), scoreTime(6, 4), scoreTime(4, 4)])
    }

    @Test
    func read_withoutPlaysRepeats_ignoresJumps() throws {
        let format = try #require(ImportFileFormat.importFileFormat(for: "gmn"))
        let result = try format.read(from: FileWrapper(regularFileWithContents: Data("[ c \\fine d \\daCapo e ]".utf8)),
                                     options: ImportOptions(playsRepeats: false))

        #expect(try playedLetters(#require(result.works.first)) == ["cde"])
    }

    @Test
    func read_withoutPlaysRepeats_readsEverythingOnce() throws {
        let gmn = "[ c \\repeatBegin d \\volta<\"1\">( e ) \\repeatEnd \\volta<\"2\">( f ) g ]"
        let format = try #require(ImportFileFormat.importFileFormat(for: "gmn"))
        let result = try format.read(from: FileWrapper(regularFileWithContents: Data(gmn.utf8)),
                                     options: ImportOptions(playsRepeats: false))

        #expect(try playedLetters(#require(result.works.first)) == ["cdefg"])
    }
}
