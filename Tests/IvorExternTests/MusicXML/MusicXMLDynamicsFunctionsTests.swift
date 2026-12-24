// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import Testing

struct MusicXMLDynamicsFunctionsTests {
}

// MARK: -

extension MusicXMLDynamicsFunctionsTests {
    @Test
    func convertToMusicXMLDynamics_mark_fixedCases_matchIgnoringCase() {
        let marks: [(String, MXLDynamics.Item)] = [("FZ", .fz),
                                                   ("rf", .rf),
                                                   ("rfz", .rfz),
                                                   ("sf", .sf),
                                                   ("SFZ", .sfz)]

        for (mark, item) in marks {
            #expect(convertToMusicXMLDynamics(mark: mark) == item)
        }
    }

    @Test
    func convertToMusicXMLDynamics_mark_namesEveryFixedItem() {
        #expect(convertToMusicXMLDynamics(mark: "p") == .p)
        #expect(convertToMusicXMLDynamics(mark: "fp") == .fp)
        #expect(convertToMusicXMLDynamics(mark: "SFZ") == .sfz)
        #expect(convertToMusicXMLDynamics(mark: "poco f") == .otherDynamics(MXLOtherText(value: "poco f")))
    }

    @Test
    func convertToMusicXMLDynamics_mark_otherText_becomesOtherDynamics() {
        #expect(convertToMusicXMLDynamics(mark: "subito") == .otherDynamics(MXLOtherText(value: "subito")))
    }

    @Test
    func dynamicWords_noWords_isNil() {
        #expect(dynamicWords(MXLDirection()) == nil)
        #expect(dynamicWords(MXLDirection(kind: [MXLDirection.Kind(content: .text("dolce"))])) == nil)
    }

    @Test
    func dynamicWords_severalPiecesInOneContent_areReadTogether() throws {
        let content = MXLDirection.Kind.Content.words([.words(MXLFormattedTextID(value: "poco")),
                                                       .words(MXLFormattedTextID(value: "cresc."))])
        let words = try #require(dynamicWords(MXLDirection(kind: [MXLDirection.Kind(content: content)])))

        #expect(words.text == "poco cresc.")
    }

    @Test
    func dynamicWords_severalWords_areReadTogether() throws {
        let kinds = ["poco", "cresc."].map { MXLDirection.Kind(content: .text($0)) }
        let words = try #require(dynamicWords(MXLDirection(kind: kinds)))

        #expect(words.direction == .crescendo)
        #expect(words.text == "poco cresc.")
    }

    @Test(arguments: [(MXLDynamics.Item.mf, "mf"),
                      (.sfzp, "sfzp"),
                      (.otherDynamics(MXLOtherText(value: "subito")), "subito")])
    func notatedDynamicsText_mark_isAsWritten(item: MXLDynamics.Item,
                                              text: String) {
        let direction = MXLDirection(kind: [MXLDirection.Kind(content: .text("dolce")),
                                            MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [item, .p])]))])

        #expect(notatedDynamicsText(direction) == text)
    }

    @Test
    func notatedDynamicsText_noMark_isNil() {
        let empty = MXLDirection(kind: [MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [])]))])

        #expect(notatedDynamicsText(MXLDirection()) == nil)
        #expect(notatedDynamicsText(empty) == nil)
    }
}
