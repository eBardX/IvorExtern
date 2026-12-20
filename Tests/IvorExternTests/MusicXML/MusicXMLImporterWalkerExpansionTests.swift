// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMXL
import Testing

struct MusicXMLImporterWalkerExpansionTests {
    private let fourFour = "<attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>"
    private let repeatStop = #"<attributes><measure-style><measure-repeat type="stop"/></measure-style></attributes>"#
}

// MARK: -

extension MusicXMLImporterWalkerExpansionTests {
    @Test
    func plan_measureRepeat_expandsEmptyCoveredMeasuresFromThePattern() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>P</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration></note>
                </measure>
                <measure number="2">
                  <note><pitch><step>D</step><octave>4</octave></pitch><duration>4</duration></note>
                </measure>
                <measure number="3">
                  <attributes>
                    <measure-style>
                      <measure-repeat type="start">2</measure-repeat>
                    </measure-style>
                  </attributes>
                </measure>
                <measure number="4">
                </measure>
                <measure number="5">
                  <attributes>
                    <measure-style>
                      <measure-repeat type="stop">2</measure-repeat>
                    </measure-style>
                  </attributes>
                </measure>
              </part>
            </score-partwise>
            """
        let score = try parseMusicXMLScore(musicXML)
        let part = try #require(score.parts.first)
        var expansion = MusicXML.Importer.Walker.Expansion()

        let plans = part.measures.enumerated().map { index, measure in
            expansion.plan(measure, at: index, in: part)
        }

        guard case let .items(patternMeasure3) = plans[2],
              case let .items(patternMeasure4) = plans[3],
              case let .items(measure5) = plans[4]
        else {
            Issue.record("expected .items for every planned measure")
            return
        }

        #expect(patternMeasure3 == part.measures[0].items + part.measures[2].items)
        #expect(patternMeasure4 == part.measures[1].items)
        #expect(measure5 == part.measures[4].items)
    }

    @Test
    func plan_measureRepeat_playsAcrossABackwardRepeat() throws {
        let notes = try playedNotes([#"\#(fourFour)<barline location="left"><repeat direction="forward"/></barline>"# + musicXMLNote("C"),
                                     #"\#(repeatStart(1))<barline location="right"><repeat direction="backward"/></barline>"#,
                                     repeatStop + musicXMLNote("D")])

        #expect(notes == ["C@0", "C@4", "C@8", "C@12", "D@16"])
    }

    @Test
    func plan_measureRepeat_writtenOutMeasure_playsOnce() throws {
        let notes = try playedNotes([fourFour + musicXMLNote("C"),
                                     repeatStart(1) + musicXMLNote("C"),
                                     repeatStop + musicXMLNote("D")])

        #expect(notes == ["C@0", "C@4", "D@8"])
    }

    @Test
    func plan_multipleRest_coveredMeasureAlreadyHasNotes_returnsItemsAsWritten() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>P</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>
                    <measure-style>
                      <multiple-rest>2</multiple-rest>
                    </measure-style>
                  </attributes>
                  <note><rest/><duration>4</duration></note>
                </measure>
              </part>
            </score-partwise>
            """
        let score = try parseMusicXMLScore(musicXML)
        let part = try #require(score.parts.first)
        var expansion = MusicXML.Importer.Walker.Expansion()

        let plan = expansion.plan(part.measures[0],
                                  at: 0,
                                  in: part)

        guard case let .items(items) = plan
        else {
            Issue.record("expected .items")
            return
        }

