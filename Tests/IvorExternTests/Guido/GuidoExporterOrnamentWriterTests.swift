// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// Writing ornamentation as Guido, round trips, and the warnings for what Guido can't hold.
struct GuidoExporterOrnamentWriterTests {
}

// MARK: -

extension GuidoExporterOrnamentWriterTests {
    @Test
    func roundTrip_everyOrnament() throws {
        let work = try readGuido(#"""
            [ \grace(d1/16) c1/4 \grace({d/16, f} e/32) e/4 \grace(c1/16 \tieEnd) c/4
              \trill<note="b&", dur=32>(a1/4) \mordent(d) \mordent<type="inverted">(e)
              \mordent<type="prallprall">(f) \arpeggio<direction="down">({c/4, e, g})
              \tremolo<style="//">(c/8) \tremolo<speed=64>(c/4) \fermata<type="short">(c/4)
              \fermata<type="long">({e, g}) \fermata(d) ]
            """#)
        let text = try writeGuido(work)

        #expect(text.contains(#"\grace"#))
        #expect(text.contains(#"\trill<"b&",dur=32>"#))
        #expect(text.contains(#"\mordent<type="inverted">"#))
        #expect(text.contains(#"\mordent<type="prallprall">"#))
        #expect(text.contains(#"\arpeggio<"down">"#))
        #expect(text.contains(#"\tremolo<"//",32>(c1*1/8)"#))
        #expect(text.contains(#"\fermata<"short">"#))
        #expect(try firstPartOrnamentations(readGuido(text)) == firstPartOrnamentations(work))
    }

    @Test
    func roundTrip_fermataMarksOnARestAndOnBarLines() throws {
        let work = try readGuido(#"[ \meter<"3/4"> c1/4 \fermata(_/4) d \bar e f \fermata(\bar) g/2 \fermata<type="long">(a/4) ]"#)
        let text = try writeGuido(work)
        let part = try #require(standardScoreParts(of: readGuido(text))?.first)

        #expect(text.contains(#"\fermata(_*1/4)"#))
        #expect(text.contains(#"\fermata(|)"#))
        #expect(part.markTable.map(\.time) == [scoreTime(1, 4), scoreTime(1, 1)])
        #expect(part.mergedNoteTable.map { $0.ornamentation?.fermata?.shape } == [nil, nil, nil, nil, nil, .long])
    }

    @Test
    func roundTrip_tiedGraceNote_isTiedFromItToTheMainNote() throws {
        let text = try writeGuido(readGuido(#"[ \meter<"2/4"> \grace(d1/16 \tieBegin:1 c) c/4 \tieEnd:1 \tieBegin:1 e/4 | e \tieEnd:1 ]"#))
        let notes = try guidoNotes(text)

        #expect(text.matches(of: /\\tie(Begin:\d|End:\d)/).map { String($0.output.1) } == ["Begin:1", "End:1", "Begin:1", "End:1"])
        #expect(notes.map(\.duration) == [dur(1, 4), dur(1, 2)])
        #expect(notes.map { $0.ornamentation?.graceBefore?.isTiedToMainNote } == [true, nil])
    }

    @Test
    func roundTrip_twoNoteTremolo() throws {
        let work = try readGuido(#"[ \tremolo<pitch="g", speed=32>(c1/8) e/4 ]"#)
        let text = try writeGuido(work)

        #expect(text.contains(#"\tremolo<"//",32,"g1">(c1*1/8)"#))
        #expect(try firstPartOrnamentations(readGuido(text)) == firstPartOrnamentations(work))
        #expect(try standardScoreParts(of: readGuido(text))?.first?.mergedNoteTable.map(\.duration) == [dur(1, 4), dur(1, 4)])
    }

    @Test
    func warnings_bracket() throws {
        let bracketed = Extras().settingNonArpeggioGroup(1)
        var upper = ScoreNotes()
        var lower = ScoreNotes()

        //
        // One bracket across the part's two strands is one warning, though it's in two voices.
        //
        upper.insert(attack: 0, duration: dur(1, 4), pitch: .c5, extras: bracketed)
        upper.insert(attack: 0, duration: dur(1, 4), pitch: .e5, extras: bracketed)
        lower.insert(attack: 0, duration: dur(1, 4), pitch: .c4, extras: bracketed)

        let part = Part(name: "Hands", strands: [Strand(name: "Upper", noteTable: upper), Strand(name: "Lower", noteTable: lower)])

        #expect(try guidoExportWarnings(standardScoreWork(parts: [part])) == [ExternWarning(kind: .droppedNonArpeggiate, count: 1, workIndex: 0)])
    }

    @Test
    func warnings_caesuraFermataAndExecutionsAreDropped() throws {
        var part = Part<ScoreTime, Pitch>(name: "P")
        let trill = try #require(ScoreNotes.Ornament(sign: .trill,
                                                     partner: .step(.above, written: nil),
                                                     execution: .init(startNote: .partner)))

        try part.strandNoteTable.insert(attack: 0, duration: dur(1, 4), pitch: .c4, ornamentation: .init(ornament: trill))
        part.strandNoteTable.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .d4)
        part.markTable.insert(time: scoreTime(1, 8), mark: .caesura(nil))
        try part.markTable.insert(time: scoreTime(1, 8), mark: .fermata(Fermata(), span: #require(PositiveDuration(dur(1, 16)))))

        #expect(try guidoExportWarnings(standardScoreWork(parts: [part])) == [ExternWarning(kind: .droppedCaesura, count: 1, workIndex: 0),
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
        let acceleratingTrill = try #require(ScoreNotes.Ornament(sign: .trill,
                                                                 partner: .step(.above, written: nil),
                                                                 execution: .init(acceleration: RenderingDefaults.ornamentAcceleration)))
        let ornamentations: [ScoreNotes.Ornamentation] = [.init(graceBefore: timedFigure),
                                                          .init(graceBefore: figureOfTimedEvents),
                                                          .init(ornament: acceleratingTrill),
                                                          .init(arpeggio: .init(group: 1, execution: .init(anchor: .lastOnBeat))),
                                                          .init(fermata: Fermata(execution: .init(isPlayed: true)))]

        for ornamentation in ornamentations {
            #expect(try guidoExportWarnings(ornamentedNoteWork(ornamentation)) == [ExternWarning(kind: .droppedExecution, count: 1, workIndex: 0)])
        }
    }

    @Test
    func warnings_figureAfterMovesToTheNextNote_andLosesItsSlash() throws {
        var part = Part<ScoreTime, Pitch>(name: "P")
        let event = try #require(ScoreNotes.GraceFigure.Event(pitches: [.d4]))
        let figure = try #require(ScoreNotes.GraceFigure(events: [event], isSlashed: true))

        try part.strandNoteTable.insert(attack: 0, duration: dur(1, 4), pitch: .c4, ornamentation: .init(graceAfter: figure))
        part.strandNoteTable.insert(attack: scoreTime(1, 2), duration: dur(1, 4), pitch: .e4)

        let work = standardScoreWork(parts: [part])
        let again = try #require(standardScoreParts(of: readGuido(writeGuido(work)))?.first)

        #expect(again.mergedNoteTable.map { $0.ornamentation?.graceBefore?.pitches } == [nil, [.d4]])
        #expect(try guidoExportWarnings(work) == [ExternWarning(kind: .droppedSlash, count: 1, workIndex: 0),
                                                  ExternWarning(kind: .movedFigureAfterNote, count: 1, workIndex: 0)])
    }

    @Test
    func warnings_rateInNotesPerSecondIsDropped() throws {
        var part = Part<ScoreTime, Pitch>(name: "P")
        let rate = try #require(NotesPerSecond(numberValue: 8))
        let trill = try #require(ScoreNotes.Ornament(sign: .trill,
                                                     partner: .step(.above, written: nil),
                                                     execution: .init(rate: .perSecond(rate))))

        try part.strandNoteTable.insert(attack: 0, duration: dur(1, 4), pitch: .c4, ornamentation: .init(ornament: trill))

        let work = standardScoreWork(parts: [part])

        #expect(try writeGuido(work).contains(#"\trill(c1*1/4)"#))
        #expect(try guidoExportWarnings(work) == [ExternWarning(kind: .droppedExecution, count: 1, workIndex: 0)])
    }

    @Test
    func warnings_splitRollAndUnsignedOrnament() throws {
        var upper = ScoreNotes()
        var lower = ScoreNotes()
        let roll = ScoreNotes.Ornamentation(arpeggio: ScoreNotes.Arpeggio(group: 1))
        let lowerTrill = try #require(ScoreNotes.Ornament(partner: .step(.below, written: nil)))

        //
        // One part's roll across its two strands, which Guido writes as two sequences.
        //
        try upper.insert(attack: 0, duration: dur(1, 4), pitch: .c5, ornamentation: roll)
        try lower.insert(attack: 0, duration: dur(1, 4), pitch: .c4, ornamentation: roll)
        try lower.insert(attack: 0, duration: dur(1, 4), pitch: .e4, ornamentation: roll)
        try lower.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .g4, ornamentation: .init(ornament: lowerTrill))

        let part = Part(name: "Hands", strands: [Strand(name: "Upper", noteTable: upper), Strand(name: "Lower", noteTable: lower)])

        #expect(try guidoExportWarnings(standardScoreWork(parts: [part])) == [ExternWarning(kind: .droppedOrnament, count: 1, workIndex: 0),
                                                                              ExternWarning(kind: .splitArpeggio, count: 1, workIndex: 0)])
    }

    @Test
    func write_fermataMarkAtANote_wrapsIt() throws {
        var part = Part<ScoreTime, Pitch>(name: "P", noteTable: quarterNotes([.c4, .d4]))

        try part.markTable.insert(time: .zero, mark: .fermata(Fermata(), span: #require(PositiveDuration(dur(1, 4)))))

        #expect(try writeGuido(standardScoreWork(parts: [part])).contains(#"\fermata(c1*1/4)"#))
    }

    @Test
    func write_fermataShapes_areLongOrShortOrPlain() throws {
        let texts = try [FermataShape.veryLong, .long, .normal, .short, .veryShort].map {
            try writeGuido(ornamentedNoteWork(.init(fermata: Fermata(shape: $0))))
        }

        #expect(texts.map { $0.contains(#"\fermata<"long">"#) } == [true, true, false, false, false])
        #expect(texts.map { $0.contains(#"\fermata<"short">"#) } == [false, false, false, true, true])
        #expect(texts.map { $0.contains(#"\fermata("#) } == [false, false, true, false, false])
    }

    @Test
    func write_lowerMordentTwice_isPrallinverted() throws {
        let twice = try #require(AlternationCount(uintValue: 2))
        let mordent = try #require(ScoreNotes.Ornament(sign: .mordent, partner: .step(.below, written: nil), execution: .init(extent: .count(twice))))
        let work = try ornamentedNoteWork(.init(ornament: mordent))

        #expect(try writeGuido(work).contains("prallinverted"))
        #expect(try guidoExportWarnings(work).isEmpty)
    }

    @Test
    func write_twoNoteTremoloWithAChord_hasAChordPitch() throws {
        let strokes = try #require(TremoloStrokes(uintValue: 3))
        let tremolo = try #require(ScoreNotes.Ornament(sign: .tremolo(.measured(strokes)), partner: .pitches([.e4, .g4])))
        let work = try ornamentedNoteWork(.init(ornament: tremolo), duration: dur(1, 2))
        let text = try writeGuido(work)

        #expect(text.contains(#""{e1, g1}""#))
        #expect(try firstPartOrnamentations(readGuido(text)) == firstPartOrnamentations(work))
    }

    @Test
    func write_unmeasuredTremolo_hasThreeStrokesAndNoSpeed() throws {
        let tremolo = try #require(ScoreNotes.Ornament(sign: .tremolo(.unmeasured), partner: .repeat))

        #expect(try writeGuido(ornamentedNoteWork(.init(ornament: tremolo))).contains(#"\tremolo<"///">(c1*1/4)"#))
    }

    @Test
    func write_upwardRoll_saysSo() throws {
        let work = try ornamentedNoteWork(.init(arpeggio: .init(group: 1, direction: .up)))

        #expect(try writeGuido(work).contains(#"\arpeggio<"up">"#))
    }
}
