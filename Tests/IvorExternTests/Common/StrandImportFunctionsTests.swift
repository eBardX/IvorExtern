// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct StrandImportFunctionsTests {
}

// MARK: -

extension StrandImportFunctionsTests {
    @Test
    func addingNoteExtra_addsItToEveryNote() {
        let noteTable = addingNoteExtra(Extra(name: Extra.exportVoice.name, values: [.int(2)]),
                                        to: quarterNotes([.c4, .d4]))

        #expect(noteTable.map { intValue($0.extras, .exportVoice) } == [2, 2])
    }

    @Test
    func addingNoteExtra_keepsTheNotesOtherExtras() {
        let noteTable = addingNoteExtra(Extra(name: Extra.exportVoice.name, values: [.int(2)]),
                                        to: quarterNotes([.c4], extras: staffExtras(1)))

        #expect(noteTable.map { intValue($0.extras, .exportStaff) } == [1])
        #expect(noteTable.map { intValue($0.extras, .exportVoice) } == [2])
    }

    @Test
    func collapsedDynamicMaps_differingStrandMap_isKept() {
        let collapsed = collapsedDynamicMaps(partMap: dynamicMap(.f),
                                             strandMaps: [nil, dynamicMap(.p)])

        #expect(collapsed.partMap.map(\.dynamic) == [.f])
        #expect(collapsed.strandMaps.map { $0?.map(\.dynamic) } == [nil, [.p]])
    }

    @Test
    func collapsedDynamicMaps_emptyPartMap_takesTheFirstStrandMap() {
        let collapsed = collapsedDynamicMaps(partMap: DynamicMap<ScoreTime>(),
                                             strandMaps: [dynamicMap(.p), nil])

        #expect(collapsed.partMap.map(\.dynamic) == [.p])
        #expect(collapsed.strandMaps.map { $0 == nil } == [true, true])
    }

    @Test
    func collapsedDynamicMaps_oneStrand_givesItsMapToThePart() {
        let collapsed = collapsedDynamicMaps(partMap: dynamicMap(.f),
                                             strandMaps: [dynamicMap(.p)])

        #expect(collapsed.partMap.map(\.dynamic) == [.p])
        #expect(collapsed.strandMaps.count == 1)
        #expect(collapsed.strandMaps[0] == nil)
    }

    @Test
    func collapsedDynamicMaps_sameEntriesAsThePart_isDropped() {
        let collapsed = collapsedDynamicMaps(partMap: dynamicMap(.f),
                                             strandMaps: [dynamicMap(.f), dynamicMap(.f)])

        #expect(collapsed.strandMaps.map { $0 == nil } == [true, true])
    }

