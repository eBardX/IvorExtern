// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTuning
import Testing

struct ExportBeamerTests {
}

// MARK: -

extension ExportBeamerTests {
    // In pairs, plain eighths are joined only within each quarter; beats that aren't whole
    // quarters, and shorter notes, are joined as without it.
    @Test(arguments: [("4/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b e b e b e b e"),
                      ("3/4", "1/8 1/8 1/8 1/8 1/8 1/8", "b e b e b e"),
                      ("2/2", "1/8 1/8 1/8 1/8 1/16 1/16 1/8 1/8 1/8", "b e b e bb ce e b e"),
                      ("4/4", "1/16 1/16 1/8 1/8 1/8 1/2", "bb ce e b e -"),
                      ("6/8", "1/8 1/8 1/8 1/8 1/8 1/8", "b c e b c e"),
                      ("7/8", "1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b e b e b c e"),
                      ("3+2+2/8", "1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b c e b e b e")])
    func beamed_eighthsInPairs_joinWithinEachQuarter(meter: String,
                                                     lengths: String,
                                                     expected: String) throws {
        #expect(try exportBeams(meter, lengths, eighthsInPairs: true) == expected)
    }

    // A quarter at a time, from the start of each run.
    @Test(arguments: [("1/8 1/8 1/8 1/8 1/8", "b e b e -"),
                      ("1/8 r1/8 1/8 1/8", "- - b e"),
                      ("1/8 1/4 1/8 1/8", "- - b e"),
                      ("1/16 1/16 1/8 1/16 1/16 1/16 1/16", "bb ce e bb cc cc ee"),
                      ("1/8 3/16 1/8 1/8", "b e b e"),
                      ("3/16 1/16 1/8", "b e< -"),
                      ("1/12 1/12 1/12 1/8 1/8", "b c e b e"),
                      ("1/4 1/2", "- -")])
    func beamed_freeMeter_countsQuartersFromEachRun(lengths: String,
                                                    expected: String) throws {
        #expect(try exportBeams("free", lengths) == expected)
    }

    // Each beam of each note: `b`egin, `c`ontinue, `e`nd, or a hook `>` or
    // `<`; `-` for a note or rest with none.
    @Test(arguments: [("4/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b c c e b c c e"),
                      ("4/4", "1/16 1/16 1/8 1/8 1/8 1/2", "bb ce e b e -"),
                      ("4/4", "1/8 1/4 1/8 1/8 1/8 1/4", "- - - b e -"),
                      ("4/4", "1/8 r1/8 1/8 1/8 1/2", "- - b e -"),
                      ("2/4", "1/8 1/8 1/8 1/8", "b c c e"),
                      ("3/4", "1/8 1/8 1/8 1/8 1/8 1/8", "b c c c c e"),
                      ("5/4", "1/8 1/8 1/8 1/8 3/4", "b e b e -"),
                      ("2/2", "1/8 1/8 1/8 1/8 1/16 1/16 1/8 1/8 1/8", "b c c e bb ce e b e"),
                      ("6/8", "1/8 1/8 1/8 1/8 1/8 1/8", "b c e b c e"),
                      ("3/8", "1/8 1/8 1/8", "b c e"),
                      ("4/8", "1/8 1/8 1/8 1/8", "b e b e"),
                      ("5/8", "1/8 1/8 1/8 1/8 1/8", "b e b c e"),
                      ("7/8", "1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b e b e b c e"),
                      ("3+2+2/8", "1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b c e b e b e"),
                      ("2+2/8", "1/8 1/8 1/8 1/8", "b e b e"),
                      ("free", "1/8 1/8", "b e")])
    func beamed_groupsFollowTheMeter(meter: String,
                                     lengths: String,
                                     expected: String) throws {
        #expect(try exportBeams(meter, lengths) == expected)
    }

    @Test(arguments: [("1/4", "3/16 1/16", "b e<"),
                      ("1/4", "1/16 3/16", "b> e"),
                      ("1/4", "1/16 1/8 1/16", "b> c e<"),
                      ("3/8", "3/16 1/16 1/8", "b c< e"),
                      ("3/8", "1/8 1/16 3/16", "b c> e")])
    func beamed_loneShortNote_hasAHookTowardItsPair(meter: String,
                                                    lengths: String,
                                                    expected: String) throws {
        #expect(try exportBeams(meter, lengths) == expected)
    }

    @Test
    func beamed_pickup_isPlacedAtTheEndOfItsBar() throws {
        #expect(try exportBeams("4/4", "1/8 1/8 1/8", isPickup: true) == "b c e")
        #expect(try exportBeams("4/4", "1/8 1/8 1/8 1/8 1/8", isPickup: true) == "- b c c e")
    }

    // Only across a rest inside a beat, and no longer than the notes beside it.
    @Test(arguments: [("1/4", "1/8 r1/16 1/16", "b - e<"),
                      ("1/4", "1/16 r1/16 1/16 1/16", "bb - cc ee"),
                      ("1/4", "1/16 r1/8 1/16", "- - -"),
                      ("1/4", "r1/16 1/16 1/16 r1/16", "- bb ee -"),
                      ("6/8", "1/8 r1/8 1/8 3/8", "b - e -"),
                      ("4/4", "1/8 1/8 r1/8 1/8 1/2", "b e - - -")])
    func beamed_rest_isJoinedAcrossInsideABeat(meter: String,
                                               lengths: String,
                                               expected: String) throws {
        #expect(try exportBeams(meter, lengths) == expected)
    }

    // Only the first beam crosses the middle of the beat.
    @Test(arguments: [("1/4", "1/32 1/32 1/32 1/32 1/32 1/32 1/32 1/32", "bbb ccc ccc cee cbb ccc ccc eee"),
                      ("1/4", "1/16 1/16 1/32 1/32 1/32 1/32", "bb cc ccb ccc ccc eee"),
                      ("1/4", "3/32 1/32 1/32 3/32", "bb ce< cb> ee"),
                      ("3/16", "1/32 1/32 1/32 1/32 1/32 1/32", "bbb ccc ccc ccc ccc eee")])
    func beamed_thirtySeconds_areSplitAtTheEighth(meter: String,
                                                  lengths: String,
                                                  expected: String) throws {
        #expect(try exportBeams(meter, lengths) == expected)
    }

    @Test(arguments: [("2/4", "1/12 1/12 1/12 1/8 1/8", "b c e b e"),
                      ("2/4", "1/10 1/10 1/10 1/10 1/10", "b c c c e")])
    func beamed_tuplet_isJoinedAsAWhole(meter: String,
                                        lengths: String,
                                        expected: String) throws {
        #expect(try exportBeams(meter, lengths) == expected)
    }

    @Test
    func beamed_twoNoteTremolo_isNotJoined() throws {
        #expect(try exportBeams("2/4", "1/8 1/8 1/4", ornament: measuredTremolo("E4")) == "- - -")
    }

    @Test
    func beams_aNoteWithNoFlag_joinsNothing() {
        #expect(ExportBeamer.beams(joining: [1, 0, 1].map { .init(flagCount: $0) }) == [[], [], []])
        #expect(ExportBeamer.beams(joining: [.init(flagCount: 1)]) == [[]])
    }
}
