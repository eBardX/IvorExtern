// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorGMN
import Testing

struct GuidoImporterRepeatItemContentTests {
}

// MARK: -

extension GuidoImporterRepeatItemContentTests {
    @Test
    func mark_carriesItsMark() {
        let content = Guido.Importer.RepeatItem.Content.mark(.endingStart([1, 2]))

        guard case let .mark(.endingStart(numbers)) = content
        else { Issue.record("Expected the start of an ending"); return }

        #expect(numbers == [1, 2])
    }

    @Test
    func symbol_carriesItsSymbol() throws {
        let note = try makeGMNNote(name: .e)
        let content = Guido.Importer.RepeatItem.Content.symbol(.note(note))

        guard case let .symbol(symbol) = content
        else { Issue.record("Expected a symbol"); return }

        #expect(symbol == .note(note))
    }
}
