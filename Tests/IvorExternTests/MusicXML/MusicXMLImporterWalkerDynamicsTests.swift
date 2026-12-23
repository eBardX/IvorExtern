// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import Testing
import XestiNumbers

struct MusicXMLImporterWalkerDynamicsTests {
}

// MARK: -

extension MusicXMLImporterWalkerDynamicsTests {
    @Test
    func handleWedge_continue_changesNothing() {
        var context = MusicXML.Importer.Context()

        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .crescendo), at: .zero, writtenAt: .zero, staff: 1, &context)
        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .continue), at: scoreTime(1), writtenAt: scoreTime(1), staff: 1, &context)

        #expect(context.pendingWedges.count == 1)
        #expect(context.directionDynamicEvents.isEmpty)
    }

    @Test
    func handleWedge_numbers_pairStopsWithTheirStarts() {
        var context = MusicXML.Importer.Context()

        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .crescendo, number: MXLNumberLevel(uintValue: 1)),
                                             at: .zero,
                                             writtenAt: .zero,
                                             staff: 1,
                                             &context)
        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .diminuendo, number: MXLNumberLevel(uintValue: 2)),
                                             at: scoreTime(1),
                                             writtenAt: scoreTime(1),
                                             staff: 2,
                                             &context)
        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .stop, number: MXLNumberLevel(uintValue: 1)),
                                             at: scoreTime(2),
                                             writtenAt: scoreTime(2),
                                             staff: 1,
                                             &context)

        #expect(context.directionDynamicEvents == [DynamicEvent(scoreTime: .zero,
                                                                kind: .hairpin(direction: .crescendo, end: scoreTime(2)),
                                                                staff: 1)])
        #expect(context.pendingWedges.count == 1)
    }

    @Test
    func handleWedge_stopAtItsStart_isSkippedUnlessWrittenLater() {
        var context = MusicXML.Importer.Context()

        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .crescendo), at: .zero, writtenAt: .zero, staff: nil, &context)
        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .stop), at: .zero, writtenAt: .zero, staff: nil, &context)

        #expect(context.directionDynamicEvents.isEmpty)

        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .crescendo), at: .zero, writtenAt: .zero, staff: nil, &context)
        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .stop), at: .zero, writtenAt: scoreTime(1), staff: nil, &context)

        #expect(context.directionDynamicEvents.map(\.kind) == [.hairpin(direction: .crescendo, end: scoreTime(1))])
    }

    @Test
    func handleWedge_stopWithNoStart_isSkipped() {
        var context = MusicXML.Importer.Context()

        MusicXML.Importer.Walker.handleWedge(MXLWedge(kind: .stop), at: scoreTime(1), writtenAt: scoreTime(1), staff: nil, &context)

        #expect(context.directionDynamicEvents.isEmpty)
    }

    @Test(arguments: [(MXLDynamics.Item.p, DynamicEvent.Kind.mark(.p)),
                      (.fp, .mark(.p, text: "fp")),
                      (.sfz, .text("sfz"))])
    func recordDynamics_mark_keepsTextThatIsNotTheLevelsName(item: MXLDynamics.Item,
                                                             kind: DynamicEvent.Kind) {
        let direction = MXLDirection(kind: [MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [item])]))])
        var context = MusicXML.Importer.Context()

        MusicXML.Importer.Walker.recordDynamics(direction, at: scoreTime(1), staff: 2, &context)

        #expect(context.directionDynamicEvents == [DynamicEvent(scoreTime: scoreTime(1), kind: kind, staff: 2)])
    }

    @Test
    func recordDynamics_noDynamics_recordsNothing() {
        var context = MusicXML.Importer.Context()

        MusicXML.Importer.Walker.recordDynamics(MXLDirection(), at: .zero, staff: nil, &context)

        #expect(context.directionDynamicEvents.isEmpty)
    }

    @Test
    func recordDynamics_sound_winsOverTheMarkAndKeepsItsText() throws {
        let sound = MXLSound(dynamics: 50)
        let direction = MXLDirection(kind: [MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [.p])]))],
                                     sound: sound)
        let level = try #require(convertToDynamic(sound))
        var context = MusicXML.Importer.Context()

        MusicXML.Importer.Walker.recordDynamics(direction, at: .zero, staff: nil, &context)

        #expect(context.directionDynamicEvents.map(\.kind) == [.mark(level, text: "p")])
    }

    @Test
    func recordWords_levelAhead_isAMarkOfItsOwn() throws {
        var context = MusicXML.Importer.Context()

        try MusicXML.Importer.Walker.recordWords(#require(DynamicWords("p cresc.")), at: scoreTime(1), staff: 1, &context)
        try MusicXML.Importer.Walker.recordWords(#require(DynamicWords("dim.")), at: scoreTime(2), staff: nil, &context)

        #expect(context.directionDynamicEvents == [DynamicEvent(scoreTime: scoreTime(1), kind: .mark(.p), staff: 1),
                                                   wordsEvent("cresc.", .crescendo, 1, staff: 1),
                                                   wordsEvent("dim.", .diminuendo, 2)])
    }

    // The level between the hairpins is Ivor's own, so it isn't written.
    @Test
    func roundTrip_accentBetweenHairpins_addsNoLevel() throws {
        let stop = musicXMLDirection(#"<wedge type="stop"/>"#)
        let items = [musicXMLDirection("<dynamics><p/></dynamics>"),
                     musicXMLDirection(#"<wedge type="crescendo"/>"#),
                     musicXMLNote("C"),
                     stop,
                     musicXMLDirection("<dynamics><fz/></dynamics>"),
                     musicXMLDirection(#"<wedge type="diminuendo"/>"#),
                     musicXMLNote("D"),
                     stop,
                     musicXMLNote("E", duration: 8)]
        let text = try writeMusicXML(readMusicXMLText(musicXMLDocument([items])))

        #expect(text.matches(of: /<(f|fz|mf|mp|p|pp)\/>/).map { String($0.output.1) } == ["p", "fz"])
    }

    // Two marks on one note, in either order.
    @Test(arguments: [["sf", "p"], ["p", "sf"]])
    func roundTrip_twoMarksOnANote_keepsBoth(marks: [String]) throws {
        let items = dynamicQuarters(["f", ""]) + marks.map { "<direction><direction-type><dynamics><\($0)/></dynamics></direction-type></direction>" }
        let text = try writeMusicXML(readMusicXMLText(musicXMLDocument([items + dynamicQuarters(["", ""])])))

        #expect(text.matches(of: /<(f|p|sf)\/>/).map { String($0.output.1) } == ["f"] + marks)
    }

    @Test(arguments: [["p cresc.", "", "f", ""],
                      ["p cresc.", "", "p", ""],
                      ["p", "cresc.", "", "f"],
                      ["p cresc.", "sf", "", "f"],
                      ["f dim.", "", "sf", "p"],
                      ["p cresc.", "", "più cresc.", "", "ff"]])
    func roundTrip_words_areWrittenAsWords(marks: [String]) throws {
        let work = try readMusicXMLText(musicXMLDocument([dynamicQuarters(marks)]))
        let text = try writeMusicXML(work)
        let again = try readMusicXMLText(text)

        #expect(!text.contains("<wedge"))
        #expect(text.matches(of: /<words[^>]*>([^<]*)<\/words>/).map { String($0.output.1) } == marks.compactMap { DynamicWords($0)?.text })
        let maps = [work, again].map { standardScoreParts(of: $0)?.first?.dynamicMap }

        #expect(maps[0]?.map(\.time) == maps[1]?.map(\.time))
        #expect(maps[0]?.map(\.dynamic) == maps[1]?.map(\.dynamic))
    }
}
