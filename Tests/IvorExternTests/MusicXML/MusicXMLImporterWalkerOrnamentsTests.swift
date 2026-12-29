// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// Reading MusicXML's grace notes, trills, mordents, tremolos, rolls, fermatas and caesuras into
// ornamentation and marks.
struct MusicXMLImporterWalkerOrnamentsTests {
}

// MARK: -

extension MusicXMLImporterWalkerOrnamentsTests {
    @Test
    func arpeggiate_oneGroupPerNumberAtEachAttack_sharedByTheVoicesOfAPart() throws {
        let down = #"<arpeggiate direction="down"/>"#
        let first = [mxlNote("C", 4, 4, voice: 1, notations: down),
                     mxlNote("E", 4, 4, voice: 1, chord: true, notations: down),
                     "<backup><duration>4</duration></backup>",
                     mxlNote("C", 3, 4, voice: 2, notations: "<arpeggiate/>")]
        let parts = try musicXMLImportedTwoParts(eachInOnePart: [first, [mxlNote("G", 4, 4, notations: "<arpeggiate/>")]])

        #expect(parts.map { $0.strands.map { $0.noteTable.map { $0.ornamentation?.arpeggio?.group.uintValue } } } == [[[1, 1], [1]], [[2]]])
        #expect(parts[0].strands[0].noteTable.map { $0.ornamentation?.arpeggio?.direction } == [.down, .down])
    }

