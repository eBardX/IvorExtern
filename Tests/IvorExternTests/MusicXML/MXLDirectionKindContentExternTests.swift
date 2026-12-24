// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import Testing

struct MXLDirectionKindContentExternTests {
}

// MARK: -

extension MXLDirectionKindContentExternTests {
    @Test
    func text_isOneWordsElement() {
        let content = MXLDirection.Kind.Content.text("dolce")

        #expect(content == .words([.words(MXLFormattedTextID(value: "dolce"))]))
    }

    @Test
    func text_keepsAnEmptyValue() {
        guard case let .words(pieces) = MXLDirection.Kind.Content.text("")
        else { Issue.record("Expected words"); return }

        #expect(pieces == [.words(MXLFormattedTextID(value: ""))])
    }
}