    @Test
    func droppingEmptyStrands_removesThem() throws {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c4])), Strand()])
        let work = Work(name: "W",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let parts = try #require(standardScoreParts(of: droppingEmptyStrands(work)))

        #expect(parts.map(\.strands.count) == [1])
    }

    @Test
    func hasSameEntries_dynamicMaps() {
        #expect(hasSameEntries(dynamicMap(.f), dynamicMap(.f)))
        #expect(!hasSameEntries(dynamicMap(.f), dynamicMap(.p)))
        #expect(!hasSameEntries(dynamicMap(.f), DynamicMap<ScoreTime>()))
    }

    @Test
    func hasSameEntries_instrumentTables() {
        #expect(hasSameEntries(violinTable(), violinTable()))
        #expect(!hasSameEntries(violinTable(), InstrumentTable<ScoreTime>()))
    }

    @Test
    func joinedVoiceParts_oneStaff_givesAStrandPerVoice_withItsVoiceNumber() {
        let voices = [Part(name: "Flute 1", noteTable: quarterNotes([.e5])),
                      Part(name: "Flute 2", noteTable: quarterNotes([.c5]))]
        let part = joinedVoiceParts(voices,
                                    staves: [[0, 1]],
                                    clefs: [nil, nil],
                                    strandsFromVoices: false)

        #expect(part.name == "Flute 1")
        #expect(part.strands.map(\.name) == ["Flute 1", "Flute 2"])
        #expect(part.strands.map { intValue($0.extras, .exportStaff) } == [1, 1])
        #expect(part.strands.map { $0.noteTable.map { intValue($0.extras, .exportVoice) } } == [[1], [2]])
    }

    @Test
    func joinedVoiceParts_severalStaves_givesAStrandPerStaff() {
        let voices = [Part(name: "Piano", noteTable: quarterNotes([.e5])),
                      Part(name: "Alto", noteTable: quarterNotes([.c5])),
                      Part(name: "LH", noteTable: quarterNotes([.c3]))]
        let part = joinedVoiceParts(voices,
                                    staves: [[0, 1], [2]],
                                    clefs: [nil, nil, "bass"],
                                    strandsFromVoices: false)

        #expect(part.name == "Piano")
        #expect(part.strands.count == 2)
        #expect(part.strands.map(\.name) == ["", "LH"])
        #expect(part.strands.map { intValue($0.extras, .exportStaff) } == [1, 2])
        #expect(part.strands.map { stringValue($0.extras, .exportClef) } == [nil, "bass"])
        #expect(part.strands[0].noteTable.map(\.startPitch).sorted() == [.c5, .e5])
    }

    @Test
    func joinedVoiceParts_strandNames_nameTheStrands() {
        let voices = [Part(name: "S", noteTable: quarterNotes([.e5])),
                      Part(name: "A", noteTable: quarterNotes([.c5]))]
        let part = joinedVoiceParts(voices,
                                    staves: [[0, 1]],
                                    clefs: [nil, nil],
                                    strandNames: ["Soprano", "Alto"],
                                    strandsFromVoices: false)

        #expect(part.strands.map(\.name) == ["Soprano", "Alto"])
    }

    @Test
    func joinedVoiceParts_strandsFromVoices_givesAStrandPerVoice() {
        let voices = [Part(name: "Piano", noteTable: quarterNotes([.e5])),
                      Part(name: "Alto", noteTable: quarterNotes([.c5])),
                      Part(name: "LH", noteTable: quarterNotes([.c3]))]
        let part = joinedVoiceParts(voices,
                                    staves: [[0, 1], [2]],
                                    clefs: [nil, nil, nil],
                                    strandsFromVoices: true)

        #expect(part.strands.map { $0.noteTable.map(\.startPitch) } == [[.e5], [.c5], [.c3]])
        #expect(part.strands.map { intValue($0.extras, .exportStaff) } == [1, 1, 2])
    }

    @Test
    func joinedVoiceParts_voiceWithItsOwnInstrument_keepsItsTable() {
        let voices = [Part(name: "Keys", noteTable: quarterNotes([.e5])),
                      Part(name: "Keys", noteTable: quarterNotes([.c3]), instrumentTable: violinTable())]
        let part = joinedVoiceParts(voices,
                                    staves: [[0], [1]],
                                    clefs: [nil, nil],
                                    strandsFromVoices: false)

        #expect(part.strands[0].instrumentTable == nil)
        #expect(part.strands[1].instrumentTable?.map(\.instrumentID) == [instrumentID("Violin")])
    }

    @Test
    func mergedMarkTables_keepsOneCopyOfCoincidingMarks() {
        var upper = MarkTable<ScoreTime>()
        var lower = MarkTable<ScoreTime>()

        upper.insert(time: scoreTime(1, 2), mark: .caesura(nil))
        lower.insert(time: scoreTime(1, 2), mark: .caesura(nil))
        lower.insert(time: scoreTime(1), mark: .caesura(nil))

        let merged = mergedMarkTables([upper, lower])

        #expect(merged.map(\.time) == [scoreTime(1, 2), scoreTime(1)])
    }
}
