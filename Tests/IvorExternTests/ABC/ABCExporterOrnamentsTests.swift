// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// Writing ornamentation as ABC, round trips, and the warnings for what ABC can't hold.
struct ABCExporterOrnamentsTests {
}

// MARK: -

extension ABCExporterOrnamentsTests {
    @Test
    func roundTrip_everyOrnament() throws {
        let work = try readABC("""
            X:1
            T:Tune
            L:1/4
            K:C
            {D}C {/DE}C {[DF]E}E {C-}C|TC !uppermordent!D !lowermordent!E !arpeggio![CEG]|!//!C !fermata!C H[EG] z|
            """)
        let text = try writeABC(work)
        let again = try readABC(text)

        #expect(text.contains("{D}C"))
        #expect(text.contains("{/DE}C"))
        #expect(text.contains("{[DF]E}E"))
        #expect(text.contains("!uppermordent!"))
        #expect(text.contains("!lowermordent!"))
        #expect(text.contains("!arpeggio!"))
        #expect(text.contains("!//!"))
        #expect(try firstPartOrnamentations(again) == firstPartOrnamentations(work))
    }

    @Test
    func roundTrip_fermataMarksOnARestAndBeforeABarLine() throws {
        let work = try readABC("""
            X:1
            T:Tune
            L:1/4
            M:2/4
            K:C
            C !fermata!z|D E !fermata!|F G|
            """)
        let text = try writeABC(work)
        let part = try #require(standardScoreParts(of: readABC(text))?.first)

        #expect(text.components(separatedBy: "!fermata!").count == 3)
        #expect(part.markTable.map(\.time) == [scoreTime(frac(1, 4)), scoreTime(frac(3, 4))])
    }

    @Test
    func roundTrip_twoNoteTremolo() throws {
        let work = try readABC("""
            X:1
            T:Tune
            L:1/8
            K:C
            C2!trem2!E2 G|
            """)
        let text = try writeABC(work)

        #expect(text.contains("!trem2!"))
        #expect(try firstPartOrnamentations(readABC(text)) == firstPartOrnamentations(work))
    }

    @Test
    func warnings_bracket() throws {
        let bracketed = Extras().settingNonArpeggioGroup(1)
        var upper = ScoreNotes()
        var lower = ScoreNotes()

        //
        // One bracket across the part's two strands is one warning, though it's in two voices.
        //
        upper.insert(attack: 0, duration: scoreDuration(frac(1, 4)), pitch: .c5, extras: bracketed)
        upper.insert(attack: 0, duration: scoreDuration(frac(1, 4)), pitch: .e5, extras: bracketed)
        lower.insert(attack: 0, duration: scoreDuration(frac(1, 4)), pitch: .c4, extras: bracketed)

        let part = Part(name: "Hands", strands: [Strand(name: "Upper", noteTable: upper), Strand(name: "Lower", noteTable: lower)])

        #expect(try abcExportWarnings(standardScoreWork(parts: [part])) == [ExternWarning(kind: .droppedNonArpeggiate, count: 1, workIndex: 0)])
    }

