// © 2026 John Gary Pusey (see LICENSE.md)

import IvorABC
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing

// Harp pedals and muffles, which ABC has no sign for, written as text annotations below the
// staff, and the sustain pedal written as `!ped!`/`!ped-up!` decorations.
struct ABCExporterPedalsTests {
}

// MARK: -

extension ABCExporterPedalsTests {
    @Test
    func convert_harpPedals_twoStaves_onlyOnTheLastVoice() throws {
        let work = try harpWork(harpPedalTable([(.zero, "---|----")]), twoStaves: true)
        let tune = try ABC.Exporter().convert(work)
        var voiceAnnotations: [[String]] = []

        for entry in tune.body {
            switch entry {
            case .field(.voice):
                voiceAnnotations.append([])

            case let .symbols(symbols):
                for case let .annotation(annotation) in symbols {
                    voiceAnnotations[voiceAnnotations.count - 1].append(annotation.text)
                }

            default:
                break
            }
        }

        #expect(voiceAnnotations == [[], ["D♮ C♮ B♮ | E♮ F♮ G♮ A♮"]])
    }

    @Test
    func convert_harpPedalsAndMuffles_areAnnotationsBelowTheStaff() throws {
        var work = try harpWork(harpPedalTable([(.zero, "---|----"), (beat(1, 2), "-v-|----")]))

        _ = try work.modifyPart(work.partIDs[0], as: Part<BeatTime, Pitch>.self) {
            $0.harpMuffles.insert(time: beat(1, 4), muffle: .bassWire)
        }

        let written = try annotations(in: ABC.Exporter().convert(work))

        #expect(written.map(\.text) == ["D♮ C♮ B♮ | E♮ F♮ G♮ A♮", "damp bass", "C♯"])
        #expect(written.allSatisfy { $0.placement == .below })
    }

    @Test
    func convert_noHarpPedals_writesNoAnnotations() throws {
        #expect(try annotations(in: ABC.Exporter().convert(harpWork(HarpPedalTable()))).isEmpty)
    }

    @Test
    func harpAnnotations_noHarpPedalsOrMuffles_isEmpty() {
        let part = Part<BeatTime, Pitch>(name: "Harp", noteTable: NoteTable())

        #expect(ABC.Exporter.harpAnnotations(part, keyTable: KeyTable()).isEmpty)
    }

    @Test
    func harpAnnotationSymbols_laterEntries_waitForTheirTime() {
        let harpAnnotations: [(time: BeatTime, lines: [String])] = [(.zero, ["a"]), (beat(1, 2), ["b"])]
        var index = 0

        let symbols = ABC.Exporter.harpAnnotationSymbols(harpAnnotations,
                                                         through: beat(1, 4),
                                                         index: &index)

        #expect(symbols.count == 1)
        #expect(index == 1)
    }

    @Test
    func harpAnnotationSymbols_noneDue_leavesIndex() {
        let harpAnnotations: [(time: BeatTime, lines: [String])] = [(.zero, ["a"]), (beat(1, 2), ["b"])]
        var index = 2

        let symbols = ABC.Exporter.harpAnnotationSymbols(harpAnnotations,
                                                         through: beat(1),
                                                         index: &index)

        #expect(symbols.isEmpty)
        #expect(index == 2)
    }

    @Test
    func harpAnnotationSymbols_throughStart_writesEachLineBelowTheStaff() {
        let harpAnnotations: [(time: BeatTime, lines: [String])] = [(.zero, ["a"]),
                                                                    (beat(1, 2), ["b", "c"]),
                                                                    (beat(1), ["d"])]
        var index = 0

        let symbols = ABC.Exporter.harpAnnotationSymbols(harpAnnotations,
                                                         through: beat(1, 2),
                                                         index: &index)
        let annotations: [ABCAnnotation] = symbols.compactMap { symbol in
            guard case let .annotation(annotation) = symbol
            else { return nil }

            return annotation
        }

        #expect(annotations.map(\.text) == ["a", "b", "c"])
        #expect(annotations.allSatisfy { $0.placement == .below })
        #expect(index == 2)
    }

    @Test
    func pedalDecorations_downThenUp() {
        var sustain = PedalTable<BeatTime>()

        sustain.insert(time: .zero, level: .down)
        sustain.insert(time: beat(1, 2), level: .up)

        let decorations = ABC.Exporter.pedalDecorations(sustain)

        #expect(decorations.map(\.0) == [.zero, beat(1, 2)])
        #expect(decorations.map(\.1.name.stringValue) == ["ped", "ped-up"])
    }

    @Test
    func pedalDecorations_nilTable_isEmpty() {
        #expect(ABC.Exporter.pedalDecorations(nil).isEmpty)
    }

    @Test
    func pedalDecorations_repedal_isPedUpThenPed() {
        var sustain = PedalTable<BeatTime>()

        sustain.insert(time: .zero, level: .down)
        sustain.insert(time: beat(1, 4), level: .up)
        sustain.insert(time: beat(1, 4), level: .down)

        let decorations = ABC.Exporter.pedalDecorations(sustain)

        #expect(decorations.map(\.0) == [.zero, beat(1, 4), beat(1, 4)])
        #expect(decorations.map(\.1.name.stringValue) == ["ped", "ped-up", "ped"])
    }

    @Test
    func pedalSymbols_writesThoseDueAndMovesPastThem() {
        var sustain = PedalTable<BeatTime>()

        sustain.insert(time: .zero, level: .down)
        sustain.insert(time: beat(1, 4), level: .up)
        sustain.insert(time: beat(1, 2), level: .down)

        let decorations = ABC.Exporter.pedalDecorations(sustain)
        var index = 0

        #expect(ABC.Exporter.pedalSymbols(decorations, through: beat(1, 4), index: &index) == decorations.prefix(2).map { .decoration($0.1) })
        #expect(index == 2)
        #expect(ABC.Exporter.pedalSymbols(decorations, through: beat(3, 8), index: &index).isEmpty)
        #expect(index == 2)
        #expect(ABC.Exporter.pedalSymbols(decorations, through: beat(1), index: &index) == [.decoration(decorations[2].1)])
        #expect(index == 3)
        #expect(ABC.Exporter.pedalSymbols(decorations, through: beat(2), index: &index).isEmpty)
    }
}
