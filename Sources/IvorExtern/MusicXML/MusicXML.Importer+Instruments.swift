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
    // `instrumentSegments`), at the volume of the first: one louder or
    // softer than the part's first `<score-instrument>` gives the strand
    // that difference as its balance (see `balance(volume:reference:)`), so
    // a strand's own volume, as the exporter writes it, comes back as
    // balance, and so do the different volumes other apps give a part's
    // instruments. Returns the part's instrument table: that of its first
    // strand with no balance, or else its first strand's; and any strand whose
    // instruments differ from it, volume aside, gets one of its own.
    internal static func assignInstruments(to strands: inout [Strand<BeatTime, Pitch>],
                                           segments: [[(time: BeatTime, id: String?)]],
                                           scorePart: MusicXML.ScorePart,
                                           transpositionEvents: [(beatTime: BeatTime, transpose: MXLTranspose.Content)],
                                           instruments: InstrumentCollector,
                                           warnings: inout [ExternWarning.Kind: Int]) -> InstrumentTable<BeatTime> {
        let firstInstrumentID = scorePart.instrument.first?.id
        let referenceVolume = _volume(scorePart, id: firstInstrumentID)
        let defaultVolume = Double(defaultChannelVolume) * 100 / 127
        let balances = segments.map { strandSegments in
            balance(volume: _volume(scorePart, id: strandSegments.first?.id ?? firstInstrumentID) ?? defaultVolume,
                    reference: referenceVolume ?? defaultVolume) ?? 0
        }
        let referenceIndex = balances.firstIndex(of: 0) ?? 0
        var strandWarnings: [[ExternWarning.Kind: Int]] = []
        let strandTables = segments.indices.map { index in
            var tableWarnings: [ExternWarning.Kind: Int] = [:]
            let balance = balances[index]
            let table = makeInstrumentTable(scorePart,
                                            segments: segments[index],
                                            transpositionEvents: transpositionEvents,
                                            instruments: instruments,
                                            warnings: &tableWarnings) { id in
                //
                // A balanced strand's volumes are its instruments' own, scaled back, if the part's
                // first has one; if not, the exporter scaled the default, which isn't kept.
                //
                guard let volume = _volume(scorePart, id: id)
                else { return nil }

                guard balance != 0
                else { return volume }

                guard referenceVolume != nil
                else { return nil }

                return (volume / balanceFactor(balance) * 100).rounded() / 100
            }

            strandWarnings.append(tableWarnings)

            return table
        }
        let instrumentTable = strandTables.isEmpty ? InstrumentTable<BeatTime>() : strandTables[referenceIndex]

        if strandTables.indices.contains(referenceIndex) {
            warnings.merge(strandWarnings[referenceIndex], uniquingKeysWith: +)
        }

        for index in strands.indices {
            strands[index].balance = balances[index]

            if index != referenceIndex, !_sameInstruments(strandTables[index], instrumentTable) {
                strands[index].instrumentTable = strandTables[index]
                warnings.merge(strandWarnings[index], uniquingKeysWith: +)
            }
        }

        return instrumentTable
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
                                            changes: [(beatTime: BeatTime, id: String)],
                                            firstID: String?,
                                            warnings: inout [ExternWarning.Kind: Int]) -> [(time: BeatTime, id: String?)] {
        let events = voices.flatMap(\.instrumentEvents)
            .map { (time: $0.beatTime, id: $0.id ?? firstID) }
            .enumerated()
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
        var segments: [(time: BeatTime, changedTo: String?, counts: [String?: Int])] = [(.zero, nil, [:])]
        var previous: (time: BeatTime, id: String?)?

        for event in events {
            if let id = event.id,
               id != previous?.id,
               let change = changes.last(where: { change in
                   change.id == id && change.beatTime <= event.time && previous.map { change.beatTime > $0.time } ?? true
               }) {
                if previous == nil {
                    segments[0].changedTo = id
                } else {
                    segments.append((change.beatTime, id, [:]))
                }
            }

            segments[segments.count - 1].counts[event.id, default: 0] += 1
            previous = event
        }

        var isMixed = false
        var result: [(time: BeatTime, id: String?)] = []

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
    // `<midi-instrument>`'s program and bank; `volume` gives the volume to
    // keep for it, which goes, with its unpitched note, in the entry's extras
    // where it takes over. With nothing that names an instrument (no name, no
    // program or unpitched note), the part's own name is tried, then its
    // abbreviation, and gives a definition only if it matches the catalog: a
    // part named "Melody" gets an empty table, and the work's default plays
    // it. A `<midi-instrument>` that carries only volume data still produces
    // an entry there, one that returns to the default, so that the volume has
    // somewhere to attach and doesn't vanish on import. Its channel isn't instrument data: it goes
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
                                             segments: [(time: BeatTime, id: String?)],
                                             transpositionEvents: [(beatTime: BeatTime, transpose: MXLTranspose.Content)],
                                             instruments: InstrumentCollector,
                                             warnings: inout [ExternWarning.Kind: Int],
                                             volume: (String?) -> Double?) -> InstrumentTable<BeatTime> {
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

        var hints: [(time: BeatTime, hint: InstrumentCatalog.TranspositionHint?)] = transpositionEvents.map {
            (time: $0.beatTime, hint: _transpositionHint($0.transpose))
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
                                            fallbackName: partName)
        }

        func extras(_ id: String?) -> Extras? {
            let midiInstrument = _midiInstrument(scorePart, id: id)
            var elements: [Extra] = []

            if let volume = volume(id) {
                elements.append(Extra(name: Extra.midiVolume.name, values: [.double(volume)]))
            }

            if let unpitched = midiInstrument?.midiUnpitched {
                elements.append(Extra(name: Extra.midiUnpitched.name, values: [.int(Int(unpitched.uintValue))]))
            }

            return elements.isEmpty ? nil : Extras(elements: elements)
        }

        var instrumentTable = InstrumentTable<BeatTime>()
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
    // times, with the same extras but volume, which a strand's balance
    // carries.
    private static func _sameInstruments(_ lhs: InstrumentTable<BeatTime>,
                                         _ rhs: InstrumentTable<BeatTime>) -> Bool {
        func entries(_ table: InstrumentTable<BeatTime>) -> [(BeatTime, InstrumentID?, [Extra])] {
            table.map { ($0.time, $0.instrumentID, $0.extras?.elements.filter { $0.name != Extra.midiVolume.name } ?? []) }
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
