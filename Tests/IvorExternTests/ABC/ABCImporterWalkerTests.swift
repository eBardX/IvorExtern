// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorABC
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct ABCImporterWalkerTests {
    private let walker = ABC.Importer.Walker()
}

// MARK: -

extension ABCImporterWalkerTests {
    @Test
    func walk_accentDecoration_attachesFlagToNextNote() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            !accent!C D|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        #expect(results[0].context.noteTable.contains { hasFlag($0.extras, .accent) })
    }

    @Test
    func walk_brokenRhythm_rescalesFlankingNotes() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            C>D|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        var durations: [ScoreDuration] = []

        for note in results[0].context.noteTable {
            durations.append(note.duration)
        }

        #expect(durations == [dur(3, 8),
                              dur(1, 8)])
    }

    @Test
    func walk_defaultShorthands_resolveToStandardDecorations() throws {
        let notes = try abcNoteExtras("""
            X:1
            L:1/4
            K:C
            TC ~D HE uF vG LA|
            """)
        let ornamented = try abcNotes("""
            X:1
            L:1/4
            K:C
            TC ~D HE uF vG LA|
            """)

        #expect(notes.count == 6)
        #expect(ornamented[0].ornamentation?.ornament?.sign == .trill)
        #expect(stringValue(notes[1], .articulation) == "roll")
        #expect(ornamented[2].ornamentation?.fermata != nil)
        #expect(hasFlag(notes[3], .upBow))
        #expect(hasFlag(notes[4], .downBow))
        #expect(hasFlag(notes[5], .accent))
    }

    @Test
    func walk_dotShorthand_isStaccato() throws {
        let extras = try abcNoteExtras("""
            X:1
            L:1/4
            K:C
            .C D|
            """)

        #expect(extras.map { hasFlag($0, .staccato) } == [true, false])
    }

    @Test
    func walk_dynamicsDecoration_recordsStepDynamicEvent() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            !mf!C D|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)
        let events = results[0].context.dynamicEvents

        #expect(events.count == 1)
        #expect(events.first?.scoreTime == .zero)
        #expect(events.first?.kind == .mark(.mf))
    }

    // A decoration just before a bar line belongs to the bar line, not the
    // next note (abc2midi's `check_and_call_bar` treats it the same way).
    @Test
    func walk_fermataBeforeBarLine_staysOffTheNextNote() throws {
        let context = try abcContext("""
            X:1
            L:1/4
            M:2/4
            K:C
            C D !fermata!|E F|
            """)
        let notes = Array(context.noteTable)

        //
        // It becomes a mark over the D, the last event before the bar line.
        //
        #expect(notes.count == 4)
        #expect(notes.allSatisfy { $0.ornamentation == nil })
        #expect(context.markTable.map(\.time) == [ScoreTime(numberValue: Number(numerator: 1, denominator: 4))])
        #expect(context.markTable.first?.mark.span == ScoreDuration(numberValue: Number(numerator: 1, denominator: 4)))
    }

    @Test
    func walk_fileHeaderShorthand_appliesToEveryTuneUnlessRedefined() throws {
        let abc = """
            U: W = !tenuto!

            X:1
            L:1/4
            K:C
            U: W = !accent!
            WC|

            X:2
            L:1/4
            K:C
            WC|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))

        #expect(tunebook.tunes.count == 2)

        let first = try walker.walk(tunebook.tunes[0], fileHeader: tunebook.fileHeader)
        let second = try walker.walk(tunebook.tunes[1], fileHeader: tunebook.fileHeader)
        let firstNote = try #require(first[0].context.noteTable.first)
        let secondNote = try #require(second[0].context.noteTable.first)

        #expect(hasFlag(firstNote.extras, .accent))
        #expect(!hasFlag(firstNote.extras, .tenuto))
        #expect(hasFlag(secondNote.extras, .tenuto))
        #expect(!hasFlag(secondNote.extras, .accent))
    }

    @Test
    func walk_hairpin_recordsItsDirectionAndSpan() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            !<(!C D!<)!E|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)
        let events = results[0].context.dynamicEvents

        #expect(events == [DynamicEvent(scoreTime: .zero, kind: .hairpin(direction: .crescendo, end: scoreTime(1, 2)))])
    }

    @Test
    func walk_inlineUserDefinedShorthand_takesEffectMidLine() throws {
        let notes = try abcNoteExtras("""
            X:1
            L:1/4
            K:C
            TC [U:T=!accent!] TD|
            """)
        let ornamented = try abcNotes("""
            X:1
            L:1/4
            K:C
            TC [U:T=!accent!] TD|
            """)

        #expect(notes.count == 2)
        #expect(ornamented[0].ornamentation?.ornament?.sign == .trill)
        #expect(hasFlag(notes[1], .accent))
        #expect(ornamented[1].ornamentation == nil)
    }

    @Test
    func walk_macroField_expandsMacroInBody() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            m:C = D
            C E|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        var pitches: [Pitch] = []

        for note in results[0].context.noteTable {
            pitches.append(note.startPitch)
        }

        #expect(pitches == ["D4", "E4"])
    }

    @Test
    func walk_multiMeasureRest_lastsThatManyMeasures() throws {
        let notes = try abcNotes("""
            X:1
            M:3/4
            L:1/4
            K:C
            Z2|C3|
            """)

        #expect(notes.map(\.attack) == [scoreTime(3, 2)])
    }

    @Test
    func walk_multiVoice_routesEachVoiceSeparately() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            V:1
            C D|
            V:2
            E F|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        #expect(results.count == 3)
        #expect(results[0].identity == nil)
        #expect(results[1].identity != nil)
        #expect(results[2].identity != nil)

        var voice1Pitches: [Pitch] = []
        var voice2Pitches: [Pitch] = []

        for note in results[1].context.noteTable {
            voice1Pitches.append(note.startPitch)
        }
        for note in results[2].context.noteTable {
            voice2Pitches.append(note.startPitch)
        }

        #expect(voice1Pitches == ["C4", "D4"])
        #expect(voice2Pitches == ["E4", "F4"])
    }

    @Test
    func walk_nestedTuplet_scalesInnerNotesByBothRatios() throws {
        let notes = try abcNotes("""
            X:1
            L:1/8
            K:C
            (3:2:5(3cdefg a|
            """)

        #expect(notes.prefix(3).allSatisfy { $0.duration == dur(1, 18) })
        #expect(notes.dropFirst(3).map(\.duration) == [dur(1, 12), dur(1, 12), dur(1, 8)])
    }

    @Test
    func walk_octaveMarks_areDropped() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            !8va(!c !8va)!d !8vb(!C !8vb)!D !15ma(!c !15ma)!d !15mb(!C !15mb)!D|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)
        let context = results[0].context

        #expect(context.noteTable.count == 8)
        #expect(context.noteTable.allSatisfy { $0.extras == nil })
        #expect(context.dynamicEvents.isEmpty)
    }

    @Test
    func walk_pedDecorations_recordSustainAtTheDecoratedNote() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            C !ped!D !ped-up!E|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)
        let sustain = results[0].context.sustainTable

        #expect(sustain.map(\.time) == [scoreTime(1, 4), scoreTime(1, 2)])
        #expect(sustain.map(\.level) == [.down, .up])
    }

    @Test
    func walk_shorthandMappedToAnnotation_isDropped() throws {
        let notes = try abcNoteExtras("""
            X:1
            L:1/4
            K:C
            U: W = "^hello"
            WC|
            """)

        #expect(notes.count == 1)
        #expect(notes[0] == nil)
    }

    @Test
    func walk_shorthandMappedToDynamic_recordsAMark() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            U: W = !ff!
            C WD|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)
        let events = results[0].context.dynamicEvents

        #expect(events.count == 1)
        #expect(events.first?.scoreTime == scoreTime(1, 4))
        #expect(events.first?.kind == .mark(.ff))
    }

    @Test
    func walk_singleVoice_returnsOneAccumulatorWithResolvedNotes() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            C D E F|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        #expect(results.count == 1)
        #expect(results[0].identity == nil)

        var pitches: [Pitch] = []

        for note in results[0].context.noteTable {
            pitches.append(note.startPitch)
        }

        #expect(pitches == ["C4", "D4", "E4", "F4"])
    }

    @Test
    func walk_slur_attachesStartAndEndFlags() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            (C D)|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        var flags: [(start: Bool, end: Bool)] = []

        for note in results[0].context.noteTable {
            flags.append((hasFlag(note.extras, .slurStart), hasFlag(note.extras, .slurEnd)))
        }

        #expect(flags.count == 2)
        #expect(flags[0] == (true, false))
        #expect(flags[1] == (false, true))
    }

    @Test
    func walk_tempoField_recordsTempoEvent() throws {
        let abc = """
            X:1
            L:1/4
            Q:1/4=120
            K:C
            C D|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        #expect(!results[0].context.tempoEvents.isEmpty)
    }

    @Test
    func walk_tieAcrossBarLine_mergesNotes() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            C-|C D|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)

        var notes: [(pitch: Pitch, duration: ScoreDuration)] = []

        for note in results[0].context.noteTable {
            notes.append((note.startPitch, note.duration))
        }

        #expect(notes.count == 2)
        #expect(notes[0].pitch == "C4")
        #expect(notes[0].duration == dur(1, 2))
        #expect(notes[1].pitch == "D4")
        #expect(notes[1].duration == dur(1, 4))
    }

    @Test
    func walk_unassignedShorthand_isDropped() throws {
        let notes = try abcNoteExtras("""
            X:1
            L:1/4
            K:C
            WC|
            """)

        #expect(notes.count == 1)
        #expect(notes[0] == nil)
    }

    @Test
    func walk_unrecognizedDecoration_recordsItsText() throws {
        let abc = """
            X:1
            L:1/4
            K:C
            !sfz!C D|
            """
        let (tunebook, _) = try ABC.BaseParser().parse(Data(abc.utf8))
        let tune = try #require(tunebook.tunes.first)

        let results = try walker.walk(tune, fileHeader: tunebook.fileHeader)
        let events = results[0].context.dynamicEvents

        #expect(events.count == 1)
        #expect(events.first?.scoreTime == .zero)
        #expect(events.first?.kind == .text("sfz"))
    }

    @Test
    func walk_userDefinedShorthand_overridesDefault() throws {
        let notes = try abcNoteExtras("""
            X:1
            L:1/4
            K:C
            U: T = !staccato!
            TC|
            """)

        #expect(notes.count == 1)
        #expect(hasFlag(notes[0], .staccato))
        #expect(try abcNotes("""
            X:1
            L:1/4
            K:C
            U: T = !staccato!
            TC|
            """).first?.ornamentation == nil)
    }

    @Test
    func walk_userDefinedShorthandNil_deassignsSymbol() throws {
        let notes = try abcNoteExtras("""
            X:1
            L:1/4
            K:C
            U: T = !nil!
            TC|
            """)

        #expect(notes.count == 1)
        #expect(notes[0] == nil)
    }
}
