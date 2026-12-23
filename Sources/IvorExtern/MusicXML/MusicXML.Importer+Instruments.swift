// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorMXL
internal import IvorTiming
internal import IvorTuning

private import XestiTools

// A part's instruments: which `<score-instrument>` each strand plays, from
// when, and at what volume.
extension MusicXML.Importer {

    // MARK: Internal Type Methods

    // Gives each of a part's `strands` the instruments its notes name (see
    // `instrumentSegments`), and the balance that the volume of the first
    // gives, measured from the default volume, which is where a balance the
    // exporter wrote started. A strand whose instruments have different
    // volumes is reported, since a balance can't change. Returns the part's
    // instrument table, its first strand's; any strand whose instruments
    // differ from it gets one of its own.
    internal static func assignInstruments(to strands: inout [Strand<ScoreTime, Pitch>],
                                           segments: [[(time: ScoreTime, id: String?)]],
                                           scorePart: MusicXML.ScorePart,
                                           transpositionEvents: [(scoreTime: ScoreTime, transpose: MXLTranspose.Content)],
                                           instruments: InstrumentCollector,
                                           warnings: inout [ExternWarning.Kind: Int]) -> InstrumentTable<ScoreTime> {
        let defaultVolume = Double(defaultChannelVolume) * 100 / 127
        var partTable: InstrumentTable<ScoreTime>?

        for index in strands.indices {
            let volumes = segments[index].map { _volume(scorePart, id: $0.id) ?? defaultVolume }
            let volume = volumes.first ?? defaultVolume
            let (balance, isClamped) = importedBalance(volume: volume,
                                                       reference: defaultVolume)

            strands[index].balance = balance

            if isClamped {
                warnings[.clampedVolume, default: 0] += 1
            }

            if volumes.contains(where: { $0 != volume }) {
                warnings[.ignoredVolumeChange, default: 0] += 1
            }

            var tableWarnings: [ExternWarning.Kind: Int] = [:]
            let table = makeInstrumentTable(scorePart,
                                            segments: segments[index],
                                            transpositionEvents: transpositionEvents,
                                            instruments: instruments,
                                            warnings: &tableWarnings)

            if let partTable {
                guard !_sameInstruments(table, partTable)
                else { continue }

                strands[index].instrumentTable = table
            } else {
                partTable = table
            }

            warnings.merge(tableWarnings, uniquingKeysWith: +)
        }

        return partTable ?? InstrumentTable<ScoreTime>()
    }

    // The `<score-instrument>` a strand plays from each time on, the first
    // from the start, by the `<instrument>` its pitched notes name (none
    // naming the part's first, `firstID`). A note naming another than the
    // note before it changes instrument only if an `<instrument-change>` to
    // it lies between the two (or before it, for the first note), and from
    // there; otherwise it's one note naming another instrument, as in a drum
    // part, and the strand plays the one most notes name until the next
    // change, the first written on a tie. That's reported.
    internal static func instrumentSegments(_ voices: [MusicXML.Voice],
                                            changes: [(scoreTime: ScoreTime, id: String)],
                                            firstID: String?,
                                            warnings: inout [ExternWarning.Kind: Int]) -> [(time: ScoreTime, id: String?)] {
        let events = voices.flatMap(\.instrumentEvents)
            .map { (time: $0.scoreTime, id: $0.id ?? firstID) }
            .enumerated()
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
        var segments: [(time: ScoreTime, changedTo: String?, counts: [String?: Int])] = [(.zero, nil, [:])]
        var previous: (time: ScoreTime, id: String?)?

        for event in events {
            if let id = event.id,
               id != previous?.id,
               let change = changes.last(where: { change in
                   change.id == id && change.scoreTime <= event.time && previous.map { change.scoreTime > $0.time } ?? true
               }) {
                if previous == nil {
                    segments[0].changedTo = id
                } else {
                    segments.append((change.scoreTime, id, [:]))
                }
            }

            segments[segments.count - 1].counts[event.id, default: 0] += 1
            previous = event
        }

        var isMixed = false
        var result: [(time: ScoreTime, id: String?)] = []

        for segment in segments {
            let mostNamed = segment.counts.max { ($0.value, $1.key ?? "") < ($1.value, $0.key ?? "") }?.key ?? firstID
            let id = segment.changedTo ?? mostNamed

            if segment.counts.keys.contains(where: { $0 != id }) {
                isMixed = true
            }

            if result.last.map({ $0.id != id }) ?? true {
                result.append((time: segment.time, id: id))
            }
        }

        if isMixed {
            warnings[.mixedStrandInstruments, default: 0] += 1
        }

        return result
    }

