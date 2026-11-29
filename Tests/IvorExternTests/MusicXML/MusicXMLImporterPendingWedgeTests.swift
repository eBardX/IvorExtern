// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import Testing

struct MusicXMLImporterPendingWedgeTests {
}

// MARK: -

extension MusicXMLImporterPendingWedgeTests {
    @Test
    func init_noStaff() {
        let wedge = MusicXML.Importer.PendingWedge(beatTime: .zero,
                                                   dynamic: .f,
                                                   kind: .diminuendo,
                                                   staff: nil)

        #expect(wedge.kind == .diminuendo)
        #expect(wedge.staff == nil)
    }

    @Test
    func init_storesValues() {
        let wedge = MusicXML.Importer.PendingWedge(beatTime: beat(1, 2),
                                                   dynamic: .p,
                                                   kind: .crescendo,
                                                   staff: 2)

        #expect(wedge.beatTime == beat(1, 2))
        #expect(wedge.dynamic == .p)
        #expect(wedge.kind == .crescendo)
        #expect(wedge.staff == 2)
    }
}
