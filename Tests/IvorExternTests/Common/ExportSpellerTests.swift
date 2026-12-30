// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct ExportSpellerTests {
}

// MARK: -

extension ExportSpellerTests {
    // Each bar has its own pieces, cut at the bar line, with no beams yet.
    @Test
    func barPieces_areUnbeamedAndByBar() throws {
        let slices = try exportBarSlices("1/8 1/8 1/8 1/8 1/4")
        let bars = [exportBar("1/4"), exportBar("2/4", start: scoreTime(1, 4))]
        let result = ExportSpeller.barPieces(of: slices, in: bars)

        #expect(result.map(\.bar.start) == [scoreTime(0), scoreTime(1, 4)])
        #expect(result.map(\.pieces.count) == [2, 3])
        #expect(result.flatMap(\.pieces).allSatisfy { $0.beams.isEmpty })
    }

    @Test
    func oddPart() {
        #expect(ExportSpeller.oddPart(frac(5, 16)) == 1)
        #expect(ExportSpeller.oddPart(frac(1, 12)) == 3)
        #expect(ExportSpeller.oddPart(frac(2, 15)) == 15)
        #expect(ExportSpeller.oddPart(0.25) == nil)
    }

    // Whatever the rhythm, the pieces fill the bar without gaps, each is as
    // long as its note value, and each tuplet is whole.
    @Test(arguments: ["4/4", "3/4", "6/8", "2+2+3/8", "5/8", "2/2", "4/3", "free"])
    func pieces_anyRhythm_fillTheBar(plainMeter: String) throws {
        let lengths = ["1/4", "r1/8", "1/12", "1/6", "r1/12", "3/8", "1/24", "1/20", "r1/4", "5/16", "1/7", "1/16"]
        let barLength = meter(plainMeter).barLength ?? dur(5, 4)
        var state: UInt64 = 12_345

        for _ in 0..<300 {
            var items: [String] = []
            var total = ScoreDuration.zero

            while total < barLength {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407

                let item = lengths[Int((state >> 33) % UInt64(lengths.count))]
                let length = ScoreDuration(plain: String(item.drop { $0 == "r" })).require()
                let remainder = barLength.numberValue - total.numberValue

                items.append(length.numberValue <= remainder ? item : "\(remainder.numerator)/\(remainder.denominator)")
                total += length
            }

            let pieces = try exportBarPieces(plainMeter, items.joined(separator: " "))
            var end = ScoreTime.zero
            var nextIndex = 0

            for piece in pieces {
                #expect(piece.slice.start == end, "\(items)")

                end = piece.slice.end

                if let noteValue = piece.noteValue {
                    #expect(noteValue.duration == end.numberValue - piece.slice.start.numberValue, "\(items)")
                }

                #expect(piece.tuplet?.index ?? 0 == nextIndex, "\(items)")

                nextIndex = piece.tuplet.map { $0.isLast ? 0 : $0.index + 1 } ?? 0
            }

            #expect(end.numberValue == barLength.numberValue, "\(items)")
            #expect(nextIndex == 0, "\(items)")
        }
    }

    @Test(arguments: [("4/4", "r1", "rbar"),
                      ("3/4", "r3/4", "rbar"),
                      ("free", "r5/4", "rbar"),
                      ("4/4", "r1/2 r1/2", "r2 r2")])
    func pieces_barRest(meter: String,
                        lengths: String,
                        expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }

    @Test(arguments: [("6/8", "3/4", "2."),
                      ("6/8", "1/2 1/4", "4.~ 8 4"),
                      ("6/8", "1/4 1/2", "4 8~ 4."),
                      ("6/8", "1/4 1/4 1/4", "4 8~ 8 4"),
                      ("9/8", "9/8", "2.~ 4."),
                      ("2+2+3/8", "7/8", "2~ 4."),
                      ("2+2+3/8", "1/4 5/8", "4 4~ 4."),
                      ("3+2/8", "1/2 1/8", "4.~ 8 8")])
    func pieces_groupedMeter(meter: String,
                             lengths: String,
                             expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }

