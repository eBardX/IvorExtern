// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

struct ExportVoiceSplitterTests {
}

// MARK: -

extension ExportVoiceSplitterTests {
    // The second voice only has the first bar's notes, so the fermata at the end is over the
    // first voice's last note alone.
    @Test(arguments: ["abc", "gmn", "musicxml"])
    func roundTrip_fermataAtTheLastBarLine_isOneMark(tag: String) throws {
        var part = try Part(name: "P", noteTable: exportVoiceNotes("C5 0 16, C4 4 4, C5 16 8, D5 24 8"))

        part.markTable.insert(time: scoreTime(3, 2), mark: .fermata(Fermata(), span: PositiveDuration(dur(1, 2)).require()))

        let exportFormat = try #require(ExportFileFormat.exportFileFormat(for: tag))
        let importFormat = try #require(ImportFileFormat.importFileFormat(for: tag))
        let work = try #require(importFormat.read(from: exportFormat.write(works: [standardScoreWork(parts: [part])]).file).works.first)

        #expect(standardScoreParts(of: work)?.flatMap(\.markTable).map(\.time) == [scoreTime(3, 2)])
    }

    @Test
    func roundTrip_laterVoicesRests_stayHidden() throws {
        let noteTable = try exportVoiceNotes("C5 0 4, D5 4 4, E5 8 8, C4 12 4, C5 16 16")
        let work = standardScoreWork(parts: [Part(name: "P", noteTable: noteTable)])
        let parts = try musicXMLImportedParts(writeMusicXML(work))

        #expect(parts.map(\.strands.count) == [2])
        #expect(try writeMusicXML(standardScoreWork(parts: parts)).components(separatedBy: "print-object=\"no\"").count == 3)
        #expect(try writeABC(standardScoreWork(parts: parts)).contains("V:V2\nx3C|x4|]"))
    }

    @Test(arguments: ["abc", "gmn", "musicxml"])
    func roundTrip_overlappingLines_keepTheirNotes(tag: String) throws {
        let noteTable = try exportVoiceNotes("C5 0 4, D5 4 4, E5 8 8, C4 0 16, C5 16 16, G4 20 4")
        let exportFormat = try #require(ExportFileFormat.exportFileFormat(for: tag))
        let importFormat = try #require(ImportFileFormat.importFileFormat(for: tag))
        let file = try exportFormat.write(works: [standardScoreWork(parts: [Part(name: "P", noteTable: noteTable)])]).file
        let work = try #require(importFormat.read(from: file).works.first)
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(standardScoreParts(of: work)?.count == 1)
        expectNoteTablesMatch(part.mergedNoteTable, noteTable)
    }

    // A chord whose notes are let go unevenly is written in one voice, and keeps each note's length.
    @Test(arguments: ["abc", "gmn", "musicxml"])
    func roundTrip_raggedChord_keepsItsNotes(tag: String) throws {
        let noteTable = try exportVoiceNotes("C4 0 16, E4 0 17, G4 0 19, C5 20 4")
        let exportFormat = try #require(ExportFileFormat.exportFileFormat(for: tag))
        let importFormat = try #require(ImportFileFormat.importFileFormat(for: tag))
        let file = try exportFormat.write(works: [standardScoreWork(parts: [Part(name: "P", noteTable: noteTable)])]).file
        let work = try #require(importFormat.read(from: file).works.first)
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect(part.strands.count == 1)
        expectNoteTablesMatch(part.mergedNoteTable, noteTable)
    }

