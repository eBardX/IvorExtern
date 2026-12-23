// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

// Reading ABC's grace groups, trills, mordents, rolls, tremolos and fermatas into
// ornamentation.
struct ABCImporterWalkerOrnamentsTests {
}

// MARK: -

extension ABCImporterWalkerOrnamentsTests {
    @Test
    func arpeggio_eachRollGetsItsOwnGroupAcrossVoices() throws {
        let work = try readABC("""
            X:1
            T:Rolls
            L:1/4
            K:C
            V:1
            !arpeggio![CEG] !arpeggio![CE]|
            V:2
            !arpeggio![C,E,]|
            """)
        let parts = try #require(standardScoreParts(of: work))
        let groups = parts.map { $0.mergedNoteTable.map { $0.ornamentation?.arpeggio?.group.uintValue } }

        #expect(groups[0] == [1, 1, 1, 2, 2])
        #expect(groups[1] == [3, 3])
    }

    @Test
    func fermata_afterABarLine_marksTheLastEventBeforeIt() throws {
        let context = try abcContext("""
            X:1
            L:1/4
            M:1/4
            K:C
            C|!fermata!|D|
            """)

        #expect(context.noteTable.allSatisfy { $0.ornamentation == nil })
        #expect(context.markTable.map(\.time) == [.zero])
    }

    @Test
    func fermata_onABarLineWithNothingBeforeIt_waitsForTheNextNote() throws {
        let context = try abcContext("""
            X:1
            L:1/4
            K:C
            !fermata!|C D|
            """)

        #expect(context.noteTable.map { $0.ornamentation?.fermata } == [Fermata(), nil])
        #expect(context.markTable.isEmpty)
    }

    @Test
    func fermata_onANoteAChordAndARest() throws {
        let context = try abcContext("""
            X:1
            L:1/4
            K:C
            !fermata!C H[EG] !invertedfermata!D !fermata!z|
            """)
        let notes = Array(context.noteTable)

        #expect(notes.map { $0.ornamentation?.fermata } == Array(repeating: Fermata(), count: 4))
        #expect(context.markTable.map(\.time) == [scoreTime(frac(3, 4))])
        #expect(context.markTable.first?.mark == .fermata(Fermata(), span: PositiveDuration(scoreDuration(frac(1, 4))).unsafelyUnwrapped))
    }

