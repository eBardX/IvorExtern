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
        let event = DynamicEvent(beatTime: .zero, kind: .mark(.p), staff: 1)
        let sameEvent = DynamicEvent(beatTime: .zero, kind: .mark(.p), staff: 1)

        #expect(event == sameEvent)
    }

    @Test
    func inequality() {
        let event = DynamicEvent(beatTime: .zero, kind: .mark(.p), staff: 1)

        #expect(event != DynamicEvent(beatTime: beat(1, 4), kind: .mark(.p), staff: 1))
        #expect(event != DynamicEvent(beatTime: .zero, kind: .mark(.f), staff: 1))
        #expect(event != DynamicEvent(beatTime: .zero, kind: .mark(.p), staff: 2))
        #expect(event != DynamicEvent(beatTime: .zero, kind: .mark(.p)))
    }

    @Test
    func init_defaultsToNoStaff() {
        #expect(DynamicEvent(beatTime: .zero, kind: .mark(.p)).staff == nil)
    }

    @Test
    func init_storesValues() {
        let event = DynamicEvent(beatTime: beat(1, 4), kind: .text("sfz"), staff: 2)

        #expect(event.beatTime == beat(1, 4))
        #expect(event.kind == .text("sfz"))
        #expect(event.staff == 2)
    }
}