    // Each note is `pitch attack length`, in 16ths, with `(` or `)` after it for a slur that starts
    // or ends on it and the slur's number, if any, and `~` for a roll. The voices are their notes'
    // pitches, in order of attack, then lowest first.
    @Test(arguments: [("melody", "C5 0 4, D5 4 4, E5 8 8", "C5 D5 E5"),
                      ("chords", "C4 0 4, E4 0 4, C4 4 4, F4 4 4", "C4 E4 C4 F4"),
                      ("held bass", "C3 0 16, C5 0 4, D5 4 4, E5 8 8", "C5 D5 E5 | C3"),
                      ("held top", "C6 0 16, E4 0 4, G4 0 4, F4 4 12", "C6 | E4 G4 F4"),
                      ("crossing starts", "E5 0 8, C4 2 8, F5 8 8, D4 10 6", "E5 F5 | C4 D4"),
                      ("one held spot in a melody", "C5 0 4, E5 4 8, C4 8 4, D4 12 4, E4 16 4", "C5 E5 D4 E4 | C4"),
                      ("four lines", "C3 0 16, E4 1 15, G4 2 14, C5 3 13", "C5 | G4 | E4 | C3"),
                      ("five lines", "C3 0 16, E4 1 15, G4 2 14, C5 3 13, E5 4 12", "C3 E4 G4 C5 E5"),
                      ("five lines, then two", "C3 0 16, E4 1 15, G4 2 14, C5 3 13, E5 4 12, C5 16 8, C4 18 6", "C3 E4 G4 C5 E5 C5 | C4"),
                      ("legato melody", "C5 0 5, D5 4 5, E5 8 5, F5 12 8", "C5 D5 E5 F5"),
                      ("legato melody over a bass", "C3 0 20, C5 0 5, D5 4 5, E5 8 5, F5 12 8", "C5 D5 E5 F5 | C3"),
                      ("quarter overlap", "C5 0 8, E4 6 8", "C5 | E4"),
                      ("rolled chord", "C4 0 16 ~, E4 0 8 ~, G4 0 12 ~", "C4 E4 G4"),
                      ("ragged chord", "C4 0 16, E4 0 17, G4 0 19", "C4 E4 G4"),
                      ("ragged chord over a held bass", "C3 0 32, C4 0 16, E4 0 17", "C4 E4 | C3"),
                      ("slur in each line", "C5 0 4 (1, E5 4 12 )1, C3 0 8 (2, D3 8 8 )2", "C5 E5 | C3 D3"),
                      ("slur keeps its voice", "C3 0 4 (, C5 1 3, C5 4 4 )", "C5 | C3 C5"),
                      ("slur across lines", "C5 0 4 (, C3 0 16, D5 4 12, D3 8 8 )", "C3 C5 D5 D3"),
                      ("no notes", "", "")])
    func voices(name: String,
                notes: String,
                expected: String) throws {
        #expect(try exportVoices(notes) == expected)
    }

    @Test
    func voices_noRoomForMore_staysOneVoice() throws {
        #expect(try exportVoices("C3 0 16, C5 0 4", limit: 1) == "C3 C5")
    }

    // Both voices rest in the second bar, and only the first voice shows it.
    @Test
    func write_barWhereEveryVoiceRests_showsOneRest() throws {
        let noteTable = try exportVoiceNotes("C5 0 16, C4 4 12, C5 32 16, C4 36 12")
        let work = standardScoreWork(parts: [Part(name: "P", noteTable: noteTable)])

        #expect(try writeABC(work).contains("V:V1\nc4|z4|c4|]"))
        #expect(try writeABC(work).contains("V:V2\nxC3|x4|xC3|]"))
    }

    @Test
    func write_dynamicWithinAHeldNote_splitsIt() throws {
        var dynamicMap = DynamicMap<ScoreTime>()

        try dynamicMap.insert(time: scoreTime(1, 2), dynamic: #require(Dynamic(numberValue: Number(0.8))))

        let part = try Part(name: "P",
                            noteTable: exportVoiceNotes("C5 0 16, C4 0 8, D4 8 8"),
                            dynamicMap: dynamicMap)
        let text = try writeABC(standardScoreWork(parts: [part]))

        #expect(text.contains(/V:V1\nc2-!\w+!c2\|\]/))
        #expect(text.contains("V:V2\nC2D2|]"))
    }

    @Test
    func write_laterVoicesRests_areHidden() throws {
        let noteTable = try exportVoiceNotes("C5 0 4, D5 4 4, E5 8 8, C4 12 4, C5 16 16")
        let work = standardScoreWork(parts: [Part(name: "P", noteTable: noteTable)])
        let chords = try writeABC(standardScoreWork(parts: [Part(name: "P", noteTable: exportVoiceNotes("C5 0 4, D5 4 4"))]))

        #expect(try writeABC(work).contains("V:V2\nx3C|x4|]"))
        #expect(try writeMusicXML(work).components(separatedBy: "print-object=\"no\"").count == 3)
        #expect(!chords.contains("V2"))
    }
}
