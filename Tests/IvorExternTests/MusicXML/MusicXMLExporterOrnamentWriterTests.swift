// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// Writing ornamentation as MusicXML, round trips, and the warnings for what MusicXML can't hold.
struct MusicXMLExporterOrnamentWriterTests {
}

// MARK: -

extension MusicXMLExporterOrnamentWriterTests {
    @Test
    func roundTrip_brackets_areWrittenAtTheirEnds() throws {
        var upper = ScoreNotes()
        var lower = ScoreNotes()

        for pitch in [Pitch.c5, .e5, .g5] {
            upper.insert(attack: 0, duration: dur(1, 4), pitch: pitch, extras: Extras().settingNonArpeggioGroup(1))
        }

        for pitch in [Pitch.c3, .g3] {
            lower.insert(attack: 0, duration: dur(1, 4), pitch: pitch, extras: Extras().settingNonArpeggioGroup(2))
        }

        lower.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .c3, extras: Extras().settingNonArpeggioGroup(3))

        let part = Part(name: "Hands", strands: [Strand(noteTable: upper), Strand(noteTable: lower)])
        let text = try writeMusicXML(standardScoreWork(parts: [part]))
        let read = try #require(standardScoreParts(of: readMusicXMLText(text))?.first)
        let brackets = NonArpeggioBracket.brackets(of: read)

