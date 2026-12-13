// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct MusicXMLExporterDirectionsTests {
}

// MARK: -

extension MusicXMLExporterDirectionsTests {
    @Test
    func makeSoundDirection_wrapsTheSoundBehindEmptyWords() {
        let sound = MXLSound(group: [MXLSound.Group(instrumentChange: MXLInstrumentChange(id: "P1-I2"))])
        let direction = MusicXML.Exporter.makeSoundDirection(sound)

        #expect(direction.sound?.group.first?.instrumentChange?.id == "P1-I2")
        #expect(direction.kind.count == 1)

        if case let .words(words)? = direction.kind.first?.content {
            #expect(words.value.isEmpty)
        } else {
            Issue.record("Expected an empty <words>")
        }
    }

    @Test
    func voiceDirections_first_carriesTheLastPanOfEachStep() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: BeatTime(0), pan: .left)
        panMap.insert(time: BeatTime(1), pan: .left)
        panMap.insert(time: BeatTime(1), pan: .right)

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5, .d5, .e5, .f5, .g5]), panMap: panMap)
        let layout = ExportLayout(part: part, in: testWork())
        let voice = try #require(layout.voices.first)
        let directions = MusicXML.Exporter.voiceDirections(part,
                                                           voice: voice,
                                                           isFirst: true,
                                                           partInstruments: noPartInstruments(),
                                                           hiddenPedals: [],
                                                           keyTimes: [],
                                                           layout: layout)

        #expect(directions.map(\.0) == [BeatTime(0), BeatTime(1)])
        #expect(directions.compactMap(\.1.sound?.pan) == [-90, 90])
    }

    @Test
    func voiceDirections_firstOfStrand_carriesInstrumentChanges() throws {
        let part = Part(name: "Flute", noteTable: quarterNotes([.c5, .d5, .e5, .f5, .g5]))
        let layout = ExportLayout(part: part, in: testWork())
        let voice = try #require(layout.voices.first)
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1"),
                                                                                   (time: BeatTime(1), id: "P1-I2")]])
        let directions = MusicXML.Exporter.voiceDirections(part,
                                                           voice: voice,
                                                           isFirst: false,
                                                           partInstruments: partInstruments,
                                                           hiddenPedals: [],
                                                           keyTimes: [],
                                                           layout: layout)

        #expect(directions.map(\.0) == [BeatTime(1)])
        #expect(directions.first?.1.sound?.group.first?.instrumentChange?.id == "P1-I2")
    }

    @Test
    func voiceDirections_notFirst_omitsThePartsDirections() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: BeatTime(0), pan: .right)

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5]), panMap: panMap)
        let layout = ExportLayout(part: part, in: testWork())
        let voice = try #require(layout.voices.first)
        let directions = MusicXML.Exporter.voiceDirections(part,
                                                           voice: voice,
                                                           isFirst: false,
                                                           partInstruments: noPartInstruments(),
                                                           hiddenPedals: [],
                                                           keyTimes: [],
                                                           layout: layout)

        #expect(directions.isEmpty)
    }

    @Test
    func voiceDirections_panAndChange_areInTimeOrder() throws {
        var panMap = PanMap<BeatTime>()

        panMap.insert(time: BeatTime(0), pan: .left)
        panMap.insert(time: BeatTime(2), pan: .right)

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5, .d5, .e5, .f5, .g5]), panMap: panMap)
        let layout = ExportLayout(part: part, in: testWork())
        let voice = try #require(layout.voices.first)
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1"),
                                                                                   (time: BeatTime(1), id: "P1-I2")]])
        let directions = MusicXML.Exporter.voiceDirections(part,
                                                           voice: voice,
                                                           isFirst: true,
                                                           partInstruments: partInstruments,
                                                           hiddenPedals: [],
                                                           keyTimes: [],
                                                           layout: layout)

        #expect(directions.map(\.0) == [BeatTime(0), BeatTime(1), BeatTime(2)])
    }
}
