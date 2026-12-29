// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorTuning
import Testing

struct MusicXMLImporterBracketEndsTests {
}

// MARK: -

extension MusicXMLImporterBracketEndsTests {
    @Test
    func range_bothEnds_isInOrderWhicheverIsHigher() {
        #expect(MusicXML.Importer.BracketEnds(bottom: .c4, top: .g4).range == .c4 ... .g4)
        #expect(MusicXML.Importer.BracketEnds(bottom: .g4, top: .c4).range == .c4 ... .g4)
    }

    @Test
    func range_missingAnEnd_isNil() {
        #expect(MusicXML.Importer.BracketEnds().range == nil)
        #expect(MusicXML.Importer.BracketEnds(bottom: .c4).range == nil)
        #expect(MusicXML.Importer.BracketEnds(top: .g4).range == nil)
    }
}
