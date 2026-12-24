// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorABC
@testable import IvorExtern
import Testing

struct ABCParserTests {
}

// MARK: -

extension ABCParserTests {
    @Test
    func parse_invalidData_throws() {
        let data = Data([0x00, 0x01, 0x02, 0x03])

        #expect(throws: (any Error).self) {
            try ABC.Parser().parse(data)
        }
    }

    // Text between tunes, and a version it doesn't know, don't affect the music.
    @Test(arguments: [("%abc-2.0\nX:1\nT:Test\nK:C\nCDEF|\n\nabc\n", []),
                      ("%abc-2.0\n%%abc-charset klingon\nX:1\nT:Test\nK:C\nCDEF|\n", [.repairedContent]),
                      ("X:1\nT:Test\nE:abc\nK:C\nCDEF|\n", [.lostContent])] as [(String, [ExternWarning.Kind])])
    func parse_reportsWhatItLostOrRepaired(abc: String,
                                           expected: [ExternWarning.Kind]) throws {
        let warnings = WarningCollector()

        _ = try ABC.Parser().parse(Data(abc.utf8), warnings: warnings)

        #expect(warnings.warnings.map(\.kind) == expected)
    }

    @Test
    func parse_validData_returnsTunebook() throws {
        let abc = """
            X:1
            T:Test Tune
            L:1/4
            K:C
            C D E F|
            """
        let data = Data(abc.utf8)

        let tunebook = try ABC.Parser().parse(data)

        #expect(tunebook.tunes.count == 1)
    }
}