    @Test
    func pieces_pickup_countsBeatsFromItsEnd() throws {
        #expect(try exportSpelling("4/4", "3/8", isPickup: true) == "8~ 4")
        #expect(try exportSpelling("4/4", "3/8") == "4.")
        #expect(try exportSpelling("6/8", "1/8 1/4", isPickup: true) == "8 4")
        #expect(try exportSpelling("4/4", "1/12", isPickup: true) == "3:8")
    }

    // 7/8 shows its beats once they're set, and 6/8 in six is still written in two.
    @Test(arguments: [("7/8", "3/8 1/4 1/4", "1/4 1/4 3/8", "4 8~ 8 8~ 4"),
                      ("7/8", "1/4 1/4 3/8", "1/4 1/4 3/8", "4 4 4."),
                      ("4/4", "3/8 3/8 1/4", "1/4 1/4 1/2", "4 8~ 8 4~ 4"),
                      ("6/8", "1/8 1/8 1/8 1/8 1/8 1/8", "1/4 1/4 1/4", "4 8~ 8 4"),
                      ("3/4+3/8", nil, "3/4 3/8", "2. 4.")])
    func pieces_pulse(meter: String,
                      pulse: String?,
                      lengths: String,
                      expected: String) throws {
        #expect(try exportSpelling(meter, lengths, pulse: pulse) == expected)
    }

    @Test(arguments: [("4/4", "1/4 r3/4", "4 r4 r2"),
                      ("4/4", "r3/8 5/8", "r4 r8 8~ 2"),
                      ("4/4", "1/8 r1/4 5/8", "8 r8 r8 8~ 2"),
                      ("6/8", "1/8 r5/8", "8 r4 r4.")])
    func pieces_rests(meter: String,
                      lengths: String,
                      expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }

    @Test
    func pieces_severalBars_followEachBarsMeter() {
        let slices = ExportSlice.slices(of: [], at: [scoreTime(0), scoreTime(3, 4), scoreTime(9, 8), scoreTime(3, 2)])
        let bars = [ExportBar(customPulse: nil,
                              extras: nil,
                              isMeterWritten: true,
                              isPickup: false,
                              length: dur(3, 4),
                              meter: meter("3/4"),
                              start: scoreTime(0)),
                    ExportBar(customPulse: nil,
                              extras: nil,
                              isMeterWritten: true,
                              isPickup: false,
                              length: dur(3, 4),
                              meter: meter("6/8"),
                              start: scoreTime(3, 4))]
        let pieces = ExportSpeller.pieces(of: slices, in: bars)

        #expect(pieces.map(\.isBarRest) == [true, false, false])
        #expect(pieces.map(\.slice.start) == [scoreTime(0), scoreTime(3, 4), scoreTime(9, 8)])
    }

    @Test(arguments: [("4/4", "1", "1"),
                      ("4/4", "1/4 1/2 1/4", "4 2 4"),
                      ("4/4", "5/8 3/8", "2~ 8 8~ 4"),
                      ("4/4", "3/8 5/8", "4. 8~ 2"),
                      ("4/4", "1/4 3/8 3/8", "4 4~ 8 8~ 4"),
                      ("4/4", "1/8 7/8", "8 8~ 2."),
                      ("4/4", "7/16 9/16", "4.. 16~ 2"),
                      ("3/4", "3/4", "2."),
                      ("3/4", "3/8 3/8", "4. 8~ 4"),
                      ("3/4", "5/8 1/8", "2~ 8 8"),
                      ("5/8", "5/8", "2~ 8"),
                      ("2/2", "1/4 1/2 1/4", "4 2 4")])
    func pieces_simpleMeter(meter: String,
                            lengths: String,
                            expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }

    @Test(arguments: [("4/4", "1/8 1/4 1/8 1/2", "8 4 8 2"),            // within the first half
                      ("4/4", "1/4 1/8 1/4 3/8", "4 8 8~ 8 8~ 4"),        // across the middle
                      ("3/4", "1/8 1/4 1/4 1/8", "8 4 4 8"),
                      ("4/4", "1/8 3/8 1/2", "8 8~ 4 2")])              // too long
    func pieces_syncopation(meter: String,
                            lengths: String,
                            expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }

