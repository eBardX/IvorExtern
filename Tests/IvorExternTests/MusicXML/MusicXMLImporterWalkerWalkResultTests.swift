// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing

struct MusicXMLImporterWalkerWalkResultTests {
}

// MARK: -

extension MusicXMLImporterWalkerWalkResultTests {
    @Test
    func init_storesProperties() throws {
        let scorePart = MXLScorePart(id: "P1",
                                     name: MXLPartName(value: "Violin",
                                                       text: .init()))
        let voice = MusicXML.Voice(id: "1",
                                   noteTable: NoteTable<BeatTime, Pitch>())
        let part = MusicXML.Part(part: scorePart,
                                 voices: [voice])
        let dynamicEvent = MusicXML.Importer.Context.DynamicEvent(beatTime: .zero,
                                                                  dynamic: .mf,
                                                                  kind: .step)

        let result = try MusicXML.Importer.Walker.WalkResult(barlines: [(beatTime: .zero, meter: .free, extras: nil)],
                                                             directionDynamicEvents: [dynamicEvent],
                                                             harpMuffleEvents: [(beatTime: .zero, muffle: .bassWire)],
                                                             harpPedalEvents: [(beatTime: .zero,
                                                                                changes: HarpPedals.Changes([.c: .sharp]),
                                                                                isDiagram: true)],
                                                             instrumentChangeEvents: [(beatTime: .zero, id: "P1-I2")],
                                                             keyEvents: [(beatTime: .zero, key: key(2, .major))],
                                                             panEvents: [(beatTime: .zero, pan: .center)],
                                                             part: part,
                                                             pedalEvents: [(beatTime: .zero, pedal: .sustain, level: .down)],
                                                             tempoEvents: [(beatTime: .zero, tempo: .default)],
                                                             transpositionEvents: [(beatTime: .zero,
                                                                                    transpose: MXLTranspose.Content(chromatic: -2))],
                                                             warningCounts: [.droppedNonArpeggiate: 1])

        #expect(result.barlines.map(\.meter) == [.free])
        #expect(result.directionDynamicEvents.map(\.kind) == [.step])
        #expect(result.harpMuffleEvents.map(\.muffle) == [.bassWire])
        #expect(result.harpPedalEvents.map(\.changes) == [HarpPedals.Changes([.c: .sharp])])
        #expect(result.instrumentChangeEvents.map(\.id) == ["P1-I2"])
        #expect(try result.keyEvents.map(\.key) == [key(2, .major)])
        #expect(result.panEvents.map(\.pan) == [.center])
        #expect(result.part.part == scorePart)
        #expect(result.pedalEvents.map(\.pedal) == [.sustain])
        #expect(result.tempoEvents.map(\.tempo) == [.default])
        #expect(result.transpositionEvents.map(\.transpose.chromatic) == [-2])
        #expect(result.warningCounts == [.droppedNonArpeggiate: 1])
    }
}
