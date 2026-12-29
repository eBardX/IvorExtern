// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiTools

// Harmonics written to and read from MusicXML, on a harp’s notes and others’.
struct WorkHarmonicsTests {
}

// MARK: -

extension WorkHarmonicsTests {
    @Test(arguments: [("Harp", "<sounding-pitch/>", Pitch.c4),
                      ("Harp", "<base-pitch/>", .c5),
                      ("Harp", "", .c5),
                      ("Violin", "<sounding-pitch/>", .c5)])
    func settlingHarmonics_readsAHarpsAtItsStringsPitch(name: String,
                                                        pitchKind: String,
                                                        expected: Pitch) throws {
        let work = try readHarmonic(name: name, pitchKind: pitchKind)

        #expect(try harmonicPitches(work) == [expected])
        #expect(try firstNotes(of: work).map(\.extras) == [Extras(elements: [.harmonic])])
    }

    @Test
    func settlingHarmonics_tooLowToMove_isLeftWhereItIs() throws {
        let lowest: Pitch = "C-1"
        var noteTable = NoteTable<ScoreTime, Pitch>()

        noteTable.insert(attack: .zero,
                         duration: .quarter,
                         pitch: lowest,
                         extras: Extras(elements: [.harmonicAtSoundingPitch]))

        let work = try harpWork(noteTable: noteTable).settlingHarmonics()

        #expect(try firstNotes(of: work).map(\.startPitch) == [lowest])
        #expect(try firstNotes(of: work).map(\.extras) == [Extras(elements: [.harmonic])])
    }

    @Test
    func settlingHarmonics_unmarkedNotes_areUnchanged() throws {
        let work = harpChordWork(harmonics: [.c4])

        #expect(try firstNotes(of: work.settlingHarmonics()) == firstNotes(of: work))
    }

    @Test
    func settlingHarmonics_withGraceNotes_movesOnlyTheHarmonic() throws {
        let grace = "<note><grace/><pitch><step>B</step><octave>4</octave></pitch><type>eighth</type></note>"
        let notes = try firstNotes(of: readHarmonic(name: "Harp", pitchKind: "<sounding-pitch/>", before: grace))

        #expect(notes.map(\.startPitch) == [.c4])
        #expect(notes.first?.ornamentation?.graceBefore?.events.flatMap(\.pitches) == [.b4])
    }

    @Test
    func statingHarpHarmonics_otherInstruments_isWrittenBare() throws {
        let work = harpChordWork(harmonics: [.c4], isHarp: false)

        #expect(try writtenHarmonics(work) == [MXLHarmonic()])
    }

    @Test
    func statingHarpHarmonics_saysItIsAtItsStringsPitch_inALockedWorkToo() throws {
        var work = harpChordWork(harmonics: [.c4])

        work.isLocked = true

        let harmonics = try writtenHarmonics(work)

        #expect(harmonics.map(\.content) == [.natural])
        #expect(harmonics.map(\.content2) == [.basePitch])
    }
}
