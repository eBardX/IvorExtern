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
        let wedge = MusicXML.Importer.PendingWedge(kind: .diminuendo,
                                                   scoreTime: .zero,
                                                   staff: nil)

        #expect(wedge.kind == .diminuendo)
        #expect(wedge.staff == nil)
    }

    @Test
    func init_storesValues() {
        let wedge = MusicXML.Importer.PendingWedge(kind: .crescendo,
                                                   scoreTime: scoreTime(1, 2),
                                                   staff: 2)

        #expect(wedge.scoreTime == scoreTime(1, 2))
        #expect(wedge.kind == .crescendo)
        #expect(wedge.staff == 2)
    }
}
