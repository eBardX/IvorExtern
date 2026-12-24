// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct GuidoImporterRepeatItemMarkTests {
}

// MARK: -

extension GuidoImporterRepeatItemMarkTests {
    @Test(arguments: [("1.", [1]),
                      ("1, 2", [1, 2]),
                      ("1-3", [1, 2, 3]),
                      ("1.–3., 5", [1, 2, 3, 5]),
                      ("12", [12]),
                      ("ok", []),
                      ("", []),
                      ("0", []),
                      ("-2", [2]),
                      ("1-99999", [1, 99_999])] as [(String, Set<Int>)])
    func endingNumbers(text: String,
                       expected: Set<Int>) {
        #expect(Guido.Importer.RepeatItem.Mark.endingNumbers(in: text) == expected)
    }
}
