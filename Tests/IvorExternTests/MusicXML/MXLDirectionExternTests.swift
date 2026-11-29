// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import Testing

struct MXLDirectionExternTests {
}

// MARK: -

extension MXLDirectionExternTests {
    @Test
    func placed_setsTheStaff_keepingTheRest() throws {
        let direction = try #require(items(in: parseMusicXMLScore(Fixtures.pianoMusicXML)).lazy.compactMap { item -> MXLDirection? in
            guard case let .direction(direction) = item
            else { return nil }

            return direction
        }.first)
        let staff = try #require(MXLStaff(uintValue: 2))
        let placed = direction.placed(staff: staff)

        #expect(direction.staff?.uintValue == 1)
        #expect(placed.staff?.uintValue == 2)
        #expect(placed.kind == direction.kind)
        #expect(placed.placement == direction.placement)
    }
}
