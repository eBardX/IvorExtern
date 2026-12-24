// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing

struct DynamicWordsTests {
}

// MARK: -

extension DynamicWordsTests {
    @Test(arguments: [("cresc.", DynamicEvent.Direction.crescendo),
                      ("Crescendo", .crescendo),
                      ("più cresc.", .crescendo),
                      ("cresc. poco a poco", .crescendo),
                      ("cresc.   _   _", .crescendo),
                      ("dim.", .diminuendo),
                      ("poco decresc.", .diminuendo),
                      ("morendo.", .diminuendo),
                      ("calando", .diminuendo),
                      ("smorz.", .diminuendo),
                      ("perdendosi", .diminuendo)])
    func init_change_hasItsDirection(text: String,
                                     direction: DynamicEvent.Direction) throws {
        let words = try #require(DynamicWords(text))

        #expect(words.direction == direction)
        #expect(words.level == nil)
    }

    @Test
    func init_levelAhead_isApart() throws {
        let words = try #require(DynamicWords("p  cresc."))

        #expect(words.level == .p)
        #expect(words.text == "cresc.")
    }

    @Test(arguments: ["", "dolce", "cre", "scen", "do", "senza cresc.", "non dim.", "p"])
    func init_otherText_isNil(text: String) {
        #expect(DynamicWords(text) == nil)
    }
}
