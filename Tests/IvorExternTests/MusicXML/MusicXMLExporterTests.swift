// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

struct MusicXMLExporterTests {
}

// MARK: -

extension MusicXMLExporterTests {
    // A 4/4 bar of eighths is beamed in two fours by default, and in four pairs with the option.
    @Test
    func convert_beamsEighthsInPairs_beginsABeamEachQuarter() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        for index in 0..<8 {
            table.insert(attack: scoreTime(index, 8), duration: dur(1, 8), pitch: "C5")
        }

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let fours = try MusicXML.Exporter().convert(work)
        let pairs = try MusicXML.Exporter().convert(work, options: ExportOptions(beamsEighthsInPairs: true))

        #expect(notes(in: fours).count { $0.beam.first?.value == .begin } == 2)
        #expect(notes(in: pairs).count { $0.beam.first?.value == .begin } == 4)
    }

    @Test
    func convert_chainedRamps_stopOneWedgeBeforeTheNext() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: "D4")

        let part = Part(name: "", noteTable: table, dynamicMap: makeDynamicMap([(0, .p), (1, .f), (2, .p)]))
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))

        #expect(wedges(in: score).map(\.kind) == [.crescendo, .stop, .diminuendo, .stop])
        #expect(dynamicsItems(in: score) == [.p, .f, .p])
    }

    @Test
    func convert_chordGrouping_differingDurationsSplitAndTie() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        // Both written in one voice.
        let extras = Extras(elements: [Extra(name: Extra.exportVoice.name, values: [.int(1)])])

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4", extras: extras)
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "E4", extras: extras)

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)
        let notes = pitchedNotes(in: score)

        // A C4–E4 chord with only the E4 tied, into an E4 of its own.
        #expect(notes.map(isChord) == [false, true, false])
        #expect(notes.map(ties) == [[], [.start], [.stop]])
    }

    @Test
    func convert_chordGrouping_sameStartAndDurationGroupIntoChord() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)
        let notes = pitchedNotes(in: score)

        #expect(notes.count == 2)
        #expect(!isChord(notes[0]))
        #expect(isChord(notes[1]))
    }

    @Test
    func convert_coincidentDynamicPair_emitsMark() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0), dynamic: .p)
        dynamicMap.insert(time: ScoreTime(0), dynamic: .ff)

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let marks = dynamicsItems(in: score)

        #expect(marks.contains(.ff))
        #expect(wedges(in: score).isEmpty)
    }

    @Test
    func convert_distinctTimeDynamicPair_emitsWedge() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(3), pitch: "C4")
        table.insert(attack: ScoreTime(3), duration: ScoreDuration(1), pitch: "D4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0), dynamic: .p)
        dynamicMap.insert(time: ScoreTime(3), dynamic: .f)

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let wedges = wedges(in: score)

        #expect(wedges.contains { $0.kind == .crescendo })
        #expect(wedges.contains { $0.kind == .stop })

        // Both endpoints are also written as explicit `<dynamics>` marks,
        // since a wedge alone carries no target level.
        let marks = dynamicsItems(in: score)

        #expect(marks.contains(.p))
        #expect(marks.contains(.f))
    }

    @Test
    func convert_dottedQuarterTempo_writesMetronomeAndQuarterNoteSound() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: .zero, tempo: tempo("3/8=67"))

        let work = Work(name: "Test",
                        content: .standardScore([Part(name: "", noteTable: NoteTable())], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try MusicXML.Exporter().convert(work)
        let metronome = try #require(directions(in: score).compactMap(extractMetronome).first)

        #expect(metronome.content == .beatUnit(MXLBeatUnit(beatUnit: .quarter, dot: 1),
                                               tied: [],
                                               content: .perMinute(MXLPerMinute(value: "67"))))
        // ♩. = 67 is ♩ = 100.5.
        #expect(sounds(in: score).compactMap(\.tempo) == [100.5])
    }

    @Test
    func convert_dynamicAtTheEnd_writesItsMarkAndWedgeStop() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(4), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0), dynamic: .p)
        dynamicMap.insert(time: ScoreTime(4), dynamic: .f)

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))

        #expect(wedges(in: score).map(\.kind) == [.crescendo, .stop])
        #expect(dynamicsItems(in: score).contains(.f))
    }

    @Test
    func convert_dynamicMarkExtra_emitsFixedCaseItem() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0),
                          dynamic: .mp,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("sfz")])]))

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let marks = dynamicsItems(in: score)

        #expect(marks.contains(.sfz))
    }

    @Test
    func convert_dynamicMarkExtra_freeText_emitsOtherDynamics() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var dynamicMap = DynamicMap<ScoreTime>()

        dynamicMap.insert(time: ScoreTime(0),
                          dynamic: .mp,
                          extras: Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string("poco f")])]))

        let part = Part(name: "", noteTable: table, dynamicMap: dynamicMap)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let marks = dynamicsItems(in: score)

        #expect(marks.contains(.otherDynamics(MXLOtherText(value: "poco f"))))
    }

    @Test
    func convert_emptyStrand_keepsItsStaffWithRests() throws {
        var lowerExtras = Extras(elements: [Extra(name: Extra.exportStaff.name, values: [.int(2)])])
        var upper = NoteTable<ScoreTime, Pitch>()

        upper.insert(attack: .zero, duration: dur(1), pitch: .e5)
        lowerExtras = Extras(elements: lowerExtras.elements + [Extra(name: Extra.exportClef.name, values: [.string("bass")])])

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: upper, extras: Extras(elements: [Extra(name: Extra.exportStaff.name, values: [.int(1)])])),
                                  Strand(extras: lowerExtras)])
        let score = try MusicXML.Exporter().convert(fourFourWork(part))
        let lowerNotes = notes(in: score).filter { $0.staff?.uintValue == 2 }

        #expect(musicXMLFirstAttributes(score)?.staves == 2)
        #expect(!lowerNotes.isEmpty)
        #expect(lowerNotes.allSatisfy { note in
            guard case let .regularNote(fullNote, _, _) = note.content,
                  case .rest = fullNote.content
            else { return false }

            return true
        })
    }

    @Test
    func convert_emptyWork_producesNoParts() throws {
        let work = standardScoreWork(parts: [])
        let score = try MusicXML.Exporter().convert(work)

        #expect(score.parts.isEmpty)
    }

    @Test
    func convert_firstMeasure_carriesDivisionsAttributes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)
        let firstMeasure = try #require(score.parts.first?.measures.first)
        let attributes = firstMeasure.items.compactMap { item -> MXLAttributes? in
            guard case let .attributes(attributes) = item
            else { return nil }

            return attributes
        }

        #expect(attributes.count == 1)
        #expect(attributes.first?.divisions != nil)
    }

    @Test
    func convert_freeMeter_writesSenzaMisura() throws {
        let table = try meterTable(summary: ["0 4/4", "1 free", "3 3/4"])

        #expect(try musicXMLExportedMeasures(table, length: dur(7, 2)) == ["1 4/4", "2 free", "3 3/4"])
    }

    @Test
    func convert_glissandoNote_exportsAtStartPitch() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), startPitch: "C4", endPitch: "G4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)
        let pitch = try #require(notes(in: score).compactMap(pitch).first)

        #expect(pitch.step == .c)
    }

    @Test
    func convert_halfLevel_writesSoundPercent() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: Pedal.Level(Number(numerator: 1, denominator: 2)))
        sustain.insert(time: scoreTime(1, 2), level: .up)

        let directions = try musicXMLExportedPedalDirections([.sustain: sustain])

        #expect(directions.map(\.marks) == [[.start], [.stop]])
        #expect(directions.map(\.damper) == [.number(50), .no])
    }

    @Test
    func convert_harpMuffles_goBelowTheLastStaff() throws {
        var work = harpWork(HarpPedalTable(), twoStaves: true)

        _ = try work.modifyPart(work.partIDs[0], as: Part<ScoreTime, Pitch>.self) {
            $0.harpMuffles.insert(time: scoreTime(1, 2), muffle: .all)
        }

        let muffles = try directions(in: MusicXML.Exporter().convert(work)).filter { convertToHarpMuffle($0) != nil }

        #expect(muffles.map { $0.staff?.uintValue } == [2])
        #expect(muffles.map(\.placement) == [.below])
    }

    @Test
    func convert_harpPedals_betweenNotes_keepTheirTime() throws {
        let table = try harpPedalTable([(.zero, "---|----"), (scoreTime(1, 3), "-v-|----")])
        let reimported = try onlyMusicXMLPart(writeMusicXML(harpWork(table)))

        #expect(harpPedalSummary(reimported.harpPedals) == harpPedalSummary(table))
    }

    @Test
    func convert_harpPedals_none_writesNothing() throws {
        let score = try MusicXML.Exporter().convert(harpWork(HarpPedalTable()))

        #expect(harpPedalDirections(in: score).isEmpty)
    }

    @Test
    func convert_harpPedals_oneStaff_writesNoStaff() throws {
        let table = try harpPedalTable([(.zero, "---|----")])
        let score = try MusicXML.Exporter().convert(harpWork(table))

        #expect(harpPedalDirections(in: score).map(\.staff) == [nil])
    }

    @Test
    func convert_harpPedals_twoStaves_goBelowTheSecond() throws {
        let table = try harpPedalTable([(.zero, "---|----"), (scoreTime(1, 2), "-v-|----")])
        let score = try MusicXML.Exporter().convert(harpWork(table, twoStaves: true))
        let harpDirections = harpPedalDirections(in: score)

        #expect(harpDirections.count == 2)
        #expect(harpDirections.map { $0.staff?.uintValue } == [2, 2])
        #expect(harpDirections.allSatisfy { $0.placement == .below })
    }

    @Test
    func convert_importedMarksThatArentTheirLevel_keepsTheMarks() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>P</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <direction>
                    <direction-type><dynamics><p/></dynamics></direction-type>
                    <sound dynamics="54"/>
                  </direction>
                  <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note>
                  <direction>
                    <direction-type><dynamics><f/></dynamics></direction-type>
                    <sound dynamics="98"/>
                  </direction>
                  <note><pitch><step>D</step><octave>4</octave></pitch><duration>1</duration></note>
                  <direction>
                    <direction-type><dynamics><sf/></dynamics></direction-type>
                    <sound dynamics="112"/>
                  </direction>
                  <note><pitch><step>E</step><octave>4</octave></pitch><duration>1</duration></note>
                  <direction><direction-type><dynamics><fp/></dynamics></direction-type></direction>
                  <note><pitch><step>F</step><octave>4</octave></pitch><duration>1</duration></note>
                </measure>
              </part>
            </score-partwise>
            """
        let wrapper = FileWrapper(regularFileWithContents: Data(musicXML.utf8))
        let works = try MusicXML.Importer().read(from: wrapper, as: .musicXML)
        let work = try #require(works.first)
        let score = try MusicXML.Exporter().convert(work)

        #expect(dynamicsItems(in: score) == [.p, .f, .sf, .fp])
    }

    @Test
    func convert_instrumentTable_midiChannelAndBankExtras_emitMidiChannelAndBank() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0),
                               instrumentID: instrumentID("Acoustic Grand Piano", program: 1, bank: 130))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable, extras: channelExtras(3))
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let scorePart = try #require(score.partList.items.compactMap { item -> MusicXML.ScorePart? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart
        }.first)

        #expect(scorePart.group2.first?.midiInstrument?.midiChannel?.uintValue == 3)
        // `<midi-bank>` numbers from 1.
        #expect(scorePart.group2.first?.midiInstrument?.midiBank?.uintValue == 131)
    }

    @Test
    func convert_instrumentTable_recognizedName_emitsMidiProgram() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Acoustic Grand Piano"))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let scorePart = try #require(score.partList.items.compactMap { item -> MusicXML.ScorePart? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart
        }.first)

        #expect(scorePart.instrument.first?.name == "Acoustic Grand Piano")
        #expect(scorePart.group2.first?.midiInstrument?.midiProgram?.uintValue == 1)
    }

    @Test
    func convert_instrumentTable_recognizedPercussionName_emitsMidiUnpitched() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Acoustic Snare"))

        let part = Part(name: "Drums", noteTable: table, instrumentTable: instrumentTable)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let scorePart = try #require(score.partList.items.compactMap { item -> MusicXML.ScorePart? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart
        }.first)

        #expect(scorePart.instrument.first?.name == "Acoustic Snare")
        #expect(scorePart.group2.first?.midiInstrument?.midiUnpitched?.uintValue == 39)
        #expect(scorePart.group2.first?.midiInstrument?.midiProgram == nil)
    }

    @Test
    func convert_instrumentTable_unrecognizedName_omitsMidiProgram() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Kazoo Ensemble"))

        let part = Part(name: "", noteTable: table, instrumentTable: instrumentTable)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let scorePart = try #require(score.partList.items.compactMap { item -> MusicXML.ScorePart? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart
        }.first)

        #expect(scorePart.instrument.first?.name == "Kazoo Ensemble")
        #expect(scorePart.group2.isEmpty)
    }

    @Test
    func convert_irregularTempoUnit_restatesTheMetronomeInQuarterNotes() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: .zero, tempo: tempo("5/8=40"))

        let work = Work(name: "Test",
                        content: .standardScore([Part(name: "", noteTable: NoteTable())], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try MusicXML.Exporter().convert(work)
        let metronome = try #require(directions(in: score).compactMap(extractMetronome).first)

        #expect(metronome.content == .beatUnit(MXLBeatUnit(beatUnit: .quarter, dot: 0),
                                               tied: [],
                                               content: .perMinute(MXLPerMinute(value: "100"))))
    }

    @Test
    func convert_legatoAndPortamento_areDropped() throws {
        var table = PedalTable<ScoreTime>()

        table.insert(time: 0, level: .down)

        #expect(try musicXMLExportedPedalDirections([.legato: table, .portamento: table]).isEmpty)
    }

    @Test
    func convert_meterChangeAndRestart_writeTimeOnlyWhereTheMeterChanges() throws {
        let table = try meterTable(summary: ["0 4/4", "1 3/4", "3/2 3/4"])

        #expect(try musicXMLExportedMeasures(table, length: dur(9, 4)) == ["1 4/4", "2 3/4", "3"])
    }

    @Test
    func convert_meterless_writesWholeNoteMeasuresOfCommonTime() throws {
        #expect(try musicXMLExportedMeasures(MeterTable(), length: dur(5, 2)) == ["1 4/4", "2", "3"])
    }

    @Test
    func convert_meterStartsLate_writesAPickupBeforeIt() throws {
        let table = try meterTable(summary: ["1 3/4"])

        #expect(try musicXMLExportedMeasures(table, length: dur(7, 4)) == ["0 implicit 3/4", "1", "2"])
    }

    @Test
    func convert_midiChannelExtraWithoutInstrumentTable_emitsMidiInstrumentWithoutProgram() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let part = Part(name: "", noteTable: table, extras: channelExtras(5))
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let scorePart = try #require(score.partList.items.compactMap { item -> MusicXML.ScorePart? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart
        }.first)

        #expect(scorePart.group2.first?.midiInstrument?.midiChannel?.uintValue == 5)
        #expect(scorePart.group2.first?.midiInstrument?.midiProgram == nil)
    }

    @Test
    func convert_multiPart_emitsOnePartPerPart() throws {
        var table1 = NoteTable<ScoreTime, Pitch>()

        table1.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var table2 = NoteTable<ScoreTime, Pitch>()

        table2.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "G4")

        let parts = [Part(name: "Lead", noteTable: table1), Part(name: "Bass", noteTable: table2)]
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: parts))
        let names = score.partList.items.compactMap { item -> String? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart.name.value
        }

        #expect(score.parts.count == 2)
        #expect(names == ["Lead", "Bass"])
    }

    @Test
    func convert_negativeMidiExtras_writeNoneOfThem() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: .zero, duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Kazoo Ensemble"),
                               extras: Extras(elements: [Extra(name: Extra.midiUnpitched.name, values: [.int(-1)])]))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable, extras: channelExtras(-1))
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let scorePart = try #require(score.partList.items.compactMap { item -> MusicXML.ScorePart? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart
        }.first)

        #expect(scorePart.group2.isEmpty)
    }

    @Test
    func convert_noteCrossingBarline_splitsIntoTiedSegments() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(3), duration: ScoreDuration(2), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)
        let notes = pitchedNotes(in: score)
        let ties = notes.flatMap(ties)

        #expect(notes.count == 2)
        #expect(notes.allSatisfy { pitch($0)?.step == .c })
        #expect(ties.contains(.start))
        #expect(ties.contains(.stop))
    }

    @Test
    func convert_panMap_emitsSoundPan() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: .right)

        let part = Part(name: "", noteTable: table, panMap: panMap)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))
        let sound = try #require(sounds(in: score).first { $0.pan != nil })

        #expect(sound.pan == 90)
    }

    @Test
    func convert_panStep_emitsOnlyTheNewPan() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(4), duration: ScoreDuration(1), pitch: "D4")

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: .left)
        panMap.insert(time: ScoreTime(4), pan: .left)
        panMap.insert(time: ScoreTime(4), pan: .right)

        let part = Part(name: "", noteTable: table, panMap: panMap)
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [part]))

        #expect(sounds(in: score).compactMap(\.pan) == [-90, 90])
    }

    @Test
    func convert_pickup_isAnImplicitMeasureZero() throws {
        let table = try meterTable(summary: ["pickup 1/4", "0 3/4"])

        #expect(try musicXMLExportedMeasures(table, length: dur(7, 4)) == ["0 implicit 3/4", "1", "2"])
    }

    @Test
    func convert_releaseVelocityExtra_emitsEndDynamicsOnLastSegmentOnly() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(3),
                     duration: ScoreDuration(2),
                     pitch: "C4",
                     extras: Extras(elements: [Extra(name: Extra.releaseVelocity.name, values: [.int(40)])]))

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)
        let notes = pitchedNotes(in: score)

        // 40 / 90 = 44.444…%, rounded to two decimal places.
        #expect(notes.map(\.endDynamics) == [nil, 44.44])
        #expect(notes.allSatisfy { $0.dynamics == nil })
    }

    @Test
    func convert_repedal_writesChange() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: .down)
        sustain.insert(time: scoreTime(1, 4), level: .up)
        sustain.insert(time: scoreTime(1, 4), level: .down)
        sustain.insert(time: scoreTime(1, 2), level: .up)

        let directions = try musicXMLExportedPedalDirections([.sustain: sustain])

        #expect(directions.map(\.marks) == [[.start], [.change], [.stop]])
        #expect(directions.allSatisfy { $0.damper == nil })
    }

    @Test(arguments: [(Fixtures.pianoMusicXML, 2, 2),
                      (Fixtures.organMusicXML, 3, 3),
                      (Fixtures.flutesMusicXML, 1, 2),
                      (Fixtures.fugueMusicXML, 2, 3)])
    func convert_roundTrip_keepsTheScorePartStavesClefsAndVoices(musicXML: String,
                                                                 staves: Int,
                                                                 voices: Int) throws {
        let original = try onlyMusicXMLPart(musicXML)
        let score = try MusicXML.Exporter().convert(fourFourWork(original))
        let attributes = try #require(musicXMLFirstAttributes(score))
        let voiceIDs = Set(notes(in: score).compactMap(\.voice?.voice))
        let backups = items(in: score).filter { if case .backup = $0 { true } else { false } }
        let reimported = try onlyMusicXMLPart(writeMusicXML(fourFourWork(original)))

        #expect(score.parts.count == 1)
        #expect((attributes.staves ?? 1) == staves)
        #expect(attributes.clef.count == staves)
        #expect((attributes.partSymbol != nil) == (staves > 1))
        #expect(voiceIDs.count == voices)
        #expect(backups.count == voices - 1)
        #expect(reimported.strands.count == original.strands.count)
        #expect(reimported.strands.map { intValue($0.extras, .exportStaff) } == original.strands.map { intValue($0.extras, .exportStaff) })
        #expect(reimported.strands.map { stringValue($0.extras, .exportClef) } == original.strands.map { stringValue($0.extras, .exportClef) })
        #expect(reimported.strands.map { $0.noteTable.map(\.startPitch) } == original.strands.map { $0.noteTable.map(\.startPitch) })
        #expect(reimported.strands.map { $0.noteTable.map { intValue($0.extras, .exportVoice) } }
            == original.strands.map { $0.noteTable.map { intValue($0.extras, .exportVoice) } })
        #expect(reimported.pedals.mapValues { $0.map(\.level) } == original.pedals.mapValues { $0.map(\.level) })
        #expect(reimported.pedals.mapValues { $0.map(\.time) } == original.pedals.mapValues { $0.map(\.time) })
    }

    @Test
    func convert_roundTrip_ownDynamicsStayOnTheirStaff() throws {
        let original = try onlyMusicXMLPart(Fixtures.pianoMusicXML(lowerDynamic: "f"))
        let reimported = try onlyMusicXMLPart(writeMusicXML(fourFourWork(original)))

        #expect(reimported.dynamicMap.map(\.dynamic) == [.p])
        #expect(reimported.strands[0].dynamicMap == nil)
        #expect(reimported.strands[1].dynamicMap?[.zero] == .f)
    }

    @Test
    func convert_severalStaves_writesPedalsOnce() throws {
        let score = try MusicXML.Exporter().convert(fourFourWork(onlyMusicXMLPart(Fixtures.organMusicXML)))
        let pedalDirections = items(in: score).filter { item in
            guard case let .direction(direction) = item
            else { return false }

            return direction.kind.contains { if case .pedal = $0.content { true } else { false } }
        }

        #expect(pedalDirections.count == 2)
    }

    @Test
    func convert_shortFinalMeasure_isRestFilled() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: dur(1, 4), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)

        #expect(notes(in: score).contains { note -> Bool in
            guard case let .regularNote(fullNote, _, _) = note.content,
                  case .rest = fullNote.content
            else { return false }

            return true
        })
    }

    @Test
    func convert_singleNote_emitsNoteSymbol() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let score = try MusicXML.Exporter().convert(work)
        let pitch = try #require(notes(in: score).compactMap(pitch).first)

        #expect(pitch.step == .c)
        #expect(pitch.alter == nil)
        #expect(pitch.octave.uintValue == 4)
    }

    @Test
    func convert_softPedal_writesSoundOnly() throws {
        var soft = PedalTable<ScoreTime>()

        soft.insert(time: 0, level: .down)
        soft.insert(time: scoreTime(1, 2), level: .up)

        let directions = try musicXMLExportedPedalDirections([.soft: soft])

        #expect(directions.map(\.marks) == [[], []])
        #expect(directions.map(\.soft) == [.yes, .no])
    }

    @Test
    func convert_sostenuto_usesItsOwnNumber() throws {
        var sustain = PedalTable<ScoreTime>()
        var sostenuto = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: .down)
        sostenuto.insert(time: scoreTime(1, 4), level: .down)
        sustain.insert(time: scoreTime(1, 2), level: .up)
        sostenuto.insert(time: scoreTime(3, 4), level: .up)

        let pedals = try musicXMLExportedPedalDirections([.sostenuto: sostenuto, .sustain: sustain]).flatMap(\.pedals)

        #expect(pedals.map(\.kind) == [.start, .sostenuto, .stop, .stop])
        #expect(pedals.map { $0.number?.uintValue } == [nil, 2, nil, 2])
    }

    @Test
    func convert_tempoMap_emitsTempoDirection() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0), tempo: Tempo(144))

        // MusicXML has no header separate from its parts — a `<sound tempo>`
        // has to live inside a `<direction>` inside a part, so at least one
        // part (even an empty one) is required for the tempo to have
        // anywhere to attach.
        let work = Work(name: "Test",
                        content: .standardScore([Part(name: "", noteTable: NoteTable())], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let score = try MusicXML.Exporter().convert(work)
        let tempo = try #require(sounds(in: score).compactMap(\.tempo).first)

        #expect(tempo == 144)
    }

    @Test
    func convert_threshold_halfIsDown() throws {
        var sustain = PedalTable<ScoreTime>()

        sustain.insert(time: 0, level: Pedal.Level(Number(numerator: 63, denominator: 127)))
        sustain.insert(time: scoreTime(1, 4), level: Pedal.Level(Number(numerator: 64, denominator: 127)))

        #expect(try musicXMLExportedPedalDirections([.sustain: sustain]).map(\.marks) == [[], [.start]])
    }

    @Test
    func convert_wallTimeContent_throwsUnsupportedTimeBasis() {
        let work = Work(name: "Test",
                        content: .standardWall([], KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: MusicXML.Error.self) {
            try MusicXML.Exporter().convert(work)
        }
    }

    @Test
    func convert_withoutHints_keyboardGetsAStaffPerStrand_clefsFromPitches() throws {
        let score = try MusicXML.Exporter().convert(fourFourWork(unhintedPart(instrument: "Acoustic Grand Piano")))
        let attributes = try #require(musicXMLFirstAttributes(score))

        #expect(attributes.staves == 2)
        #expect(attributes.partSymbol?.value == .brace)
        #expect(attributes.clef.map(\.content.sign) == [.g, .f])
        #expect(notes(in: score).compactMap(\.staff?.uintValue) == [1, 2])
    }

    @Test
    func convert_withoutHints_otherInstrumentsShareOneStaff() throws {
        let score = try MusicXML.Exporter().convert(fourFourWork(unhintedPart(instrument: "Flute")))
        let attributes = try #require(musicXMLFirstAttributes(score))

        #expect(attributes.staves == nil)
        #expect(attributes.clef.count == 1)
        #expect(notes(in: score).compactMap(\.voice?.voice) == ["1", "2"])
    }

    @Test
    func convert_wrongPitchNotation_throwsUnsupportedPitchNotation() {
        let work = Work(name: "Test",
                        content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        #expect(throws: MusicXML.Error.self) {
            try MusicXML.Exporter().convert(work)
        }
    }

    @Test
    func export_bFlatClarinet_writesTransposeKeyAndWrittenPitch() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4, .g4])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLTransposes(in: score) == ["-1 -2 0"])
        #expect(musicXMLKeyFifths(in: score) == [2])
        #expect(musicXMLWrittenPitches(in: score) == ["D4", "A4"])
    }

    @Test
    func export_concertKeyNeedingTheEnharmonicMove() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 5)], pitches: ["B4", "F#4"])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLKeyFifths(in: score) == [-5])
        #expect(musicXMLWrittenPitches(in: score) == ["Db5", "Ab4"])
    }

    @Test
    func export_guitar_writesAnOctaveChange() throws {
        let work = try transposingWork([(0, .guitar)], keys: [(0, 1)], pitches: [.c4])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLTransposes(in: score) == ["0 0 -1"])
        #expect(musicXMLKeyFifths(in: score) == [1])
        #expect(musicXMLWrittenPitches(in: score) == ["C5"])
    }

    @Test
    func export_hornInF() throws {
        let work = try transposingWork([(0, .hornInF)], keys: [(0, 0)], pitches: [.c4])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLTransposes(in: score) == ["-4 -7 0"])
        #expect(musicXMLKeyFifths(in: score) == [1])
        #expect(musicXMLWrittenPitches(in: score) == ["G4"])
    }

    @Test
    func export_instrumentSound() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [], pitches: [.c4])
        let score = try MusicXML.Exporter().convert(work)
        let sounds = score.partList.items.compactMap { item -> String? in
            guard case let .scorePart(scorePart) = item
            else { return nil }

            return scorePart.instrument.first?.virtualInstrumentData.instrumentSound
        }

        #expect(sounds == ["wind.reed.clarinet.bflat"])
    }

    @Test
    func export_keyChangeDuringTransposition() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0), (1, 2)], pitches: [.c4, .c4, .c4, .c4, .d4])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLTransposes(in: score) == ["-1 -2 0"])
        #expect(musicXMLKeyFifths(in: score) == [2, 4])
        #expect(musicXMLWrittenPitches(in: score).last == "E4")
    }

    @Test
    func export_midBarTranspositionChange_getsAttributesOfItsOwn() throws {
        let work = try transposingWork([(0, .clarinetInBFlat), (1, .clarinetInA)],
                                       keys: [(0, 0)],
                                       pitches: Array(repeating: .c4, count: 8),
                                       plainMeter: "8/4")
        let score = try MusicXML.Exporter().convert(work)

        #expect(score.parts.first?.measures.count == 1)
        #expect(musicXMLTransposes(in: score) == ["-1 -2 0", "-2 -3 0"])
        #expect(musicXMLWrittenPitches(in: score) == Array(repeating: "D4", count: 4) + Array(repeating: "Eb4", count: 4))
    }

    @Test
    func export_midPartChange_bFlatToA() throws {
        let work = try transposingWork([(0, .clarinetInBFlat), (1, .clarinetInA)], keys: [(0, 0)], pitches: [.c4, .c4, .c4, .c4, .c4])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLTransposes(in: score) == ["-1 -2 0", "-2 -3 0"])
        #expect(musicXMLKeyFifths(in: score) == [2, -3])
        #expect(musicXMLWrittenPitches(in: score) == ["D4", "D4", "D4", "D4", "Eb4"])
    }

    @Test
    func export_nonTransposingPart_writesNoTranspose() throws {
        let work = try transposingWork([(0, .flute)], keys: [(0, 0)], pitches: [.c4])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLTransposes(in: score).isEmpty)
        #expect(musicXMLKeyFifths(in: score) == [0])
        #expect(musicXMLWrittenPitches(in: score) == ["C4"])
    }

    @Test
    func export_returnToConcert_writesAZeroTranspose() throws {
        let work = try transposingWork([(0, .clarinetInBFlat), (1, .flute)], keys: [(0, 0)], pitches: [.c4, .c4, .c4, .c4, .c4])
        let score = try MusicXML.Exporter().convert(work)

        #expect(musicXMLTransposes(in: score) == ["-1 -2 0", "0 0 0"])
        #expect(musicXMLKeyFifths(in: score) == [2, 0])
        #expect(musicXMLWrittenPitches(in: score).last == "C4")
    }

    @Test
    func export_strandWithADifferentTransposition_warns() throws {
        var work = try transposingWork([(0, .flute)], keys: [(0, 0)], pitches: [.c4])
        let clarinetID = try work.addInstrument(InstrumentCatalog.Entry.clarinetInBFlat.instrument())
        let partID = try #require(work.partIDs.first)

        try work.modifyPart(partID, as: Part<ScoreTime, Pitch>.self) { part in
            var table = InstrumentTable<ScoreTime>()

            table.insert(time: .zero, instrumentID: clarinetID)
            part.modifyStrand(part.strands[0].strandID) { $0.instrumentTable = table }
        }

        let warnings = WarningCollector()
        let score = try MusicXML.Exporter().convert(work, warnings: warnings)

        #expect(musicXMLWrittenPitches(in: score) == ["C4"])
        #expect(warnings.warnings.map(\.kind) == [.mismatchedStrandTransposition])
    }

    @Test
    func export_tenorWithoutHints_writesItsClefAtSoundingPitch() throws {
        let work = try transposingWork([(0, .tenor)], keys: [(0, 0)], pitches: [.c4])
        let score = try MusicXML.Exporter().convert(work)
        let attributes = try #require(musicXMLFirstAttributes(score))

        #expect(attributes.clef.map(\.content) == [convertToMusicXMLClef("treble8vb")])
        #expect(musicXMLTransposes(in: score).isEmpty)
        #expect(musicXMLWrittenPitches(in: score) == ["C4"])
    }

    @Test
    func export_unwritablePitch_throws() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4, "B9"])

        #expect {
            _ = try writeMusicXML(work)
        } throws: { error in
            guard case let .convertFailure(cause) = error as? MusicXML.Error,
                  case .unrepresentablePitch = cause as? MusicXML.Error
            else { return false }

            return true
        }
    }

    @Test
    func export_violaWithoutHints_writesTheAltoClef() throws {
        let work = try transposingWork([(0, .viola)], keys: [(0, 0)], pitches: [.c4])
        let attributes = try #require(musicXMLFirstAttributes(MusicXML.Exporter().convert(work)))

        #expect(attributes.clef.map(\.content) == [convertToMusicXMLClef("alto")])
    }

    @Test
    func roundTrip_articulationAndSlur_preservesFlags() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0),
                     duration: ScoreDuration(1),
                     pitch: "C4",
                     extras: Extras(elements: [Extra(name: Extra.accent.name, values: []),
                                               Extra(name: Extra.slurStart.name, values: [.string("1")])]))
        table.insert(attack: ScoreTime(1),
                     duration: ScoreDuration(1),
                     pitch: "D4",
                     extras: Extras(elements: [Extra(name: Extra.slurEnd.name, values: [.string("1")])]))

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Articulation",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        var flags: [(accent: Bool, slurStart: String?, slurEnd: String?)] = []

        for note in recoveredPart.mergedNoteTable {
            flags.append((hasFlag(note.extras, .accent), stringValue(note.extras, .slurStart), stringValue(note.extras, .slurEnd)))
        }

        #expect(flags.count == 2)
        #expect(flags[0].accent)
        #expect(flags[0].slurStart == "1")
        #expect(flags[1].slurEnd == "1")
    }

    @Test
    func roundTrip_chord_preservesSimultaneousNotes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "E4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "G4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Chord",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_commonTimeSymbol_isKept() throws {
        let extras = Extras(elements: [Extra(name: Extra.meterSymbol.name,
                                             values: [.string("common")])])
        let table = try meterTable([(.zero, "4/4")], extras: extras)
        let recovered = try roundTrip(meteredStandardWork(table, length: dur(2)),
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)

        #expect(meterSummary(recovered.meterTable) == ["0 4/4"])
        #expect(recovered.meterTable?.first?.extras == extras)
    }

    @Test
    func roundTrip_compressed_preservesNotes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Compressed",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .mxl)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_info_preservesWork() throws {
        let work = sampleMusicXMLWork()
        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try namedStandardPart(recovered, "Flute")
        let entry = try #require(recoveredPart.instrumentTable.first)
        var expected = work.info

        // `movement number` and `work number` come back first, since they
        // have elements of their own ahead of `<identification>`.
        expected.remarks = expected.remarks.filter { $0.label == "work number" } + expected.remarks.filter { $0.label != "work number" }

        // IvorMXL collapses the whitespace in an element's text, line
        // breaks included.
        expected.rights = [RightsNotice(text: "© 1998 Acme Line two", scope: .music)].compactMap(\.self)

        #expect(recovered.info == expected)

        // The part's name, "Flute", matches the catalog on the way back in.
        #expect(instrument(entry.instrumentID, in: recovered) == Instrument(copying: .flute, name: "Flauto 1", shortName: "Fl. 1"))
    }

    @Test
    func roundTrip_instrumentTable_preservesRecognizedName() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0), instrumentID: instrumentID("Acoustic Grand Piano"))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "Instrument",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        #expect(instrumentNames(recoveredPart.instrumentTable, in: recovered).contains("Acoustic Grand Piano"))
    }

    @Test
    func roundTrip_keepsSoundingPitchesTranspositionsAndCatalogIDs() throws {
        let work = try transposingWork([(0, .clarinetInBFlat), (1, .clarinetInA), (2, .flute)],
                                       keys: [(0, 5)],
                                       pitches: ["B4", "C#5", "A#4", "D#5", "B4", "F#4", "G#4", "E4", "B3"])
        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let original = try #require(standardScoreParts(of: work)?.first)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        #expect(part.strands[0].noteTable.map(\.startPitch) == original.strands[0].noteTable.map(\.startPitch))
        #expect(try recovered.scoreKeyTable?.map(\.key) == [key(5, nil)])

        let times: [ScoreTime] = [.zero, ScoreTime.zero + .quarter * 4, ScoreTime.zero + .quarter * 8]

        for time in times {
            #expect(recovered.transposition(in: part, at: time) == work.transposition(in: original, at: time))
        }

        //
        // MusicXML declares only a part's first instrument, so only it comes back as a catalog
        // copy; the later ones keep their transpositions under its name.
        //
        #expect(recovered.instrument(in: part, at: .zero).origin?.catalogID == "clarinet-in-b-flat")
    }

    @Test(arguments: [["0 6/8"],
                      ["0 3/4+3/8", "9/4 3+2/8+1/4"],
                      ["0 2+2+3/8"],
                      ["0 5/8"],
                      ["0 4/3"],
                      ["0 6/12"],
                      ["0 4/4", "1 4/3", "7/3 3/4"],
                      ["pickup 1/4", "0 3/4"],
                      ["pickup 1/4", "0 4/4", "1/4 3/4"],
                      ["0 4/4", "7/4 4/4"],
                      ["0 4/4", "1 3/4", "3/2 3/4"],
                      ["0 4/4", "1 free", "3 3/4"],
                      ["0 free"]])
    func roundTrip_meterTable_isKept(_ summary: [String]) throws {
        let table = try meterTable(summary: summary)
        let recovered = try roundTrip(meteredStandardWork(table, length: dur(4)),
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)

        #expect(meterSummary(recovered.meterTable) == summary)
    }

    @Test
    func roundTrip_midiInstrumentExtras_preservesExactValues() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: ScoreTime(0),
                               instrumentID: instrumentID("Acoustic Grand Piano", program: 1),
                               extras: Extras(elements: [Extra(name: Extra.midiUnpitched.name, values: [.int(38)])]))

        let part = Part(name: "Piano", noteTable: table, instrumentTable: instrumentTable)
        let work = Work(name: "InstrumentExtras",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        var program: Int?
        var unpitched: Int?

        for entry in recoveredPart.instrumentTable {
            program = instrument(entry.instrumentID, in: recovered).profile.defaultProgram?.program
            unpitched = intValue(entry.extras, .midiUnpitched)
        }

        #expect(program == 1)
        #expect(unpitched == 38)
    }

    @Test
    func roundTrip_multiPart_preservesEachPartsNotesAndNames() throws {
        var table1 = NoteTable<ScoreTime, Pitch>()

        table1.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var table2 = NoteTable<ScoreTime, Pitch>()

        table2.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "G3")

        let parts = [Part(name: "Lead", noteTable: table1), Part(name: "Bass", noteTable: table2)]
        let work = Work(name: "MultiPart",
                        content: .standardScore(parts, TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredParts = try #require(standardScoreParts(of: recovered))

        #expect(recoveredParts.count == 2)

        let lead = try #require(recoveredParts.first { $0.name == "Lead" })
        let bass = try #require(recoveredParts.first { $0.name == "Bass" })

        expectNoteTablesMatch(lead.mergedNoteTable, table1)
        expectNoteTablesMatch(bass.mergedNoteTable, table2)
    }

    @Test
    func roundTrip_noteCrossingBarline_preservesTotalDuration() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(3), duration: ScoreDuration(2), pitch: "C4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Tie",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        // The tied halves recombine on import into a single note spanning
        // the original attack and duration — barring is a synthesized
        // export-side detail, not part of the model.
        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_notes_preservesAttackDurationAndPitch() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(2), pitch: "E4")
        table.insert(attack: ScoreTime(3), duration: ScoreDuration(1), pitch: "G4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Notes",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    @Test
    func roundTrip_notesAcrossShortBars_keepTheirTimes() throws {
        let table = try meterTable(summary: ["pickup 1/4", "0 3/4", "5/4 3/4"])
        let work = meteredStandardWork(table, length: dur(5, 2))
        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let notes = try notes(in: #require(standardScoreParts(of: recovered)?.first))

        #expect(notes.map(\.attack) == [.zero])
        #expect(notes.map(\.duration) == [dur(5, 2)])
    }

    @Test
    func roundTrip_overlappingNotes_keepANoteUnderAHeldNote() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "C4")
        table.insert(attack: ScoreTime(1), duration: ScoreDuration(1), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(part.mergedNoteTable, table)
    }

    @Test
    func roundTrip_overlappingNotes_keepTheirTimes() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")
        table.insert(attack: ScoreTime(0), duration: ScoreDuration(2), pitch: "E4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let part = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(part.mergedNoteTable, table)
    }

    @Test(arguments: OverlapCase.allCases)
    func roundTrip_overlappingNotes_splitAndTie(_ overlap: OverlapCase) throws {
        let work = try overlap.work()
        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)

        try expectNoteTablesMatch(#require(standardScoreParts(of: recovered)?.first).mergedNoteTable,
                                  #require(standardScoreParts(of: work)?.first).mergedNoteTable)
    }

    // MusicXML declares elevation once per part, so it applies to every
    // pan change in that part, not just the first.

    @Test
    func roundTrip_panMap_appliesVerticalToEveryEntry() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(8), pitch: "C4")

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: Pan(horizontal: -90, vertical: 30))
        panMap.insert(time: ScoreTime(4), pan: Pan(horizontal: 90, vertical: 30))

        let part = Part(name: "Piano", noteTable: table, panMap: panMap)
        let work = Work(name: "Elevation",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)
        var verticals: [Pan.Angle] = []

        for entry in recoveredPart.panMap {
            verticals.append(entry.pan.vertical)
        }

        #expect(!verticals.isEmpty)
        #expect(verticals.allSatisfy { $0 == 30 })
        #expect(recoveredPart.panMap[ScoreTime(4)] == Pan(horizontal: 90, vertical: 30))
    }

    @Test
    func roundTrip_panMap_preservesHardRight() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: .right)

        let part = Part(name: "Piano", noteTable: table, panMap: panMap)
        let work = Work(name: "Pan",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        #expect(recoveredPart.panMap[ScoreTime(0)] == .right)
    }

    @Test
    func roundTrip_panMap_preservesHorizontalBeyondHardRight() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: Pan(horizontal: 135))

        let part = Part(name: "Piano", noteTable: table, panMap: panMap)
        let work = Work(name: "PanDegree",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        #expect(recoveredPart.panMap[.zero] == Pan(horizontal: 135))
    }

    // Elevation is the vertical angle of pan, so it rides on the `PanMap`
    // even though MusicXML declares it inside `<midi-instrument>` — and it
    // survives the trip on a part with no instrument assignment of its own.

    @Test
    func roundTrip_panMap_preservesVertical() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        var panMap = PanMap<ScoreTime>()

        panMap.insert(time: ScoreTime(0), pan: Pan(vertical: 45))

        let part = Part(name: "Piano", noteTable: table, panMap: panMap)
        let work = Work(name: "Elevation",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        #expect(recoveredPart.panMap[.zero] == Pan(vertical: 45))
    }

    @Test(arguments: [scoreTime(1, 1), scoreTime(5, 4)])
    func roundTrip_pedalReleaseAtOrAfterTheLastNote_isKept(_ releaseTime: ScoreTime) throws {
        var noteTable = NoteTable<ScoreTime, Pitch>()

        noteTable.insert(attack: 0, duration: 1, pitch: .c4)

        let part = Part<ScoreTime, Pitch>(name: "Piano",
                                          noteTable: noteTable,
                                          pedals: [.sustain: scoreSustainTable([(0, .down), (releaseTime, .up)])])
        let work = standardScoreWork(parts: [part])
        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)

        #expect(try pedalSummary(standardScoreParts(of: recovered)) == pedalSummary(standardScoreParts(of: work)))
    }

    @Test
    func roundTrip_pedals() throws {
        let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(Fixtures.pedalMusicXML.utf8)),
                                                 as: .musicXML)
        let work = try #require(works.first)
        let pedals = try pedalSummary(standardScoreParts(of: work))

        #expect(pedals == [.soft: ["down @ 0", "up @ 2"],
                           .sostenuto: ["down @ 1", "up @ 3"],
                           .sustain: ["down @ 0", "up @ 1", "down @ 1", "1/2 @ 2", "up @ 3"]])

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)

        #expect(try pedalSummary(standardScoreParts(of: recovered)) == pedals)
    }

    @Test(arguments: [nil, 1, 40, 64, 127])
    func roundTrip_releaseVelocity_preservesValue(_ velocity: Int?) throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0),
                     duration: ScoreDuration(1),
                     pitch: "C4",
                     extras: velocity.map { Extras(elements: [Extra(name: Extra.releaseVelocity.name, values: [.int($0)])]) })

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "ReleaseVelocity",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        var recoveredVelocities: [Int?] = []

        for note in recoveredPart.mergedNoteTable {
            recoveredVelocities.append(intValue(note.extras, .releaseVelocity))
        }

        #expect(recoveredVelocities == [velocity])
    }

    @Test
    func roundTrip_repeatedPedals_markedOnceButKeptInEveryPart() throws {
        let sustain = scoreSustainTable([(0, .down), (scoreTime(1, 4), .up), (scoreTime(1, 4), .down), (scoreTime(1, 2), .up)])
        let parts = ["C4", "E4"].map { pitch in
            var noteTable = NoteTable<ScoreTime, Pitch>()

            noteTable.insert(attack: ScoreTime(0),
                             duration: dur(1, 2),
                             pitch: Pitch(stringLiteral: pitch))

            return Part<ScoreTime, Pitch>(name: "Piano",
                                          noteTable: noteTable,
                                          pedals: [.sustain: sustain])
        }
        let work = standardScoreWork(parts: parts)
        let file = try MusicXML.Exporter().write(works: [work],
                                                 as: .musicXML)
        let data = try #require(file.regularFileContents)
        let xml = try #require(String(bytes: data, encoding: .utf8))

        #expect(xml.components(separatedBy: "<pedal ").count - 1 == 3)
        #expect(xml.components(separatedBy: "damper-pedal=").count - 1 == 4)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredParts = try #require(standardScoreParts(of: recovered))

        #expect(recoveredParts.map { $0.pedals[.sustain]?.map(\.level) } == [[.down, .up, .down, .up],
                                                                             [.down, .up, .down, .up]])
    }

    @Test
    func roundTrip_tempo_preservesFlatValue() throws {
        var tempoMap = TempoMap()

        tempoMap.insert(scoreTime: ScoreTime(0), tempo: Tempo(96))

        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Tempo",
                        content: .standardScore([part], tempoMap, MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredTempoMap = try #require(recovered.tempoMap)

        #expect(recoveredTempoMap[ScoreTime(0)] == Tempo(96))
    }

    // A duration whose fraction of a whole note has no power-of-2
    // denominator has no plain ABC spelling, but MusicXML's integer
    // `<divisions>` represents any rational exactly — no tuplet
    // reconstruction is needed.

    @Test
    func roundTrip_tripletNotes_preservesDurations() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(Number(numerator: 1, denominator: 3)), pitch: "C4")
        table.insert(attack: ScoreTime(Number(numerator: 1, denominator: 3)),
                     duration: ScoreDuration(Number(numerator: 1, denominator: 3)),
                     pitch: "D4")
        table.insert(attack: ScoreTime(Number(numerator: 2, denominator: 3)),
                     duration: ScoreDuration(Number(numerator: 1, denominator: 3)),
                     pitch: "E4")

        let part = Part(name: "Piano", noteTable: table)
        let work = Work(name: "Triplet",
                        content: .standardScore([part], TempoMap(), MeterTable(), KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)

        let recovered = try roundTrip(work,
                                      exporter: MusicXML.Exporter(),
                                      importer: MusicXML.Importer(),
                                      fileFormat: .musicXML)
        let recoveredPart = try #require(standardScoreParts(of: recovered)?.first)

        expectNoteTablesMatch(recoveredPart.mergedNoteTable, table)
    }

    // MusicXML's `<inverted-mordent>` (no vertical stroke) is the upper
    // mordent: main, upper, main.
    @Test
    func roundTrip_upperMordent_keepsItsDirection() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>Piano</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note>
                    <pitch><step>C</step><octave>5</octave></pitch>
                    <duration>1</duration>
                    <type>quarter</type>
                    <notations><ornaments><inverted-mordent/></ornaments></notations>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let works = try MusicXML.Importer().read(from: FileWrapper(regularFileWithContents: Data(musicXML.utf8)),
                                                 as: .musicXML)
        let score = try MusicXML.Exporter().convert(#require(works.first))
        let ornaments = pitchedNotes(in: score).flatMap { note in
            note.notations.flatMap(\.items).flatMap { item -> [MXLOrnaments.Content] in
                guard case let .ornaments(ornaments) = item
                else { return [] }

                return ornaments.entries.map(\.content)
            }
        }

        #expect(ornaments.count == 1)

        #expect(ornaments.contains { if case .invertedMordent = $0 { true } else { false } })
    }

    @Test
    func supportedOptions_isEighthBeaming() {
        #expect(MusicXML.Exporter().supportedOptions == [.beamsEighthsInPairs])
    }

    @Test
    func writableFileFormats_containsMusicXMLAndMXL() {
        #expect(MusicXML.Exporter().writableFileFormats == [.musicXML, .mxl])
    }

    @Test
    func write_emptyWorks_throwsNoWorksToExport() {
        #expect(throws: MusicXML.Error.self) {
            try MusicXML.Exporter().write(works: [], as: .musicXML)
        }
    }

    @Test
    func write_harpMuffles_roundTripEveryFlavor() throws {
        var work = try harpWork(harpPedalTable([(.zero, "---|----"), (scoreTime(1), "-v-|----")]), twoStaves: true)
        let partID = work.partIDs[0]
        let range = try HarpMuffle(parsing: "C2–G2")
        let strings = try HarpMuffle(parsing: "D3 A3")

        _ = try work.modifyPart(partID, as: Part<ScoreTime, Pitch>.self) { part in
            part.harpMuffles.insert(time: scoreTime(1, 2), muffle: .bassWire)
            part.harpMuffles.insert(time: scoreTime(1), muffle: .all)
            part.harpMuffles.insert(time: scoreTime(1), muffle: range)
            part.harpMuffles.insert(time: scoreTime(3, 2), muffle: strings)
        }

        let original = try #require(work.part(partID, as: Part<ScoreTime, Pitch>.self))
        let reimported = try onlyMusicXMLPart(writeMusicXML(work))

        #expect(reimported.harpMuffles == original.harpMuffles)
        #expect(harpPedalSummary(reimported.harpPedals) == harpPedalSummary(original.harpPedals))
    }

    @Test
    func write_harpPedals_roundTrip_givesBackTheTable() throws {
        var keyTable = KeyTable<ScoreTime>()

        try keyTable.insert(time: scoreTime(1), key: key(2))

        let table = try harpPedalTable([(.zero, "---|----"),
                                        (scoreTime(1, 4), "-v-|-v--"),
                                        (scoreTime(1), "-v-|-v-^"),
                                        (scoreTime(3, 2), "^v^|^v-^")])
        let reimported = try onlyMusicXMLPart(writeMusicXML(harpWork(table, keyTable: keyTable, twoStaves: true)))

        #expect(harpPedalSummary(reimported.harpPedals) == harpPedalSummary(table))
    }

    @Test
    func write_harpPedals_writesWholePedalAlters() throws {
        let table = try harpPedalTable([(.zero, "^-v|----")])
        let text = try writeMusicXML(harpWork(table))

        #expect(text.contains("<pedal-alter>-1</pedal-alter>"))
        #expect(text.contains("<pedal-alter>1</pedal-alter>"))
    }

    @Test
    func write_info_writesWorkIdentificationAndCredits() throws {
        let score = try MusicXML.Exporter().convert(sampleMusicXMLWork())
        let identification = try #require(score.identification)

        #expect(score.work?.title == "Collected Pieces")
        #expect(score.work?.number == "Op. 2")
        #expect(score.movementTitle == "Aubade")
        #expect(identification.creator == [MXLTypedText(value: "J. Smith", kind: "composer"),
                                           MXLTypedText(value: "A. Poet", kind: "lyricist")])
        #expect(identification.rights == [MXLTypedText(value: "© 1998 Acme\nLine two", kind: "music")])
        #expect(identification.encoding?.items == [.encoder(MXLTypedText(value: "T. Scribe"))])
        #expect(identification.source == "From a fiddler")
        #expect(identification.miscellaneous?.field == [MXLMiscellaneous.Field(value: "Morning Piece", name: "alternate title"),
                                                        MXLMiscellaneous.Field(value: "A plain remark", name: "remark")])
        #expect(score.credit.map(\.kind) == [["title"], ["subtitle"], ["dedication"]])
    }

    @Test
    func write_multipleWorks_throwsMultipleWorksNotSupported() {
        let works = [standardScoreWork(parts: []), standardScoreWork(parts: [])]

        #expect(throws: MusicXML.Error.self) {
            try MusicXML.Exporter().write(works: works, as: .musicXML)
        }
    }

    @Test
    func write_noTitle_writesWorkNameAsWorkTitle() throws {
        let score = try MusicXML.Exporter().convert(Work(name: "Sketch 3",
                                                         content: .standardScore([], TempoMap(), MeterTable(), KeyTable()),
                                                         instruments: testInstruments(),
                                                         defaultInstrumentID: vanillaID))

        #expect(score.work?.title == "Sketch 3")
        #expect(score.movementTitle == nil)
        #expect(score.identification == nil)
        #expect(score.credit.isEmpty)
    }

    @Test
    func write_singleWork_musicXML_succeeds() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let file = try MusicXML.Exporter().write(works: [work], as: .musicXML)

        #expect(file.regularFileContents != nil)
    }

    @Test
    func write_singleWork_mxl_succeeds() throws {
        var table = NoteTable<ScoreTime, Pitch>()

        table.insert(attack: ScoreTime(0), duration: ScoreDuration(1), pitch: "C4")

        let work = standardScoreWork(parts: [Part(name: "", noteTable: table)])
        let file = try MusicXML.Exporter().write(works: [work], as: .mxl)

        #expect(file.regularFileContents != nil)
    }

    @Test
    func write_unsupportedFormat_throws() {
        #expect(throws: MusicXML.Error.self) {
            try MusicXML.Exporter().write(works: [standardScoreWork(parts: [])], as: .midi)
        }
    }
}

// swiftlint:enable file_length
