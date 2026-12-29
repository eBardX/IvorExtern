// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorMXL
import IvorTiming
import IvorTuning
import Testing
import XestiTools

internal func firstNotes(of work: Work) throws -> [NoteTable<ScoreTime, Pitch>.Note] {
    try Array(#require(standardScoreParts(of: work)?.first).mergedNoteTable)
}

internal func harmonicPitches(_ work: Work) throws -> Set<Pitch> {
    try Set(firstNotes(of: work).filter { $0.extras?.isHarmonic == true }.map(\.startPitch))
}

// A chord of C4 and E4, the given ones harmonics.
internal func harpChordWork(harmonics: Set<Pitch>,
                            isHarp: Bool = true) -> Work {
    var noteTable = NoteTable<ScoreTime, Pitch>()

    for pitch in [Pitch.c4, .e4] {
        noteTable.insert(attack: .zero,
                         duration: .quarter,
                         pitch: pitch,
                         extras: harmonics.contains(pitch) ? Extras(elements: [.harmonic]) : nil)
    }

    return harpWork(noteTable: noteTable, isHarp: isHarp)
}

// A work of one part with these notes, for a harp or a violin.
internal func harpWork(noteTable: NoteTable<ScoreTime, Pitch>,
                       isHarp: Bool = true) -> Work {
    let entry: InstrumentCatalog.Entry = isHarp ? .harp : .violin
    let instrumentID = InstrumentID()

    return Work(content: .standardScore([Part(name: entry.instrument().name, noteTable: noteTable)],
                                        TempoMap(),
                                        MeterTable(),
                                        KeyTable()),
                instruments: [instrumentID: entry.instrument()],
                defaultInstrumentID: instrumentID)
}

internal func keyNumbers(_ work: Work) throws -> Set<NoteNumber> {
    try Set(#require(keyboardScoreParts(of: work)).flatMap(\.mergedNoteTable).map(\.startPitch))
}

internal func musicXMLRoundTrip(_ work: Work) throws -> Work {
    try roundTrip(work,
                  exporter: MusicXML.Exporter(),
                  importer: MusicXML.Importer(),
                  fileFormat: .musicXML)
}

internal func readHarmonic(name: String,
                           pitchKind: String,
                           before: String = "") throws -> Work {
    try readMusicXMLWithWarnings("""
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <part-list><score-part id="P1"><part-name>\(name)</part-name></score-part></part-list>
          <part id="P1"><measure number="1">
            <attributes><divisions>1</divisions></attributes>
            \(before)
            <note>
              <pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type>
              <notations><technical><harmonic><natural/>\(pitchKind)</harmonic></technical></notations>
            </note>
          </measure></part>
        </score-partwise>
        """).work
}

internal func writtenHarmonics(_ work: Work) throws -> [MXLHarmonic] {
    try MusicXML.Exporter().convert(work).parts.flatMap(\.measures).flatMap(\.items).flatMap { item -> [MXLHarmonic] in
        guard case let .note(note) = item
        else { return [] }

        return note.notations.flatMap(\.items).flatMap { notation -> [MXLHarmonic] in
            guard case let .technical(technical) = notation
            else { return [] }

            return technical.items.compactMap {
                guard case let .harmonic(harmonic) = $0
                else { return nil }

                return harmonic
            }
        }
    }
}
