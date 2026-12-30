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

    // The 5/8 note is written as two tied together.
    @Test
    func beamed_groupWithATiedNote_isIgnored() throws {
        #expect(try hintedBeams("4/4", "1/8 5/8 1/8 1/8", hints: "- b e -") == hintedBeams("4/4", "1/8 5/8 1/8 1/8", hints: "- - - -"))
    }

    @Test
    func beamed_hintedGroup_crossesRests() throws {
        #expect(try hintedBeams("4/4", "1/8 r1/8 r1/8 1/8 1/2", hints: "b - - e -") == "b - - e -")
    }

    // The notes a hinted group leaves out of a usual one are joined without it.
    @Test(arguments: [("4/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b e b e - - - -", "b e b e b c c e"),
                      ("4/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", "- - - b c e - -", "b c e b c e b e"),
                      ("2/4", "1/8 1/8 1/8 1/8", "- s - -", "- - b e"),
                      ("2/4", "1/8 1/8 1/8 1/8", "s s s s", "- - - -"),
                      ("6/8", "1/8 1/8 1/8 1/8 1/8 1/8", "b e b e b e", "b e b e b e"),
                      ("2/4", "1/16 1/16 1/8 1/8 1/8", "bb ce c e -", "bb ce c e -"),
                      ("free", "1/8 1/8 1/8 1/8 1/8", "b c e - -", "b c e b e")])
    func beamed_hintedGroup_isJoinedAsAsked(meter: String,
                                            lengths: String,
                                            hints: String,
                                            expected: String) throws {
        #expect(try hintedBeams(meter, lengths, hints: hints) == expected)
    }

    @Test
    func beamed_hintedGroup_winsOverPairs() throws {
        #expect(try hintedBeams("4/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", hints: "b c e s - - - -", eighthsInPairs: true)
            == "b c e - b e b e")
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

    @Test(arguments: [("7/8", "3/8 1/4 1/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b c e b e b e"),
                      ("4/4", "3/8 3/8 1/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b c e b c e b e"),
                      ("5/8", "3/8 1/4", "1/8 1/8 1/8 1/8 1/8", "b c e b e"),
                      ("3/4", "3/4", "1/8 1/8 1/8 1/8 1/8 1/8", "b c c c c e"),
                      ("6/8", "1/8 1/8 1/8 1/8 1/8 1/8", "1/8 1/8 1/8 1/8 1/8 1/8", "b c e b c e")])
    func beamed_pulseSetByHand(meter: String,
                               pulse: String,
                               lengths: String,
                               expected: String) throws {
        #expect(try exportBeams(meter, lengths, pulse: pulse) == expected)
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

    // Each term by its own rules: the 3/4 as one, the 3/8 as another, and 5/8 as 2+3.
    @Test(arguments: [("3/4+3/8", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b c c c c e b c e"),
                      ("5/8+1/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b e b c e b e"),
                      ("3+2/8+2/4", "1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8 1/8", "b c e b e b c c e")])
    func beamed_severalTerms(meter: String,
                             lengths: String,
                             expected: String) throws {
        #expect(try exportBeams(meter, lengths) == expected)
    }

    // A group that's lost a note, been reversed, or has notes of other lengths; a lone note's flag
    // where it has none; and an inner beam that doesn't close.
    @Test(arguments: [("2/4", "1/8 1/8 1/8 1/8", "b c - -", "b c c e"),
                      ("2/4", "1/8 1/8 1/8 1/8", "e b - -", "b c c e"),
                      ("2/4", "1/8 1/8 1/8 1/8", "- c e -", "b c c e"),
                      ("2/4", "1/8 1/8 1/8 1/8", "b - e -", "b c c e"),
                      ("2/4", "1/16 1/16 1/16 1/16 1/4", "b e b e -", "bb cc cc ee -"),
                      ("2/4", "1/4 1/4", "b e", "- -"),
                      ("2/4", "1/4 1/4", "s s", "- -"),
                      ("1/4", "1/16 1/16 1/8", "bb cc e", "bb ce e"),
                      ("1/4", "1/16 1/16 1/8", "b< c> e", "b< c> e"),
                      ("1/4", "1/8 1/8", "> <", "b e")])
    func beamed_staleGroup_isIgnored(meter: String,
                                     lengths: String,
                                     hints: String,
                                     expected: String) throws {
        #expect(try hintedBeams(meter, lengths, hints: hints) == expected)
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
    func beamed_usualGroup_isNotHinted() throws {
        let pieces = try exportBarPieces("1/4", "1/8 1/8")

        #expect(pieces.allSatisfy { !$0.isBeamHinted && !$0.beams.isEmpty })
    }

    @Test
    func beams_aNoteWithNoFlag_joinsNothing() {
        #expect(ExportBeamer.beams(joining: [1, 0, 1].map { .init(flagCount: $0) }) == [[], [], []])
        #expect(ExportBeamer.beams(joining: [.init(flagCount: 1)]) == [[]])
    }

    // Joined whatever the beat, with inner beams still divided by it.
    @Test
    func beams_joiningPieces_crossesTheBeat() throws {
        let pieces = try exportBarPieces("2/4", "1/8 1/16 1/16 1/8 1/8")

        #expect(ExportBeamer.beams(joining: [1, 2, 3], of: pieces, in: exportBar("2/4")) == [beams("bb"), beams("ce"), beams("e")])
    }

    @Test
    func beams_joiningPieces_noneGivesNone() throws {
        let pieces = try exportBarPieces("1/4", "1/8 1/8")

        #expect(ExportBeamer.beams(joining: [], of: pieces, in: exportBar("1/4")).isEmpty)
    }

    // Only rests can come between a group's notes, and each needs as many flags as beams.
    @Test(arguments: [("1/8 1/8 1/8 1/8", [0, 1], "b e", true),
                      ("1/8 r1/8 1/8 1/8", [0, 2], "b e", true),
                      ("1/8 1/8 1/8 1/8", [0, 2], "b e", false),
                      ("1/8 1/8 1/4", [0, 1], "bb ee", false),
                      ("1/8 1/8 1/4", [0, 1], "b", false),
                      ("1/8 1/8 1/4", [0], "s", true),
                      ("1/8 1/8 1/4", [2], "s", false),
                      ("1/8 1/8 1/4", [], "", false)])
    func canBeam(lengths: String,
                 indices: [Int],
                 letters: String,
                 expected: Bool) throws {
        let pieces = try exportBarPieces("2/4", lengths)
        let groupBeams = letters.split(separator: " ").map { beams(String($0)) }

        #expect(ExportBeamer.canBeam(indices, of: pieces, as: groupBeams) == expected)
    }

    @Test
    func flaggedRuns_splitAtNotesWithNoFlag() throws {
        let pieces = try exportBarPieces("4/4", "1/8 1/8 1/4 1/8 1/8 1/4")

        #expect(ExportBeamer.flaggedRuns(Array(pieces.indices), of: pieces) == [[0, 1], [3, 4]])
        #expect(ExportBeamer.flaggedRuns([2], of: pieces).isEmpty)
    }
}
