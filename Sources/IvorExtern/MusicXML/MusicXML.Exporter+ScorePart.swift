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
    // The part's first instrument is its first `<score-instrument>`. Every
    // other instrument a strand plays adds another, from its own instrument
    // table if it has one and the part's if not, unless an earlier one
    // already names the same definition with the same data and the same
    // balance: a later entry, as an instrument change, and a strand with a
    // balance, as the same instruments at its own volume (see
    // `_makeInstrumentDeclaration`). A part with no instrument table
    // entries declares `work`'s default. The result says which the notes of
    // each strand name, from when.
    internal static func makeScorePart(id: String,
                                       part: Part<BeatTime, Pitch>,
                                       work: Work) -> (MusicXML.ScorePart, PartInstruments) {
        var instruments: [MXLScoreInstrument] = []
        var group2: [MusicXML.ScorePart.Group2] = []
        var midiInstruments: [String: MXLMidiInstrument] = [:]
        let first = _entries(part.instrumentTable, work: work).first?.entry
        let strandEntries = part.strands.map { _entries($0.instrumentTable ?? part.instrumentTable, work: work) }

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
        let hasMore = part.strands.contains { $0.instrumentTable != nil || $0.balance != 0 } || strandEntries.contains { $0.count > 1 }
        var declared: [(entry: (instrumentID: InstrumentID, extras: Extras?, balance: Int), id: String)] = []

        func declare(_ entry: (instrumentID: InstrumentID, extras: Extras?),
                     balance: Int,
                     elevation: Double? = nil,
                     midiChannel: MXLMidi16? = nil) -> String {
            if let known = declared.first(where: { $0.entry == (entry.instrumentID, entry.extras, balance) }) {
                return known.id
            }

            let instrumentID = id + "-I\(declared.count + 1)"
            let instrument = work.instrument(entry.instrumentID) ?? work.defaultInstrument
            let (scoreInstrument, midiInstrument) = _makeInstrumentDeclaration(id: instrumentID,
                                                                               instrument: instrument,
                                                                               extras: entry.extras,
                                                                               balance: balance,
                                                                               elevation: elevation,
                                                                               midiChannel: midiChannel)

            instruments.append(scoreInstrument)

            if let midiInstrument {
                group2.append(MusicXML.ScorePart.Group2(midiInstrument: midiInstrument))
                midiInstruments[instrumentID] = midiInstrument
            }

            declared.append(((entry.instrumentID, entry.extras, balance), instrumentID))

            return instrumentID
        }

        var firstID: String?
        var timelines: [[(time: BeatTime, id: String)]] = []

        if first != nil || elevation != nil || midiChannel != nil || hasMore {
            let defaultEntry = (instrumentID: work.defaultInstrumentID, extras: Extras?.none)

            firstID = declare(first ?? defaultEntry, balance: 0, elevation: elevation, midiChannel: midiChannel)

            for (strand, entries) in zip(part.strands, strandEntries) {
                var timeline: [(time: BeatTime, id: String)] = []

                for (offset, change) in (entries.isEmpty ? [(time: .zero, entry: defaultEntry)] : entries).enumerated() {
                    let instrumentID = declare(change.entry, balance: strand.balance)

                    if timeline.last?.id != instrumentID {
                        timeline.append((time: offset == 0 ? .zero : change.time, id: instrumentID))
                    }
                }

                timelines.append(timeline)
            }
        }

        return (MusicXML.ScorePart(id: id,
                                   name: MXLPartName(value: part.name, text: MXLPartName.Text()),
                                   instrument: instruments,
                                   group2: group2),
                PartInstruments(firstID: firstID,
                                midiInstruments: midiInstruments,
                                strandTimelines: timelines))
    }

    // MARK: Private Type Methods

    // A `<midi-instrument>` volume, a percentage, scaled by `balance`,
    // to four decimal places, so that the balance and volume read back.
    private static func _balancedVolume(_ volume: Double?,
                                        balance: Int) -> Double {
        let base = volume ?? Double(defaultChannelVolume) * 100 / 127

        return (min(base * balanceFactor(balance), 100) * 10_000).rounded() / 10_000
    }

    // An instrument table's entries, each with its definition: one that
    // returns to the default names `work`'s default.
    private static func _entries(_ instrumentTable: InstrumentTable<BeatTime>,
                                 work: Work) -> [(time: BeatTime, entry: (instrumentID: InstrumentID, extras: Extras?))] {
        instrumentTable.map { (time: $0.time, entry: (instrumentID: work.resolvedInstrumentID($0.instrumentID), extras: $0.extras)) }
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
    //
    // A strand's balance scales the volume, which scales channel volume
    // (CC 7) and so follows the same curve as velocity (see
    // `balanceFactor(_:)`): from the entry's volume, or else from
    // `defaultChannelVolume`, clamped to 100. A positive balance on a loud
    // part loses its top.
    private static func _makeInstrumentDeclaration(id instrumentID: String,
                                                   instrument: Instrument,
                                                   extras: Extras?,
                                                   balance: Int,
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
        let volume = balance == 0 ? doubleValue(extras, .midiVolume) : _balancedVolume(doubleValue(extras, .midiVolume), balance: balance)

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
