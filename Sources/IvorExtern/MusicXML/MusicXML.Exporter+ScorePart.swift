// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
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
    // adds another, unless an earlier one already names the same definition
    // with the same data. A part with no instrument table entries declares
    // `work`'s default. Returns, by strand index, the `<score-instrument>` id
    // the notes of each such strand name.
    internal static func makeScorePart(id: String,
                                       part: Part<BeatTime, Pitch>,
                                       work: Work) -> (MusicXML.ScorePart, [Int: String]) {
        var instruments: [MXLScoreInstrument] = []
        var group2: [MusicXML.ScorePart.Group2] = []
        let first = _firstInstrument(part.instrumentTable,
                                     work: work)
        let strandFirsts = part.strands.enumerated().compactMap { index, strand in
            strand.instrumentTable.flatMap { _firstInstrument($0, work: work) }.map { (index, $0) }
        }

        // Elevation lives on the `PanMap` — it is the vertical angle of pan,
        // not a property of instrument — but MusicXML declares it inside
        // `<midi-instrument>`, so a part carrying elevation and no instrument
        // assignment at all still needs a `<score-instrument>`/
        // `<midi-instrument>` pair (named for the work's default, Vanilla
        // unless changed, as `MusicXML.Importer._makePanMap` assumes on the
        // way back in) for the
        // elevation to have anywhere to go. A level pan (the common case)
        // declares no elevation.
        let vertical = _firstPan(part.panMap)?.vertical
        let elevation = vertical.flatMap { $0.numberValue.isZero ? nil : $0.doubleValue }
        // The channel belongs to the part as a whole (its `midiChannel`
        // extra), but MusicXML declares it inside `<midi-instrument>` too,
        // so like elevation it needs a `<score-instrument>` even when the
        // part has no instrument assignment.
        let midiChannel = intValue(part.extras, .midiChannel).flatMap(UInt.init(exactly:)).flatMap(MXLMidi16.init(uintValue:))
        var declared: [(instrumentID: InstrumentID, extras: Extras?, id: String)] = []
        var strandInstruments: [Int: String] = [:]

        func declare(_ entry: (instrumentID: InstrumentID, extras: Extras?),
                     elevation: Double?,
                     midiChannel: MXLMidi16?) -> String {
            if let known = declared.first(where: { $0.instrumentID == entry.instrumentID && $0.extras == entry.extras }) {
                return known.id
            }

            let instrumentID = id + "-I\(declared.count + 1)"
            let instrument = work.instrument(entry.instrumentID) ?? work.defaultInstrument
            let (scoreInstrument, midiInstrument) = _makeInstrumentDeclaration(id: instrumentID,
                                                                               instrument: instrument,
                                                                               extras: entry.extras,
                                                                               elevation: elevation,
                                                                               midiChannel: midiChannel)

            instruments.append(scoreInstrument)

            if let midiInstrument {
                group2.append(MusicXML.ScorePart.Group2(midiInstrument: midiInstrument))
            }

            declared.append((entry.instrumentID, entry.extras, instrumentID))

            return instrumentID
        }

        if first != nil || elevation != nil || midiChannel != nil || !strandFirsts.isEmpty {
            _ = declare(first ?? (work.defaultInstrumentID, nil), elevation: elevation, midiChannel: midiChannel)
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
    // entry. An entry that returns to the default names `work`'s default.
    private static func _firstInstrument(_ instrumentTable: InstrumentTable<BeatTime>,
                                         work: Work) -> (instrumentID: InstrumentID, extras: Extras?)? {
        var first: (instrumentID: InstrumentID, extras: Extras?)?

        for entry in instrumentTable where first == nil {
            first = (work.resolvedInstrumentID(entry.instrumentID), entry.extras)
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

    // One `<score-instrument>`, named and abbreviated as the definition is,
    // with its sound ID as `<instrument-sound>`, and the `<midi-instrument>` that goes with it if it has anything to
    // say: the program and bank the definition sounds as (see
    // `Instrument.generalMIDIProgram`), and the entry's volume and unpitched
    // note, the latter else derived from the name.
    private static func _makeInstrumentDeclaration(id instrumentID: String,
                                                   instrument: Instrument,
                                                   extras: Extras?,
                                                   elevation: Double?,
                                                   midiChannel: MXLMidi16?) -> (MXLScoreInstrument, MXLMidiInstrument?) {
        let virtualInstrumentData = MXLVirtualInstrumentData(instrumentSound: instrument.profile.soundID?.stringValue)
        let scoreInstrument = MXLScoreInstrument(id: instrumentID,
                                                 name: instrument.name,
                                                 abbreviation: instrument.shortName,
                                                 virtualInstrumentData: virtualInstrumentData)
        let sound = instrument.generalMIDIProgram
        let midiProgram = sound.flatMap { MXLMidi128(uintValue: $0.program.uintValue) }
        // `<midi-bank>` numbers banks from 1; a definition's bank, from 0.
        let midiBank = sound?.bank.flatMap { MXLMidi16384(uintValue: $0.uintValue + 1) }
        let exactUnpitched = intValue(extras, .midiUnpitched)
        let derivedUnpitched = generalMIDIPercussionNote(name: instrument.name).map { $0 + 1 }
        let midiUnpitched = (exactUnpitched ?? derivedUnpitched).flatMap(UInt.init(exactly:)).flatMap(MXLMidi128.init(uintValue:))
        let volume = doubleValue(extras, .midiVolume)

        // `<midi-program>` is optional per the MusicXML schema, so a part
        // with only a channel, or an entry returning to the default imported
        // from a volume-only `<midi-instrument>` (see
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
