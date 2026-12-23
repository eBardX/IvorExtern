// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

//
// A one-part work in `plainMeter` whose part plays `pitches` as quarter notes, played by each
// catalog entry from its bar, in the keys (fifths) from theirs. The bars count as 4/4 whatever the
// meter, so in 8/4 bar 1 is the middle of the first.
//
internal func transposingWork(_ instruments: [(Int, InstrumentCatalog.Entry)],
                              keys: [(Int, Int)],
                              pitches: [Pitch],
                              partName: String = "Winds",
                              plainMeter: String = "4/4") throws -> Work {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for (index, pitch) in pitches.enumerated() {
        noteTable.insert(attack: ScoreTime.zero + .quarter * Number(index),
                         duration: .quarter,
                         pitch: pitch)
    }

    var definitions: [InstrumentID: Instrument] = [:]
    var instrumentTable = InstrumentTable<ScoreTime>()

    for (bar, entry) in instruments {
        let instrumentID = InstrumentID()

        definitions[instrumentID] = entry.instrument()
        instrumentTable.insert(time: ScoreTime.zero + .quarter * Number(4 * bar),
                               instrumentID: instrumentID)
    }

    let defaultID = InstrumentID()

    definitions[defaultID] = .vanilla

    var keyTable = KeyTable<ScoreTime>()

    for (bar, fifths) in keys {
        try keyTable.insert(time: ScoreTime.zero + .quarter * Number(4 * bar),
                            key: key(fifths, nil))
    }

    var meterTable = MeterTable()

    try meterTable.insert(scoreTime: .zero, meter: Meter(plain: plainMeter).require())

    return Work(name: "Transposing",
                content: .standardScore([Part(name: partName,
                                              noteTable: noteTable,
                                              instrumentTable: instrumentTable)],
                                        TempoMap(),
                                        meterTable,
                                        keyTable),
                instruments: definitions,
                defaultInstrumentID: defaultID)
}

internal func musicXMLImportedTransposingWork(partName: String,
                                              instrumentSound: String? = nil,
                                              attributes: String = "",
                                              notes: [(String, Int)],
                                              secondMeasure: (attributes: String, note: (String, Int))? = nil,
                                              isConcertScore: Bool = false,
                                              warnings: WarningCollector = WarningCollector()) throws -> Work {
    let sound = instrumentSound.map { "<instrument-sound>\($0)</instrument-sound>" } ?? ""
    let instrument = #"<score-instrument id="P1-I1"><instrument-name>\#(partName)</instrument-name>\#(sound)</score-instrument>"#
    let body = notes.map { step, octave in
        "<note><pitch><step>\(step)</step><octave>\(octave)</octave></pitch><duration>1</duration><type>quarter</type></note>"
    }.joined()
    let second = secondMeasure.map { measure in
        #"<measure number="2"><attributes>\#(measure.attributes)</attributes>"#
            + "<note><pitch><step>\(measure.note.0)</step><octave>\(measure.note.1)</octave></pitch>"
            + "<duration>4</duration><type>whole</type></note></measure>"
    } ?? ""
    let musicXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          \(isConcertScore ? "<defaults><concert-score/></defaults>" : "")
          <part-list><score-part id="P1"><part-name>\(partName)</part-name>\(instrument)</score-part></part-list>
          <part id="P1">
            <measure number="1">
              <attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time>\(attributes)</attributes>
              \(body)
              <forward><duration>\(4 - notes.count)</duration></forward>
            </measure>
            \(second)
          </part>
        </score-partwise>
        """
    let document = try MusicXML.Parser().parse(Data(musicXML.utf8), compressed: false)

    return try MusicXML.Importer().convert(document, warnings: warnings)
}

internal func musicXMLKeyFifths(in score: MusicXML.Score) -> [Int] {
    items(in: score).compactMap { item -> [Int]? in
        guard case let .attributes(attributes) = item
        else { return nil }

        return attributes.key.compactMap {
            guard case let .traditionalKey(key) = $0.content
            else { return nil }

            return key.fifths.intValue
        }
    }.flatMap(\.self)
}

//
// Each `<transpose>` as "diatonic chromatic octave-change".
//
internal func musicXMLTransposes(in score: MusicXML.Score) -> [String] {
    items(in: score).compactMap { item -> [String]? in
        guard case let .attributes(attributes) = item,
              case let .transpose(transposes) = attributes.content
        else { return nil }

        return transposes.map {
            "\($0.content.diatonic?.intValue ?? 0) \(Int($0.content.chromatic)) \($0.content.octaveChange?.intValue ?? 0)"
        }
    }.flatMap(\.self)
}

internal func musicXMLWrittenPitches(in score: MusicXML.Score) -> [String] {
    var result: [String] = []

    for note in pitchedNotes(in: score) {
        guard let written = IvorExternTests.pitch(note)
        else { continue }

        let alter = written.alter ?? 0
        let accidental = alter < 0 ? "b" : alter > 0 ? "#" : ""

        result.append("\(String(describing: written.step).uppercased())\(accidental)\(written.octave.uintValue)")
    }

    return result
}

//
// The sole part of `work`, as the ABC exporter writes it, in the work's concert keys.
//
internal func writtenVoice(_ work: Work) throws -> ABC.Exporter.WrittenVoice {
    let part = try #require(standardScoreParts(of: work)?.first)

    return try ABC.Exporter.WrittenVoice(WrittenPart(part, in: work),
                                         concertKeyTable: work.scoreKeyTable ?? KeyTable())
}

//
// A rest of one division, on `staff` if given, for asking which `<transpose>` applies to it.
//
internal func mxlRestNote(staff: UInt? = nil) throws -> MXLNote {
    try MXLNote(content: .regularNote(fullNote: MXLFullNote(isChord: false,
                                                            content: .rest(MXLRest())),
                                      duration: MXLPositiveDivisions(intValue: 1).require(),
                                      tie: []),
                staff: staff.flatMap { MXLStaff(uintValue: $0) })
}

//
// A `<transpose>` of `chromatic` semitones and `diatonic` steps, for `staff` if given.
//
internal func mxlTranspose(chromatic: Double,
                           diatonic: Int? = nil,
                           double: MXLDouble? = nil,
                           staff: UInt? = nil) -> MXLTranspose {
    MXLTranspose(content: .init(diatonic: diatonic.flatMap { MXLDiatonicSteps(intValue: $0) },
                                chromatic: chromatic,
                                double: double),
                 number: staff.flatMap { MXLStaffNumber(uintValue: $0) })
}

//
// The clef each strand is given when a part that plays `pitches` on `entry` has none hinted.
//
internal func statedClefs(_ entry: InstrumentCatalog.Entry,
                          _ pitches: [Pitch]) throws -> [String?] {
    let work = try transposingWork([(0, entry)], keys: [(0, 0)], pitches: pitches)
    let part = try #require(standardScoreParts(of: work)?.first)

    return ExportLayout.statingClefs(of: part, in: work).strands.map { stringValue($0.extras, .exportClef) }
}