    @Test
    func caesura_isAMarkAtTheRelease() throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: "<articulations><caesura/></articulations>"),
                                             mxlNote("D", 4, 4)])

        #expect(part.markTable.map(\.time) == [scoreTime(1, 4)])
        #expect(part.markTable.map(\.mark) == [.caesura(nil)])
    }

    @Test
    func caesura_onARest_isAMarkAtItsEnd() throws {
        let rest = "<note><rest/><duration>4</duration><voice>1</voice><notations><articulations><caesura/></articulations></notations></note>"
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4), rest, mxlNote("D", 4, 4)])

        #expect(part.markTable.map(\.time) == [scoreTime(1, 2)])
        #expect(part.markTable.map(\.mark) == [.caesura(nil)])
    }

    @Test
    func chordToneAfterAGraceNote_joinsTheChordBeforeIt() throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4),
                                             mxlGrace("D", 4),
                                             mxlNote("E", 4, 4, chord: true)])

        #expect(part.mergedNoteTable.map(\.attack) == [.zero, .zero])
        #expect(part.mergedNoteTable.map(\.duration) == [dur(1, 4), dur(1, 4)])
    }

    @Test
    func fermata_onABarLine_isAMarkOverTheLastEvent() throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 8),
                                             mxlNote("D", 4, 8),
                                             #"<barline location="right"><fermata type="inverted">angled</fermata></barline>"#])

        #expect(part.mergedNoteTable.allSatisfy { $0.ornamentation == nil })
        #expect(part.markTable.map(\.time) == [scoreTime(1, 2)])
        #expect(try part.markTable.map(\.mark) == [.fermata(Fermata(shape: .short), span: #require(PositiveDuration(dur(1, 2))))])
    }

    @Test(arguments: [("left", scoreTime(0, 4)), ("middle", scoreTime(1, 4))])
    func fermata_onALeftOrMiddleBarLine_marksTheEventEndingThere(location: String,
                                                                 time: ScoreTime) throws {
        let barline = #"<barline location="\#(location)"><fermata/></barline>"#
        let measures = location == "left" ? [[mxlNote("C", 4, 4)], [barline, mxlNote("D", 4, 4)]]
            : [[mxlNote("B", 3, 4), mxlNote("C", 4, 4), barline, mxlNote("D", 4, 4)]]
        let part = try musicXMLImportedPart(measures: measures)

        #expect(part.markTable.map(\.time) == [time])
        #expect(part.mergedNoteTable.allSatisfy { $0.ornamentation == nil })
    }

    @Test
    func fermata_onARest_isAMarkOverTheRest() throws {
        let rest = "<note><rest/><duration>4</duration><voice>1</voice><notations><fermata>square</fermata></notations></note>"
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4),
                                             rest,
                                             mxlNote("D", 4, 4)])

        #expect(part.mergedNoteTable.allSatisfy { $0.ornamentation == nil })
        #expect(part.markTable.map(\.time) == [scoreTime(1, 4)])
        #expect(try part.markTable.map(\.mark) == [.fermata(Fermata(shape: .long), span: #require(PositiveDuration(dur(1, 4))))])
    }

    @Test(arguments: [("normal", FermataShape.normal),
                      ("angled", .short),
                      ("square", .long),
                      ("double-angled", .veryShort),
                      ("double-square", .veryLong),
                      ("half-curve", .normal)])
    func fermata_shapes(_ text: String, _ shape: FermataShape) throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: #"<fermata type="inverted">\#(text)</fermata>"#)])

        #expect(part.mergedNoteTable.first?.ornamentation?.fermata == Fermata(shape: shape))
    }

    @Test
    func grace_afterATiedNote_staysWithIt() throws {
        let slur = #"<slur type="start" number="2"/>"#
        let part = try musicXMLImportedPart(measures: [[mxlNote("C", 4, 16, tie: "start", notations: slur),
                                                        mxlGrace("D", notations: #"<slur type="stop" number="2"/>"#)],
                                                       [mxlNote("E", 4, 16)]])

        #expect(part.mergedNoteTable.map { $0.ornamentation?.graceAfter?.pitches } == [[.d4], nil])
        #expect(part.mergedNoteTable.map(\.extras) == [nil, nil])
    }

    @Test
    func grace_afterTheNoteBefore_underEachRule() throws {
        let stealsPrevious = try musicXMLImportedPart([mxlNote("C", 4, 4),
                                                       mxlGrace("D", attributes: #"steal-time-previous="20""#),
                                                       mxlNote("E", 4, 4)])
        let endsASlur = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: #"<slur type="start" number="2"/>"#),
                                                  mxlGrace("D", notations: #"<slur type="stop" number="2"/>"#),
                                                  mxlNote("E", 4, 4)])
        let endsTheMeasure = try musicXMLImportedPart(measures: [[mxlNote("C", 4, 16), mxlGrace("D")], [mxlNote("E", 4, 16)]])
        let comesBeforeARest = try musicXMLImportedPart([mxlNote("C", 4, 4),
                                                         mxlGrace("D"),
                                                         "<note><rest/><duration>4</duration><voice>1</voice></note>",
                                                         mxlNote("E", 4, 4)])

        for part in [stealsPrevious, endsASlur, endsTheMeasure, comesBeforeARest] {
            #expect(part.mergedNoteTable.map { $0.ornamentation?.graceAfter?.pitches } == [[.d4], nil])
            #expect(part.mergedNoteTable.map { $0.ornamentation?.graceBefore } == [nil, nil])
        }

        #expect(endsASlur.mergedNoteTable.first?.extras == nil)
        #expect(try stealsPrevious.mergedNoteTable.first?.ornamentation?.graceAfter?.events.first?.execution
            == .init(fromMain: .share(#require(Proportion(numberValue: Number(numerator: 1, denominator: 5))))))
    }

    @Test
    func grace_betweenTiedNotes_breaksTheTie() throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, tie: "start"),
                                             mxlGrace("D"),
                                             mxlNote("C", 4, 4, tie: "stop")])

        #expect(part.mergedNoteTable.map(\.duration) == [dur(1, 4), dur(1, 4)])
        #expect(part.mergedNoteTable.map { $0.ornamentation?.graceBefore?.pitches } == [nil, [.d4]])
    }

    @Test
    func grace_makeTime_becomesAShareOfTheMainNote() throws {
        let part = try musicXMLImportedPart([mxlGrace("D", attributes: #"make-time="2""#),
                                             mxlNote("C", 4, 4)])
        let half = try #require(Proportion(numberValue: Number(numerator: 1, denominator: 2)))

        #expect(part.mergedNoteTable.first?.ornamentation?.graceBefore?.events.first?.execution == .init(fromMain: .share(half)))
    }

    @Test
    func grace_onAChord_belongsToItsLowestTone() throws {
        let part = try musicXMLImportedPart([mxlGrace("D"),
                                             mxlNote("G", 4, 4),
                                             mxlNote("C", 4, 4, chord: true)])
        let figures = Dictionary(uniqueKeysWithValues: part.mergedNoteTable.map { ($0.startPitch, $0.ornamentation?.graceBefore?.pitches) })

        #expect(figures == [.c4: [.d4], .g4: nil])
    }

    @Test
    func grace_runBeforeANote_becomesItsFigure() throws {
        let part = try musicXMLImportedPart([mxlGrace("D", type: "eighth", attributes: #"slash="yes""#),
                                             mxlGrace("F", type: "eighth", chord: true),
                                             mxlGrace("E", type: "16th", dots: 1, attributes: #"steal-time-following="25""#),
                                             mxlNote("C", 4, 4)])
        let figure = try #require(part.mergedNoteTable.first?.ornamentation?.graceBefore)
        let quarter = try #require(Proportion(numberValue: Number(numerator: 1, denominator: 4)))

        #expect(part.mergedNoteTable.map(\.attack) == [.zero])
        #expect(figure.isSlashed)
        #expect(figure.events.map(\.pitches) == [[.d4, .f4], [.e4]])
        #expect(figure.events.map { $0.length?.duration } == [dur(1, 8), dur(3, 32)])
        #expect(figure.events.map(\.execution) == [nil, .init(fromMain: .share(quarter))])
    }

    @Test
    func grace_stoppingAWavyLine_followsTheTrill() throws {
        let start = #"<ornaments><trill-mark/><wavy-line type="start"/></ornaments>"#
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: start),
                                             mxlGrace("D", notations: #"<ornaments><wavy-line type="stop"/></ornaments>"#),
                                             mxlNote("E", 4, 4)])

        #expect(part.mergedNoteTable.map { $0.ornamentation?.graceAfter?.pitches } == [[.d4], nil])
        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament?.sign } == [.trill, nil])
    }

    @Test
    func grace_tiedIntoItsMainNote() throws {
        let part = try musicXMLImportedPart([mxlGrace("C", tie: "start"),
                                             mxlNote("C", 4, 4, tie: "stop")])

        #expect(part.mergedNoteTable.count == 1)
        #expect(part.mergedNoteTable.first?.ornamentation?.graceBefore?.isTiedToMainNote == true)
    }

    @Test
    func mordent_long_soundsItsPartnerTwice() throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: #"<ornaments><inverted-mordent long="yes"/></ornaments>"#)])
        let twice = try #require(AlternationCount(uintValue: 2))

        #expect(part.mergedNoteTable.first?.ornamentation?.ornament?.execution == .init(extent: .count(twice)))
    }

    @Test
    func mordent_lowerWithAnAccidentalMark_hasAWrittenPartnerBelow() throws {
        let part = try musicXMLImportedPart([mxlNote("C",
                                                     4,
                                                     4,
                                                     notations: "<ornaments><mordent/><accidental-mark>flat</accidental-mark></ornaments>")])

        #expect(part.mergedNoteTable.first?.ornamentation?.ornament?.partner == .step(.below, written: .bFlat3))
    }

    @Test
    func mordent_startNote_isThePartnerOnlyOnItsOwnSide() throws {
        let lowerFromBelow = #"<ornaments><mordent start-note="below"/></ornaments>"#
        let lowerFromUpper = #"<ornaments><mordent start-note="upper"/></ornaments>"#
        let upperFromUpper = #"<ornaments><inverted-mordent start-note="upper"/></ornaments>"#
        let upperFromBelow = #"<ornaments><inverted-mordent start-note="below"/></ornaments>"#
        let items = [mxlNote("C", 4, 4, notations: lowerFromBelow),
                     mxlNote("D", 4, 4, notations: lowerFromUpper),
                     mxlNote("E", 4, 4, notations: upperFromUpper),
                     mxlNote("F", 4, 4, notations: upperFromBelow)]
        let part = try musicXMLImportedPart(items)

        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament?.execution?.startNote } == [.partner, nil, .partner, nil])
        #expect(try musicXMLImportWarnings(items) == [ExternWarning(kind: .droppedExecution, count: 2, workIndex: 0)])
    }

    @Test
    func nonArpeggiate_bracketsEveryNoteBetweenItsEnds() throws {
        let items = [mxlNote("C", 4, 4, notations: #"<non-arpeggiate type="bottom"/>"#),
                     mxlNote("E", 4, 4, chord: true),
                     mxlNote("G", 4, 4, chord: true, notations: #"<non-arpeggiate type="top"/>"#),
                     mxlNote("C", 5, 4, chord: true),
                     mxlNote("C", 4, 4, notations: #"<non-arpeggiate type="top"/>"#),
                     mxlNote("A", 3, 4, chord: true, notations: #"<non-arpeggiate type="bottom"/>"#)]
        let part = try musicXMLImportedPart(items)
        let groups = Dictionary(grouping: part.mergedNoteTable, by: \.attack).sorted { $0.key < $1.key }.map { _, notes in
            notes.sorted { $0.startPitch < $1.startPitch }.map { $0.extras?.nonArpeggioGroup?.uintValue }
        }

        #expect(groups == [[1, 1, 1, nil], [2, 2]])
        #expect(try musicXMLImportWarnings(items).isEmpty)
    }

    @Test
    func nonArpeggiate_overARoll_isDroppedAndTheRollKept() throws {
        let items = [mxlNote("C", 4, 4, notations: #"<arpeggiate/><non-arpeggiate type="bottom"/>"#),
                     mxlNote("E", 4, 4, chord: true, notations: #"<arpeggiate/><non-arpeggiate type="top"/>"#)]
        let part = try musicXMLImportedPart(items)

        #expect(part.mergedNoteTable.allSatisfy { $0.ornamentation?.arpeggio != nil && $0.extras?.nonArpeggioGroup == nil })
        #expect(try musicXMLImportWarnings(items) == [ExternWarning(kind: .droppedNonArpeggiate, count: 1, workIndex: 0)])
    }

    @Test
    func nonArpeggiate_withoutBothEnds_isDroppedWithAWarning() throws {
        let warnings = try musicXMLImportWarnings([mxlNote("C", 4, 4, notations: #"<non-arpeggiate type="bottom"/>"#),
                                                   mxlNote("E", 4, 4, chord: true, notations: #"<non-arpeggiate type="top" number="2"/>"#)])

        #expect(warnings == [ExternWarning(kind: .droppedNonArpeggiate, count: 2, workIndex: 0)])
    }

    @Test
    func tremolo_single_addsTheNotesFlagsToItsMarks() throws {
        let part = try musicXMLImportedPart([mxlNote("C",
                                                     4,
                                                     2,
                                                     type: "eighth",
                                                     notations: #"<ornaments><tremolo type="single">2</tremolo></ornaments>"#),
                                             mxlNote("D", 4, 2, notations: #"<ornaments><tremolo type="unmeasured">0</tremolo></ornaments>"#)])
        let three = try #require(TremoloStrokes(uintValue: 3))

        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament?.sign } == [.tremolo(.measured(three)), .tremolo(.unmeasured)])
        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament?.partner } == [.repeat, .repeat])
    }

    @Test
    func tremolo_startWithNoStop_isAPlainNote() throws {
        let start = #"<ornaments><tremolo type="start">3</tremolo></ornaments>"#
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: start),
                                             "<note><rest/><duration>4</duration><voice>1</voice></note>",
                                             mxlNote("E", 4, 4)])

        #expect(part.mergedNoteTable.map(\.startPitch) == [.c4, .e4])
        #expect(part.mergedNoteTable.map(\.duration) == [dur(1, 4), dur(1, 4)])
        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament } == [nil, nil])
    }

    @Test
    func tremolo_twoNotes_joinIntoOneNoteWithItsPartner() throws {
        let timeModification = "<time-modification><actual-notes>2</actual-notes><normal-notes>1</normal-notes></time-modification>"
        let part = try musicXMLImportedPart([mxlNote("C",
                                                     4,
                                                     4,
                                                     type: "half",
                                                     extra: timeModification,
                                                     notations: #"<ornaments><tremolo type="start">3</tremolo></ornaments>"#),
                                             mxlNote("E",
                                                     4,
                                                     4,
                                                     type: "half",
                                                     extra: timeModification,
                                                     notations: #"<ornaments><tremolo type="stop">3</tremolo></ornaments>"#),
                                             mxlNote("G", 4, 4)])
        let three = try #require(TremoloStrokes(uintValue: 3))

        #expect(part.mergedNoteTable.map(\.startPitch) == [.c4, .g4])
        #expect(part.mergedNoteTable.map(\.duration) == [dur(1, 2), dur(1, 4)])
        #expect(part.mergedNoteTable.first?.ornamentation?.ornament == .init(sign: .tremolo(.measured(three)), partner: .pitches([.e4])))
    }

    @Test
    func trill_accelerate_speedsUpByTheUsualAmount() throws {
        let items = ["yes", "no"].map { mxlNote("C", 4, 4, notations: "<ornaments><trill-mark accelerate=\"\($0)\"/></ornaments>") }
        let part = try musicXMLImportedPart(items)

        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament?.execution?.acceleration }
            == [RenderingDefaults.ornamentAcceleration, nil])
        #expect(try musicXMLImportWarnings(items).isEmpty)
    }

    @Test
    func trill_accidentalMark_isTheWrittenPartner() throws {
        let part = try musicXMLImportedPart([mxlNote("C",
                                                     4,
                                                     4,
                                                     notations: "<ornaments><trill-mark/><accidental-mark>sharp</accidental-mark></ornaments>")])

        #expect(part.mergedNoteTable.first?.ornamentation?.ornament?.partner == .step(.above, written: .dSharp4))
    }

    @Test(arguments: [("A", "flat-flat", Pitch.bDoubleFlat4),
                      ("C", "natural", .d4),
                      ("B", "sharp", .cSharp5),
                      ("E", "double-sharp", .fDoubleSharp4)])
    func trill_accidentalMarks_alterTheNeighborAbove(step: String,
                                                     accidental: String,
                                                     partner: Pitch) throws {
        let notations = "<ornaments><trill-mark/><accidental-mark>\(accidental)</accidental-mark></ornaments>"
        let part = try musicXMLImportedPart([mxlNote(step, 4, 4, notations: notations)])

        #expect(part.mergedNoteTable.first?.ornamentation?.ornament?.partner == .step(.above, written: partner))
    }

    @Test
    func trill_microtonalAccidentalMark_isDroppedWithAWarning() throws {
        let notations = "<ornaments><trill-mark/><accidental-mark>quarter-sharp</accidental-mark></ornaments>"
        let items = [mxlNote("C", 4, 4, notations: notations)]

        #expect(try musicXMLImportedPart(items).mergedNoteTable.first?.ornamentation?.ornament?.partner == .step(.above, written: nil))
        #expect(try musicXMLImportWarnings(items) == [ExternWarning(kind: .droppedExecution, count: 1, workIndex: 0)])
    }

    @Test
    func trill_trillSound_becomesItsExecution() throws {
        let mainHalf = #"<ornaments><trill-mark start-note="main" trill-step="half" beats="5"/></ornaments>"#
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: mainHalf),
                                             mxlNote("D", 4, 4, notations: #"<ornaments><trill-mark start-note="upper" beats="4"/></ornaments>"#),
                                             mxlNote("E", 4, 4, notations: #"<ornaments><trill-mark last-beat="50"/></ornaments>"#)])
        let two = try #require(AlternationCount(uintValue: 2))
        let half = try #require(Proportion(numberValue: Number(numerator: 1, denominator: 2)))

        let executions = part.mergedNoteTable.map { $0.ornamentation?.ornament?.execution }

        #expect(executions == [.init(startNote: .main, partnerRule: .halfStep, extent: .count(two)),
                               .init(startNote: .partner, extent: .count(two)),
                               .init(extent: .span(half))])
    }

    @Test
    func trill_unsupportedTrillSound_isDroppedWithWarnings() throws {
        let unison = #"<ornaments><trill-mark trill-step="unison" second-beat="25"/></ornaments>"#
        let warnings = try musicXMLImportWarnings([mxlNote("C", 4, 4, notations: #"<ornaments><trill-mark start-note="below"/></ornaments>"#),
                                                   mxlNote("D", 4, 4, notations: unison),
                                                   mxlNote("E", 4, 4, notations: #"<ornaments><trill-mark two-note-turn="whole"/></ornaments>"#)])

        #expect(warnings == [ExternWarning(kind: .droppedExecution, count: 4, workIndex: 0)])
    }

    @Test
    func trill_wholeStep_isItsPartnerRule() throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: #"<ornaments><trill-mark trill-step="whole"/></ornaments>"#)])

        #expect(part.mergedNoteTable.first?.ornamentation?.ornament?.execution == .init(partnerRule: .wholeStep))
    }

    @Test
    func wavyLine_putsTheTrillOnEveryNoteUntilItsStop() throws {
        let start = #"<ornaments><trill-mark/><accidental-mark>flat</accidental-mark><wavy-line type="start"/></ornaments>"#
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: start),
                                             mxlNote("D", 4, 4),
                                             mxlNote("E", 4, 4, notations: #"<ornaments><wavy-line type="stop"/></ornaments>"#),
                                             mxlNote("F", 4, 4)])

        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament?.sign } == [.trill, .trill, .trill, nil])
        #expect(part.mergedNoteTable.first?.ornamentation?.ornament?.partner == .step(.above, written: .dFlat4))
    }

    @Test
    func wavyLine_withNoTrillMark_isATrill() throws {
        let part = try musicXMLImportedPart([mxlNote("C", 4, 4, notations: #"<ornaments><wavy-line type="start"/></ornaments>"#),
                                             mxlNote("D", 4, 4, notations: #"<ornaments><wavy-line type="continue"/></ornaments>"#),
                                             mxlNote("E", 4, 4, notations: #"<ornaments><wavy-line type="stop"/></ornaments>"#),
                                             mxlNote("F", 4, 4)])

        #expect(part.mergedNoteTable.map { $0.ornamentation?.ornament?.sign } == [.trill, .trill, .trill, nil])
    }
}
