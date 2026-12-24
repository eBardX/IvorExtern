// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorDKM
@testable import IvorExtern
import Testing

struct JohnnySonicParserTests {
}

// MARK: -

extension JohnnySonicParserTests {
    @Test
    func parse_invalidData_throws() {
        let data = Data([0x00, 0x01, 0x02, 0x03])

        #expect(throws: (any Error).self) {
            try JohnnySonic.Parser().parse(data)
        }
    }

    // A `/GEQ` line with too few gains doesn't affect the music.
    @Test(arguments: [("/GEQ\n0.0 1.0 2.0\n", []),
                      ("/Chorus\n1.0 2.0 4.5 0.5 0\n", [.repairedContent])] as [(String, [ExternWarning.Kind])])
    func parse_reportsWhatItRepaired(dkm: String,
                                     expected: [ExternWarning.Kind]) throws {
        let warnings = WarningCollector()

        _ = try JohnnySonic.Parser().parse(Data(dkm.utf8), warnings: warnings)

        #expect(warnings.warnings.map(\.kind) == expected)
    }

    @Test
    func parse_validData_returnsScore() throws {
        let original = JohnnySonic.Score(commands: [.end])
        let data = try JohnnySonic.Formatter().format(original)

        let score = try JohnnySonic.Parser().parse(data)

        #expect(score.commands.contains(.end))
    }
}