        //
        // The last bracket has only one note left, so it isn't written.
        //
        #expect(text.components(separatedBy: "<non-arpeggiate").count == 5)
        #expect(brackets.map(\.lowest) == [.c5, .c3] || brackets.map(\.lowest) == [.c3, .c5])
        #expect(read.mergedNoteTable.count { $0.extras?.nonArpeggioGroup != nil } == 5)
    }

    @Test
    func roundTrip_everyOrnament() throws {
        let graceD = #"<note><grace slash="yes"/><pitch><step>D</step><octave>4</octave></pitch><voice>1</voice><type>eighth</type></note>"#
        let graceF = #"""
            <note><grace steal-time-following="25"/><chord/><pitch><step>F</step><octave>4</octave></pitch>
            <voice>1</voice><type>eighth</type></note>
            """#
        let trill = #"<ornaments><trill-mark start-note="main" trill-step="half" beats="4"/><accidental-mark>sharp</accidental-mark></ornaments>"#
        let rest = #"<note><rest/><duration>4</duration><voice>1</voice><notations><fermata>square</fermata></notations></note>"#
        let flatMordent = #"<ornaments><mordent/><accidental-mark>flat</accidental-mark></ornaments>"#
        let work = try readMusicXMLDocument([graceD,
                                             graceF,
                                             musicXMLNoteItem("C", 4, notations: trill),
                                             musicXMLNoteItem("D", 4, notations: #"<ornaments><inverted-mordent long="yes"/></ornaments>"#),
                                             musicXMLNoteItem("E",
                                                              4,
                                                              notations: flatMordent),
                                             musicXMLNoteItem("F",
                                                              4,
                                                              type: "quarter",
                                                              notations: #"<ornaments><tremolo type="single">2</tremolo></ornaments>"#),
                                             musicXMLNoteItem("C", 4, notations: #"<arpeggiate direction="down"/><fermata>angled</fermata>"#),
                                             musicXMLNoteItem("E",
                                                              4,
                                                              chord: true,
                                                              notations: #"<arpeggiate direction="down"/><fermata>angled</fermata>"#),
                                             musicXMLNoteItem("G", 4, notations: "<articulations><caesura/></articulations>"),
                                             rest,
                                             musicXMLNoteItem("B", 4),
                                             #"<barline location="right"><fermata>double-square</fermata></barline>"#])
        let text = try writeMusicXML(work)
        let again = try readMusicXMLText(text)
        let written = try firstPartOrnamentations(work)
        let read = try firstPartOrnamentations(again)
        let writtenMarks = try firstMarkTable(work)
        let readMarks = try firstMarkTable(again)

        #expect(read == written)
        #expect(readMarks == writtenMarks)
        #expect(writtenMarks.count == 3)
    }

    @Test
    func roundTrip_executions() throws {
        let half = try proportion(1, 2)
        let four = try #require(AlternationCount(uintValue: 4))
        let twice = try #require(AlternationCount(uintValue: 2))
        let above = ScoreNotes.Ornament.Partner.step(.above, written: nil)
        let below = ScoreNotes.Ornament.Partner.step(.below, written: nil)
        let wholeStep = ScoreNotes.OrnamentExecution(startNote: .partner, partnerRule: .wholeStep, extent: .count(four))
        let ornaments = try [#require(ScoreNotes.Ornament(sign: .trill, partner: above, execution: wholeStep)),
                             #require(ScoreNotes.Ornament(sign: .trill, partner: above, execution: .init(startNote: .main, extent: .span(half)))),
                             #require(ScoreNotes.Ornament(sign: .mordent, partner: below, execution: .init(startNote: .partner))),
                             #require(ScoreNotes.Ornament(sign: .mordent, partner: below, execution: .init(extent: .count(twice)))),
                             #require(ScoreNotes.Ornament(sign: .mordent, partner: above, execution: .init(partnerRule: .halfStep)))]

        for ornament in ornaments {
            let work = try ornamentedNoteWork(.init(ornament: ornament))

            #expect(try firstPartOrnamentations(readMusicXMLText(writeMusicXML(work))) == [.init(ornament: ornament)])
            #expect(try musicXMLExportWarnings(work).isEmpty)
        }
    }

    @Test
    func roundTrip_fermataMarkAndCaesuraOnARest() throws {
        let notations = "<notations><fermata/><articulations><caesura/></articulations></notations>"
        let work = try readMusicXMLDocument([musicXMLNoteItem("C", 4),
                                             "<note><rest/><duration>4</duration><voice>1</voice>\(notations)</note>",
                                             musicXMLNoteItem("D", 4)])
        let marks = try firstMarkTable(work)

        #expect(marks.count == 2)
        #expect(try firstMarkTable(readMusicXMLText(writeMusicXML(work))) == marks)
    }

    @Test
    func roundTrip_figureAfterMidMeasure_isBoundBySlur() throws {
        let grace = #"<note><grace steal-time-previous="20"/><pitch><step>D</step><octave>4</octave></pitch><voice>1</voice></note>"#
        let work = try readMusicXMLDocument([musicXMLNoteItem("C", 4), grace, musicXMLNoteItem("E", 4)])
        let text = try writeMusicXML(work)
        let again = try readMusicXMLText(text)
        let notes = try #require(standardScoreParts(of: again)?.first).mergedNoteTable

        #expect(text.components(separatedBy: "<slur ").count == 3)
        #expect(notes.map { $0.ornamentation?.graceAfter?.pitches } == [[.d4], nil])
        let fifth = try #require(Proportion(numberValue: Number(numerator: 1, denominator: 5)))

        #expect(notes.map { $0.ornamentation?.graceAfter?.events.first?.execution } == [.init(fromMain: .share(fifth)), nil])
        #expect(notes.map(\.extras) == [nil, nil])
    }

    //
    // A figure's amount, shared among its grace notes, comes back as an amount on each, whichever way
    // it was said, and always before the same note.
    //
    @Test(arguments: [(false, ScoreNotes.GraceExecution(placement: .beforeBeat)),
                      (true, .init(placement: .beforeBeat)),
                      (false, .init(placement: .onBeat)),
                      (true, .init(placement: .onBeat)),
                      (false, .init(fromPrevious: .duration(PositiveDuration(dur(1, 32)).require()))),
                      (false, .init(fromMain: .share(Proportion(numberValue: Number(numerator: 1, denominator: 4)).require())))])
    func roundTrip_graceTimes(isSlashed: Bool,
                              execution: ScoreNotes.GraceExecution) throws {
        for pitches in [[Pitch.d4], [.d4, .e4, .f4]] {
            let events = try pitches.map { try #require(ScoreNotes.GraceFigure.Event(pitches: [$0])) }
            let figure = try #require(ScoreNotes.GraceFigure(events: events, isSlashed: isSlashed, execution: execution))
            let work = try graceFigureWork(figure)
            let again = try readMusicXMLText(writeMusicXML(work))
            let expected = try renderedAttacks(work)
            let found = try renderedAttacks(again)
            let notes = try #require(standardScoreParts(of: again)?.first).mergedNoteTable

            #expect(notes.map { $0.ornamentation?.graceBefore?.pitches } == [nil, pitches])
            #expect(expected.count == pitches.count + 2)
            #expect(found.count == expected.count)
            #expect(zip(found, expected).allSatisfy { abs($0 - $1) < 1 / 10_000 })
            #expect(try musicXMLExportWarnings(work).isEmpty)
        }
    }

    //
    // The same for a figure after its note, whose time comes from that note's end or the next
    // note's start.
    //
    @Test(arguments: [ScoreNotes.GraceExecution(fromMain: .duration(PositiveDuration(dur(1, 32)).require())),
                      .init(fromMain: .share(Proportion(numberValue: Number(numerator: 1, denominator: 4)).require())),
                      .init(fromPrevious: .duration(PositiveDuration(dur(1, 32)).require()))])
    func roundTrip_graceTimesAfter(execution: ScoreNotes.GraceExecution) throws {
        for pitches in [[Pitch.d4], [.d4, .e4, .f4]] {
            let events = try pitches.map { try #require(ScoreNotes.GraceFigure.Event(pitches: [$0])) }
            let figure = try #require(ScoreNotes.GraceFigure(events: events, execution: execution))
            let work = try graceFigureWork(figure, isAfter: true)
            let again = try readMusicXMLText(writeMusicXML(work))
            let expected = try renderedAttacks(work)
            let found = try renderedAttacks(again)
            let notes = try #require(standardScoreParts(of: again)?.first).mergedNoteTable

            #expect(notes.map { $0.ornamentation?.graceAfter?.pitches } == [pitches, nil])
            #expect(expected.count == pitches.count + 2)
            #expect(found.count == expected.count)
            #expect(zip(found, expected).allSatisfy { abs($0 - $1) < 1 / 10_000 })
            #expect(try musicXMLExportWarnings(work).isEmpty)
        }
    }

    @Test
    func roundTrip_longTrill_hasAWavyLineOverItsPieces() throws {
        var part = Part<ScoreTime, Pitch>(name: "P")
        let trill = try #require(ScoreNotes.Ornament(sign: .trill, partner: .step(.above, written: nil)))

        try part.strandNoteTable.insert(attack: scoreTime(1, 2), duration: dur(1, 1), pitch: .c4, ornamentation: .init(ornament: trill))

        let work = try Work(name: "Metered",
                            content: .standardScore([part], TempoMap(), meterTable([(.zero, "4/4")]), KeyTable()),
                            instruments: testInstruments(),
                            defaultInstrumentID: vanillaID)
        let text = try writeMusicXML(work)

        #expect(text.contains(#"<wavy-line type="start"/>"#))
        #expect(text.contains(#"<wavy-line type="stop"/>"#))
        #expect(try firstPartOrnamentations(readMusicXMLText(text)) == [.init(ornament: trill)])
    }

    @Test
    func roundTrip_tiedGraceChord() throws {
        let length = try #require(PositiveDuration(dur(1, 16)))
        let event = try #require(ScoreNotes.GraceFigure.Event(pitches: [.c4, .e4], length: length))
        let figure = try #require(ScoreNotes.GraceFigure(events: [event], isSlashed: true, isTiedToMainNote: true))
        let work = try ornamentedNoteWork(.init(graceBefore: figure))

        #expect(try firstPartOrnamentations(readMusicXMLText(writeMusicXML(work))) == [.init(graceBefore: figure)])
    }

    @Test
    func roundTrip_twoNoteTremolo() throws {
        let timeModification = "<time-modification><actual-notes>2</actual-notes><normal-notes>1</normal-notes></time-modification>"
        let start = #"<ornaments><tremolo type="start">3</tremolo></ornaments>"#
        let stop = #"<ornaments><tremolo type="stop">3</tremolo></ornaments>"#
        let work = try readMusicXMLDocument([musicXMLNoteItem("C", 4, type: "half", extra: timeModification, notations: start),
                                             musicXMLNoteItem("E", 4, type: "half", extra: timeModification, notations: stop),
                                             musicXMLNoteItem("G", 4, duration: 8)])
        let text = try writeMusicXML(work)

        #expect(text.contains(#"<tremolo type="start">3</tremolo>"#))
        #expect(text.contains("<actual-notes>2</actual-notes>"))
        #expect(try firstPartOrnamentations(readMusicXMLText(text)) == firstPartOrnamentations(work))
    }

    @Test
    func roundTrip_twoRollsAtOnce_areNumbered() throws {
        var part = Part<ScoreTime, Pitch>(name: "P")

        try part.strandNoteTable.insert(attack: .zero, duration: dur(1, 4), pitch: .c4, ornamentation: .init(arpeggio: .init(group: 1)))
        try part.strandNoteTable.insert(attack: .zero, duration: dur(1, 4), pitch: .g4, ornamentation: .init(arpeggio: .init(group: 2)))

        let text = try writeMusicXML(standardScoreWork(parts: [part]))
        let groups = try firstPartOrnamentations(readMusicXMLText(text)).map { $0?.arpeggio?.group.uintValue }

        #expect(text.contains(#"<arpeggiate number="1"/>"#))
        #expect(text.contains(#"<arpeggiate number="2"/>"#))
        #expect(Set(groups).count == 2)
    }

    @Test
    func roundTrip_unmeasuredTremolo() throws {
        let tremolo = try #require(ScoreNotes.Ornament(sign: .tremolo(.unmeasured), partner: .repeat))
        let work = try ornamentedNoteWork(.init(ornament: tremolo))

        #expect(try firstPartOrnamentations(readMusicXMLText(writeMusicXML(work))) == [.init(ornament: tremolo)])
    }

    @Test
    func warnings_caesuraKept_rateAndDiatonicRuleDropped() throws {
        var part = Part<ScoreTime, Pitch>(name: "P")
        let rate = try #require(NotesPerSecond(numberValue: 8))
        let trill = try #require(ScoreNotes.Ornament(sign: .trill,
                                                     partner: .step(.above, written: nil),
                                                     execution: .init(partnerRule: .diatonic, rate: .perSecond(rate))))

        try part.strandNoteTable.insert(attack: 0, duration: dur(1, 4), pitch: .c4, ornamentation: .init(ornament: trill))
        part.strandNoteTable.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .d4)
        part.markTable.insert(time: scoreTime(1, 4), mark: .caesura(nil))

        let work = standardScoreWork(parts: [part])

        #expect(try writeMusicXML(work).contains("<caesura"))
        #expect(try musicXMLExportWarnings(work) == [ExternWarning(kind: .droppedExecution, count: 1, workIndex: 0)])
    }

    @Test
    func warnings_executionsMusicXMLCannotHoldAreDropped() throws {
        let sixteenth = try #require(PositiveDuration(dur(1, 16)))
        let strokes = try #require(TremoloStrokes(uintValue: 3))
        let rated = ScoreNotes.OrnamentExecution(rate: .noteValue(sixteenth))
        let single = try #require(ScoreNotes.Ornament(sign: .tremolo(.measured(strokes)), partner: .repeat, execution: rated))
        let double = try #require(ScoreNotes.Ornament(sign: .tremolo(.measured(strokes)), partner: .pitches([.e4]), execution: rated))
        let trill = try #require(ScoreNotes.Ornament(sign: .trill, partner: .step(.above, written: .e4)))
        let ornamentations: [ScoreNotes.Ornamentation] = [.init(ornament: single),
                                                          .init(ornament: double),
                                                          .init(ornament: trill),
                                                          .init(arpeggio: .init(group: 1, execution: .init(anchor: .lastOnBeat))),
                                                          .init(fermata: Fermata(execution: .init(isPlayed: true)))]

        for ornamentation in ornamentations {
            #expect(try musicXMLExportWarnings(ornamentedNoteWork(ornamentation)) == [ExternWarning(kind: .droppedExecution, count: 1, workIndex: 0)])
        }
    }

    @Test
    func warnings_unsignedOrnament_rollsAreNeverSplit() throws {
        var upper = ScoreNotes()
        var lower = ScoreNotes()
        let roll = ScoreNotes.Ornamentation(arpeggio: ScoreNotes.Arpeggio(group: 1))
        let lowerTrill = try #require(ScoreNotes.Ornament(partner: .step(.below, written: nil)))

        try upper.insert(attack: 0, duration: dur(1, 4), pitch: .c5, ornamentation: roll)
        try lower.insert(attack: 0, duration: dur(1, 4), pitch: .c4, ornamentation: roll)
        try lower.insert(attack: 0, duration: dur(1, 4), pitch: .e4, ornamentation: roll)
        try lower.insert(attack: scoreTime(1, 4), duration: dur(1, 4), pitch: .g4, ornamentation: .init(ornament: lowerTrill))

        //
        // Two parts each with a group 1 roll are two rolls, and one part's roll across its
        // strands is written whole across its voices: MusicXML splits neither.
        //
        let parts = [Part(name: "Upper", noteTable: upper), Part(name: "Lower", noteTable: lower)]
        let hands = Part(name: "Hands", strands: [Strand(noteTable: upper), Strand(noteTable: lower)])

        #expect(try musicXMLExportWarnings(standardScoreWork(parts: parts)) == [ExternWarning(kind: .droppedOrnament, count: 1, workIndex: 0)])
        #expect(try musicXMLExportWarnings(standardScoreWork(parts: [hands])) == [ExternWarning(kind: .droppedOrnament, count: 1, workIndex: 0)])
    }

    // MusicXML says only that a trill speeds up.
    @Test(arguments: [("3/2", true, 0), ("3", true, 1), ("1/2", false, 1), ("1", false, 0)])
    func write_acceleration_saysOnlyThatItSpeedsUp(rate: String,
                                                   accelerates: Bool,
                                                   warningCount: Int) throws {
        let parts = rate.split(separator: "/").compactMap { Int($0) }
        let number = Number(numerator: parts[0], denominator: parts.count > 1 ? parts[1] : 1)
        let execution = ScoreNotes.OrnamentExecution(acceleration: OrnamentAcceleration(numberValue: number))
        let work = try ornamentedNoteWork(.init(ornament: #require(ScoreNotes.Ornament(sign: .trill,
                                                                                       partner: .step(.above, written: nil),
                                                                                       execution: execution))))
        let back = try firstPartOrnamentations(readMusicXMLText(writeMusicXML(work))).first??.ornament?.execution?.acceleration

        #expect(back == (accelerates ? RenderingDefaults.ornamentAcceleration : nil))
        #expect(try musicXMLExportWarnings(work).map(\.kind) == Array(repeating: .droppedExecution, count: warningCount))
    }

    @Test
    func write_fermataMarkAtANote_isOnIt() throws {
        var part = Part<ScoreTime, Pitch>(name: "P", noteTable: quarterNotes([.c4, .d4]))

        try part.markTable.insert(time: .zero, mark: .fermata(Fermata(shape: .long), span: #require(PositiveDuration(dur(1, 4)))))

        let again = try readMusicXMLText(writeMusicXML(standardScoreWork(parts: [part])))

        #expect(try firstPartOrnamentations(again) == [.init(fermata: Fermata(shape: .long)), nil])
    }

    // Chords of these lengths, as 1/n of a whole note (0 for none, which a group writes as a
    // sixteenth). Only a chord's first note has its beams.
    @Test(arguments: [([0, 0], [[.begin, .begin], [.end, .end]]),
                      ([8, 16], [[.begin], [.end, .backwardHook]]),
                      ([16, 4], [[], []]),
                      ([0], [[]])] as [([Int], [[MXLBeamValue]])])
    func write_graceGroup_isBeamed(lengths: [Int],
                                   expected: [[MXLBeamValue]]) throws {
        let events = try lengths.map { length in
            try #require(ScoreNotes.GraceFigure.Event(pitches: [.c4, .e4],
                                                      length: length == 0 ? nil : PositiveDuration(dur(1, length))))
        }
        let figure = try #require(ScoreNotes.GraceFigure(events: events))
        let score = try MusicXML.Exporter().convert(ornamentedNoteWork(.init(graceBefore: figure)))
        let graceNotes = notes(in: score).filter { if case .graceNote = $0.content { true } else { false } }

        #expect(graceNotes.map { $0.beam.map(\.value) } == expected.flatMap { [$0, []] })
    }

    //
    // An eighth of a whole note from a quarter is half of it. Only an unslashed figure before its
    // note, taking time from the note before alone, says it takes nothing from its main note. One
    // with no timing says nothing.
    //
    @Test(arguments: [((false, false), nil, [nil, nil]),
                      ((true, false), nil, [nil, nil]),
                      ((false, false), .init(fromPrevious: .duration(PositiveDuration(dur(1, 8)).require())), [50, 0]),
                      ((true, false), .init(fromPrevious: .duration(PositiveDuration(dur(1, 8)).require())), [50, nil]),
                      ((false, false), .init(fromMain: .duration(PositiveDuration(dur(1, 8)).require())), [nil, 50]),
                      ((false, true), .init(fromMain: .duration(PositiveDuration(dur(1, 8)).require())), [50, nil]),
                      ((false, true), .init(fromPrevious: .duration(PositiveDuration(dur(1, 8)).require())), [nil, 50])]
        as [((Bool, Bool), ScoreNotes.GraceExecution?, [MXLPercent?])])
    func write_graceTimes_sayWhichNoteTheyComeFrom(figureKind: (isSlashed: Bool, isAfter: Bool),
                                                   execution: ScoreNotes.GraceExecution?,
                                                   previousAndFollowing: [MXLPercent?]) throws {
        let event = try #require(ScoreNotes.GraceFigure.Event(pitches: [.d4]))
        let figure = try #require(ScoreNotes.GraceFigure(events: [event], isSlashed: figureKind.isSlashed, execution: execution))
        let score = try MusicXML.Exporter().convert(graceFigureWork(figure, isAfter: figureKind.isAfter))
        let graces = notes(in: score).compactMap { if case let .graceNote(_, grace, _) = $0.content { grace } else { nil } }

        #expect(graces.map(\.stealTimePrevious) == [previousAndFollowing[0]])
        #expect(graces.map(\.stealTimeFollowing) == [previousAndFollowing[1]])
        #expect(graces.map(\.isSlashed) == [figureKind.isSlashed ? true : nil])
    }

    @Test
    func write_unmeasuredTwoNoteTremolo_hasThreeMarksAndAChord() throws {
        let tremolo = try #require(ScoreNotes.Ornament(sign: .tremolo(.unmeasured), partner: .pitches([.e4, .g4])))
        let text = try writeMusicXML(ornamentedNoteWork(.init(ornament: tremolo), duration: dur(1, 2)))

        #expect(text.contains(#"<tremolo type="start">3</tremolo>"#))
        #expect(text.contains(#"<tremolo type="stop">3</tremolo>"#))
        #expect(text.components(separatedBy: "<chord/>").count == 2)
    }
}
