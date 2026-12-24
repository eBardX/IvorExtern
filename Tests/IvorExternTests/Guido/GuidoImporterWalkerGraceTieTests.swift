// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import Testing

struct GuidoImporterWalkerGraceTieTests {
}

// MARK: -

extension GuidoImporterWalkerGraceTieTests {
    @Test
    func init_isNotTied() {
        let tie = Guido.Importer.Walker.GraceTie()

        #expect(!tie.isTied)
        #expect(tie.open.isEmpty)
    }

    // However it's written, only the grace note is tied, not the note after the main one.
    @Test(arguments: [(#"[ \grace(\tieBegin:1 c1/16) c/4 \tieEnd:1 c ]"#, true),
                      (#"[ \grace(d1/16 \tieBegin:1 c) c/4 \tieEnd:1 c ]"#, true),
                      (#"[ \grace(c1/16 \tieEnd) c/4 c ]"#, true),
                      (#"[ \grace(\tieBegin:1 c1/16 c \tieEnd:1) c/4 c ]"#, false),
                      (#"[ \grace(c1/16) c/4 c ]"#, false)])
    func read_graceTie_tiesOnlyTheGraceNote(gmn: String,
                                            isTied: Bool) throws {
        let notes = try guidoNotes(gmn)

        #expect(notes.map(\.duration) == [dur(1, 4), dur(1, 4)])
        #expect(notes.first?.ornamentation?.graceBefore?.isTiedToMainNote == isTied)
    }
}
