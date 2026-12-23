// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct WrittenPartTests {
}

// MARK: -

extension WrittenPartTests {
    @Test(arguments: [("tenor", "treble8vb", false),
                      ("tenor", "bass", false),
                      ("tenor", "tenor", false),
                      ("tenor", "treble", true),
                      ("tenor", nil, true),
                      ("guitar", "treble8vb", false),
                      ("guitar", "treble", true),
                      ("double-bass", "bass", true),
                      ("clarinet-in-b-flat", "treble8vb", true)])
    func init_clefHint_mayAlreadySayTheOctave(catalogID: String,
                                              clef: String?,
                                              transposes: Bool) throws {
        let entry = try #require(InstrumentCatalog.entries.first { $0.catalogID.stringValue == catalogID })
        var work = try transposingWork([(0, entry)], keys: [(0, 0)], pitches: [.c4])
        let partID = try #require(work.partIDs.first)

        try work.modifyPart(partID, as: Part<ScoreTime, Pitch>.self) { part in
            part.modifyStrand(part.strands[0].strandID) { strand in
                strand.extras = clef.map { Extras(elements: [Extra(name: Extra.exportClef.name, values: [.string($0)])]) }
            }
        }

        work.isLocked = true

        let part = try #require(standardScoreParts(of: work)?.first)
        let written = try WrittenPart(part, in: work)

        #expect(written.map.isIdentity == !transposes)
        #expect((written.part.mergedNoteTable.map(\.startPitch) == [.c4]) == !transposes)
    }

    @Test
    func init_nonTransposing_keepsThePart() throws {
        let work = try transposingWork([(0, .violin)], keys: [(0, 0)], pitches: [.c4, "F#4"])
        let part = try #require(standardScoreParts(of: work)?.first)
        let written = try WrittenPart(part, in: work)

        #expect(written.map.isIdentity)
        #expect(written.mismatchedStrandCount == 0)
        #expect(written.part.mergedNoteTable.map(\.startPitch) == [.c4, "F#4"])
    }

    @Test
    func init_strandWithADifferentTransposition_isCounted() throws {
        var work = try transposingWork([(0, .flute)], keys: [(0, 0)], pitches: [.c4])
        let clarinetID = try work.addInstrument(InstrumentCatalog.Entry.clarinetInBFlat.instrument())
        let partID = try #require(work.partIDs.first)

        try work.modifyPart(partID, as: Part<ScoreTime, Pitch>.self) { part in
            var table = InstrumentTable<ScoreTime>()

            table.insert(time: .zero, instrumentID: clarinetID)
            part.modifyStrand(part.strands[0].strandID) { $0.instrumentTable = table }
        }

        let part = try #require(standardScoreParts(of: work)?.first)
        let written = try WrittenPart(part, in: work)

        #expect(written.mismatchedStrandCount == 1)
        #expect(written.part.mergedNoteTable.map(\.startPitch) == [.c4])
    }

    @Test
    func init_transposing_writesEveryPitch() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4, .g4])
        let part = try #require(standardScoreParts(of: work)?.first)
        let written = try WrittenPart(part, in: work)

        #expect(!written.map.isIdentity)
        #expect(written.mismatchedStrandCount == 0)
        #expect(written.part.mergedNoteTable.map(\.startPitch) == [.d4, .a4])
    }

    @Test
    func init_unwritableGraceNote_throwsAtItsNotesAttack() throws {
        var work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4])
        let partID = try #require(work.partIDs.first)
        let ornamentation = try NoteTable<ScoreTime, Pitch>.Ornamentation(graceBefore: graceFigure("B9"))

        var noteTable = quarterNotes([.c4])

        try noteTable.insert(attack: scoreTime(1, 4), duration: .quarter, pitch: .c4, ornamentation: ornamentation)
        try work.modifyPart(partID, as: Part<ScoreTime, Pitch>.self) { part in
            part.modifyStrand(part.strands[0].strandID) { $0.noteTable = noteTable }
        }

        let part = try #require(standardScoreParts(of: work)?.first)

        #expect {
            _ = try WrittenPart(part, in: work)
        } throws: { error in
            guard let error = error as? WrittenPart.UnwritablePitch
            else { return false }

            return error.pitch == "B9" && error.time == scoreTime(1, 4)
        }
    }

    @Test
    func init_unwritablePitch_throws() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4, "B9"])
        let part = try #require(standardScoreParts(of: work)?.first)

        #expect {
            _ = try WrittenPart(part, in: work)
        } throws: { error in
            guard let error = error as? WrittenPart.UnwritablePitch
            else { return false }

            return error.pitch == "B9" && error.time == ScoreTime.zero + .quarter
        }
    }

    @Test(arguments: [(InstrumentCatalog.Entry.tenor, "treble8vb", true),
                      (InstrumentCatalog.Entry.tenor, "bass", true),
                      (InstrumentCatalog.Entry.tenor, "treble", false),
                      (InstrumentCatalog.Entry.guitar, "treble8vb", true),
                      (InstrumentCatalog.Entry.guitar, "bass", false),
                      (InstrumentCatalog.Entry.doubleBass, "bass", false),
                      (InstrumentCatalog.Entry.clarinetInBFlat, "treble8vb", false),
                      (InstrumentCatalog.Entry.violin, "treble8vb", false)])
    func readsAtPitch(entry: InstrumentCatalog.Entry,
                      clef: String,
                      expected: Bool) {
        let profile = entry.instrument().profile

        #expect(WrittenPart.readsAtPitch(clef, profile: profile) == expected)
    }
}