    @Test
    func grace_afterARest_gracesTheNextNote() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            C z {D}z E|
            """)

        #expect(notes.map { $0.ornamentation?.graceAfter } == [nil, nil])
        #expect(notes.map { $0.ornamentation?.graceBefore?.pitches } == [nil, [.d4]])
    }

    @Test
    func grace_atTheStartBeforeARestGracesTheNextNote() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            {D}z C|
            """)

        #expect(notes.first?.ornamentation?.graceBefore?.pitches == [.d4])
    }

    @Test
    func grace_beforeARestOrBarLineFollowsThePreviousNote() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            M:2/4
            K:C
            C {D}z E {F}|G2|
            """)

        #expect(notes.map { $0.ornamentation?.graceAfter?.pitches } == [[.d4], [.f4], nil])
        #expect(notes.allSatisfy { $0.ornamentation?.graceBefore == nil })
    }

    @Test
    func grace_betweenTiedNotesBreaksTheTie() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            C-{D}C|
            """)

        #expect(notes.map(\.attack) == [0, scoreTime(frac(1, 4))])
        #expect(notes.last?.ornamentation?.graceBefore?.pitches == [.d4])
    }

    @Test
    func grace_chord_multipliesItsLengthsAndTies() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            {[C2E2]}C {[CE]2}C {[CE]-}C {[CE-]}C|
            """)
        let figures = notes.compactMap(\.ornamentation?.graceBefore)

        #expect(figures.map { $0.events.map { $0.length?.duration } } == [[dur(1, 4)], [dur(1, 4)], [dur(1, 8)], [dur(1, 8)]])
        #expect(figures.map(\.isTiedToMainNote) == [false, false, true, true])
    }

    @Test
    func grace_chordInBracesAndOnAChord() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            {[DF]E}[CEG]|
            """)
        let figure = try #require(notes.first { $0.startPitch == .c4 }?.ornamentation?.graceBefore)

        #expect(figure.events.map(\.pitches) == [[.d4, .f4], [.e4]])
        #expect(notes.filter { $0.ornamentation?.graceBefore != nil }.count == 1)
    }

    @Test
    func grace_unitLengthsSlashAndTie() throws {
        let notes = try abcNotes("""
            X:1
            L:1/2
            K:C
            {D}C {/DE}C {D2E}C {C-}C|
            """)
        let figures = notes.compactMap(\.ornamentation?.graceBefore)

        //
        // A lone grace note is an eighth; each of a group a sixteenth; written lengths multiply.
        //
        #expect(figures.map { $0.events.map { $0.length?.duration } } == [[scoreDuration(frac(1, 8))],
                                                                          [scoreDuration(frac(1, 16)), scoreDuration(frac(1, 16))],
                                                                          [scoreDuration(frac(1, 8)), scoreDuration(frac(1, 16))],
                                                                          [scoreDuration(frac(1, 8))]])
        #expect(figures.map(\.isSlashed) == [false, true, false, false])
        #expect(figures.map(\.isTiedToMainNote) == [false, false, false, true])
    }

    @Test
    func mordents_keepTheirSide() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            !uppermordent!C PC !pralltriller!C !lowermordent!C MC !mordent!C|
            """)
        let sides = notes.map { note -> PartnerSide? in
            guard case let .step(side, _)? = note.ornamentation?.ornament?.partner
            else { return nil }

            return side
        }

        #expect(notes.allSatisfy { $0.ornamentation?.ornament?.sign == .mordent })
        #expect(sides == [.above, .above, .above, .below, .below, .below])
    }

    @Test
    func tremolo_singleAddsTheWrittenNotesFlags() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            !//!C [L:1/8] !/!D|
            """)

        #expect(notes.map(\.ornamentation?.ornament?.sign) == [.tremolo(.measured(TremoloStrokes(uintValue: 2).unsafelyUnwrapped)),
                                                               .tremolo(.measured(TremoloStrokes(uintValue: 2).unsafelyUnwrapped))])
        #expect(notes.allSatisfy { $0.ornamentation?.ornament?.partner == .repeat })
    }

    @Test(arguments: [1, 2, 3, 4] as [UInt])
    func tremolo_twoNote_takesItsStrokesFromItsName(_ marks: UInt) throws {
        let notes = try abcNotes("X:1\nL:1/4\nK:C\nC!trem\(marks)!E|\n")
        let strokes = try #require(TremoloStrokes(uintValue: marks))

        #expect(notes.count == 1)
        #expect(notes.first?.ornamentation?.ornament == .init(sign: .tremolo(.measured(strokes)), partner: .pitches([.e4])))
    }

    @Test
    func tremolo_twoNoteAfterARest_joinsNothing() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            z!trem2!E|
            """)

        #expect(notes.map(\.startPitch) == [.e4])
        #expect(notes.map(\.attack) == [scoreTime(1, 4)])
        #expect(notes.first?.ornamentation == nil)
    }

    @Test
    func tremolo_twoNoteJoinsTheHalves() throws {
        let notes = try abcNotes("""
            X:1
            L:1/8
            K:C
            C2!trem2!E2 G|
            """)
        let ornament = try #require(notes.first?.ornamentation?.ornament)

        //
        // Each half is written as a quarter of a half note's tremolo: one note, as long as the two.
        //
        #expect(notes.map(\.startPitch) == [.c4, .g4])
        #expect(notes.first?.duration == scoreDuration(frac(1, 2)))
        #expect(ornament.sign == .tremolo(.measured(TremoloStrokes(uintValue: 2).unsafelyUnwrapped)))
        #expect(ornament.partner == .pitches([.e4]))
        #expect(notes.last?.attack == scoreTime(frac(1, 2)))
    }

    @Test
    func trill_markAndExtendedTrillOverTiedNotes() throws {
        let notes = try abcNotes("""
            X:1
            L:1/4
            K:C
            TC !trill(!D-D!trill)! E|
            """)

        #expect(notes.map(\.startPitch) == [.c4, .d4, .e4])
        #expect(notes[1].duration == scoreDuration(frac(1, 2)))
        #expect(notes.map(\.ornamentation?.ornament?.sign) == [.trill, .trill, nil])
        #expect(notes[0].ornamentation?.ornament?.partner == .step(.above, written: nil))
    }
}
