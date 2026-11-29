// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning

private import IvorGeneralMIDI
private import IvorMIDI
private import XestiNumbers
private import XestiTools

// A part's `<score-part>`: its name, and its instruments.
extension MusicXML.Exporter {

    // MARK: Internal Type Methods

    // A part's own name is its `<part-name>` — `determinePartName(_:)` reads
    // that directly, unlike Guido's single `\instrument`-name identity
    // channel — so the name and the (optional) instrument assignment travel
    // independently and neither has to stand in for the other.
    //
    // The part's first instrument is its first `<score-instrument>`, and the
    // first instrument of each strand with an instrument table of its own
    // adds another, unless an earlier one already names it with the same
    // data. Returns, by strand index, the `<score-instrument>` id the notes
    // of each such strand name.
    internal static func makeScorePart(id: String,
                                       part: Part<BeatTime, Pitch>) -> (MusicXML.ScorePart, [Int: String]) {
        var instruments: [MXLScoreInstrument] = []
        var group2: [MusicXML.ScorePart.Group2] = []
        let first = _firstInstrument(part.instrumentTable)
        let strandFirsts = part.strands.enumerated().compactMap { index, strand in
            strand.instrumentTable.flatMap(_firstInstrument).map { (index, $0) }
        }

        // Elevation lives on the `PanMap` — it is the vertical angle of pan,
        // not a property of instrument — but MusicXML declares it inside
        // `<midi-instrument>`, so a part carrying elevation and no instrument
        // assignment at all still needs a `<score-instrument>`/
        // `<midi-instrument>` pair (named for `.vanilla`, as
        // `MusicXML.Importer._makePanMap` assumes on the way back in) for the
        // elevation to have anywhere to go. A level pan (the common case)
        // declares no elevation.
        let vertical = _firstPan(part.panMap)?.vertical
        let elevation = vertical.flatMap { $0.numberValue.isZero ? nil : $0.doubleValue }
        // The channel belongs to the part as a whole (its `midiChannel`
        // extra), but MusicXML declares it inside `<midi-instrument>` too,
        // so like elevation it needs a `<score-instrument>` even when the
        // part has no instrument assignment.
        let midiChannel = intValue(part.extras, .midiChannel).flatMap(UInt.init(exactly:)).flatMap(MXLMidi16.init(uintValue:))
        var declared: [(instrument: Instrument, extras: Extras?, id: String)] = []
        var strandInstruments: [Int: String] = [:]

        func declare(_ entry: (instrument: Instrument, extras: Extras?),
                     elevation: Double?,
                     midiChannel: MXLMidi16?) -> String {
            if let known = declared.first(where: { $0.instrument == entry.instrument && $0.extras == entry.extras }) {
                return known.id
            }

            let instrumentID = id + "-I\(declared.count + 1)"
            let (scoreInstrument, midiInstrument) = _makeInstrumentDeclaration(id: instrumentID,
                                                                               instrument: entry.instrument,
                                                                               extras: entry.extras,
                                                                               elevation: elevation,
                                                                               midiChannel: midiChannel)

            instruments.append(scoreInstrument)

            if let midiInstrument {
                group2.append(MusicXML.ScorePart.Group2(midiInstrument: midiInstrument))
            }

            declared.append((entry.instrument, entry.extras, instrumentID))

            return instrumentID
        }

        if first != nil || elevation != nil || midiChannel != nil || !strandFirsts.isEmpty {
            _ = declare(first ?? (.vanilla, nil), elevation: elevation, midiChannel: midiChannel)
        }

        for (index, entry) in strandFirsts {
            strandInstruments[index] = declare(entry, elevation: nil, midiChannel: nil)
        }

        return (MusicXML.ScorePart(id: id,
                                   name: MXLPartName(value: part.name, text: MXLPartName.Text()),
                                   instrument: instruments,
                                   group2: group2),
                strandInstruments)
    }

    // MARK: Private Type Methods

    // The earliest `InstrumentTable` entry only. A `<score-part>` carries at
    // most one static `<score-instrument>`/`<midi-instrument>` pair, so a
    // mid-piece instrument change (unlike a mid-piece tempo, pan, or dynamic
    // change, all of which have a `<direction>`/`<sound>` home mid-measure)
    // has no lossless home in this exporter and is dropped after the first
    // entry.
    private static func _firstInstrument(_ instrumentTable: InstrumentTable<BeatTime>) -> (instrument: Instrument, extras: Extras?)? {
        var first: (instrument: Instrument, extras: Extras?)?

        for entry in instrumentTable where first == nil {
            first = (entry.instrument, entry.extras)
        }

        return first
    }

    // The earliest `PanMap` entry only, for the one datum MusicXML declares
    // statically per part rather than mid-measure: elevation, its vertical
    // angle. The horizontal angle needs no such lookup — every entry becomes
    // its own `<direction>`/`<sound pan="...">` in `_panDirectives`.
    private static func _firstPan(_ panMap: PanMap<BeatTime>) -> Pan? {
        var first: Pan?

        for entry in panMap where first == nil {
            first = entry.pan
        }

        return first
    }

    // One `<score-instrument>`, and the `<midi-instrument>` that goes with
    // it if it has anything to say.
    private static func _makeInstrumentDeclaration(id instrumentID: String,
                                                   instrument: Instrument,
                                                   extras: Extras?,
                                                   elevation: Double?,
                                                   midiChannel: MXLMidi16?) -> (MXLScoreInstrument, MXLMidiInstrument?) {
        let scoreInstrument = MXLScoreInstrument(id: instrumentID,
                                                 name: stringValue(extras, .instrumentName) ?? instrument.stringValue,
                                                 abbreviation: stringValue(extras, .instrumentAbbreviation))
        let exactProgram = intValue(extras, .midiProgram)
        let derivedProgram = GM1Instrument(name: instrument.stringValue).map { Int($0.program.uintValue) }
        let midiProgram = (exactProgram ?? derivedProgram).flatMap(UInt.init(exactly:)).flatMap(MXLMidi128.init(uintValue:))
        // `<midi-bank>` numbers banks from 1; the `midiBank` extra, from 0.
        let midiBank = intValue(extras, .midiBank).flatMap { $0 >= 0 ? MXLMidi16384(uintValue: UInt($0 + 1)) : nil }
        let exactUnpitched = intValue(extras, .midiUnpitched)
        let derivedUnpitched = generalMIDIPercussionNote(name: instrument.stringValue).map { $0 + 1 }
        let midiUnpitched = (exactUnpitched ?? derivedUnpitched).flatMap(UInt.init(exactly:)).flatMap(MXLMidi128.init(uintValue:))
        let volume = doubleValue(extras, .midiVolume)

        // `<midi-program>` is optional per the MusicXML schema, so a part
        // with only a channel, or a `.vanilla` instrument imported from a
        // bank/volume/unpitched-only `<midi-instrument>` (see
        // `MusicXML.Importer._makeInstrumentTable`), still round-trips its
        // data even though no program can be derived for it — emitting the
        // element on any one field being present, not gating the whole thing
        // on `midiProgram` alone.
        guard midiProgram != nil || midiChannel != nil || midiBank != nil ||
              midiUnpitched != nil || volume != nil || elevation != nil
        else { return (scoreInstrument, nil) }

        return (scoreInstrument, MXLMidiInstrument(id: instrumentID,
                                                   midiChannel: midiChannel,
                                                   midiBank: midiBank,
                                                   midiProgram: midiProgram,
                                                   midiUnpitched: midiUnpitched,
                                                   volume: volume,
                                                   elevation: elevation))
    }
}
