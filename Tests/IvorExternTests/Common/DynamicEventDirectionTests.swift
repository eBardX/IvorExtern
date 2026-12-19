// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import Testing

struct DynamicEventDirectionTests {
}

// MARK: -

extension DynamicEventDirectionTests {
    @Test
    func cases_areDistinct() {
        #expect(DynamicEvent.Direction.crescendo != .diminuendo)
    }
}
