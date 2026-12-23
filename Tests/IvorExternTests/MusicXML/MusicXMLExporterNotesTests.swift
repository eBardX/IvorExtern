// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing

struct MusicXMLExporterNotesTests {
}

// MARK: -

extension MusicXMLExporterNotesTests {
    @Test
    func makeSegmentItems_chord_laterTonesAreChordNotes() throws {
        let slices = exportSlices([(0, 1, "C4"), (0, 1, "E4"), (0, 1, "G4")], at: [0, 1])
        let slice = try #require(slices.first)
        let items = try MusicXML.Exporter.makeSegmentItems(piece: exportPiece(slice),
                                                           divisions: 1,
                                                           writer: musicXMLOrnamentWriter(Part(name: "P")))
        let notes = mxlNoteItems(items)

        #expect(notes.map(\.isChord) == [false, true, true])
        #expect(Set(notes.map(\.step)) == ["c", "e", "g"])
        #expect(notes.map(\.duration) == [4, 4, 4])
    }

    @Test
    func makeSegmentItems_emptySlice_isARest() throws {
        let slices = exportSlices([(1, 1, "C4")], at: [0, 1, 2])
        let slice = try #require(slices.first)
        let items = try MusicXML.Exporter.makeSegmentItems(piece: exportPiece(slice),
                                                           divisions: 2,
                                                           writer: musicXMLOrnamentWriter(Part(name: "P")))
        let notes = mxlNoteItems(items)

        #expect(notes.count == 1)
        #expect(notes.first?.step == "rest")
        #expect(notes.first?.duration == 8)
        #expect(notes.first?.ties.isEmpty == true)
    }

    @Test
    func makeSegmentItems_graceBefore_comesFirst() throws {
        var noteTable = NoteTable<ScoreTime, Pitch>()

        try noteTable.insert(attack: scoreTime(0),
                             duration: dur(1),
                             pitch: "C4",
                             ornamentation: .init(graceBefore: graceFigure("D4")))

        let part = Part(name: "P", noteTable: noteTable)
        let slice = try #require(ExportSlice.slices(of: ExportTone.tones(of: noteTable), at: [scoreTime(0), scoreTime(1)]).first)
        let items = try MusicXML.Exporter.makeSegmentItems(piece: exportPiece(slice),
                                                           divisions: 1,
                                                           writer: musicXMLOrnamentWriter(part, sliceStarts: [scoreTime(0)]))

        #expect(items.count == 2)

        guard case let .note(grace) = items.first,
              case .graceNote = grace.content
        else { Issue.record("Expected the grace note first"); return }

        #expect(mxlNoteItems(items).map(\.step) == ["c"])
    }

    @Test
    func makeSegmentItems_singleNote() throws {
        let slices = exportSlices([(0, 1, "D4")], at: [0, 1])
        let slice = try #require(slices.first)
        let items = try MusicXML.Exporter.makeSegmentItems(piece: exportPiece(slice),
                                                           divisions: 4,
                                                           writer: musicXMLOrnamentWriter(Part(name: "P")))
        let notes = mxlNoteItems(items)

        #expect(notes.count == 1)
        #expect(notes.first?.isChord == false)
        #expect(notes.first?.step == "d")
        #expect(notes.first?.duration == 16)
        #expect(notes.first?.ties.isEmpty == true)
    }

    @Test
    func makeSegmentItems_toneAcrossABoundary_isTied() throws {
        let slices = exportSlices([(0, 2, "C4")], at: [0, 1, 2])
        let writer = musicXMLOrnamentWriter(Part(name: "P"))
        let first = try MusicXML.Exporter.makeSegmentItems(piece: exportPiece(slices[0]), divisions: 1, writer: writer)
        let second = try MusicXML.Exporter.makeSegmentItems(piece: exportPiece(slices[1]), divisions: 1, writer: writer)

        #expect(mxlNoteItems(first).first?.ties == [.start])
        #expect(mxlNoteItems(second).first?.ties == [.stop])
    }

    @Test
    func makeSegmentItems_tremoloInATuplet_countsTheWrittenFlags() throws {
        let strokes = try #require(TremoloStrokes(uintValue: 3))
        let tremolo = try #require(NoteTable<ScoreTime, Pitch>.Ornament(sign: .tremolo(.measured(strokes)), partner: .repeat))
        let pieces = try exportBarPieces("1/4", "1/12 1/12 1/12", ornament: tremolo)
        let items = try MusicXML.Exporter.makeSegmentItems(piece: pieces[0],
                                                           divisions: 12,
                                                           writer: musicXMLOrnamentWriter(Part(name: "P")))

        // A triplet eighth has one flag, which leaves two strokes.
        #expect(mxlTremoloMarks(items) == [2])
    }

    @Test
    func makeSegmentItems_twoNoteTremoloInATuplet_multipliesTheRatios() throws {
        let strokes = try #require(TremoloStrokes(uintValue: 3))
        let tremolo = try #require(NoteTable<ScoreTime, Pitch>.Ornament(sign: .tremolo(.measured(strokes)), partner: .pitches([.e4])))
        let pieces = try exportBarPieces("1/4", "1/12 1/12 1/12", ornament: tremolo)
        let items = try pieces.flatMap {
            try MusicXML.Exporter.makeSegmentItems(piece: $0,
                                                   divisions: 12,
                                                   writer: musicXMLOrnamentWriter(Part(name: "P")))
        }

        #expect(mxlNoteValues(items) == ["eighth 6:2 start", "eighth 6:2", "eighth 6:2", "eighth 6:2", "eighth 6:2", "eighth 6:2 stop"])
        #expect(mxlTremoloMarks(items) == [2, 2, 2, 2, 2, 2])
    }

    @Test(arguments: [("4/4", "5/8 r3/8", ["half", "eighth", "rest eighth", "rest quarter"]),
                      ("6/8", "3/8 r3/8", ["quarter.", "rest quarter."]),
                      ("2/4", "1/6 r1/12 1/4", ["quarter 3:2 start", "rest eighth 3:2 stop", "quarter"]),
                      ("free", "1/12 1/12", ["eighth 3:2", "eighth 3:2"]),
                      ("3/4", "r3/4", ["bar rest"]),
                      ("4/4", "1/17 16/17", ["none", "none"])])
    func makeSegmentItems_writesNoteValues(meter: String,
                                           lengths: String,
                                           expected: [String]) throws {
        let items = try exportBarPieces(meter, lengths).flatMap {
            try MusicXML.Exporter.makeSegmentItems(piece: $0,
                                                   divisions: 240,
                                                   writer: musicXMLOrnamentWriter(Part(name: "P")))
        }

        #expect(mxlNoteValues(items) == expected)
    }
}
