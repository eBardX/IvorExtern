// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

struct MusicXMLImporterDirectionPlacerTests {
}

// MARK: -

extension MusicXMLImporterDirectionPlacerTests {
    // Moved to where it starts, the hairpin would be gone.
    @Test
    func import_hairpinMovedToItsStart_stopsWhereWritten() throws {
        let map = try musicXMLImportedPart([musicXMLDirection(#"<wedge type="crescendo"/>"#, 0),
                                            musicXMLNote("C", duration: 16),
                                            musicXMLDirection(#"<wedge type="stop"/>"#, -10)]).dynamicMap

        #expect(map.last?.time == scoreTime(1, 1))
    }

    @Test
    func import_noOffset_staysWhereWritten() throws {
        let map = try musicXMLImportedPart([musicXMLNote("C"),
                                            musicXMLDirection("<dynamics><f/></dynamics>", 0),
                                            musicXMLNote("C")]).dynamicMap

        #expect(map.last?.time == scoreTime(1, 4))
    }

    @Test
    func import_offsetHairpin_runsBetweenNotes() throws {
        let map = try musicXMLImportedPart([musicXMLNote("C"),
                                            musicXMLNote("C"),
                                            musicXMLDirection(#"<wedge type="crescendo"/>"#, -7),
                                            musicXMLNote("C"),
                                            musicXMLNote("C"),
                                            musicXMLDirection(#"<wedge type="stop"/>"#, -3.5)]).dynamicMap

        #expect(map.first?.time == .zero)
        #expect(map.last?.time == scoreTime(3, 4))
    }

    // An `f` written after the last of four quarters of four divisions each, with an offset.
    @Test(arguments: [(-15.0, 0), (-16, 0), (-11, 1), (-6, 2), (-5, 3), (-4, 3), (-40, 0)])
    func import_offsetMark_isAtTheNearestNote(offset: Double,
                                              quarter: Int) throws {
        let notes = (0..<4).map { _ in musicXMLNote("C") }
        let map = try musicXMLImportedPart(notes + [musicXMLDirection("<dynamics><f/></dynamics>", offset)]).dynamicMap

        #expect(map.last?.time == scoreTime(quarter, 4))
        #expect(map.last?.dynamic == .f)
    }

    // The next voice starts at the measure's start, however far back the backup goes.
    @Test
    func import_offsetMarkAfterABackupPastTheStart() throws {
        let map = try musicXMLImportedPart([musicXMLNote("C"),
                                            "<backup><duration>12</duration></backup>",
                                            musicXMLNote("E"),
                                            musicXMLNote("F"),
                                            musicXMLNote("G"),
                                            musicXMLDirection("<dynamics><f/></dynamics>", -4)]).dynamicMap

        #expect(map.last?.time == scoreTime(2, 4))
    }

    @Test
    func import_offsetMarks_keepTheirOwnTimes() throws {
        let notes = (0..<4).map { _ in musicXMLNote("C") }
        let map = try musicXMLImportedPart(notes + [musicXMLDirection("<dynamics><f/></dynamics>", -12),
                                                    musicXMLDirection("<dynamics><p/></dynamics>", -4)]).dynamicMap

        #expect(map[scoreTime(1, 4)] == .f)
        #expect(map[scoreTime(3, 4)] == .p)
    }

    // A chord's other tones and grace notes take no time of their own.
    @Test
    func place_chordAndGraceNotes_areNotCounted() throws {
        let chordTone = "<note><chord/><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration></note>"
        let graceNote = "<note><grace/><pitch><step>E</step><octave>4</octave></pitch></note>"
        let items = [musicXMLNote("C"), chordTone, graceNote, musicXMLNote("D"), musicXMLDirection("<dynamics><f/></dynamics>", -4)]

        #expect(try placedDirectionTime(items, writtenAt: frac(1, 2)) == frac(1, 4))
    }

    // The offset can't be told from a position in the measure once the divisions change.
    @Test
    func place_divisionsChangePartway_staysWhereWritten() throws {
        let items = [musicXMLNote("C"),
                     "<attributes><divisions>8</divisions></attributes>",
                     musicXMLNote("D", duration: 8),
                     musicXMLDirection("<dynamics><f/></dynamics>", -8)]

        #expect(try placedDirectionTime(items, writtenAt: frac(1, 2)) == frac(1, 2))
    }

    @Test
    func place_forwardAndCueNotes_takeTime() throws {
        let cueNote = "<note><cue/><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration></note>"
        let direction = musicXMLDirection("<dynamics><f/></dynamics>", -4)

        #expect(try placedDirectionTime(["<forward><duration>4</duration></forward>", musicXMLNote("C"), direction],
                                        writtenAt: frac(1, 2)) == frac(1, 4))
        #expect(try placedDirectionTime([cueNote, musicXMLNote("C"), direction],
                                        writtenAt: frac(1, 2)) == frac(1, 4))
    }

    @Test
    func place_noteTiedFromTheOneBefore_isPassedOver() throws {
        let tied = ["start", "stop"].map {
            "<note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><tie type=\"\($0)\"/></note>"
        }
        let items = tied + [musicXMLNote("D"), musicXMLDirection("<dynamics><f/></dynamics>", -7)]

        #expect(try placedDirectionTime(items, writtenAt: frac(3, 4)) == frac(1, 2))
    }

    @Test
    func place_onAStaff_isAtThatStaffsNotes() throws {
        let marks = [1, 2].map {
            musicXMLDirection("<dynamics><f/></dynamics>", -4).replacing("</direction>", with: "<staff>\($0)</staff></direction>")
        }
        let longNote = musicXMLNote("C", duration: 16).replacing("</note>", with: "<staff>1</staff></note>")
        let quarter = musicXMLNote("C").replacing("</note>", with: "<staff>2</staff></note>")
        let notes = [longNote, "<backup><duration>16</duration></backup>"] + Array(repeating: quarter, count: 4)

        #expect(try placedDirectionTime(notes + [marks[0]], writtenAt: 1) == 0)
        #expect(try placedDirectionTime(notes + [marks[1]], writtenAt: 1) == frac(3, 4))
    }

    // A mark goes to a rest only if there are no notes, but a hairpin can end at one.
    @Test
    func place_rests_areForHairpinEndsOrWithNoNotes() throws {
        let rest = "<note><rest/><duration>4</duration></note>"
        let mark = musicXMLDirection("<dynamics><f/></dynamics>", -4)
        let stop = musicXMLDirection(#"<wedge type="stop"/>"#, -4)

        #expect(try placedDirectionTime([rest, rest, mark], writtenAt: frac(1, 2)) == frac(1, 4))
        #expect(try placedDirectionTime([musicXMLNote("C"), rest, mark], writtenAt: frac(1, 2)) == 0)
        #expect(try placedDirectionTime([musicXMLNote("C"), rest, stop], writtenAt: frac(1, 2)) == frac(1, 4))
    }
}
