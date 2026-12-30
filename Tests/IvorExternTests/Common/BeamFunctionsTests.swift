// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct BeamFunctionsTests {
}

// MARK: -

extension BeamFunctionsTests {
    // The first of each is a vocal line, beamed by syllable.
    @Test(arguments: [("CD E FG AB c|", 4, "b e s b e b e s"),
                      ("CDEF GABc|", 4, "- - - - - - - -"),
                      ("CD EF GA Bc|", 4, "b e b e b e b e"),
                      ("C D E F G A B c|", 4, "- - - - - - - -"),
                      ("CDE FGA|", 6, "- - - - - -"),
                      ("CD EF GA|", 6, "b e b e b e"),
                      ("CDz2 EF G2|", 4, "- - - - -"),
                      ("CDzEFG A2|", 4, "b c c c e -")])
    func addingBeamHints_abc(notes: String,
                             beats: Int,
                             expected: String) throws {
        let work = try readABC("""
            X:1
            T:Tune
            M:\(beats)/\(beats == 6 ? 8 : 4)
            L:1/8
            K:C
            \(notes)
            """)

        #expect(try beamHints(work) == expected)
        #expect(try beamHints(readABC(writeABC(work))) == expected)
    }

    // The end of a line ends a beam, and each overlay voice has its own.
    @Test
    func addingBeamHints_abc_linesAndOverlays() throws {
        let work = try readABC("""
            X:1
            T:Tune
            M:2/4
            L:1/8
            K:C
            CD
            EF|z4&cd ef|
            """)

        #expect(try beamHints(work) == "b e b e b e b e")
    }

    // A tied note's group has no hint.
    @Test
    func addingBeamHints_abc_tiedNote() throws {
        let work = try readABC("""
            X:1
            T:Tune
            M:4/4
            L:1/8
            K:C
            CD EF-F G AB|
            """)

        #expect(try beamHints(work).hasPrefix("b e - "))
    }

    @Test
    func addingBeamHints_givesEveryNoteOfAChordTheSame() throws {
        let work = try readMusicXMLText(beamedMusicXML(2, 4, "4:b &4 4:e 4:b 4:e"))

        #expect(try beamHints(work) == "b b e b e")
    }

    @Test(arguments: [("\\beam(c1*1/8 d) \\beam(e f) g*1/2", "b e b e -"),
                      ("\\beamBegin:1 c1*1/8 d \\beamEnd:1 \\beamBegin:2 e f \\beamEnd:2 g*1/2", "b e b e -"),
                      ("\\fBeam(c1*1/8 d) e f g*1/2", "b e - - -"),
                      ("\\beam(c1*1/8 d e f) g*1/2", "- - - - -"),
                      ("\\beam(\\beam(c1*1/8 d) \\beam(e f g)) a b c", "b c c c e - - -"),
                      ("\\beamsOff c1*1/8 d e \\beamsAuto f g*1/2", "s s s - -"),
                      ("\\beamsOff \\beam(c1*1/8 d e) f g*1/2", "b c e s -"),
                      ("c1*1/8 d e f g*1/2", "- - - - -")])
    func addingBeamHints_guido(notes: String,
                               expected: String) throws {
        let work = try readGuido("[ \\meter<\"4/4\"> \(notes) ]")

        #expect(try beamHints(work) == expected)
        try expectStableBeams(work, writeGuido, readGuido)
    }

    @Test
    func addingBeamHints_keepsOtherExtras() throws {
        let work = try readABC("""
            X:1
            T:Tune
            M:2/4
            L:1/8
            K:C
            .CD EF|
            """)
        let note = try #require(standardScoreParts(of: work)?.first?.mergedNoteTable.first)

        #expect(note.extras?.elements.map(\.name).sorted() == [Extra.exportBeam.name, Extra.staccato.name])
    }

    // Lengths are in 32nds.
    @Test(arguments: [("4:b 4:e 4:b 4:e 4:b 4:c 4:c 4:e", "b e b e - - - -"),
                      ("4:b 4:c 4:c 4:e 4:b 4:c 4:c 4:e", "- - - - - - - -"),
                      ("4 4 4 4 4 4 4 4", "- - - - - - - -"),
                      ("4 4 4:b 4:e 4:b 4:c 4:c 4:e", "s s b e - - - -"),
                      ("2:bb 2:cc 2:cc 2:cc 2:cc 2:cc 2:cc 2:ee 16", "bb cc cc cc cc cc cc ee -"),
                      ("4:b 4:c 4:c 4:c~ ~4:c 4:c 4:c 4:e", "- - - - - - -"),
                      ("4:e 4:e 4:b 4:e 4:b 4:c 4:c 4:e", "- - b e - - - -"),
                      ("4:b r8 4:e 16", "b e -")])
    func addingBeamHints_musicXML(notes: String,
                                  expected: String) throws {
        let work = try readMusicXMLText(beamedMusicXML(4, 4, notes))

        #expect(try beamHints(work) == expected)
        try expectStableBeams(work, writeMusicXML, readMusicXMLText)
    }

    // A group can't cross a bar line, but the notes beside it are still written with flags.
    @Test
    func addingBeamHints_musicXML_acrossABarLine() throws {
        let work = try readMusicXMLText(beamedMusicXML(2, 4, "8 4 4:b", "4:e 4 8"))

        #expect(try beamHints(work) == "- s - - s -")
    }

    @Test
    func addingBeamHints_musicXML_toABCAndGuido() throws {
        let work = try readMusicXMLText(beamedMusicXML(4, 4, "4:b 4:e 4 4 4:b 4:c 4:c 4:e"))

        #expect(try beamHints(readABC(writeABC(work))) == "b e s s - - - -")
        #expect(try beamHints(readGuido(writeGuido(work))) == "b e s s - - - -")
    }

    @Test
    func addingBeamHints_withNoGroups_changesNothing() throws {
        let noteTable = try exportVoiceNotes("C5 0 2, D5 2 2")

        #expect(Array(addingBeamHints([], to: noteTable, in: [])).allSatisfy { $0.extras == nil })
    }

    @Test
    func convertToExportBeams_readsOnlyAValidExtra() {
        #expect(convertToExportBeams(exportBeamExtras([.string("begin"), .string("forwardHook")])) == [.begin, .forwardHook])
        #expect(convertToExportBeams(exportBeamExtras([.string("single")]))?.isEmpty == true)
        #expect(convertToExportBeams(exportBeamExtras([])) == nil)
        #expect(convertToExportBeams(exportBeamExtras([.string("begin"), .string("single")])) == nil)
        #expect(convertToExportBeams(exportBeamExtras([.int(1)])) == nil)
        #expect(convertToExportBeams(nil) == nil)
        #expect(convertToExportBeams(Extras(elements: [.staccato])) == nil)
    }

    // Every value written is one the extra's definition accepts.
    @Test(arguments: ["b", "cc", "e<", "b>", "s", "bbbbbbbb", "bbbbbbbbb"])
    func convertToExtra_isValid(letters: String) throws {
        let extra = convertToExtra(beams(letters))
        let definition = try #require(Extra.definition(named: Extra.exportBeam.name))

        #expect(definition.accepts(extra.values))
        #expect(convertToExportBeams(Extras(elements: [extra])) == Array(beams(letters).prefix(8)))
    }
}
