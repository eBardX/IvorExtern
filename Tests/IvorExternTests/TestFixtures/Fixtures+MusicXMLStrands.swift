// © 2026 John Gary Pusey (see LICENSE.md)

// MusicXML parts with several staves or voices, for the strand import and
// round-trip tests. Each is one 4/4 measure at one division per quarter.
extension Fixtures {

    // MARK: Internal Type Properties

    // A melody in voice 1 whose third note dips onto the lower staff, over
    // a bass line in voice 5.
    static let crossStaffMusicXML = musicXMLScore(scoreParts: _scorePart("P1", "Piano", program: 1),
                                                  parts: _part("P1", attributes: _attributes(staves: 2, clefs: ["G2", "F4"]), body: """
                                                      \(_note("E", 5, 1, voice: 1, staff: 1))
                                                      \(_note("D", 5, 1, voice: 1, staff: 1))
                                                      \(_note("G", 3, 1, voice: 1, staff: 2))
                                                      \(_note("C", 5, 1, voice: 1, staff: 1))
                                                      <backup><duration>4</duration></backup>
                                                      \(_note("C", 3, 4, voice: 5, staff: 2))
                                                      """))

    // A rest with a fermata on each staff of a piano, at the same moment.
    static let fermataBothStavesMusicXML = musicXMLScore(scoreParts: _scorePart("P1", "Piano", program: 1),
                                                         parts: _part("P1", attributes: _attributes(staves: 2, clefs: ["G2", "F4"]), body: """
                                                             \(_note("C", 5, 2, voice: 1, staff: 1))
                                                             \(_fermataRest(voice: 1, staff: 1))
                                                             <backup><duration>4</duration></backup>
                                                             \(_note("C", 3, 2, voice: 5, staff: 2))
                                                             \(_fermataRest(voice: 5, staff: 2))
                                                             """))

    // Flutes 1 and 2 on one staff, as voices 1 and 2.
    static let flutesMusicXML = musicXMLScore(scoreParts: _scorePart("P1", "Flutes", program: 74),
                                              parts: _part("P1", attributes: _attributes(staves: 1, clefs: ["G2"]), body: """
                                                  \(_note("A", 5, 4, voice: 1))
                                                  <backup><duration>4</duration></backup>
                                                  \(_note("F", 5, 4, voice: 2))
                                                  """))

    // A fugue's three voices on two staves: voices 1 and 2 on the upper,
    // voice 5 on the lower.
    static let fugueMusicXML = musicXMLScore(scoreParts: _scorePart("P1", "Harpsichord", program: 7),
                                             parts: _part("P1", attributes: _attributes(staves: 2, clefs: ["G2", "F4"]), body: """
                                                 \(_note("G", 5, 4, voice: 1, staff: 1))
                                                 <backup><duration>4</duration></backup>
                                                 \(_note("C", 5, 4, voice: 2, staff: 1))
                                                 <backup><duration>4</duration></backup>
                                                 \(_note("C", 3, 4, voice: 5, staff: 2))
                                                 """))

    // Three staves (treble, bass, bass): the manuals in voices 1 and 5, the
    // pedals in voice 9, with a sustain pedal across the first half.
    static let organMusicXML = musicXMLScore(scoreParts: _scorePart("P1", "Organ", program: 20),
                                             parts: _part("P1", attributes: _attributes(staves: 3, clefs: ["G2", "F4", "F4"]), body: """
                                                 <direction><direction-type><pedal type="start"/></direction-type></direction>
                                                 \(_note("E", 5, 2, voice: 1, staff: 1))
                                                 <direction><direction-type><pedal type="stop"/></direction-type></direction>
                                                 \(_note("E", 5, 2, voice: 1, staff: 1))
                                                 <backup><duration>4</duration></backup>
                                                 \(_note("C", 4, 4, voice: 5, staff: 2))
                                                 <backup><duration>4</duration></backup>
                                                 \(_note("C", 2, 4, voice: 9, staff: 3))
                                                 """))

    // A two-staff piano: p written on the upper staff only, a sustain pedal
    // over the first half, two half notes above and a whole note below.
    static let pianoMusicXML = pianoMusicXML(lowerDynamic: nil)

    // MARK: Internal Type Methods

    static func musicXMLScore(partList: String? = nil,
                              scoreParts: String,
                              parts: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list>\(partList ?? scoreParts)</part-list>
          \(parts)
        </score-partwise>
        """
    }

    // A two-staff piano with p on the upper staff and, if given, its own
    // dynamic on the lower.
    static func pianoMusicXML(lowerDynamic: String?) -> String {
        let lower = lowerDynamic.map { "<direction><direction-type><dynamics><\($0)/></dynamics></direction-type><staff>2</staff></direction>" } ?? ""

        return musicXMLScore(scoreParts: _scorePart("P1", "Piano", program: 1),
                             parts: _part("P1", attributes: _attributes(staves: 2, clefs: ["G2", "F4"]), body: """
                                 <direction><direction-type><dynamics><p/></dynamics></direction-type><staff>1</staff></direction>
                                 <direction><direction-type><pedal type="start"/></direction-type></direction>
                                 \(_note("E", 5, 2, voice: 1, staff: 1))
                                 <direction><direction-type><pedal type="stop"/></direction-type></direction>
                                 \(_note("E", 5, 2, voice: 1, staff: 1))
                                 <backup><duration>4</duration></backup>
                                 \(lower)
                                 \(_note("C", 3, 4, voice: 5, staff: 2))
                                 """))
    }

    // MARK: Private Type Methods

    private static func _attributes(staves: Int,
                                    clefs: [String]) -> String {
        let clefItems = clefs.enumerated().map { index, clef in
            let number = staves > 1 ? #" number="\#(index + 1)""# : ""

            return "<clef\(number)><sign>\(clef.prefix(1))</sign><line>\(clef.suffix(1))</line></clef>"
        }

        return "<attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time>"
            + (staves > 1 ? "<staves>\(staves)</staves>" : "")
            + clefItems.joined()
            + "</attributes>"
    }

    private static func _fermataRest(voice: Int,
                                     staff: Int) -> String {
        "<note><rest/><duration>2</duration><voice>\(voice)</voice><type>half</type><staff>\(staff)</staff>"
            + "<notations><fermata/></notations></note>"
    }

    private static func _note(_ step: String,
                              _ octave: Int,
                              _ duration: Int,
                              voice: Int,
                              staff: Int? = nil) -> String {
        let type = [1: "quarter", 2: "half", 4: "whole"][duration] ?? "quarter"
        let staffItem = staff.map { "<staff>\($0)</staff>" } ?? ""

        return "<note><pitch><step>\(step)</step><octave>\(octave)</octave></pitch><duration>\(duration)</duration>"
            + "<voice>\(voice)</voice><type>\(type)</type>\(staffItem)</note>"
    }

    private static func _part(_ id: String,
                              attributes: String,
                              body: String) -> String {
        """
        <part id="\(id)">
          <measure number="1">
            \(attributes)
            \(body)
          </measure>
        </part>
        """
    }

    private static func _scorePart(_ id: String,
                                   _ name: String,
                                   program: Int) -> String {
        """
        <score-part id="\(id)"><part-name>\(name)</part-name>\
        <score-instrument id="\(id)-I1"><instrument-name>\(name)</instrument-name></score-instrument>\
        <midi-instrument id="\(id)-I1"><midi-program>\(program)</midi-program></midi-instrument></score-part>
        """
    }
}
