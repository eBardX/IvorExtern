// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct ExportLayoutTests {
}

// MARK: -

extension ExportLayoutTests {
    @Test
    func init_clefHint_namesTheStaffsClef() {
        let part = Part(name: "Viola",
                        strands: [Strand(noteTable: quarterNotes([.c4]), extras: staffExtras(1, clef: "alto"))])

        #expect(ExportLayout(part: part, in: testWork()).clefs == ["alto"])
    }

    @Test
    func init_emptyStrand_isOneVoiceOfNoNotes() {
        let layout = ExportLayout(part: Part(name: "Rest", strands: [Strand()]), in: testWork())

        #expect(layout.staffCount == 1)
        #expect(layout.voices.count == 1)
        #expect(layout.voices.first?.noteTable.isEmpty == true)
        #expect(layout.clefs == ["treble"])
    }

    @Test
    func init_exportVoiceHints_splitAStrandIntoVoices() {
        let upper = quarterNotes([.e5, .f5], extras: Extras(elements: [Extra(name: Extra.exportVoice.name, values: [.int(1)])]))
        let lower = quarterNotes([.c5, .d5], extras: Extras(elements: [Extra(name: Extra.exportVoice.name, values: [.int(2)])]))
        var noteTable = upper

        noteTable.merge(with: lower)

        let layout = ExportLayout(part: Part(name: "Flutes", noteTable: noteTable), in: testWork())

        #expect(layout.voices.map { $0.noteTable.map(\.startPitch) } == [[.e5, .f5], [.c5, .d5]])
        #expect(layout.voices.map(\.isFirstOfStrand) == [true, false])
        #expect(layout.writesVoices)
    }

    @Test
    func init_keyboardWithoutHints_aStaffPerStrand_clefsFromPitches() {
        let layout = ExportLayout(part: unhintedPart(instrument: "Acoustic Grand Piano"), in: testWork())

        #expect(layout.staffCount == 2)
        #expect(layout.clefs == ["treble", "bass"])
        #expect(layout.voices.map(\.staff) == [1, 2])
        #expect(layout.voices.map(\.number) == [1, 2])
        #expect(layout.voices.map(\.strandIndex) == [0, 1])
    }

    @Test
    func init_lowNotes_takeTheBassClef() {
        let layout = ExportLayout(part: Part(name: "Cello", noteTable: quarterNotes([.c3, .e3])), in: testWork())

        #expect(layout.clefs == ["bass"])
    }

    @Test
    func init_otherInstrumentWithoutHints_sharesOneStaff() {
        let layout = ExportLayout(part: unhintedPart(instrument: "Flute"), in: testWork())

        #expect(layout.staffCount == 1)
        #expect(layout.voices.map(\.staff) == [1, 1])
        #expect(layout.voices.map(\.number) == [1, 2])
    }

    @Test
    func init_singleStrand_isOneStaffOfOneVoice() {
        let layout = ExportLayout(part: Part(name: "Flute", noteTable: quarterNotes([.c5, .d5])), in: testWork())

        #expect(layout.staffCount == 1)
        #expect(layout.clefs == ["treble"])
        #expect(layout.voices.count == 1)
        #expect(!layout.writesVoices)
    }

    @Test
    func init_someStaffHints_keyboardGivesTheRestStavesOfTheirOwn() {
        let piano = unhintedPart(instrument: "Acoustic Grand Piano")
        let flute = unhintedPart(instrument: "Flute")
        let strands = [Strand(noteTable: quarterNotes([.c5]), extras: staffExtras(1)), Strand(noteTable: quarterNotes([.c3]))]
        let keyboardPart = Part(name: "Piano", strands: strands, instrumentTable: piano.instrumentTable)
        let otherPart = Part(name: "Flute", strands: strands, instrumentTable: flute.instrumentTable)

        #expect(ExportLayout(part: keyboardPart, in: testWork()).voices.map(\.staff) == [1, 2])
        #expect(ExportLayout(part: otherPart, in: testWork()).voices.map(\.staff) == [1, 1])
    }

