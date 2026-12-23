// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing

struct MusicXMLExporterMeasuresTests {
    init() {
        self.layout = ExportLayout(part: Part(name: "", noteTable: NoteTable<ScoreTime, Pitch>()),
                                   in: standardScoreWork(parts: []))
    }

    private let layout: ExportLayout
}

// MARK: -

extension MusicXMLExporterMeasuresTests {
    @Test
    func assembleMeasures_laterMeasure_opensWithAttributesOnlyWhereTheMeterIsWritten() {
        let bars = [exportBar("4/4", start: scoreTime(0), length: dur(1)),
                    exportBar("4/4", start: scoreTime(1), length: dur(1), isMeterWritten: false),
                    exportBar("3/4", start: scoreTime(2), length: dur(3, 4))]
        let voiceBars = [[[mxlRestItem(divisions: 4)], [mxlRestItem(divisions: 4)], [mxlRestItem(divisions: 3)]]]

        let measures = MusicXML.Exporter.assembleMeasures(voiceBars: voiceBars,
                                                          layout: layout,
                                                          bars: bars,
                                                          divisions: 1,
                                                          barKeys: [:],
                                                          barTransposes: [:],
                                                          writer: nil)

        #expect(measures.map(\.number) == ["1", "2", "3"])
        #expect(measures.map { $0.items.contains { if case .attributes = $0 { true } else { false } } } == [true, false, true])
    }

    @Test
    func assembleMeasures_laterVoice_backsUpByTheVoiceBeforesAdvance() throws {
        let bars = [exportBar("4/4", start: scoreTime(0), length: dur(1))]
        let first = [mxlRestItem(divisions: 2), mxlRestItem(divisions: 2, isChord: true), mxlRestItem(divisions: 2)]
        let second = [mxlRestItem(divisions: 4)]

        let measures = MusicXML.Exporter.assembleMeasures(voiceBars: [[first], [second]],
                                                          layout: layout,
                                                          bars: bars,
                                                          divisions: 1,
                                                          barKeys: [:],
                                                          barTransposes: [:],
                                                          writer: nil)
        let backups = try #require(measures.first).items.compactMap { item -> Int? in
            guard case let .backup(backup) = item
            else { return nil }

            return backup.duration.intValue
        }

        // The chord tone doesn't move the position, so the first voice advances 4, not 6.
        #expect(backups == [4])
    }

    @Test
    func assembleMeasures_noBars_isEmpty() {
        #expect(MusicXML.Exporter.assembleMeasures(voiceBars: [[]],
                                                   layout: layout,
                                                   bars: [],
                                                   divisions: 1,
                                                   barKeys: [:],
                                                   barTransposes: [:],
                                                   writer: nil).isEmpty)
    }

    @Test
    func assembleMeasures_pickup_isAnImplicitMeasureZero() {
        let bars = [exportBar("3/4", start: scoreTime(0), length: dur(1, 4), isPickup: true),
                    exportBar("3/4", start: scoreTime(1, 4), length: dur(3, 4), isMeterWritten: false)]

        let measures = MusicXML.Exporter.assembleMeasures(voiceBars: [[[mxlRestItem(divisions: 1)], [mxlRestItem(divisions: 3)]]],
                                                          layout: layout,
                                                          bars: bars,
                                                          divisions: 1,
                                                          barKeys: [:],
                                                          barTransposes: [:],
                                                          writer: nil)

        #expect(measures.map(\.number) == ["0", "1"])
        #expect(measures.map(\.isImplicit) == [true, false])
    }
}