    @Test
    func pieces_tremolos_stayWhole() throws {
        let strokes = try #require(TremoloStrokes(uintValue: 3))
        let single = try #require(NoteTable<ScoreTime, Pitch>.Ornament(sign: .tremolo(.measured(strokes)), partner: .repeat))
        let double = try #require(NoteTable<ScoreTime, Pitch>.Ornament(sign: .tremolo(.measured(strokes)), partner: .pitches([.e4])))

        #expect(try exportSpelling("6/8", "1/2 1/4") == "4.~ 8 4")
        #expect(try exportSpelling("6/8", "1/2 1/4", ornament: single) == "2 4")
        #expect(try exportSpelling("5/8", "5/8", ornament: single) == "2~ 8")
        #expect(try exportSpelling("5/8", "5/8", ornament: double) == "?")
    }

    @Test(arguments: [("4/4", "1/12 1/12 1/12 3/4", "3[8 8 8] 2."),
                      ("4/4", "1/6 1/12 3/4", "3[4 8] 2."),
                      ("4/4", "1/6 1/6 1/6 1/2", "3[4 4 4] 2"),
                      ("4/4", "1/4 1/6 1/6 1/6 1/4", "4 3[4 4 4] 4"),       // beats 2 and 3
                      ("4/4", "1/3 1/3 1/3", "3[2 2 2]"),
                      ("4/4", "1/3 1/6 1/2", "3[2 4] 2"),
                      ("2/4", "1/8 1/24 1/24 1/24 1/4", "8 3[16 16 16] 4"), // half a beat
                      ("2/4", "1/12 1/24 1/24 1/12 1/4", "3[8 16 16 8] 4"),
                      ("1/4", "1/24 1/24 1/24 1/24 1/24 1/24", "6[16 16 16 16 16 16]"),
                      ("1/4", "r1/24 1/24 1/24 1/24 1/24 1/24", "6[r16 16 16 16 16 16]"),
                      ("1/4", "1/12 1/24 1/24 1/24 1/24", "3[8 16 16 16 16]"),
                      ("1/8", "1/48 1/48 1/48 1/48 1/48 1/48", "6[32 32 32 32 32 32]"),
                      ("2/2", "1/12 1/12 1/12 1/12 1/12 1/12 1/2", "3[8 8 8] 3[8 8 8] 2"),
                      ("2/4", "1/20 1/20 1/20 1/20 1/20 1/4", "5[16 16 16 16 16] 4"),
                      ("4/4", "1/7 1/7 1/7 1/7 1/7 1/7 1/7", "7[4 4 4 4 4 4 4]"),
                      ("6/8", "1/24 1/24 1/24 1/4 3/8", "3[16 16 16] 4 4."),
                      ("1/4", "1/24 1/24 1/24 1/40 1/40 1/40 1/40 1/40", "3[16 16 16] 5[32 32 32 32 32]")])
    func pieces_tuplets(meter: String,
                        lengths: String,
                        expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }

    @Test(arguments: [("4/4", "1/12 1/12 5/6", "3[8 8 8~] 2."),
                      ("4/4", "5/6 1/12 1/12", "2.~ 3[8 8 8]"),
                      ("4/4", "1/12 r11/12", "3[8 r4] r4 r2"),
                      ("2/4", "1/12 1/12 1/6 1/12 1/12", "3[8 8 8~] 3[8 8 8]"),
                      ("2/4", "1/6 r1/6 1/6", "3[4 r4 4]")])
    func pieces_tupletsCutNotesAtTheirEdges(meter: String,
                                            lengths: String,
                                            expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }

    @Test(arguments: [("free", "1/12 1/12 1/12", "3:8 3:8 3:8"),
                      ("free", "5/4", "1~ 4"),
                      ("4/3", "1/3 1/3 1/3 1/3", "3:2 3:2 3:2 3:2"),
                      ("4/4", "1/17 16/17", "? ?"),
                      ("4/4", "1/512 511/512", "? ?"),
                      ("4/4", "1/12 11/12", "3[8 4~] 2.")])
    func pieces_withoutGroupsOrValues(meter: String,
                                      lengths: String,
                                      expected: String) throws {
        #expect(try exportSpelling(meter, lengths) == expected)
    }
}
