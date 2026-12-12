// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorInstrument
internal import IvorModel

private import IvorMXL
private import IvorTiming
private import IvorTuning
private import XestiNumbers
private import XestiTools

extension MusicXML {

    // MARK: Internal Nested Types

    internal struct Importer {
    }
}

// MARK: -

extension MusicXML.Importer {

    // MARK: Internal Instance Methods

    internal func convert(_ document: MusicXML.Document,
                          options: ImportOptions = .default,
                          warnings: WarningCollector = WarningCollector()) throws(MusicXML.Error) -> Work {
        do {
            return try Self._convert(document, options: options, warnings: warnings)
        } catch let error as any EnhancedError {
            throw MusicXML.Error.convertFailure(error)
        } catch {
            throw MusicXML.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Properties

    // MusicXML's defaults for the on-or-off import options: every one off.
    private static let optionDefaults: [ImportOptions.Key: Bool] = [:]

    // MARK: Private Type Methods

    // The score-part ids of each brace `<part-group>`, for `joinBracedParts`.
    // A brace nested in another joins with it.
    private static func _bracedGroups(_ score: MusicXML.Score) -> [[String]] {
        var openBraces: [(number: String, ids: [String])] = []
        var groups: [[String]] = []

        for item in score.partList.items {
            switch item {
            case let .partGroup(group) where group.kind == .start:
                if group.symbol?.value == .brace {
                    openBraces.append((group.number, []))
                }

            case let .partGroup(group) where group.kind == .stop:
                if let index = openBraces.lastIndex(where: { $0.number == group.number }) {
                    let closed = openBraces.remove(at: index)

                    if openBraces.isEmpty {
                        groups.append(closed.ids)
                    } else {
                        openBraces[openBraces.count - 1].ids += closed.ids
                    }
                }

            case let .scorePart(scorePart):
                if !openBraces.isEmpty {
                    openBraces[openBraces.count - 1].ids.append(scorePart.id)
                }

            default:
                break
            }
        }

        return groups.filter { $0.count > 1 }
    }

    // What the walk drops is reported against the one work.
    private static func _convert(_ document: MusicXML.Document,
                                 options: ImportOptions,
                                 warnings: WarningCollector) throws -> Work {
        let (normalized, _) = MusicXML.Normalizer().normalize(document)
        let (validated, issues) = try MusicXML.Validator().validate(normalized)
        let fatalIssues = issues.filter(_isFatal)

        guard fatalIssues.isEmpty
        else { throw MusicXML.Error.validationFailure(fatalIssues) }

        guard case let .scorePartwise(score) = validated.content
        else { throw MusicXML.Error.unsupportedScoreFormat("opus") }

        let plan = try Plan(score)
        let results = try Walker().walk(score, order: plan.order)

        for (kind, count) in results.flatMap(\.warningCounts) {
            warnings.add(kind, count: count, workIndex: 0)
        }

        let groupNames = _groupNames(score)
        let strandsFromVoices = options.isOn(.strandsFromVoices, defaults: optionDefaults)
        var strandWarnings: [ExternWarning.Kind: Int] = [:]
        let instruments = InstrumentCollector(isChoral: InstrumentCatalog.looksChoral(results.map { normalizeName($0.part.part.name.value) }))
        let parts = results.map {
            _convert($0,
                     groupName: groupNames[$0.part.part.id],
                     strandsFromVoices: strandsFromVoices,
                     instruments: instruments,
                     warnings: &strandWarnings)
        }

        for (kind, count) in strandWarnings {
            warnings.add(kind, count: count, workIndex: 0)
        }

        var work = Work(name: determineWorkName(score),
                        content: .standardBeat(fillEmptyPartNames(parts),
                                               _makeTempoMap(results.flatMap(\.tempoEvents)),
                                               makeMeterTable(results.first?.barlines ?? []),
                                               makeKeyTable((results.first?.keyEvents ?? []).map { (time: $0.beatTime, key: $0.key) })),
                        info: determineWorkInfo(score),
                        instruments: instruments.instruments,
                        defaultInstrumentID: instruments.defaultInstrumentID)

        if options.isOn(.joinBracedParts, defaults: optionDefaults) {
            let partIDs = Dictionary(uniqueKeysWithValues: zip(results.map(\.part.part.id), work.partIDs))

            for group in _bracedGroups(score) {
                try work.joinParts(Set(group.compactMap { partIDs[$0] }))
            }
        }

        return work
    }

    // One Ivor `Part` per `<score-part>`, its strands laid out by the number
    // of staves: a part on one staff gets a strand per voice, and a part on
    // several staves a strand per staff, each voice going to its home staff
    // (the staff most of its notes are on), so a melody that dips onto the
    // lower staff stays in the upper strand. With `strandsFromVoices`, every
    // voice is a strand whatever the staves. Strands go in staff order, then
    // voice order, and are unnamed; the part keeps its own name.
    //
    // Each strand records its staff (`exportStaff`, when the part has more
    // than one strand or staff) and that staff's clef (`exportClef`), and
    // each note the voice it was written in within its staff (`exportVoice`,
    // where the staff has more than one), so that export lays the part out
    // again as it was. A part with no voices still yields one empty strand.
    //
    // Pan, pedals, harp pedals and muffles, the instrument and the channel
    // belong to the part. So do dynamics directions without a `<staff>`; in a part with
    // several staves one with a staff goes to that staff's strands, and a
    // strand whose voices carry note-level `dynamics` (velocity) data plays
    // a map built from those instead. The maps are then collapsed (see
    // `collapsedDynamicMaps`), so a piano whose staves have the same
    // dynamics, or dynamics written on one staff only, has one part map. A
    // strand whose notes name an `<instrument>` other than the part's first
    // gets an instrument table of its own (the most common, with a warning
    // if its notes name several). Every voice's fermatas and caesuras go in
    // the part's one mark table, coinciding marks once.
    private static func _convert(_ result: Walker.WalkResult,
                                 groupName: String?,
                                 strandsFromVoices: Bool,
                                 instruments: InstrumentCollector,
                                 warnings: inout [ExternWarning.Kind: Int]) -> Part<BeatTime, Pitch> {
        let part = result.part
        let scorePart = part.part
        let staffCount = max(part.staffCount, 1)
        let layouts = _strandLayouts(part, strandsFromVoices: strandsFromVoices)
        let writesStaff = staffCount > 1 || layouts.count > 1
        let partEvents = result.directionDynamicEvents.filter { staffCount == 1 || $0.staff == nil }
        let firstInstrumentID = scorePart.instrument.first?.id
        var strands: [Strand<BeatTime, Pitch>] = []
        var strandMaps: [DynamicMap<BeatTime>?] = []

        for layout in layouts {
            let noteDynamicEvents = layout.voices.flatMap(\.noteDynamicEvents)
            let staffEvents = staffCount > 1 ? result.directionDynamicEvents.filter { $0.staff == layout.staff } : []

            let strandMap: DynamicMap<BeatTime>? = if !noteDynamicEvents.isEmpty {
                _makeDynamicMap(noteDynamicEvents)
            } else if !staffEvents.isEmpty {
                _makeDirectionDynamicMap(partEvents + staffEvents)
            } else {
                nil
            }

            strandMaps.append(strandMap)

            var noteTable = NoteTable<BeatTime, Pitch>()

            for voice in layout.voices {
                guard let number = layout.voiceNumbers[voice.id]
                else {
                    noteTable.merge(with: voice.noteTable)
                    continue
                }

                noteTable.merge(with: addingNoteExtra(Extra(name: Extra.exportVoice.name, values: [.int(number)]),
                                                      to: voice.noteTable))
            }

            var elements: [Extra] = []

            if writesStaff {
                elements.append(Extra(name: Extra.exportStaff.name, values: [.int(Int(layout.staff))]))
            }

            if let clef = part.clefs[layout.staff].flatMap(convertToExportClef) {
                elements.append(Extra(name: Extra.exportClef.name, values: [.string(clef)]))
            }

            let instrumentID = _strandInstrumentID(layout.voices, warnings: &warnings).flatMap { $0 == firstInstrumentID ? nil : $0 }
            let instrumentTable = instrumentID.map {
                _makeInstrumentTable(scorePart,
                                     instrumentID: $0,
                                     transpositionEvents: result.transpositionEvents,
                                     instruments: instruments,
                                     warnings: &warnings)
            }

            strands.append(Strand(noteTable: noteTable,
                                  instrumentTable: instrumentTable,
                                  extras: elements.isEmpty ? nil : Extras(elements: elements)))
        }

        let (partMap, collapsedMaps) = collapsedDynamicMaps(partMap: _makeDirectionDynamicMap(partEvents),
                                                            strandMaps: strandMaps)

        for index in strands.indices {
            strands[index].dynamicMap = collapsedMaps[index]
        }

        let instrumentTable = _makeInstrumentTable(scorePart,
                                                   transpositionEvents: result.transpositionEvents,
                                                   instruments: instruments,
                                                   warnings: &warnings)

        return Part(name: determinePartName(scorePart, groupName: groupName),
                    strands: strands,
                    dynamicMap: partMap,
                    instrumentTable: instrumentTable,
                    panMap: _makePanMap(scorePart, result.panEvents),
                    pedals: _makePedals(result.pedalEvents),
                    harpPedals: makeHarpPedalTable(result.harpPedalEvents),
                    harpMuffles: makeHarpMuffleTable(result.harpMuffleEvents),
                    markTable: mergedMarkTables(part.voices.map(\.markTable)),
                    extras: _makeExtras(scorePart))
    }

    private static func _exactTransposition(_ hint: InstrumentCatalog.TranspositionHint) -> Instrument.Transposition? {
        guard case let .exact(transposition) = hint
        else { return nil }

        return transposition
    }

    // Maps each score-part id to the name of its nearest enclosing *named*
    // `<part-group>` — skipping outward past an unnamed brace/bracket
    // nested directly around it, such as the plain bracket MuseScore (and
    // others) write around a "1 2"/"3 4" divisi pair in addition to the
    // named brace around the whole instrument family — or `nil` if it has
    // none. A `<part-group>`'s `number` disambiguates overlapping/nested
    // groups, not sequence, and the same number is reused across separate,
    // non-overlapping sibling groups later in the list (see
    // `ActorPreludeSample.mxl`'s flutes/oboes pairs, each their own
    // `number="2"`), so this is a proper open/close stack keyed by number,
    // not a running "current name per number" table.
    private static func _groupNames(_ score: MusicXML.Score) -> [String: String] {
        var openGroups: [(number: String, name: String?)] = []
        var groupNames: [String: String] = [:]

        for item in score.partList.items {
            switch item {
            case let .partGroup(group) where group.kind == .start:
                openGroups.append((group.number, group.name?.value.nilIfEmpty))

            case let .partGroup(group) where group.kind == .stop:
                if let index = openGroups.lastIndex(where: { $0.number == group.number }) {
                    openGroups.remove(at: index)
                }

            case let .scorePart(scorePart):
                if let name = openGroups.last(where: { $0.name != nil })?.name {
                    groupNames[scorePart.id] = name
                }

            default:
                break
            }
        }

        return groupNames
    }

    // Whether a validation issue should stop the import. An `<ending>` stop
    // with no start — which old Finale exports write, closing a first ending
    // that was never opened, or stopping one already discontinued — isn't:
    // `Plan` infers the missing start of a first ending and otherwise lets a
    // stray stop end nothing.
    private static func _isFatal(_ issue: MusicXML.Validator.Issue) -> Bool {
        switch issue {
        case .unknownInstrumentSound,
             .unmatchedEndingStop:
            false

        default:
            true
        }
    }

    // A part's static `<score-part><midi-instrument><pan>` — the common
    // case, since most notation software declares pan once per part there
    // rather than as a repeated inline `<sound>` — seeds the map at `.zero`
    // the same way `_makeInstrumentTable` seeds bank/volume from the
    // same element. It's placed first so a stable sort keeps it
    // ahead of any real `<sound>` pan event also at `.zero`, letting that
    // more explicit, in-score event take priority when both exist.
    private static func _makeDefaultPanEvent(_ scorePart: MusicXML.ScorePart) -> (beatTime: BeatTime, pan: Pan)? {
        guard let degree = scorePart.group2.lazy.compactMap(\.midiInstrument?.pan).first,
              let pan = convertToPan(horizontal: degree, vertical: nil)
        else { return nil }

        return (beatTime: .zero, pan: pan)
    }

    // Unlike `_makeDynamicMap` below, this isn't a uniform reassert-then-
    // insert step builder: a `.step` event (a `<sound>`'s `dynamics` or a
    // notated `<dynamics>` mark) still gets that treatment, since it is an
    // instant change, but a `.rampBoundary` event (one endpoint of a
    // `<wedge>`) is inserted plainly and left for `DynamicMap`'s own linear
    // interpolation to glide across — reasserting it first would turn the
    // glide back into a step. Mirrors Guido's and ABC's own dynamics-map
    // builders.
    private static func _makeDirectionDynamicMap(_ events: [MusicXML.Importer.Context.DynamicEvent]) -> DynamicMap<BeatTime> {
        var dynamicMap = DynamicMap<BeatTime>()
        var previousDynamic: Dynamic = .mp

        for event in events.sorted(by: { $0.beatTime < $1.beatTime }) {
            switch event.kind {
            case .rampBoundary:
                dynamicMap.insert(time: event.beatTime, dynamic: event.dynamic)

            case .step:
                if event.mark == nil, event.beatTime != .zero {
                    dynamicMap.insert(time: event.beatTime, dynamic: previousDynamic)
                }

                let extras = event.mark.map { Extras(elements: [Extra(name: Extra.dynamicMark.name, values: [.string($0)])]) }

                dynamicMap.insert(time: event.beatTime,
                                  dynamic: event.dynamic,
                                  extras: extras)
            }

            previousDynamic = event.dynamic
        }

        return dynamicMap
    }

    // The same prev/curr double-insert step `_makeTempoMap` uses below, for
    // the same reason: a `DynamicMap` lookup finds the dynamic active *at or
    // before* a time, so the dynamic in effect immediately before a change
    // has to be reasserted at the change's own beat position before the new
    // dynamic is inserted there too. Every event this builds from — a
    // note's own velocity — is a discrete point, not a ramp, so unlike
    // `_makeDirectionDynamicMap` above this one never needs a second,
    // plain-insert code path.
    private static func _makeDynamicMap(_ events: [(beatTime: BeatTime, dynamic: Dynamic)]) -> DynamicMap<BeatTime> {
        var dynamicMap = DynamicMap<BeatTime>()
        var previousDynamic: Dynamic = .mp

        for event in events.sorted(by: { $0.beatTime < $1.beatTime }) {
            if event.beatTime != .zero {
                dynamicMap.insert(time: event.beatTime, dynamic: previousDynamic)
            }

            dynamicMap.insert(time: event.beatTime, dynamic: event.dynamic)
            previousDynamic = event.dynamic
        }

        return dynamicMap
    }

    // A `<midi-instrument>`'s `<midi-channel>` holds for the whole part, so
    // it's kept in the part's `midiChannel` extra rather than on an
    // instrument table entry. Every voice split from the part shares it.
    private static func _makeExtras(_ scorePart: MusicXML.ScorePart) -> Extras? {
        guard let channel = scorePart.group2.lazy.compactMap(\.midiInstrument).first?.midiChannel
        else { return nil }

        return Extras(elements: [Extra(name: Extra.midiChannel.name, values: [.int(Int(channel.uintValue))])])
    }

    // An instrument assignment, like pan, applies to the whole MusicXML part
    // rather than any one voice — see the type-level comment above — so
    // every voice split from the same part shares this one table. Its one
    // entry, at the start, refers to the definition `instruments` collects
    // for the `<score-instrument>`'s name (see `convertToInstrumentName(_:)`)
    // and abbreviation and the `<midi-instrument>`'s program and bank. A part
    // with no usable instrument data at all (no name, no `<midi-instrument>`)
    // gets an empty table: the work's default plays it. A `<midi-instrument>`
    // that carries only volume data and nothing that names an instrument
    // still produces an entry, one that returns to the default, so that the
    // volume has somewhere to attach and doesn't vanish on import. Its
    // channel isn't instrument data: it goes in the part's own extras
    // instead (see `_makeExtras`).
    //
    // `instrumentID` picks the `<score-instrument>` (and its
    // `<midi-instrument>`) by id, for a strand whose notes name one; `nil`
    // takes the first, the part's.
    //
    // Each transposition the part's `<transpose>` (or a concert score's
    // `<for-part>`) puts in force gives a definition of its own, from where
    // it takes effect: matched to the catalog with that transposition, an
    // explicit zero matching only instruments that don't transpose. Before
    // the first, or with none, the file says nothing about transposition.
    // An `<instrument-sound>` that isn't a valid sound ID is dropped.
    private static func _makeInstrumentTable(_ scorePart: MusicXML.ScorePart,
                                             instrumentID: String? = nil,
                                             transpositionEvents: [(beatTime: BeatTime, transpose: MXLTranspose.Content)],
                                             instruments: InstrumentCollector,
                                             warnings: inout [ExternWarning.Kind: Int]) -> InstrumentTable<BeatTime> {
        var instrumentTable = InstrumentTable<BeatTime>()
        let scoreInstrument = instrumentID.flatMap { id in scorePart.instrument.first { $0.id == id } } ?? scorePart.instrument.first
        let midiInstruments = scorePart.group2.compactMap(\.midiInstrument)
        let midiInstrument = instrumentID.flatMap { id in midiInstruments.first { $0.id == id } } ?? midiInstruments.first
        let instrumentSound = scoreInstrument?.virtualInstrumentData.instrumentSound
        let soundID = instrumentSound.flatMap { Instrument.SoundID(stringValue: $0) }

        if instrumentSound != nil, soundID == nil {
            warnings[.droppedInstrumentSound, default: 0] += 1
        }

        var segments: [(time: BeatTime, hint: InstrumentCatalog.TranspositionHint?)] = transpositionEvents.map {
            (time: $0.beatTime, hint: _transpositionHint($0.transpose))
        }

        if segments.first.map({ $0.time > .zero }) ?? true {
            segments.insert((time: .zero, hint: nil), at: 0)
        }

        let name = convertToInstrumentName(scorePart, instrumentID: instrumentID)
        // `<midi-program>` is already 1-based, per MusicXML's own convention, and `<midi-bank>`
        // numbers banks from 1, where a definition's bank counts from 0, the value sent.
        let definitionIDs = segments.map { segment in
            name.flatMap {
                instruments.instrumentID(name: $0,
                                         shortName: scoreInstrument?.abbreviation,
                                         program: midiInstrument?.midiProgram.map { Int($0.uintValue) },
                                         bank: midiInstrument?.midiBank.map { Int($0.uintValue) - 1 },
                                         soundID: soundID,
                                         hint: segment.hint,
                                         transposition: segment.hint.flatMap(_exactTransposition),
                                         fallbackName: normalizeName(scorePart.name.value).nilIfEmpty)
            }
        }
        let definitionID = definitionIDs[0]

        var elements: [Extra] = []

        if let volume = midiInstrument?.volume {
            elements.append(Extra(name: Extra.midiVolume.name, values: [.double(volume)]))
        }

        if let unpitched = midiInstrument?.midiUnpitched {
            elements.append(Extra(name: Extra.midiUnpitched.name, values: [.int(Int(unpitched.uintValue))]))
        }

        if definitionID != nil || !elements.isEmpty {
            instrumentTable.insert(time: .zero,
                                   instrumentID: definitionID,
                                   extras: elements.isEmpty ? nil : Extras(elements: elements))
        }

        var previousID = definitionID

        for (segment, segmentID) in zip(segments, definitionIDs).dropFirst() where segmentID != previousID {
            instrumentTable.insert(time: segment.time,
                                   instrumentID: segmentID)

            previousID = segmentID
        }

        return instrumentTable
    }

    // The same prev/curr double-insert step `_makeTempoMap` uses below, for
    // the same reason: a `PanMap` lookup finds the pan active *at or before*
    // a time, so the pan in effect immediately before a change has to be
    // reasserted at the change's own beat position before the new pan is
    // inserted there too.
    private static func _makePanMap(_ scorePart: MusicXML.ScorePart,
                                    _ events: [(beatTime: BeatTime, pan: Pan)]) -> PanMap<BeatTime> {
        var panMap = PanMap<BeatTime>()
        let elevation = scorePart.group2.lazy.compactMap(\.midiInstrument?.elevation).first
        let vertical = elevation.flatMap { Pan.Angle(numberValue: Number($0)) } ?? 0
        var previousPan = Pan(vertical: vertical)

        // Elevation is the vertical angle of `Pan` — `<pan>` supplies the
        // horizontal one — but MusicXML only ever declares it statically, in
        // `<score-part>`, so it is applied to every entry alike (otherwise
        // the map would interpolate it away between entries). A part
        // declaring elevation but no pan at all still needs an entry at
        // `.zero` to carry it, so one facing straight ahead is synthesized,
        // the same way `_makeInstrumentTable` falls back to an entry that
        // returns to the default instrument.
        let defaultEvent = _makeDefaultPanEvent(scorePart)
            ?? (elevation != nil ? (beatTime: BeatTime.zero, pan: Pan.center) : nil)
        let allEvents = defaultEvent.map { [$0] + events } ?? events

        for event in allEvents.sorted(by: { $0.beatTime < $1.beatTime }) {
            if event.beatTime != .zero {
                panMap.insert(time: event.beatTime, pan: previousPan)
            }

            let pan = Pan(horizontal: event.pan.horizontal, vertical: vertical)

            panMap.insert(time: event.beatTime, pan: pan)
            previousPan = pan
        }

        return panMap
    }

    // Inserted in walk order, so same-time entries — a `change`'s Up then
    // Down — keep their order.
    private static func _makePedals(_ events: [(beatTime: BeatTime, pedal: Pedal, level: Pedal.Level)]) -> [Pedal: PedalTable<BeatTime>] {
        var pedals: [Pedal: PedalTable<BeatTime>] = [:]

        for event in events {
            pedals[event.pedal, default: PedalTable()].insert(time: event.beatTime,
                                                              level: event.level)
        }

        return pedals
    }

    // The same prev/curr double-insert step MIDI's, Guido's, and ABC's
    // `TempoMap` builders use: a `TempoMap` lookup finds the tempo active *at
    // or before* a beat, so the tempo that was in effect immediately before a
    // change has to be reasserted at the change's own beat position before
    // the new tempo is inserted there too — otherwise the lookup would report
    // the new tempo one instant too early.
    private static func _makeTempoMap(_ events: [(beatTime: BeatTime, tempo: Tempo)]) -> TempoMap {
        var tempoMap = TempoMap()
        var previousTempo: Tempo = .default

        for event in events.sorted(by: { $0.beatTime < $1.beatTime }) {
            if event.beatTime != .zero {
                tempoMap.insert(beatTime: event.beatTime, tempo: previousTempo)
            }

            tempoMap.insert(beatTime: event.beatTime, tempo: event.tempo)
            previousTempo = event.tempo
        }

        return tempoMap
    }

    // The instrument a strand's notes name, by `<instrument>` id: the one
    // most of them name, the first written on a tie, or `nil` if none name
    // one. Naming several is reported.
    private static func _strandInstrumentID(_ voices: [MusicXML.Voice],
                                            warnings: inout [ExternWarning.Kind: Int]) -> String? {
        var counts: [String: Int] = [:]

        for voice in voices {
            counts.merge(voice.instrumentCounts, uniquingKeysWith: +)
        }

        if counts.count > 1 {
            warnings[.mixedStrandInstruments, default: 0] += 1
        }

        return counts.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    // How a part's voices become strands (see `_convert(_:groupName:...)`):
    // each strand's staff and voices, and the number, within its staff, of
    // each voice on a staff that has more than one.
    private static func _strandLayouts(_ part: MusicXML.Part,
                                       strandsFromVoices: Bool) -> [StrandLayout] {
        let staffCount = UInt(max(part.staffCount, 1))
        let byVoice = staffCount == 1 || strandsFromVoices

        func staff(of voice: MusicXML.Voice) -> UInt {
            staffCount == 1 ? 1 : min(max(voice.homeStaff, 1), staffCount)
        }

        var voiceNumbers: [String?: Int] = [:]

        for staffNumber in 1...staffCount {
            let onStaff = part.voices.filter { staff(of: $0) == staffNumber }

            if onStaff.count > 1 {
                for (index, voice) in onStaff.enumerated() {
                    voiceNumbers[voice.id] = index + 1
                }
            }
        }

        if byVoice {
            let voices = part.voices.enumerated()
                .sorted { (staff(of: $0.element), $0.offset) < (staff(of: $1.element), $1.offset) }
                .map(\.element)

            guard !voices.isEmpty
            else { return [StrandLayout(staff: 1, voiceNumbers: [:], voices: [])] }

            return voices.map { StrandLayout(staff: staff(of: $0), voiceNumbers: voiceNumbers, voices: [$0]) }
        }

        return (1...staffCount).map { staffNumber in
            StrandLayout(staff: staffNumber,
                         voiceNumbers: voiceNumbers,
                         voices: part.voices.filter { staff(of: $0) == staffNumber })
        }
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

    // MARK: Private Instance Methods

    private func _parse(_ file: FileWrapper,
                        _ compressed: Bool) throws -> MusicXML.Document {
        let data = try file.contentsOfRegularFile()

        return try MusicXML.Parser().parse(data,
                                           compressed: compressed)
    }

    private func _read(_ file: FileWrapper,
                       _ compressed: Bool,
                       _ options: ImportOptions,
                       _ warnings: WarningCollector) throws -> [Work] {
        let document = try _parse(file, compressed)

        return try [convert(document, options: options, warnings: warnings)]
    }
}

// MARK: - ImporterProtocol

extension MusicXML.Importer: ImporterProtocol {

    // MARK: Internal Instance Properties

    internal var readableFileFormats: [FileFormat] {
        [.musicXML,
         .mxl]
    }

    internal var supportedOptions: Set<ImportOptions.Key> {
        [.dropEmptyStavesAndVoices,
         .joinBracedParts,
         .pedalSimplification,
         .strandsFromVoices]
    }

    // MARK: Internal Instance Methods

    internal func read(from file: FileWrapper,
                       as fileFormat: FileFormat,
                       options: ImportOptions = .default,
                       warnings: WarningCollector = WarningCollector()) throws -> [Work] {
        switch fileFormat {
        case .musicXML:
            return try _read(file, false, options, warnings)

        case .mxl:
            return try _read(file, true, options, warnings)

        default:
            throw MusicXML.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension MusicXML.Importer: Sendable {
}
