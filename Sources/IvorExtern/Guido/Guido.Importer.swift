// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorModel

private import IvorGMN
private import IvorInstrument
private import IvorTiming
private import IvorTuning
private import XestiTools

extension Guido {

    // MARK: Internal Nested Types

    internal struct Importer {
    }
}

// MARK: -

extension Guido.Importer {

    // MARK: Internal Instance Methods

    internal func convert(_ score: Guido.Score,
                          options: ImportOptions = .default,
                          warnings: WarningCollector = WarningCollector()) throws(Guido.Error) -> Work {
        do {
            return try Self._convert(score, options: options, warnings: warnings)
        } catch let error as any EnhancedError {
            throw Guido.Error.convertFailure(error)
        } catch {
            throw Guido.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Properties

    // Guido's defaults for the on-or-off import options: a curly-brace
    // accolade is the only sign of a keyboard, so braced staves join. Repeats
    // are played out.
    private static let optionDefaults: [ImportOptions.Key: Bool] = [.joinBracedParts: true,
                                                                    .playsRepeats: true]

    // MARK: Private Type Methods

    // Rolled chords are numbered across every voice, and what the walk
    // drops is reported against the one work. The voices are then made into
    // parts by their staves and accolades (see `_groups`), each laid out by
    // `joinedVoiceParts`; a voice alone in its part is a part of one strand,
    // as before.
    private static func _convert(_ score: Guido.Score,
                                 options: ImportOptions,
                                 warnings: WarningCollector) throws -> Work {
        let (normalized, _) = Guido.Normalizer().normalize(score)
        let (validated, issues) = try Guido.Validator().validate(normalized)

        guard issues.isEmpty
        else { throw Guido.Error.validationFailure(issues) }

        let variables = Dictionary(validated.variables.map { ($0.name, $0) }) { _, latest in latest }
        let walker = Walker(variables: variables)
        let playsRepeats = options.isOn(.playsRepeats, defaults: optionDefaults)
        let plan = playsRepeats ? try _repeatPlan(validated.voices, walker) : nil
        var contexts: [Context] = []
        var nextArpeggioGroup: UInt = 1

        for voice in validated.voices {
            let context = try walker.walk(voice, firstArpeggioGroup: nextArpeggioGroup, plan: plan)

            nextArpeggioGroup = context.nextArpeggioGroup
            contexts.append(context)

            for (kind, count) in context.warningCounts {
                warnings.add(kind, count: count, workIndex: 0)
            }
        }

        // The walk's own `instrumentName` sees through `$variable` splicing;
        // `determinePartName` is kept as the fallback for an `\instrument`
        // tag nested inside a chord segment, which the walk never visits.
        let partNames = zip(validated.voices, contexts).map { voice, context in
            normalizeName(context.instrumentName ?? determinePartName(voice))
        }
        let instruments = InstrumentCollector(isChoral: InstrumentCatalog.looksChoral(partNames),
                                              options: options,
                                              warnings: warnings)
        let meterTable = _makeMeterTable(contexts.first)
        let bars = exportBars(meterTable, through: contexts.map(\.currentScoreTime).max() ?? .zero)
        let voices = zip(partNames, contexts).map { name, context in
            Part(name: name,
                 noteTable: addingBeamHints(context.beamGroups, to: context.noteTable, in: bars),
                 dynamicMap: DynamicMapBuilder.dynamicMap(of: context.dynamicEvents),
                 instrumentTable: _makeInstrumentTable(context.instrumentEvents,
                                                       firstAttack: context.noteTable.timeRange?.lowerBound,
                                                       instruments: instruments),
                 pedals: [.sustain: context.sustainTable],
                 markTable: context.markTable)
        }
        let homeStaves = contexts.enumerated().map { _homeStaff(of: $1, index: $0) }
        let clefs = zip(contexts, homeStaves).map { context, staff in
            (context.clefs[staff] ?? context.clefs[nil]).flatMap(convertToExportClef(guidoClef:))
        }
        let strandsFromVoices = options.isOn(.strandsFromVoices, defaults: optionDefaults)
        let groups = _groups(homeStaves: homeStaves,
                             accolades: contexts.flatMap(\.accolades),
                             joinsBraces: options.isOn(.joinBracedParts, defaults: optionDefaults))
        let parts = groups.map { staves in
            guard staves.count == 1, staves[0].count == 1
            else { return joinedVoiceParts(voices, staves: staves, clefs: clefs, strandsFromVoices: strandsFromVoices) }

            var part = voices[staves[0][0]]

            if let clef = clefs[staves[0][0]] {
                part.modifyStrand(part.strandIDs[0]) { $0.extras = Extras(elements: [Extra(name: Extra.exportClef.name, values: [.string(clef)])]) }
            }

            return part
        }

        var tempoMapBuilder = TempoMapBuilder(events: contexts.flatMap(\.tempoEvents),
                                              changes: contexts.flatMap(\.tempoChanges),
                                              attacks: contexts.flatMap { $0.noteTable.map(\.attack) })

        return Work(name: determineWorkName(validated),
                    content: .standardScore(markingSections(fillEmptyPartNames(parts), instruments: instruments),
                                            tempoMapBuilder.build(),
                                            meterTable,
                                            _makeKeyTable(contexts.first)),
                    info: determineWorkInfo(validated),
                    instruments: instruments.instruments,
                    defaultInstrumentID: instruments.defaultInstrumentID)
    }

    // The parts, each as its staves, each as the indices of the voices whose
    // home staff it is, in voice order: a `curlyBrace` accolade (when
    // `joinsBraces`) joins the staves in its range into one part, unless
    // its range lies inside a bracket accolade's (`standard` or
    // `straightBrace`); every other staff is a part of its own, its voices
    // its strands. Parts go in the order of their first staff.
    private static func _groups(homeStaves: [Int],
                                accolades: [GMNAccolade],
                                joinsBraces: Bool) -> [[[Int]]] {
        let staves = Set(homeStaves).sorted()
        let ranges = accolades.compactMap { accolade in accolade.range.flatMap(_range).map { (accolade.type?.lowercased() ?? "", $0) } }
        let brackets = ranges.filter { ["standard", "straightbrace"].contains($0.0) }.map(\.1)
        let braces = joinsBraces ? ranges.filter { $0.0 == "curlybrace" }.map(\.1).filter { brace in
            !brackets.contains { $0.contains(brace.lowerBound) && $0.contains(brace.upperBound) && $0 != brace }
        } : []
        var used: Set<Int> = []
        var groups: [(first: Int, staves: [Int])] = []

        for brace in braces {
            let members = staves.filter { brace.contains($0) && !used.contains($0) }

            if !members.isEmpty {
                used.formUnion(members)
                groups.append((members[0], members))
            }
        }

        for staff in staves where !used.contains(staff) {
            groups.append((staff, [staff]))
        }

        return groups.sorted { $0.first < $1.first }.map { group in
            group.staves.map { staff in homeStaves.indices.filter { homeStaves[$0] == staff } }
        }
    }

    // The staff most of a voice's notes are on (by the `\staff` in effect at
    // each attack), the lowest on a tie; a voice with no `\staff` is on a
    // staff of its own, numbered by its place among the voices.
    private static func _homeStaff(of context: Context,
                                   index: Int) -> Int {
        let ownStaff = index + 1
        var counts: [Int: Int] = [:]

        for note in context.noteTable {
            let staff = context.staffChanges.last { $0.scoreTime <= note.attack }?.staff ?? ownStaff

            counts[staff, default: 0] += 1
        }

        return counts.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
            ?? context.staffChanges.first?.staff
            ?? ownStaff
    }

    // Unlike `TempoMapBuilder`, no reassert-then-insert step
    // is needed: `InstrumentTable`'s own subscript already reads as a step
    // function — the entry in effect at or before a queried time, with no
    // interpolation — so one plain insert per `\instrument` tag is enough.
    // Each tag's entry refers to the definition `instruments` collects for
    // its name (see `convertToInstrumentName(_:)`) and `MIDI` program, which
    // is 0–127 in the tag and 1–128 on a definition. A tag with neither
    // gives an entry that returns to the work's default. A tag's `transp` (see
    // `convertToPitchClass(transp:)`) narrows the catalog match to entries
    // whose written C sounds as that pitch class, and a definition that
    // matches none transposes down to it, within an octave (see
    // `makeTransposition(soundingPitchClass:)`). Pitches stay as written: a
    // Guido score is at concert pitch.
    //
    // Before its first entry, an `InstrumentTable` gives the work's default
    // instrument. Notes before the first tag genuinely have no instrument,
    // so they keep the default. But a first tag that no note precedes (one
    // after a leading rest, say) is moved to zero, so that the default
    // doesn't sound, or show up among the part's instruments, for a rest.
    private static func _makeInstrumentTable(_ events: [(scoreTime: ScoreTime, tag: GMNInstrument)],
                                             firstAttack: ScoreTime?,
                                             instruments: InstrumentCollector) -> InstrumentTable<ScoreTime> {
        var instrumentTable = InstrumentTable<ScoreTime>()

        for (idx, event) in events.sorted(by: { $0.scoreTime < $1.scoreTime }).enumerated() {
            let pitchClass = event.tag.transp.flatMap(convertToPitchClass)
            let instrumentID = convertToInstrumentName(event.tag).flatMap {
                instruments.instrumentID(name: $0,
                                         program: event.tag.midi.map { $0 + 1 },
                                         hint: pitchClass.map { .pitchClass($0) },
                                         transposition: pitchClass.flatMap { makeTransposition(soundingPitchClass: $0) },
                                         isNamedByProgram: event.tag.instrumentName.normalizingWhitespace().isEmpty)
            }
            let isUnpreceded = idx == 0 && firstAttack.map { $0 >= event.scoreTime } ?? true

            instrumentTable.insert(time: isUnpreceded ? .zero : event.scoreTime,
                                   instrumentID: instrumentID)
        }

        return instrumentTable
    }

    // The key is work-wide, so, like the meter, it's read from the
    // first voice. A `\key` at or after the end of its music is dropped,
    // except at time 0.
    private static func _makeKeyTable(_ context: Guido.Importer.Context?) -> KeyTable<ScoreTime> {
        guard let context
        else { return KeyTable<ScoreTime>() }

        let end = context.currentScoreTime

        return makeKeyTable(context.keyEvents
            .filter { $0.scoreTime < end || $0.scoreTime == .zero }
            .map { (time: $0.scoreTime, key: $0.key) })
    }

    // The meter is work-wide, so it's read from the first voice only. A bar
    // line at or after the end of that voice's music starts no bar, so it's
    // dropped (the final bar line would otherwise make a short last bar a
    // restart), except at time 0, where it still states the meter. A score
    // with no `\meter` tag has no meter.
    private static func _makeMeterTable(_ context: Guido.Importer.Context?) -> MeterTable {
        guard let context
        else { return MeterTable() }

        let end = context.currentScoreTime

        return makeMeterTable(context.barlines.filter { $0.scoreTime < end || $0.scoreTime == .zero })
    }

    // An accolade's `range` ("1-2", or "3"), as staff numbers.
    private static func _range(_ text: String) -> ClosedRange<Int>? {
        let bounds = text.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }

        guard let lower = bounds.first,
              let upper = bounds.last,
              lower <= upper
        else { return nil }

        return lower...upper
    }

    private static func _repeatPlan(_ voices: [Guido.Voice],
                                    _ walker: Walker) throws(Guido.Error) -> RepeatPlan? {
        guard voices.contains(where: walker.hasRepeatMark)
        else { return nil }

        var items: [[RepeatItem]] = []

        for voice in voices {
            try items.append(walker.repeatItems(voice))
        }

        return try RepeatPlan(items)
    }
}

// MARK: - ImporterProtocol

extension Guido.Importer: ImporterProtocol {

    // MARK: Internal Instance Properties

    internal var optionDefaults: [ImportOptions.Key: Bool] {
        Self.optionDefaults
    }

    internal var readableFileFormats: [FileFormat] {
        [.gmn]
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
                       warnings: WarningCollector = WarningCollector()) throws(Guido.Error) -> [Work] {
        switch fileFormat {
        case .gmn:
            guard let data = file.regularFileContents
            else { throw Guido.Error.parseFailure(nil) }

            let score = try Guido.Parser().parse(data, warnings: warnings)
            let work = try convert(score, options: options, warnings: warnings)

            return [work]

        default:
            throw Guido.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension Guido.Importer: Sendable {
}