        #expect(items == part.measures[0].items)
    }

    @Test
    func plan_multipleRest_emptyCoveredMeasures_synthesizesRests() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>P</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <attributes>
                    <measure-style>
                      <multiple-rest>2</multiple-rest>
                    </measure-style>
                  </attributes>
                </measure>
                <measure number="2">
                </measure>
                <measure number="3">
                  <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration></note>
                </measure>
              </part>
            </score-partwise>
            """
        let score = try parseMusicXMLScore(musicXML)
        let part = try #require(score.parts.first)
        var expansion = MusicXML.Importer.Walker.Expansion()

        let plans = part.measures.enumerated().map { index, measure in
            expansion.plan(measure, at: index, in: part)
        }

        guard case .syntheticRest = plans[0],
              case .syntheticRest = plans[1],
              case let .items(thirdItems) = plans[2]
        else {
            Issue.record("expected two synthetic rests followed by written items")
            return
        }

        #expect(thirdItems == part.measures[2].items)
    }

    @Test(arguments: [("3", "4", 3, 9), ("6", "8", 3, 9), ("4", "4", 4, 12)])
    func plan_multipleRest_lastsAsManyMeasuresOfItsTime(beats: String,
                                                        beatType: String,
                                                        duration: Int,
                                                        attack: Int) throws {
        let time = "<time><beats>\(beats)</beats><beat-type>\(beatType)</beat-type></time>"
        let notes = try playedNotes(["<attributes><divisions>1</divisions>\(time)</attributes>" + musicXMLNote("C", duration: duration),
                                     "<attributes><measure-style><multiple-rest>2</multiple-rest></measure-style></attributes>",
                                     "",
                                     musicXMLNote("D", duration: duration)])

        #expect(notes == ["C@0", "D@\(attack)"])
    }

    @Test
    func plan_noMeasureStyle_returnsWrittenItemsUnchanged() throws {
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
              <part-list>
                <score-part id="P1"><part-name>P</part-name></score-part>
              </part-list>
              <part id="P1">
                <measure number="1">
                  <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration></note>
                </measure>
              </part>
            </score-partwise>
            """
        let score = try parseMusicXMLScore(musicXML)
        let part = try #require(score.parts.first)
        var expansion = MusicXML.Importer.Walker.Expansion()

        let plan = expansion.plan(part.measures[0],
                                  at: 0,
                                  in: part)

        guard case let .items(items) = plan
        else {
            Issue.record("expected .items")
            return
        }

        #expect(items == part.measures[0].items)
    }

    @Test
    func plan_oneMeasureRepeat_replaysItsPatternEachMeasure() throws {
        let notes = try playedNotes([fourFour + musicXMLNote("C"),
                                     repeatStart(1),
                                     "",
                                     repeatStop + musicXMLNote("D"),
                                     repeatStart(1),
                                     repeatStop + musicXMLNote("E")])

        #expect(notes == ["C@0", "C@4", "C@8", "D@12", "D@16", "E@20"])
    }

    @Test(arguments: [#"<beat-repeat type="start" slashes="1"/>"#,
                      #"<slash type="start"/>"#])
    func plan_otherMeasureStyles_changeNothing(style: String) throws {
        let notes = try playedNotes([fourFour + musicXMLNote("C"),
                                     "<attributes><measure-style>\(style)</measure-style></attributes>" + musicXMLNote("D")])

        #expect(notes == ["C@0", "D@4"])
    }

    @Test
    func plan_twoMeasureRepeat_replaysItsPatternInOrder() throws {
        let notes = try playedNotes([fourFour + musicXMLNote("C"),
                                     musicXMLNote("D"),
                                     repeatStart(2),
                                     "",
                                     repeatStop + musicXMLNote("E")])

        #expect(notes == ["C@0", "D@4", "C@8", "D@12", "E@16"])
    }

    @Test
    func plan_twoMeasureRepeat_writtenOutMeasure_keepsItsPlaceInThePattern() throws {
        let notes = try playedNotes([fourFour + musicXMLNote("C"),
                                     musicXMLNote("D"),
                                     repeatStart(2),
                                     musicXMLNote("F"),
                                     "",
                                     repeatStop + musicXMLNote("E")])

        #expect(notes == ["C@0", "D@4", "C@8", "F@12", "C@16", "E@20"])
    }
}
