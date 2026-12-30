// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing
import XestiNumbers

struct ExportBeatGridTests {
}

// MARK: -

extension ExportBeatGridTests {
    @Test
    func init_freeMeter_hasNoBeats() {
        let grid = ExportBeatGrid(ExportBar(customPulse: nil,
                                            extras: nil,
                                            isMeterWritten: true,
                                            isPickup: false,
                                            length: dur(5, 4),
                                            meter: .free,
                                            start: scoreTime(1)))

        #expect(grid.edges.isEmpty)
        #expect(grid.beat(at: 0) == nil)
        #expect(grid.tupletWindows(around: frac(1, 12)).isEmpty)
        #expect(grid.end == frac(5, 4))
    }

    @Test
    func init_pickup_startsPartWayThroughAFullBar() {
        let grid = ExportBeatGrid(ExportBar(customPulse: nil,
                                            extras: nil,
                                            isMeterWritten: true,
                                            isPickup: true,
                                            length: dur(1, 4),
                                            meter: meter("4/4"),
                                            start: .zero))

        #expect(grid.start == frac(3, 4))
        #expect(grid.end == 1)
        #expect(grid.middle == frac(1, 2))
        #expect(grid.position(of: scoreTime(1, 8)) == frac(7, 8))
        #expect(grid.time(at: frac(7, 8)) == scoreTime(1, 8))
    }

    @Test
    func tupletWindows_areBeatThenPartsThenPairsThenBar() {
        let grid = ExportBeatGrid(ExportBar(customPulse: nil,
                                            extras: nil,
                                            isMeterWritten: true,
                                            isPickup: false,
                                            length: dur(1),
                                            meter: meter("4/4"),
                                            start: scoreTime(3)))
        let windows = grid.tupletWindows(around: frac(1, 3))

        #expect(windows.map(\.start) == [frac(1, 4), frac(1, 4), frac(5, 16), frac(5, 16), 0, frac(1, 4), 0])
        #expect(windows.map(\.end) == [frac(1, 2), frac(3, 8), frac(3, 8), frac(11, 32), frac(1, 2), frac(3, 4), 1])
    }
}
