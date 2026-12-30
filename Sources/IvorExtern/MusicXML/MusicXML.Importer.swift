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

    // MusicXML's defaults for the on-or-off import options: only repeats are
    // on.
    private static let optionDefaults: [ImportOptions.Key: Bool] = [.playsRepeats: true]

    // MARK: Private Type Methods

    // The part list with every `<part-group>` closed. A stop whose number no
    // open group has — old music21 exports open groups 1 and 2, then close 1
    // twice — closes the innermost open group, or is dropped if none is open,
    // and a group never closed runs to the end of the list.
    private static func _balancedPartList(_ score: MusicXML.Score) -> [MusicXML.PartList.Item] {
        var openNumbers: [String] = []
        var items: [MusicXML.PartList.Item] = []

        for item in score.partList.items {
            guard case let .partGroup(group) = item
            else { items.append(item); continue }

            switch group.kind {
            case .start:
                openNumbers.append(group.number)
                items.append(item)

            case .stop:
                guard let index = openNumbers.lastIndex(of: group.number) ?? openNumbers.indices.last
                else { continue }

                items.append(.partGroup(MusicXML.PartGroup(stretchesTimeSignature: false,
                                                           kind: .stop,
                                                           number: openNumbers.remove(at: index))))
            }
        }

        return items + openNumbers.reversed().map {
            .partGroup(MusicXML.PartGroup(stretchesTimeSignature: false,
                                          kind: .stop,
                                          number: $0))
        }
    }

    // The score-part ids of each brace `<part-group>`, for `joinBracedParts`.
    // A brace nested in another joins with it.
    private static func _bracedGroups(_ score: MusicXML.Score) -> [[String]] {
        var openBraces: [(number: String, ids: [String])] = []
        var groups: [[String]] = []

        for item in _balancedPartList(score) {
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

        let plan = try Plan(score, playsRepeats: options.isOn(.playsRepeats, defaults: optionDefaults))
        let results = try Walker().walk(score, order: plan.order)

        for (kind, count) in results.flatMap(\.warningCounts) {
            warnings.add(kind, count: count, workIndex: 0)
        }

        let meterTable = makeMeterTable(results.first?.barlines ?? [])
        let bars = exportBars(meterTable, through: _notesEnd(results))
        let groupNames = _groupNames(score)
        let strandsFromVoices = options.isOn(.strandsFromVoices, defaults: optionDefaults)
        var strandWarnings: [ExternWarning.Kind: Int] = [:]
        let instruments = InstrumentCollector(isChoral: InstrumentCatalog.looksChoral(results.map { normalizeName($0.part.part.name.value) }),
                                              options: options,
                                              warnings: warnings)
        var parts = results.map {
            _convert($0,
                     groupName: groupNames[$0.part.part.id],
                     strandsFromVoices: strandsFromVoices,
                     bars: bars,
                     instruments: instruments,
                     warnings: &strandWarnings)
        }

        for (kind, count) in strandWarnings {
            warnings.add(kind, count: count, workIndex: 0)
        }

        chooseVoices(in: &parts,
                     instruments: instruments)

        var work = Work(name: determineWorkName(score),
                        content: .standardScore(markingSections(fillEmptyPartNames(parts), instruments: instruments),
                                                _makeTempoMap(results.flatMap(\.tempoEvents)),
                                                meterTable,
                                                makeKeyTable((results.first?.keyEvents ?? []).map { (time: $0.scoreTime, key: $0.key) })),
                        info: determineWorkInfo(score),
                        instruments: instruments.instruments,
                        defaultInstrumentID: instruments.defaultInstrumentID)

        if options.isOn(.joinBracedParts, defaults: optionDefaults) {
            let partIDs = Dictionary(uniqueKeysWithValues: zip(results.map(\.part.part.id), work.partIDs))

            for group in _bracedGroups(score) {
                try work.joinParts(Set(group.compactMap { partIDs[$0] }))
            }
        }

        return try work.settlingHarmonics()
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
    // where the staff has more than one) and its beams, where Ivor's own would
    // differ (`exportBeam`; see `addingBeamHints(_:to:in:)`), so that export lays the part out
    // again as it was. A part with no voices still yields one empty strand.
    //
    // Pan, pedals, harp pedals and muffles, the instrument and the channel
    // belong to the part. So do dynamics directions without a `<staff>`; in a part with
    // several staves one with a staff goes to that staff's strands, and a
    // strand whose voices carry note-level `dynamics` (velocity) data plays
    // a map built from those instead. The maps are then collapsed (see
    // `collapsedDynamicMaps`), so a piano whose staves have the same
    // dynamics, or dynamics written on one staff only, has one part map.
    // Every voice's fermatas and caesuras go in the part's one mark table,
    // coinciding marks once. Each strand's instruments and balance come from
    // the instruments its notes name (see `assignInstruments`).
    private static func _convert(_ result: Walker.WalkResult,
                                 groupName: String?,
                                 strandsFromVoices: Bool,
                                 bars: [ExportBar],
                                 instruments: InstrumentCollector,
                                 warnings: inout [ExternWarning.Kind: Int]) -> Part<ScoreTime, Pitch> {
        let part = result.part
        let scorePart = part.part
        let staffCount = max(part.staffCount, 1)
        let layouts = _strandLayouts(part, strandsFromVoices: strandsFromVoices)
        let writesStaff = staffCount > 1 || layouts.count > 1
        let partEvents = result.directionDynamicEvents.compactMap { event in
            staffCount == 1 || event.staff == nil ? DynamicEvent(scoreTime: event.scoreTime, kind: event.kind) : nil
        }
        let firstInstrumentID = scorePart.instrument.first?.id
        var strands: [Strand<ScoreTime, Pitch>] = []
        var strandMaps: [DynamicMap<ScoreTime>?] = []
        var strandSegments: [[InstrumentSegment]] = []

        for layout in layouts {
            let noteDynamicEvents = layout.voices.flatMap(\.noteDynamicEvents)
            let staffEvents = staffCount > 1 ? result.directionDynamicEvents.filter { $0.staff == layout.staff } : []

            let strandMap: DynamicMap<ScoreTime>? = if !noteDynamicEvents.isEmpty {
                _makeDynamicMap(noteDynamicEvents)
            } else if !staffEvents.isEmpty {
                DynamicMapBuilder.dynamicMap(of: partEvents + staffEvents)
            } else {
                nil
            }

            strandMaps.append(strandMap)

            var noteTable = NoteTable<ScoreTime, Pitch>()

            for voice in layout.voices {
                let voiceNotes = addingBeamHints(voice.beamGroups, to: voice.noteTable, in: bars)

                guard let number = layout.voiceNumbers[voice.id]
                else {
                    noteTable.merge(with: voiceNotes)
                    continue
                }

                noteTable.merge(with: addingNoteExtra(Extra(name: Extra.exportVoice.name, values: [.int(number)]),
                                                      to: voiceNotes))
            }

            var elements: [Extra] = []

            if writesStaff {
                elements.append(Extra(name: Extra.exportStaff.name, values: [.int(Int(layout.staff))]))
            }

            if let clef = part.clefs[layout.staff].flatMap(convertToExportClef) {
                elements.append(Extra(name: Extra.exportClef.name, values: [.string(clef)]))
            }

            strandSegments.append(instrumentSegments(layout.voices,
                                                     changes: result.instrumentChangeEvents,
                                                     firstID: firstInstrumentID,
                                                     warnings: &warnings))
            strands.append(Strand(noteTable: noteTable,
                                  extras: elements.isEmpty ? nil : Extras(elements: elements)))
        }

        let instrumentTable = assignInstruments(to: &strands,
                                                segments: strandSegments,
                                                scorePart: scorePart,
                                                transpositionEvents: result.transpositionEvents,
                                                instruments: instruments,
                                                warnings: &warnings)

        let (partMap, collapsedMaps) = collapsedDynamicMaps(partMap: DynamicMapBuilder.dynamicMap(of: partEvents),
                                                            strandMaps: strandMaps)

        for index in strands.indices {
            strands[index].dynamicMap = collapsedMaps[index]
        }

        return Part(name: determinePartName(scorePart, groupName: groupName),
                    strands: strands,
                    dynamicMap: partMap,
                    instrumentTable: instrumentTable,
                    panMap: _makePanMap(scorePart, result.panEvents),
                    pedals: _makePedals(result.pedalEvents),
                    harpPedals: makeHarpPedalTable(result.harpPedalEvents),
                    harpMuffles: makeHarpMuffleTable(result.harpMuffleEvents),
                    markTable: mergedMarkTables(part.voices.map(\.markTable)),
                    players: makePlayers(scorePart.instrument),
                    extras: _makeExtras(scorePart))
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

        for item in _balancedPartList(score) {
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
    // stray stop end nothing. Nor are `<part-group>`s that don't pair up,
    // which `_balancedPartList` closes.
    private static func _isFatal(_ issue: MusicXML.Validator.Issue) -> Bool {
        switch issue {
        case .unbalancedPartGroup,
             .unknownInstrumentSound,
             .unmatchedEndingStop:
            false

        default:
            true
        }
    }

    // A part's static `<score-part><midi-instrument><pan>` — the common
    // case, since most notation software declares pan once per part there
    // rather than as a repeated inline `<sound>` — seeds the map at `.zero`
    // the same way `makeInstrumentTable` seeds bank/volume from the
    // same element. It's placed first so a stable sort keeps it
    // ahead of any real `<sound>` pan event also at `.zero`, letting that
    // more explicit, in-score event take priority when both exist.
    private static func _makeDefaultPanEvent(_ scorePart: MusicXML.ScorePart) -> (scoreTime: ScoreTime, pan: Pan)? {
        guard let degree = scorePart.group2.lazy.compactMap(\.midiInstrument?.pan).first,
              let pan = convertToPan(horizontal: degree, vertical: nil)
        else { return nil }

        return (scoreTime: .zero, pan: pan)
    }

    // The same prev/curr double-insert step `_makeTempoMap` uses below, for
    // the same reason: a `DynamicMap` lookup finds the dynamic active *at or
    // before* a time, so the dynamic in effect immediately before a change
    // has to be reasserted at the change's own beat position before the new
    // dynamic is inserted there too. Every event this builds from — a
    // note's own velocity — is a discrete point, so unlike the marks and
    // hairpins `DynamicMapBuilder` takes, none of them is a ramp.
    private static func _makeDynamicMap(_ events: [(scoreTime: ScoreTime, dynamic: Dynamic)]) -> DynamicMap<ScoreTime> {
        var dynamicMap = DynamicMap<ScoreTime>()
        var previousDynamic: Dynamic = .mp

        for event in events.sorted(by: { $0.scoreTime < $1.scoreTime }) {
            if event.scoreTime != .zero {
                dynamicMap.insert(time: event.scoreTime, dynamic: previousDynamic)
            }

            dynamicMap.insert(time: event.scoreTime, dynamic: event.dynamic)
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

    // The same prev/curr double-insert step `_makeTempoMap` uses below, for
    // the same reason: a `PanMap` lookup finds the pan active *at or before*
    // a time, so the pan in effect immediately before a change has to be
    // reasserted at the change's own beat position before the new pan is
    // inserted there too.
    private static func _makePanMap(_ scorePart: MusicXML.ScorePart,
                                    _ events: [(scoreTime: ScoreTime, pan: Pan)]) -> PanMap<ScoreTime> {
        var panMap = PanMap<ScoreTime>()
        let elevation = scorePart.group2.lazy.compactMap(\.midiInstrument?.elevation).first
        let vertical = elevation.flatMap { Pan.Angle(numberValue: Number($0)) } ?? 0
        var previousPan = Pan(vertical: vertical)

        // Elevation is the vertical angle of `Pan` — `<pan>` supplies the
        // horizontal one — but MusicXML only ever declares it statically, in
        // `<score-part>`, so it is applied to every entry alike (otherwise
        // the map would interpolate it away between entries). A part
        // declaring elevation but no pan at all still needs an entry at
        // `.zero` to carry it, so one facing straight ahead is synthesized,
        // the same way `makeInstrumentTable` falls back to an entry that
        // returns to the default instrument.
        let defaultEvent = _makeDefaultPanEvent(scorePart)
            ?? (elevation != nil ? (scoreTime: ScoreTime.zero, pan: Pan.center) : nil)
        let allEvents = defaultEvent.map { [$0] + events } ?? events

        for event in allEvents.sorted(by: { $0.scoreTime < $1.scoreTime }) {
            if event.scoreTime != .zero {
                panMap.insert(time: event.scoreTime, pan: previousPan)
            }

            let pan = Pan(horizontal: event.pan.horizontal, vertical: vertical)

            panMap.insert(time: event.scoreTime, pan: pan)
            previousPan = pan
        }

        return panMap
    }

    // Inserted in walk order, so same-time entries — a `change`'s Up then
    // Down — keep their order.
    private static func _makePedals(_ events: [(scoreTime: ScoreTime, pedal: Pedal, level: Pedal.Level)]) -> [Pedal: PedalTable<ScoreTime>] {
        var pedals: [Pedal: PedalTable<ScoreTime>] = [:]

        for event in events {
            pedals[event.pedal, default: PedalTable()].insert(time: event.scoreTime,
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
    private static func _makeTempoMap(_ events: [(scoreTime: ScoreTime, tempo: Tempo)]) -> TempoMap {
        var tempoMap = TempoMap()
        var previousTempo: Tempo = .default

        for event in events.sorted(by: { $0.scoreTime < $1.scoreTime }) {
            if event.scoreTime != .zero {
                tempoMap.insert(scoreTime: event.scoreTime, tempo: previousTempo)
            }

            tempoMap.insert(scoreTime: event.scoreTime, tempo: event.tempo)
            previousTempo = event.tempo
        }

        return tempoMap
    }

    // Where the last note of any voice ends.
    private static func _notesEnd(_ results: [Walker.WalkResult]) -> ScoreTime {
        results.flatMap(\.part.voices).compactMap { $0.noteTable.timeRange?.upperBound }.max() ?? .zero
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

    // MARK: Private Instance Methods

    private func _parse(_ file: FileWrapper,
                        _ compressed: Bool,
                        _ warnings: WarningCollector) throws -> MusicXML.Document {
        let data = try file.contentsOfRegularFile()

        return try MusicXML.Parser().parse(data,
                                           compressed: compressed,
                                           warnings: warnings)
    }

    private func _read(_ file: FileWrapper,
                       _ compressed: Bool,
                       _ options: ImportOptions,
                       _ warnings: WarningCollector) throws -> [Work] {
        let document = try _parse(file, compressed, warnings)

        return try [convert(document, options: options, warnings: warnings)]
    }
}

// MARK: - ImporterProtocol

extension MusicXML.Importer: ImporterProtocol {

    // MARK: Internal Instance Properties

    internal var optionDefaults: [ImportOptions.Key: Bool] {
        Self.optionDefaults
    }

    internal var readableFileFormats: [FileFormat] {
        [.musicXML,
         .mxl]
    }

    internal var supportedOptions: Set<ImportOptions.Key> {
        [.dropEmptyStavesAndVoices,
         .joinBracedParts,
         .pedalSimplification,
         .playsRepeats,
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