    @Test
    func warnings_caesuraFermataAndExecutionsAreDropped() throws {
        var part = Part<ScoreTime, Pitch>(name: "P")
        let trill = try #require(ScoreNotes.Ornament(sign: .trill,
                                                     partner: .step(.above, written: nil),
                                                     execution: .init(startNote: .partner)))

        try part.strandNoteTable.insert(attack: 0, duration: scoreDuration(frac(1, 4)), pitch: .c4, ornamentation: .init(ornament: trill))
        part.strandNoteTable.insert(attack: scoreTime(frac(1, 4)), duration: scoreDuration(frac(1, 4)), pitch: .d4)
        part.markTable.insert(time: scoreTime(frac(1, 8)), mark: .caesura(nil))
        part.markTable.insert(time: scoreTime(frac(1, 8)),
                              mark: .fermata(Fermata(), span: PositiveDuration(scoreDuration(frac(1, 16))).unsafelyUnwrapped))

        let warnings = try abcExportWarnings(standardScoreWork(parts: [part]))

        #expect(warnings == [ExternWarning(kind: .droppedCaesura, count: 1, workIndex: 0),
                             ExternWarning(kind: .droppedExecution, count: 1, workIndex: 0),
                             ExternWarning(kind: .droppedFermata, count: 1, workIndex: 0)])
    }

    @Test
    func warnings_executionsOfEveryKindAreDropped() throws {
        let third = try proportion(1, 3)
        let event = try #require(ScoreNotes.GraceFigure.Event(pitches: [.d4]))
        let timedEvent = try #require(ScoreNotes.GraceFigure.Event(pitches: [.d4], execution: .init(fromMain: .share(third))))
        let timedFigure = try #require(ScoreNotes.GraceFigure(events: [event], execution: .init(fromMain: .share(third))))
        let figureOfTimedEvents = try #require(ScoreNotes.GraceFigure(events: [timedEvent]))
        let trill = try #require(ScoreNotes.Ornament(sign: .trill, partner: .step(.above, written: .dFlat4)))
        let ornamentations: [ScoreNotes.Ornamentation] = [.init(graceBefore: timedFigure),
                                                          .init(graceBefore: figureOfTimedEvents),
                                                          .init(arpeggio: .init(group: 1, execution: .init(anchor: .lastOnBeat))),
                                                          .init(fermata: Fermata(execution: .init(isPlayed: true))),
                                                          .init(arpeggio: .init(group: 1, direction: .down)),
                                                          .init(ornament: trill)]

        for ornamentation in ornamentations {
            #expect(try abcExportWarnings(ornamentedNoteWork(ornamentation)) == [ExternWarning(kind: .droppedExecution, count: 1, workIndex: 0)])
        }
    }

    @Test
    func warnings_figureAfterMovesToTheNextNote() throws {
        let work = try readABC("""
            X:1
            T:Tune
            L:1/4
            K:C
            C {D}z E|
            """)
        let text = try writeABC(work)
        let again = try #require(standardScoreParts(of: readABC(text))?.first)

        #expect(text.contains("{D}E"))
        #expect(again.mergedNoteTable.map { $0.ornamentation?.graceBefore?.pitches } == [nil, [.d4]])
        #expect(try abcExportWarnings(work) == [ExternWarning(kind: .movedFigureAfterNote, count: 1, workIndex: 0)])
    }

    @Test
    func warnings_splitRollAndUnsignedOrnament() throws {
        var upper = ScoreNotes()
        var lower = ScoreNotes()
        let roll = ScoreNotes.Ornamentation(arpeggio: ScoreNotes.Arpeggio(group: 1))
        let lowerTrill = try #require(ScoreNotes.Ornament(partner: .step(.below, written: nil)))

        //
        // One part's roll across its two strands, which ABC writes as two voices.
        //
        try upper.insert(attack: 0, duration: scoreDuration(frac(1, 4)), pitch: .c5, ornamentation: roll)
        try lower.insert(attack: 0, duration: scoreDuration(frac(1, 4)), pitch: .c4, ornamentation: roll)
        try lower.insert(attack: 0, duration: scoreDuration(frac(1, 4)), pitch: .e4, ornamentation: roll)
        try lower.insert(attack: scoreTime(frac(1, 4)),
                         duration: scoreDuration(frac(1, 4)),
                         pitch: .g4,
                         ornamentation: .init(ornament: lowerTrill))

        let part = Part(name: "Hands", strands: [Strand(name: "Upper", noteTable: upper), Strand(name: "Lower", noteTable: lower)])

        #expect(try abcExportWarnings(standardScoreWork(parts: [part])) == [ExternWarning(kind: .droppedOrnament, count: 1, workIndex: 0),
                                                                            ExternWarning(kind: .splitArpeggio, count: 1, workIndex: 0)])
    }

    @Test
    func write_graceLengthABCCannotHold_becomesTheUnit() throws {
        let length = try #require(PositiveDuration(dur(1, 12)))
        let event = try #require(ScoreNotes.GraceFigure.Event(pitches: [.d4], length: length))
        let figure = try #require(ScoreNotes.GraceFigure(events: [event]))

        #expect(try writeABC(ornamentedNoteWork(.init(graceBefore: figure))).contains("{D}C"))
    }

    @Test
    func write_twoNoteTremoloOfATripletLength_writesBothHalvesInATuplet() throws {
        let strokes = try #require(TremoloStrokes(uintValue: 2))
        let tremolo = try #require(ScoreNotes.Ornament(sign: .tremolo(.measured(strokes)), partner: .pitches([.e4])))
        let text = try writeABC(ornamentedNoteWork(.init(ornament: tremolo), duration: dur(1, 6)))
        let notes = try #require(standardScoreParts(of: readABC(text))?.first).mergedNoteTable

        #expect(text.contains("(3:2:3"))
        #expect(text.contains("!trem1!"))
        #expect(notes.map(\.startPitch) == [.c4])
        #expect(notes.map(\.duration) == [dur(1, 6)])
        #expect(notes.first?.ornamentation?.ornament == tremolo)
    }

    @Test
    func write_unmeasuredTremolo_hasThreeStrokes() throws {
        let single = try #require(ScoreNotes.Ornament(sign: .tremolo(.unmeasured), partner: .repeat))
        let double = try #require(ScoreNotes.Ornament(sign: .tremolo(.unmeasured), partner: .pitches([.e4])))

        #expect(try writeABC(ornamentedNoteWork(.init(ornament: single))).contains("!///!C"))
        #expect(try writeABC(ornamentedNoteWork(.init(ornament: double))).contains("!trem3!"))
    }
}
