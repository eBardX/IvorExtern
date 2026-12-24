// © 2025–2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import Testing

struct GuidoParserTests {
}

// MARK: -

extension GuidoParserTests {
    @Test
    func parse_invalidData_throws() {
        let data = Data([0x00, 0x01, 0x02, 0x03])

        #expect(throws: (any Error).self) {
            try Guido.Parser().parse(data)
        }
    }

    @Test
    func parse_reportsWhatItRepaired() throws {
        let warnings = WarningCollector()

        _ = try Guido.Parser().parse(Data("[ c*0/4 d<2> e*1/0 ]".utf8), warnings: warnings)

        #expect(warnings.warnings.map(\.kind) == [.repairedContent])
        #expect(warnings.warnings.map(\.count) == [2])
        #expect(warnings.warnings.map(\.workIndex) == [nil])
    }

    @Test
    func parse_validData_returnsScore() throws {
        let data = Data("[ c d e ]".utf8)

        let score = try Guido.Parser().parse(data)

        #expect(score.voices.count == 1)
    }
}