    @Test
    func init_staffHints_numberTheStavesWithoutGaps() {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c3]), extras: staffExtras(5)),
                                  Strand(noteTable: quarterNotes([.c5]), extras: staffExtras(2))])
        let layout = ExportLayout(part: part, in: testWork())

        #expect(layout.staffCount == 2)
        #expect(layout.voices.map(\.strandIndex) == [1, 0])
        #expect(layout.voices.map(\.staff) == [1, 2])
    }

    // Two strands on one staff, their notes hinted as these voices (0 for no hint).
    @Test(arguments: [([1, 2], [1, 1], [false, true]),
                      ([2, 1], [1, 1], [false, false]),
                      ([0, 0], [1, 1], [false, false]),
                      ([1, 2], [1, 2], [false, false])])
    func init_strandsSharingAStaff_hideALaterVoicesRests(voices: [Int],
                                                         staves: [Int],
                                                         expected: [Bool]) {
        let strands = zip(voices, staves).map { voice, staff in
            let extras = voice == 0 ? nil : Extras(elements: [Extra(name: Extra.exportVoice.name, values: [.int(voice)])])

            return Strand(noteTable: quarterNotes([.c5], extras: extras), extras: staffExtras(staff))
        }

        #expect(ExportLayout(part: Part(name: "P", strands: strands), in: testWork()).voices.map(\.hidesRests) == expected)
    }

    @Test
    func statingClefs_celloHighPassage_takesTheTenorClef() throws {
        #expect(try statedClefs(.cello, [.c5, .d5, .e5]) == ["tenor"])
        #expect(try statedClefs(.cello, [.c3, .d3, .e3]) == ["bass"])
        #expect(try statedClefs(.cello, [.c6, .d6, .e6]) == ["treble"])
    }

    @Test
    func statingClefs_clefHint_wins() throws {
        let work = try transposingWork([(0, .viola)], keys: [(0, 0)], pitches: [.c4])
        var part = try #require(standardScoreParts(of: work)?.first)

        part.modifyStrand(part.strandIDs[0]) { $0.extras = staffExtras(1, clef: "bass") }

        let stated = ExportLayout.statingClefs(of: part, in: work)

        #expect(stated.strands.map { stringValue($0.extras, .exportClef) } == ["bass"])
    }

    @Test
    func statingClefs_emptyStaff_takesTheFirstClef() throws {
        #expect(try statedClefs(.viola, []) == ["alto"])
    }

    @Test
    func statingClefs_instrumentWithoutClefs_isLeftAlone() {
        let part = Part(name: "Vanilla", noteTable: quarterNotes([.c3]))

        let stated = ExportLayout.statingClefs(of: part, in: testWork())

        #expect(stated.strands.map { stringValue($0.extras, .exportClef) } == [nil])
    }

    @Test
    func statingClefs_moreStavesThanClefs_repeatsTheLastClef() throws {
        let work = try transposingWork([(0, .piano)], keys: [(0, 0)], pitches: [.c5])
        let instrumentTable = try #require(standardScoreParts(of: work)?.first).instrumentTable
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5])),
                                  Strand(noteTable: quarterNotes([.c3])),
                                  Strand()],
                        instrumentTable: instrumentTable)
        let stated = ExportLayout.statingClefs(of: part, in: work)

        #expect(stated.strands.map { stringValue($0.extras, .exportClef) } == ["treble", "bass", "bass"])
    }

    @Test
    func statingClefs_noClefSuitsMost_takesTheOneThatSuitsTheMost() throws {
        // Treble suits the two highest; alto none.
        #expect(try statedClefs(.viola, [.c8, .d8, .e8, .a5, .b5]) == ["treble"])
    }

    @Test
    func statingClefs_oneStaffHinted_statesOnlyTheOther() throws {
        let work = try transposingWork([(0, .piano)], keys: [(0, 0)], pitches: [.c5])
        let instrumentTable = try #require(standardScoreParts(of: work)?.first).instrumentTable
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5]), extras: staffExtras(1, clef: "alto")),
                                  Strand(noteTable: quarterNotes([.c3]), extras: staffExtras(2))],
                        instrumentTable: instrumentTable)
        let stated = ExportLayout.statingClefs(of: part, in: work)

        #expect(stated.strands.map { stringValue($0.extras, .exportClef) } == ["alto", "bass"])
    }

    @Test
    func statingClefs_piano_landsOnTrebleAndBass() throws {
        let work = try transposingWork([(0, .piano)], keys: [(0, 0)], pitches: [.c5])
        let instrumentTable = try #require(standardScoreParts(of: work)?.first).instrumentTable
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5, .e5])),
                                  Strand(noteTable: quarterNotes([.c4, .d4, .e4]))],
                        instrumentTable: instrumentTable)
        let stated = ExportLayout.statingClefs(of: part, in: work)

        #expect(stated.strands.map { stringValue($0.extras, .exportClef) } == ["treble", "bass"])
    }

    @Test
    func statingClefs_sharedStaff_hintsEveryStrandAndKeepsItsExtras() throws {
        let work = try transposingWork([(0, .viola)], keys: [(0, 0)], pitches: [.c4])
        let instrumentTable = try #require(standardScoreParts(of: work)?.first).instrumentTable
        let part = Part(name: "Violas",
                        strands: [Strand(noteTable: quarterNotes([.e4]), extras: staffExtras(1)),
                                  Strand(noteTable: quarterNotes([.c4]), extras: staffExtras(1))],
                        instrumentTable: instrumentTable)
        let stated = ExportLayout.statingClefs(of: part, in: work)

        #expect(stated.strands.map { stringValue($0.extras, .exportClef) } == ["alto", "alto"])
        #expect(stated.strands.map { intValue($0.extras, .exportStaff) } == [1, 1])
    }

    @Test
    func statingClefs_tenorVoice_readsAtSoundingPitch() throws {
        let work = try transposingWork([(0, .tenor)], keys: [(0, 0)], pitches: [.c4, .g4])
        let part = try #require(standardScoreParts(of: work)?.first)
        let stated = ExportLayout.statingClefs(of: part, in: work)

        #expect(stated.strands.map { stringValue($0.extras, .exportClef) } == ["treble8vb"])
        #expect(try WrittenPart(stated, in: work).part.mergedNoteTable.map(\.startPitch) == [.c4, .g4])
    }

    @Test
    func statingClefs_viola_judgesEachClef() throws {
        #expect(try statedClefs(.viola, [.c4, .d4, .e4]) == ["alto"])
        #expect(try statedClefs(.viola, [.a5, .c6, .e6]) == ["treble"])
    }

    @Test
    func statingClefs_writtenPitch_decides() throws {
        // A horn's concert F3–A3 is written C4–E4, which suits the treble clef.
        #expect(try statedClefs(.hornInF, [.f3, .g3, .a3]) == ["treble"])
        #expect(try statedClefs(.hornInF, [.c2, .d2, .e2]) == ["bass"])
    }

    @Test
    func voiceParts_firstVoiceTakesThePartsNamePanAndPedals() {
        let part = Part(name: "Piano",
                        strands: [Strand(name: "RH", noteTable: quarterNotes([.c5]), extras: staffExtras(1)),
                                  Strand(name: "LH", noteTable: quarterNotes([.c3]), extras: staffExtras(2))],
                        pedals: [.sustain: scoreSustainTable([(.zero, .down), (scoreTime(1, 4), .up)])])

        let voiceParts = ExportLayout(part: part, in: testWork()).voiceParts(of: part)

        #expect(voiceParts.map(\.name) == ["Piano", "LH"])
        #expect(voiceParts.map { $0.mergedNoteTable.map(\.startPitch) } == [[.c5], [.c3]])
        #expect(voiceParts[0].pedals[.sustain]?.count == 2)
        #expect(voiceParts[1].pedals.isEmpty)
    }

    @Test
    func voiceParts_harpPedals_goToTheLastVoice() throws {
        let part = try Part(name: "Harp",
                            strands: [Strand(noteTable: quarterNotes([.c5]), extras: staffExtras(1)),
                                      Strand(noteTable: quarterNotes([.c3]), extras: staffExtras(2))],
                            harpPedals: harpPedalTable(changes: [(.zero, "")]))
        let voiceParts = ExportLayout(part: part, in: testWork()).voiceParts(of: part)

        #expect(voiceParts.map(\.harpPedals.count) == [0, 1])
    }

    @Test
    func voiceParts_strandsOwnDynamics_goToItsFirstVoice() {
        var partDynamics = DynamicMap<ScoreTime>()
        var ownDynamics = DynamicMap<ScoreTime>()

        partDynamics.insert(time: .zero, dynamic: .f)
        ownDynamics.insert(time: .zero, dynamic: .p)

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5]), dynamicMap: ownDynamics, extras: staffExtras(1)),
                                  Strand(noteTable: quarterNotes([.c3]), extras: staffExtras(2))],
                        dynamicMap: partDynamics)
        let voiceParts = ExportLayout(part: part, in: testWork()).voiceParts(of: part)

        #expect(voiceParts.map { $0.dynamicMap.map(\.dynamic) } == [[.p], [.f]])
    }

    // A strand of four lines, after `strandsBefore` strands of one voice each on its staff.
    @Test(arguments: [(0, "C5 | G4 | E4 | C3"),
                      (1, "C3 E4 G4 C5"),
                      (4, "C3 E4 G4 C5")])
    func voices_overlappingLines_shareTheStaffsFour(strandsBefore: Int,
                                                    expected: String) throws {
        let others = try (0..<strandsBefore).map { _ in
            try Strand(noteTable: exportVoiceNotes("C5 0 4"), extras: staffExtras(1))
        }
        let strand = try Strand(noteTable: exportVoiceNotes("C3 0 16, E4 1 15, G4 2 14, C5 3 13"), extras: staffExtras(1))
        let part = Part(name: "", strands: others + [strand])
        let voices = ExportLayout(part: part, in: testWork()).voices.filter { $0.strandIndex == strandsBefore }

        #expect(voices.map { $0.noteTable.map(\.startPitch).sorted().map { $0.stringValue(ascii: true) }.joined(separator: " ") }
            .joined(separator: " | ") == expected)
    }

    @Test
    func writesVoices_severalStaves() {
        #expect(ExportLayout(part: unhintedPart(instrument: "Acoustic Grand Piano"), in: testWork()).writesVoices)
    }
}