    // A strand's instrument table, from the `<score-instrument>` in force
    // from each time on (see `instrumentSegments`). Each entry refers to the
    // definition `instruments` collects for its `<score-instrument>`'s name
    // (see `convertToInstrumentName(_:)`) and abbreviation and its
    // `<midi-instrument>`'s program and bank; its unpitched note goes in the
    // entry's extras where it takes over. With nothing that names an instrument (no name, no
    // program or unpitched note), the part's own name is tried, then its
    // abbreviation, and gives a definition only if it matches the catalog: a
    // part named "Melody" gets an empty table, and the work's default plays
    // it. The channel of a `<midi-instrument>` isn't instrument data: it goes
    // in the part's own extras instead (see `_makeExtras`).
    //
    // Each transposition the part's `<transpose>` (or a concert score's
    // `<for-part>`) puts in force gives a definition of its own, from where
    // it takes effect: matched to the catalog with that transposition, an
    // explicit zero matching only instruments that don't transpose. Before
    // the first, or with none, the file says nothing about transposition.
    // Instrument and transposition changes merge by time: each entry has the
    // instrument and the transposition in force there. An
    // `<instrument-sound>` that isn't a valid sound ID is dropped.
    internal static func makeInstrumentTable(_ scorePart: MusicXML.ScorePart,
                                             segments: [(time: ScoreTime, id: String?)],
                                             transpositionEvents: [(scoreTime: ScoreTime, transpose: MXLTranspose.Content)],
                                             instruments: InstrumentCollector,
                                             warnings: inout [ExternWarning.Kind: Int]) -> InstrumentTable<ScoreTime> {
        var soundIDs: [String?: Instrument.SoundID?] = [:]

        for id in segments.map(\.id) where soundIDs[id] == nil {
            let scoreInstrument = id.flatMap { id in scorePart.instrument.first { $0.id == id } } ?? scorePart.instrument.first
            let instrumentSound = scoreInstrument?.virtualInstrumentData.instrumentSound
            let soundID = instrumentSound.flatMap { Instrument.SoundID(stringValue: $0) }

            if instrumentSound != nil, soundID == nil {
                warnings[.droppedInstrumentSound, default: 0] += 1
            }

            soundIDs[id] = .some(soundID)
        }

        var hints: [(time: ScoreTime, hint: InstrumentCatalog.TranspositionHint?)] = transpositionEvents.map {
            (time: $0.scoreTime, hint: _transpositionHint($0.transpose))
        }

        if hints.first.map({ $0.time > .zero }) ?? true {
            hints.insert((time: .zero, hint: nil), at: 0)
        }

        let partName = normalizeName(scorePart.name.value).nilIfEmpty
        let partAbbreviation = (scorePart.abbreviation?.value).flatMap { normalizeName($0).nilIfEmpty }

        func definitionID(_ id: String?,
                          _ hint: InstrumentCatalog.TranspositionHint?) -> InstrumentID? {
            let scoreInstrument = id.flatMap { id in scorePart.instrument.first { $0.id == id } } ?? scorePart.instrument.first
            let midiInstrument = _midiInstrument(scorePart, id: id)

            let soundID = soundIDs[id].flatMap { $0 }
            let transposition = hint.flatMap(_exactTransposition)

            guard let name = convertToInstrumentName(scorePart, instrumentID: id)
            else {
                return (partName ?? partAbbreviation).flatMap {
                    instruments.instrumentID(name: $0,
                                             shortName: partAbbreviation,
                                             soundID: soundID,
                                             hint: hint,
                                             transposition: transposition,
                                             fallbackName: partAbbreviation,
                                             requiresMatch: true)
                }
            }

            // `<midi-program>` is already 1-based, per MusicXML's own convention, and `<midi-bank>`
            // numbers banks from 1, where a definition's bank counts from 0, the value sent.
            return instruments.instrumentID(name: name,
                                            shortName: scoreInstrument?.abbreviation,
                                            program: midiInstrument?.midiProgram.map { Int($0.uintValue) },
                                            bank: midiInstrument?.midiBank.map { Int($0.uintValue) - 1 },
                                            soundID: soundID,
                                            hint: hint,
                                            transposition: transposition,
                                            fallbackName: partName,
                                            isNamedByProgram: scoreInstrument?.name.normalizingWhitespace().nilIfEmpty == nil)
        }

        func extras(_ id: String?) -> Extras? {
            _midiInstrument(scorePart, id: id)?.midiUnpitched.map { unpitched in
                Extras(elements: [Extra(name: Extra.midiUnpitched.name, values: [.int(Int(unpitched.uintValue))])])
            }
        }

        var instrumentTable = InstrumentTable<ScoreTime>()
        var previous: (instrumentID: InstrumentID?, extras: Extras?)?

        for time in Set(hints.map(\.time) + segments.map(\.time)).sorted() {
            let id = segments.last { $0.time <= time }?.id ?? segments.first?.id
            let startsSegment = time == .zero || segments.contains { $0.time == time }
            let entryID = definitionID(id, hints.last { $0.time <= time }?.hint)
            let entryExtras = startsSegment ? extras(id) : nil
            let isNew = if let previous {
                entryID != previous.instrumentID || (startsSegment && entryExtras != previous.extras)
            } else {
                entryID != nil || entryExtras != nil
            }

            defer { previous = (entryID, entryExtras) }

            guard isNew
            else { continue }

            instrumentTable.insert(time: time,
                                   instrumentID: entryID,
                                   extras: entryExtras)
        }

        return instrumentTable
    }

