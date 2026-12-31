// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorMXL
import Testing

struct MusicXMLParserTests {
}

// MARK: -

extension MusicXMLParserTests {
    @Test
    func parse_invalidData_throws() {
        let data = Data([0x00, 0x01, 0x02, 0x03])

        #expect(throws: (any Error).self) {
            try MusicXML.Parser().parse(data,
                                        compressed: false)
        }
    }

    // The archive holds only a `score.xml`, with no container to lead to it. Which file the score was
    // in doesn't change what's imported.
    @Test
    func parse_missingContainer_reportsNothing() throws {
        let warnings = WarningCollector()
        let archive = try #require(Data(base64Encoded: """
            UEsDBBQAAAAIAAAAIVwhtMMcYwAAAKkAAAAJAAAAc2NvcmUueG1sVY5LCoAwDESvUrLXKrhMc4ZeoWoWBdtK4uf6IirF5cy8GQZ1\
            KsLNGmQ7o7I5WDSW7GBoOyC8/WaJuhFW0MTZge+/OIfE5NFWgbbC9AbPyL+eOOgubPKeRhYHPdgX/03cx+gCUEsBAhQDFAAAAAgA\
            AAAhXCG0wxxjAAAAqQAAAAkAAAAAAAAAAAAAAKQBAAAAAHNjb3JlLnhtbFBLBQYAAAAAAQABADcAAACKAAAAAAA=
            """))

        let document = try MusicXML.Parser().parse(archive, compressed: true, warnings: warnings)

        guard case let .scorePartwise(score) = document.content
        else { Issue.record("Expected a score-partwise document"); return }

        #expect(score.parts.count == 1)
        #expect(warnings.warnings.isEmpty)
    }

    // Only the program can change what's imported.
    @Test
    func parse_reportsRepairsThatMatter() throws {
        let warnings = WarningCollector()
        let musicXML = """
            <score-partwise version="4.0">
              <part-list><score-part id="P1"><part-name font-size="9,2">Piano</part-name>
                <score-instrument id="I1"><instrument-name>Piano</instrument-name></score-instrument>
                <midi-instrument id="I1"><midi-program>0</midi-program></midi-instrument>
              </score-part></part-list>
              <part id="P1"><measure number="1">
                <harmony><root><root-step>C</root-step></root><kind>maj69</kind></harmony>
                <figured-bass/>
                <note><rest/><duration>0</duration></note>
              </measure></part>
            </score-partwise>
            """

        _ = try MusicXML.Parser().parse(Data(musicXML.utf8), compressed: false, warnings: warnings)

        #expect(warnings.warnings == [ExternWarning(kind: .repairedContent, count: 1, workIndex: nil)])
    }

    @Test
    func parse_reportsWhatItLost() throws {
        let warnings = WarningCollector()
        let musicXML = """
            <score-partwise>
              <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
              <part id="P1"><measure number="1" flavor="odd"><mystery/></measure></part>
            </score-partwise>
            """

        _ = try MusicXML.Parser().parse(Data(musicXML.utf8), compressed: false, warnings: warnings)

        //
        // The missing version isn't counted.
        //
        #expect(warnings.warnings.map(\.kind) == [.lostContent])
        #expect(warnings.warnings.map(\.count) == [2])
    }

    @Test
    func parse_validData_returnsDocument() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1">
                  <part-name>Piano</part-name>
                </score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <note>
                    <pitch><step>C</step><octave>4</octave></pitch>
                    <duration>4</duration>
                    <type>quarter</type>
                  </note>
                </measure>
              </part>
            </score-partwise>
            """
        let data = Data(musicXML.utf8)

        let document = try MusicXML.Parser().parse(data,
                                                   compressed: false)

        guard case let .scorePartwise(score) = document.content
        else { Issue.record("Expected a score-partwise document"); return }

        #expect(score.parts.count == 1)
    }
}
