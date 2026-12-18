// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

// The same music, with the same marks and hairpins, read from each of the formats that writes
// hairpins without levels.
struct HairpinImportTests {
}

// MARK: -

extension HairpinImportTests {
    @Test(arguments: Format.allCases)
    func read_bareHairpin_rampsToTheNextLevelAtLeast4dBAway(_ format: Format) throws {
        #expect(try levels(format, [.mark("p"), .open, .note, .note, .close, .note]) == ["0 p", "2 mf"])
        #expect(try levels(format, [.mark("fff"), .open, .note, .note, .close, .note]) == ["0 fff", "2 ffff"])
        #expect(try levels(format, [.mark("ffff"), .open, .note, .note, .close, .note]) == ["0 ffff", "2 ffff"])
    }

    @Test(arguments: Format.allCases)
    func read_chainedHairpins_buildOnOneAnother(_ format: Format) throws {
        let items: [Item] = [.mark("p"), .open, .note, .close, .open, .note, .close, .note]

        #expect(try levels(format, items) == ["0 p", "1 mf", "2 ff"])
    }

    @Test(arguments: Format.allCases)
    func read_markAQuarterNoteAfterTheStop_isReachedAtTheStop(_ format: Format) throws {
        let items: [Item] = [.mark("mf"), .open, .note, .close, .note, .mark("f"), .note]

        #expect(try levels(format, items) == ["0 mf", "1 f", "2 f"])
    }

    @Test(arguments: Format.allCases)
    func read_markAfterTheStop_isTheTarget(_ format: Format) throws {
        #expect(try levels(format, [.mark("mf"), .open, .note, .note, .close, .mark("ff"), .note]) == ["0 mf", "2 ff"])
    }

    @Test(arguments: Format.allCases)
    func read_markBeforeTheStop_isTheTarget(_ format: Format) throws {
        #expect(try levels(format, [.mark("mf"), .open, .note, .note, .mark("f"), .close, .note]) == ["0 mf", "2 f"])
    }

    @Test(arguments: Format.allCases)
    func read_markFurtherOff_isAStepOfItsOwn(_ format: Format) throws {
        let items: [Item] = [.mark("mf"), .open, .note, .close, .note, .note, .mark("f"), .note]

        #expect(try levels(format, items) == ["0 mf", "1 ff", "3 ff", "3 f"])
    }

    @Test(arguments: Format.allCases)
    func read_markInTheOppositeDirection_isAStepOfItsOwn(_ format: Format) throws {
        let items: [Item] = [.mark("mf"), .open, .note, .note, .close, .mark("p"), .note]

        #expect(try levels(format, items) == ["0 mf", "2 ff", "2 p"])
    }

    @Test(arguments: Format.allCases)
    func read_sforzandoAtTheStop_isNotTheTarget(_ format: Format) throws {
        let items: [Item] = [.mark("p"), .open, .note, .note, .mark("sfz"), .close, .note]

        #expect(try levels(format, items) == ["0 p", "2 mf", "2 mf"])
    }

    @Test
    func read_musicXML_markOnAnotherStaff_isIgnored() throws {
        let part = try onlyMusicXMLPart(Self.musicXML("""
            <attributes><divisions>1</divisions><staves>2</staves></attributes>
            <direction><direction-type><dynamics><p/></dynamics></direction-type><staff>1</staff></direction>
            <direction><direction-type><dynamics><mf/></dynamics></direction-type><staff>2</staff></direction>
            <direction><direction-type><wedge type="crescendo"/></direction-type><staff>1</staff></direction>
            \(Self.note(voice: 1, staff: 1))
            <direction><direction-type><wedge type="stop"/></direction-type><staff>1</staff></direction>
            <direction><direction-type><dynamics><ff/></dynamics></direction-type><staff>2</staff></direction>
            \(Self.note(voice: 1, staff: 1))
            <backup><duration>2</duration></backup>
            \(Self.note(voice: 2, staff: 2))
            \(Self.note(voice: 2, staff: 2))
            """))

        #expect(Self.summary(part.strands[0].dynamicMap ?? part.dynamicMap) == ["0 p", "1 mf"])
        #expect(Self.summary(part.strands[1].dynamicMap ?? part.dynamicMap) == ["0 mf", "1 mf", "1 ff"])
    }

    // A one-staff part's marks and wedges are on the same staff, whether they say so or not.
    @Test
    func read_musicXML_staffNamedOnlyByTheWedge_isTheSameStaff() throws {
        let part = try onlyMusicXMLPart(Self.musicXML("""
            <attributes><divisions>1</divisions></attributes>
            <direction><direction-type><dynamics><p/></dynamics></direction-type></direction>
            <direction><direction-type><wedge type="crescendo"/></direction-type><staff>1</staff></direction>
            \(Self.note(voice: 1, staff: 1))
            <direction><direction-type><wedge type="stop"/></direction-type><staff>1</staff></direction>
            <direction><direction-type><dynamics><f/></dynamics></direction-type></direction>
            \(Self.note(voice: 1, staff: 1))
            """))

        #expect(Self.summary(part.dynamicMap) == ["0 p", "1 f"])
    }

    @Test
    func read_musicXML_soundDynamicsOffTheScale_stillRamps() throws {
        let part = try onlyMusicXMLPart(Self.musicXML("""
            <attributes><divisions>1</divisions></attributes>
            <sound dynamics="88.89"/>
            <direction><direction-type><wedge type="crescendo"/></direction-type></direction>
            \(Self.note(voice: 1, staff: 1))
            <direction><direction-type><wedge type="stop"/></direction-type></direction>
            """))

        #expect(part.dynamicMap.count == 2)
        #expect(part.dynamicMap.last?.dynamic == .ff)
    }

