// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing

struct DynamicEventKindTests {
}

// MARK: -

extension DynamicEventKindTests {
    @Test
    func equality() {
        #expect(DynamicEvent.Kind.hairpin(direction: .crescendo, end: scoreTime(1, 4)) == .hairpin(direction: .crescendo, end: scoreTime(1, 4)))
        #expect(DynamicEvent.Kind.mark(.p) == .mark(.p))
        #expect(DynamicEvent.Kind.text("sfz") == .text("sfz"))
        #expect(DynamicEvent.Kind.words("cresc.", direction: .crescendo) == .words("cresc.", direction: .crescendo))
    }

    @Test
    func inequality() {
        #expect(DynamicEvent.Kind.hairpin(direction: .crescendo, end: scoreTime(1, 4)) != .hairpin(direction: .diminuendo, end: scoreTime(1, 4)))
        #expect(DynamicEvent.Kind.hairpin(direction: .crescendo, end: scoreTime(1, 4)) != .hairpin(direction: .crescendo, end: scoreTime(1, 2)))
        #expect(DynamicEvent.Kind.mark(.p) != .mark(.f))
        #expect(DynamicEvent.Kind.mark(.p) != .text("p"))
        #expect(DynamicEvent.Kind.mark(.p) != .mark(.p, text: "fp"))
        #expect(DynamicEvent.Kind.text("sfz") != .text("fp"))
        #expect(DynamicEvent.Kind.words("cresc.", direction: .crescendo) != .words("dim.", direction: .diminuendo))
    }
}
