// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing

struct DynamicEventTests {
}

// MARK: -

extension DynamicEventTests {
    @Test
    func equality() {
        let event = DynamicEvent(scoreTime: .zero, kind: .mark(.p), staff: 1)
        let sameEvent = DynamicEvent(scoreTime: .zero, kind: .mark(.p), staff: 1)

        #expect(event == sameEvent)
    }

    @Test
    func inequality() {
        let event = DynamicEvent(scoreTime: .zero, kind: .mark(.p), staff: 1)

        #expect(event != DynamicEvent(scoreTime: scoreTime(1, 4), kind: .mark(.p), staff: 1))
        #expect(event != DynamicEvent(scoreTime: .zero, kind: .mark(.f), staff: 1))
        #expect(event != DynamicEvent(scoreTime: .zero, kind: .mark(.p), staff: 2))
        #expect(event != DynamicEvent(scoreTime: .zero, kind: .mark(.p)))
    }

    @Test
    func init_defaultsToNoStaff() {
        #expect(DynamicEvent(scoreTime: .zero, kind: .mark(.p)).staff == nil)
    }

    @Test
    func init_storesValues() {
        let event = DynamicEvent(scoreTime: scoreTime(1, 4), kind: .text("sfz"), staff: 2)

        #expect(event.scoreTime == scoreTime(1, 4))
        #expect(event.kind == .text("sfz"))
        #expect(event.staff == 2)
    }
}