    @Test(arguments: Format.allCases)
    func roundTrip_chainedRamps_keepTheirLevels(_ format: Format) throws {
        #expect(try roundTrip(format, [(0, .p), (Number(0.5), .f), (1, .p)]) == ["0 p", "2 f", "4 p"])
        #expect(try roundTrip(format, [(0, .pp), (Number(0.5), .mf), (1, .ff)]) == ["0 pp", "2 mf", "4 ff"])
    }

    @Test(arguments: Format.allCases)
    func roundTrip_ramp_keepsItsLevels(_ format: Format) throws {
        #expect(try roundTrip(format, [(0, .p), (1, .f)]) == ["0 p", "4 f"])
        #expect(try roundTrip(format, [(0, .p), (Number(0.5), .f)]) == ["0 p", "2 f"])
        #expect(try roundTrip(format, [(0, .ff), (Number(0.75), .pp)]) == ["0 ff", "3 pp"])
    }

    @Test(arguments: Format.allCases)
    func roundTrip_rampAfterAStep_keepsItsLevels(_ format: Format) throws {
        #expect(try roundTrip(format, [(0, .mf), (Number(0.5), .mf), (Number(0.5), .p), (1, .f)]) == ["0 mf", "2 mf", "2 p", "4 f"])
        #expect(try roundTrip(format, [(0, .p), (Number(0.5), .f), (Number(0.5), .p), (1, .f)]) == ["0 p", "2 f", "2 p", "4 f"])
    }

    // MARK: Internal Nested Types

    internal enum Format: CaseIterable {
        case abc
        case guido
        case musicXML
    }

    // MARK: Private Nested Types

    // `open` and `close` are a crescendo's; a note is a quarter note.
    private enum Item {
        case close
        case mark(String)
        case note
        case open
    }

    // MARK: Private Type Methods

    private static func abc(_ item: Item) -> String {
        switch item {
        case .close:
            "!<)!"

        case let .mark(name):
            "!\(name)!"

        case .note:
            "C"

        case .open:
            "!<(!"
        }
    }

    private static func guido(_ item: Item) -> String {
        switch item {
        case .close:
            #"\crescEnd"#

        case let .mark(name):
            #"\intens<"\#(name)">"#

        case .note:
            "c1/4"

        case .open:
            #"\crescBegin"#
        }
    }

    private static func musicXML(_ item: Item) -> String {
        switch item {
        case .close:
            #"<direction><direction-type><wedge type="stop"/></direction-type></direction>"#

        case let .mark(name):
            "<direction><direction-type><dynamics><\(name)/></dynamics></direction-type></direction>"

        case .note:
            note(voice: 1, staff: 1)

        case .open:
            #"<direction><direction-type><wedge type="crescendo"/></direction-type></direction>"#
        }
    }

    private static func musicXML(_ measure: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list><score-part id="P1"><part-name>P</part-name></score-part></part-list>
          <part id="P1"><measure number="1">\(measure)</measure></part>
        </score-partwise>
        """
    }

    private static func note(voice: Int,
                             staff: Int) -> String {
        """
        <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration>\
        <voice>\(voice)</voice><type>quarter</type><staff>\(staff)</staff></note>
        """
    }

    // Each entry as its time, in quarter notes, and its level.
    private static func summary(_ dynamicMap: DynamicMap<BeatTime>) -> [String] {
        let names: [Dynamic: String] = [.pp: "pp", .p: "p", .mf: "mf", .f: "f", .ff: "ff", .fff: "fff", .ffff: "ffff"]

        return dynamicMap.map { "\(BeatTime($0.time.numberValue * 4).plain) \(names[$0.dynamic] ?? $0.dynamic.plain)" }
    }

    // MARK: Private Instance Methods

    private func levels(_ format: Format,
                        _ items: [Item]) throws -> [String] {
        let part = switch format {
        case .abc:
            try #require(standardBeatParts(of: readABC("X:1\nT:T\nL:1/4\nK:C\n" + items.map(Self.abc).joined(separator: " ")))?.first)

        case .guido:
            try #require(standardBeatParts(of: readGuido("[ " + items.map(Self.guido).joined(separator: " ") + " ]"))?.first)

        case .musicXML:
            try onlyMusicXMLPart(Self.musicXML("<attributes><divisions>1</divisions></attributes>"
                    + items.map { Self.musicXML($0) as String }.joined()))
        }

        return Self.summary(part.dynamicMap)
    }

    // A whole note's worth of quarter notes, then one more, out to `format` and back.
    private func roundTrip(_ format: Format,
                           _ entries: [(Number, Dynamic)]) throws -> [String] {
        var noteTable = NoteTable<BeatTime, Pitch>()

        for index in 0...4 {
            noteTable.insert(attack: BeatTime(Number(numerator: index, denominator: 4)), duration: dur(1, 4), pitch: "C4")
        }

        let work = standardBeatWork(parts: [Part(name: "", noteTable: noteTable, dynamicMap: makeDynamicMap(entries))])
        let recovered = switch format {
        case .abc:
            try readABC(writeABC(work))

        case .guido:
            try readGuido(writeGuido(work))

        case .musicXML:
            try IvorExternTests.roundTrip(work, exporter: MusicXML.Exporter(), importer: MusicXML.Importer(), fileFormat: .musicXML)
        }

        return try Self.summary(#require(standardBeatParts(of: recovered)?.first).dynamicMap)
    }
}