    // MARK: Private Type Methods

    private static func _exactTransposition(_ hint: InstrumentCatalog.TranspositionHint) -> Instrument.Transposition? {
        guard case let .exact(transposition) = hint
        else { return nil }

        return transposition
    }

    // The `<midi-instrument>` of the `<score-instrument>` `id` names, the
    // part's first if `nil`: the one with the same id, else one whose id
    // names no `<score-instrument>`, as some files write. One belonging to
    // another `<score-instrument>` isn't borrowed.
    private static func _midiInstrument(_ scorePart: MusicXML.ScorePart,
                                        id: String?) -> MXLMidiInstrument? {
        let midiInstruments = scorePart.group2.compactMap(\.midiInstrument)
        let id = id ?? scorePart.instrument.first?.id

        return midiInstruments.first { $0.id == id }
            ?? midiInstruments.first { midiInstrument in !scorePart.instrument.contains { $0.id == midiInstrument.id } }
    }

    // Whether two instrument tables name the same definitions at the same
    // times, with the same extras.
    private static func _sameInstruments(_ lhs: InstrumentTable<ScoreTime>,
                                         _ rhs: InstrumentTable<ScoreTime>) -> Bool {
        func entries(_ table: InstrumentTable<ScoreTime>) -> [(ScoreTime, InstrumentID?, Extras?)] {
            table.map { ($0.time, $0.instrumentID, $0.extras) }
        }

        let (lhsEntries, rhsEntries) = (entries(lhs), entries(rhs))

        return lhsEntries.count == rhsEntries.count && zip(lhsEntries, rhsEntries).allSatisfy { $0 == $1 }
    }

    // What a `<transpose>` says about the instrument's transposition: `nil`
    // (nothing) when its semitones aren't whole or it makes no interval;
    // `<double>` isn't a transposition of the instrument, so it's left out.
    private static func _transpositionHint(_ transpose: MXLTranspose.Content) -> InstrumentCatalog.TranspositionHint? {
        if isZeroMusicXMLTransposition(transpose) {
            return .exact(nil)
        }

        return musicXMLTransposition(transpose).map { .exact($0) }
    }

    // The `<midi-instrument>` volume of the `<score-instrument>` `id` names
    // (see `_midiInstrument`).
    private static func _volume(_ scorePart: MusicXML.ScorePart,
                                id: String?) -> Double? {
        _midiInstrument(scorePart, id: id)?.volume
    }
}
