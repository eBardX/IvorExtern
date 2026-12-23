// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

// The levels `DynamicMapBuilder` makes of `events`.
internal func builtDynamicLevels(_ events: [DynamicEvent]) -> [DynamicLevel] {
    DynamicMapBuilder.dynamicMap(of: events).map { DynamicLevel(time: $0.time, dynamic: $0.dynamic) }
}

internal func dynamicLevels(_ levels: [(Number, Dynamic)]) -> [DynamicLevel] {
    levels.map { DynamicLevel(time: ScoreTime($0.0), dynamic: $0.1) }
}

internal func hairpinEvent(_ direction: DynamicEvent.Direction,
                           _ start: Number,
                           _ end: Number) -> DynamicEvent {
    DynamicEvent(scoreTime: ScoreTime(start), kind: .hairpin(direction: direction, end: ScoreTime(end)))
}

internal func markEvent(_ time: Number,
                        _ dynamic: Dynamic) -> DynamicEvent {
    DynamicEvent(scoreTime: ScoreTime(time), kind: .mark(dynamic))
}

internal func hairpinABC(_ item: HairpinItem) -> String {
    switch item {
    case .close:
        "!<)!"

    case let .mark(name):
        "!\(name)!"

    case .note:
        "C"

    case .open:
        "!<(!"
    }
}

internal func hairpinGuido(_ item: HairpinItem) -> String {
    switch item {
    case .close:
        #"\crescEnd"#

    case let .mark(name):
        #"\intens<"\#(name)">"#

    case .note:
        "c1/4"

    case .open:
        #"\crescBegin"#
    }
}

internal func hairpinItemXML(_ item: HairpinItem) -> String {
    switch item {
    case .close:
        #"<direction><direction-type><wedge type="stop"/></direction-type></direction>"#

    case let .mark(name):
        "<direction><direction-type><dynamics><\(name)/></dynamics></direction-type></direction>"

    case .note:
        hairpinNoteXML(voice: 1, staff: 1)

    case .open:
        #"<direction><direction-type><wedge type="crescendo"/></direction-type></direction>"#
    }
}

internal func hairpinMusicXML(_ measure: String) -> String {
    """
    <?xml version="1.0" encoding="UTF-8"?>
    <score-partwise version="4.0">
      <part-list><score-part id="P1"><part-name>P</part-name></score-part></part-list>
      <part id="P1"><measure number="1">\(measure)</measure></part>
    </score-partwise>
    """
}

internal func hairpinNoteXML(voice: Int,
                             staff: Int) -> String {
    """
    <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration>\
    <voice>\(voice)</voice><type>quarter</type><staff>\(staff)</staff></note>
    """
}

// Each entry as its time, in quarter notes, and its level.
internal func hairpinSummary(_ dynamicMap: DynamicMap<ScoreTime>) -> [String] {
    let names: [Dynamic: String] = [.pp: "pp", .p: "p", .mf: "mf", .f: "f", .ff: "ff", .fff: "fff", .ffff: "ffff"]

    return dynamicMap.map { "\(ScoreTime($0.time.numberValue * 4).plain) \(names[$0.dynamic] ?? $0.dynamic.plain)" }
}

internal func hairpinLevels(_ format: HairpinFormat,
                            _ items: [HairpinItem]) throws -> [String] {
    let part = switch format {
    case .abc:
        try #require(standardScoreParts(of: readABC("X:1\nT:T\nL:1/4\nK:C\n" + items.map(hairpinABC).joined(separator: " ")))?.first)

    case .guido:
        try #require(standardScoreParts(of: readGuido("[ " + items.map(hairpinGuido).joined(separator: " ") + " ]"))?.first)

    case .musicXML:
        try onlyMusicXMLPart(hairpinMusicXML("<attributes><divisions>1</divisions></attributes>"
                + items.map(hairpinItemXML).joined()))
    }

    return hairpinSummary(part.dynamicMap)
}

// A whole note's worth of quarter notes, then one more, out to `format` and back.
internal func hairpinRoundTrip(_ format: HairpinFormat,
                               _ entries: [(Number, Dynamic)]) throws -> [String] {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for index in 0...4 {
        noteTable.insert(attack: ScoreTime(Number(numerator: index, denominator: 4)), duration: dur(1, 4), pitch: "C4")
    }

    let work = standardScoreWork(parts: [Part(name: "", noteTable: noteTable, dynamicMap: makeDynamicMap(entries))])
    let recovered = switch format {
    case .abc:
        try readABC(writeABC(work))

    case .guido:
        try readGuido(writeGuido(work))

    case .musicXML:
        try roundTrip(work, exporter: MusicXML.Exporter(), importer: MusicXML.Importer(), fileFormat: .musicXML)
    }

    return try hairpinSummary(#require(standardScoreParts(of: recovered)?.first).dynamicMap)
}

// A quarter note at each of `marks`, which is a level, other mark or words, or nothing.
internal func dynamicQuarters(_ marks: [String]) -> [String] {
    marks.flatMap { mark -> [String] in
        var kinds: [String] = []

        if let words = DynamicWords(mark) {
            kinds = (words.level == nil ? [] : ["<dynamics><\(mark.prefix(1))/></dynamics>"]) + ["<words>\(words.text)</words>"]
        } else if !mark.isEmpty {
            kinds = ["<dynamics><\(mark)/></dynamics>"]
        }

        return kinds.map { musicXMLDirection($0) } + [musicXMLNote("C")]
    }
}

// A `<direction>` of `kind`, with an `<offset>` unless it's 0.
internal func musicXMLDirection(_ kind: String,
                                _ offset: Double = 0) -> String {
    "<direction><direction-type>\(kind)</direction-type>" + (offset == 0 ? "" : "<offset>\(offset)</offset>") + "</direction>"
}

// Where `DirectionPlacer` puts the last direction of a measure of `items`, of four divisions
// each quarter, when it's written at `time`; both in whole notes.
internal func placedDirectionTime(_ items: [String],
                                  writtenAt time: Number) throws -> Number {
    let score = try parseMusicXMLScore(musicXMLDocument([items]))
    let measureItems = score.parts[0].measures[0].items
    let direction = try #require(directions(in: score).last)

    return MusicXML.Importer.DirectionPlacer(measureItems).place(direction,
                                                                 writtenAt: MusicXML.Duration(numberValue: time),
                                                                 divisions: 4).numberValue
}

// A change written in `words`.
internal func wordsEvent(_ words: String,
                         _ direction: DynamicEvent.Direction,
                         _ time: Number,
                         staff: UInt? = nil) -> DynamicEvent {
    DynamicEvent(scoreTime: ScoreTime(time), kind: .words(words, direction: direction), staff: staff)
}

// The ramps among the shapes of `dynamicMap`.
internal func dynamicRamps(_ dynamicMap: DynamicMap<ScoreTime>) -> [DynamicShape.Ramp] {
    DynamicShape.shapes(of: dynamicMap).compactMap {
        guard case let .ramp(ramp) = $0
        else { return nil }

        return ramp
    }
}
