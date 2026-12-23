// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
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
    func makeInnerDirectionItems_dynamicsInsideANote_keepTheirTimes() throws {
        var dynamicMap = DynamicMap<ScoreTime>()

        for (time, level) in [(scoreTime(0), 0.3), (scoreTime(1, 4), 0.5), (scoreTime(5, 8), 0.8)] {
            try dynamicMap.insert(time: time, dynamic: #require(Dynamic(numberValue: Number(level))))
        }

        let work = try standardScoreWork(parts: [Part(name: "P", noteTable: exportVoiceNotes("C5 0 16, C5 16 16"), dynamicMap: dynamicMap)])
        let score = try MusicXML.Exporter().convert(work)
        let readPart = try #require(musicXMLImportedParts(writeMusicXML(work)).first)

        #expect(mxlNoteValues(score.parts.flatMap(\.measures).flatMap(\.items)) == ["whole", "whole"])
        #expect(readPart.dynamicMap.map(\.time) == [scoreTime(0), scoreTime(1, 4), scoreTime(5, 8)])
    }

    // The `<forward>` to the pedal's time adds no voice, whether or not it names its own.
    @Test(arguments: [true, false])
    func makeInnerDirectionItems_inAPartOfTwoVoices_addsNoVoice(namesVoice: Bool) throws {
        var table = PedalTable<ScoreTime>()

        table.insert(time: scoreTime(1, 2), level: .down)

        let part = try Part(name: "P", noteTable: exportVoiceNotes("C5 0 16, C4 4 12"), pedals: [.sustain: table])
        let text = try writeMusicXML(standardScoreWork(parts: [part]))
        let forward = /(<forward>\s*<duration>\d+<\/duration>)\s*<voice>1<\/voice>/

        #expect(text.contains(forward))

        let readPart = try #require(musicXMLImportedParts(namesVoice ? text : text.replacing(forward) { $0.output.1 }).first)

        #expect(readPart.strands.count == 2)
        #expect(readPart.pedals[.sustain]?.map(\.time) == [scoreTime(1, 2)])
    }

    // The pedal comes up one tick before the bar line, during the last note or rest.
    @Test(arguments: [("C5 0 4, D5 4 12, C5 16 16", ["quarter", "half.", "whole"]),
                      ("C5 0 12, C5 16 16", ["half.", "rest quarter", "whole"])])
    func makeInnerDirectionItems_pedalUpBeforeTheBarLine_cutsNothing(notes: String,
                                                                     expected: [String]) throws {
        var table = PedalTable<ScoreTime>()

        table.insert(time: .zero, level: .down)
        table.insert(time: scoreTime(1_919, 1_920), level: .up)

        let part = try Part(name: "P", noteTable: exportVoiceNotes(notes), pedals: [.sustain: table])
        let work = standardScoreWork(parts: [part])
        let score = try MusicXML.Exporter().convert(work)
        let readPart = try #require(musicXMLImportedParts(writeMusicXML(work)).first)

        #expect(mxlNoteValues(score.parts.flatMap(\.measures).flatMap(\.items)) == expected)
        #expect(readPart.pedals[.sustain]?.map(\.time) == [.zero, scoreTime(1_919, 1_920)])
        expectNoteTablesMatch(readPart.mergedNoteTable, part.mergedNoteTable)
    }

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
        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: .left)
        panMap.insert(time: ScoreTime(1), pan: .left)
        panMap.insert(time: ScoreTime(1), pan: .right)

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

        #expect(directions.map(\.0) == [ScoreTime(0), ScoreTime(1)])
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
                                                                                   (time: ScoreTime(1), id: "P1-I2")]])
        let directions = MusicXML.Exporter.voiceDirections(part,
                                                           voice: voice,
                                                           isFirst: false,
                                                           partInstruments: partInstruments,
                                                           hiddenPedals: [],
                                                           keyTimes: [],
                                                           layout: layout)

        #expect(directions.map(\.0) == [ScoreTime(1)])
        #expect(directions.first?.1.sound?.group.first?.instrumentChange?.id == "P1-I2")
    }

    @Test
    func voiceDirections_notFirst_omitsThePartsDirections() throws {
        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: .right)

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
        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: .left)
        panMap.insert(time: ScoreTime(2), pan: .right)

        let part = Part(name: "Flute", noteTable: quarterNotes([.c5, .d5, .e5, .f5, .g5]), panMap: panMap)
        let layout = ExportLayout(part: part, in: testWork())
        let voice = try #require(layout.voices.first)
        let partInstruments = MusicXML.Exporter.PartInstruments(firstID: "P1-I1",
                                                                midiInstruments: [:],
                                                                strandTimelines: [[(time: .zero, id: "P1-I1"),
                                                                                   (time: ScoreTime(1), id: "P1-I2")]])
        let directions = MusicXML.Exporter.voiceDirections(part,
                                                           voice: voice,
                                                           isFirst: true,
                                                           partInstruments: partInstruments,
                                                           hiddenPedals: [],
                                                           keyTimes: [],
                                                           layout: layout)

        #expect(directions.map(\.0) == [ScoreTime(0), ScoreTime(1), ScoreTime(2)])
    }
}
