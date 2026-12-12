// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorInstrument
internal import IvorModel
internal import IvorMXL

private import IvorGeneralMIDI
private import IvorMIDI
private import IvorTiming
private import IvorTuning
private import XestiNumbers
private import XestiTools

extension MusicXML {

    // MARK: Internal Nested Types

    // Not a namespace: `ExporterProtocol`'s instance members live in the
    // following extension, invisible to this check from here.
    // swiftformat:disable:next enumNamespaces
    internal struct Exporter { // swiftlint:disable:this convenience_type

        // MARK: Private Type Aliases

        // Makes a part's ornament writer for one voice from its slices'
        // starts, its bar times, and whether it reports the marks it drops
        // (only the first voice does, since every voice writes the part's).
        private typealias WriterFactory = (Set<BeatTime>, Set<BeatTime>, Bool) -> OrnamentWriter

        // MARK: Private Nested Types

        private enum DynamicAnnotation {
            case mark(time: BeatTime, dynamic: Dynamic, mark: String?)
            case ramp(start: BeatTime, startDynamic: Dynamic, end: BeatTime, endDynamic: Dynamic, kind: MXLWedge.Kind)
        }

        private struct Ramp {

            // MARK: Fileprivate Instance Properties

            fileprivate let end: BeatTime
            fileprivate let endDynamic: Dynamic
            fileprivate let kind: MXLWedge.Kind
            fileprivate let startDynamic: Dynamic
        }
    }
}

// MARK: -

extension MusicXML.Exporter {

    // MARK: Internal Instance Methods

    internal func convert(_ work: Work,
                          workIndex: Int? = nil,
                          warnings: WarningCollector = WarningCollector()) throws(MusicXML.Error) -> MusicXML.Score {
        do {
            return try Self._convert(work: work,
                                     workIndex: workIndex,
                                     warnings: warnings)
        } catch let error as any EnhancedError {
            throw MusicXML.Error.convertFailure(error)
        } catch {
            throw MusicXML.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Properties

    // `MXLPositiveDivisions` is a positive integer, so every onset and
    // duration in the work has to land on one exactly. This is the ceiling on
    // how fine that grid is allowed to get, matched to what
    // `MXLValidator`/most real-world readers expect (720 divisions per
    // quarter note is already finer than any conventional written rhythm
    // needs); past it, durations round to the nearest division instead of
    // enlarging the grid further.
    private static let maxDivisions = 30_240

    // MARK: Private Type Methods

    // How far a voice's items for one bar move the musical position: the
    // durations of its notes and rests, chord tones and grace notes aside.
    private static func _advance(of items: [MXLMusicItem]) -> Int {
        items.reduce(0) { total, item in
            guard case let .note(note) = item,
                  case let .regularNote(fullNote, duration, _) = note.content,
                  !fullNote.isChord
            else { return total }

            return total + duration.intValue
        }
    }

    // A part's measures: each voice's items for the bar, the voices after
    // the first each after a `<backup>` to the bar's start. The first
    // measure opens with `<attributes>` (divisions, the key signature in
    // `barKeys` for it, if any, the time signature, and — for a part with
    // several staves — the staves and their brace), per `MXLValidator`'s
    // `durationBeforeDivisions` check, and each staff's clef; any later
    // measure where the meter is written, or a key signature starts, opens
    // with `<attributes>` holding its `<key>` and `<time>`. A pickup is an
    // implicit measure numbered 0, and short measures are simply short.
    private static func _assembleMeasures(voiceBars: [[[MXLMusicItem]]],
                                          layout: ExportLayout,
                                          bars: [ExportBar],
                                          divisions: Int,
                                          barKeys: [Int: MXLKey],
                                          barTransposes: [Int: MXLTranspose],
                                          writer: OrnamentWriter?) -> [MusicXML.Score.Part.Measure] {
        var measures: [MusicXML.Score.Part.Measure] = []
        let firstNumber = bars.first?.isPickup == true ? 0 : 1

        for (index, bar) in bars.enumerated() {
            var items: [MXLMusicItem] = []

            if let attributes = makeMusicXMLMeasureAttributes(bar,
                                                              isFirst: index == 0,
                                                              divisions: divisions,
                                                              key: barKeys[index],
                                                              transpose: barTransposes[index],
                                                              clefs: layout.clefs) {
                items.append(.attributes(attributes))
            }

            for (voiceIndex, bodies) in voiceBars.enumerated() {
                if voiceIndex > 0,
                   let duration = MXLPositiveDivisions(intValue: _advance(of: voiceBars[voiceIndex - 1][index])) {
                    items.append(.backup(MXLBackup(duration: duration)))
                }

                items += bodies[index]
            }

            if let barline = writer?.barlineItem(at: bar.end) {
                items.append(barline)
            }

            measures.append(MusicXML.Score.Part.Measure(number: String(firstNumber + index),
                                                        isImplicit: bar.isPickup ? true : nil,
                                                        items: items))
        }

        return measures
    }

    // Bins one voice's flat, boundary-ordered stream of music items into
    // its items for each bar (see `exportBars(_:through:)`).
    private static func _binIntoBars(chunks: [(start: BeatTime, items: [MXLMusicItem])],
                                     bars: [ExportBar]) -> [[MXLMusicItem]] {
        var itemsByBar = Array(repeating: [MXLMusicItem](), count: bars.count)

        for chunk in chunks {
            itemsByBar[bars.lastIndex { $0.start <= chunk.start } ?? 0] += chunk.items
        }

        return itemsByBar
    }

    // The sorted union of every time this part's body needs to notice:
    // `.zero` and the work's end, every time in `barTimes` (each bar line,
    // and each mid-bar key signature change), every note's attack and end,
    // and every tempo/pan/pedal/dynamic annotation's own time. Splitting a
    // note at one of these — even one with no note of its own — is what lets
    // a tempo change, pan change, or dynamic mark/wedge boundary land exactly
    // where the model says it should, and what lets a note crossing a bar
    // line split into per-measure, tied segments.
    private static func _boundaries(tones: [ExportTone],
                                    tempos: [(BeatTime, Tempo)],
                                    directions: [(BeatTime, MXLDirection)],
                                    annotations: [DynamicAnnotation],
                                    barTimes: [BeatTime],
                                    endTime: BeatTime) -> [BeatTime] {
        var boundaries: Set<BeatTime> = [.zero, endTime]

        for barTime in barTimes {
            boundaries.insert(barTime)
        }

        for tone in tones {
            boundaries.insert(tone.attack)
            boundaries.insert(tone.end)
        }

        for (time, _) in tempos {
            boundaries.insert(time)
        }

        for (time, _) in directions {
            boundaries.insert(time)
        }

        for annotation in annotations {
            switch annotation {
            case let .mark(time, _, _):
                boundaries.insert(time)

            case let .ramp(start, _, end, _, _):
                boundaries.insert(start)
                boundaries.insert(end)
            }
        }

        return boundaries.sorted()
    }

    private static func _convert(work: Work,
                                 workIndex: Int?,
                                 warnings: WarningCollector) throws(MusicXML.Error) -> MusicXML.Score {
        guard case let .standardBeat(parts, tempoMap, meterTable, keyTable) = work.content.cases
        else {
            guard work.pitchNotation == .standard
            else { throw MusicXML.Error.unsupportedPitchNotation(work.pitchNotation) }

            throw MusicXML.Error.unsupportedTimeBasis(work.timeBasis)
        }

        let bars = exportBars(meterTable,
                              through: _exportEnd(parts: parts,
                                                  notesEnd: work.beatTimeRange?.upperBound ?? .zero))
        let divisions = _divisions(parts: parts, tempoMap: tempoMap, bars: bars)
        let frame = WorkFrame(bars: bars,
                              divisions: divisions,
                              keyTimes: keyTable.map(\.time),
                              tempoMap: tempoMap)

        let hiddenPedals = repeatedPedals(parts.map(\.pedals))
        // A roll never spans parts, and MusicXML writes one across a part's
        // voices whole, so none is split.
        let sharedRolls: [RollKey: Int] = [:]
        var scoreParts: [MusicXML.ScorePart] = []
        var xmlParts: [MusicXML.Score.Part] = []

        for (index, concertPart) in parts.enumerated() {
            let id = "P\(index + 1)"
            let written: WrittenPart

            do {
                written = try WrittenPart(concertPart, in: work)
            } catch {
                throw MusicXML.Error.unrepresentablePitch("\(error.pitch) in part \(index + 1) at beat \(error.time)")
            }

            warnings.add(.mismatchedStrandTransposition,
                         count: written.mismatchedStrandCount,
                         workIndex: workIndex)

            let part = written.part
            let keys = placeMusicXMLKeys(written.map, in: bars)
            let layout = ExportLayout(part: part,
                                      in: work)
            let (scorePart, strandInstruments) = makeScorePart(id: id, part: part, work: work)

            scoreParts.append(scorePart)
            try xmlParts.append(MusicXML.Score.Part(id: id,
                                                    measures: _makePartMeasures(part: part,
                                                                                layout: layout,
                                                                                strandInstruments: strandInstruments,
                                                                                index: index,
                                                                                hiddenPedals: hiddenPedals[index],
                                                                                frame: frame,
                                                                                keys: keys) {
                                                        OrnamentWriter(part: part,
                                                                       partIndex: index,
                                                                       sharedRolls: sharedRolls,
                                                                       sliceStarts: $0,
                                                                       barTimes: $1,
                                                                       reportsMarks: $2,
                                                                       warnings: warnings,
                                                                       workIndex: workIndex)
                                                    }))
        }

        let info = work.info
        let title = info.title ?? work.name.nilIfEmpty
        let parentTitle = info.parentWorkTitle
        let workNumber = _firstRemark(info.remarks, RemarkLabel.workNumber)
        let xmlWork = parentTitle != nil || title != nil || workNumber != nil
            ? MXLWork(number: workNumber, title: parentTitle ?? title)
            : nil

        // A movement's title is the title of the work, and the work it
        // belongs to is its parent (see `determineWorkInfo(_:)`), so
        // without a parent the title is the work title alone.
        return MusicXML.Score(work: xmlWork,
                              movementNumber: _firstRemark(info.remarks, RemarkLabel.movementNumber),
                              movementTitle: parentTitle != nil ? title : nil,
                              identification: convertToMusicXMLIdentification(info),
                              credit: convertToMusicXMLCredits(title: title,
                                                               subtitles: info.subtitles,
                                                               dedication: info.dedication),
                              partList: MXLPartList(items: scoreParts.map { .scorePart($0) }),
                              parts: xmlParts)
    }

    // Computes the finest resolution (divisions per quarter note) needed to
    // land every attack, duration, tempo-change time, and barline in the
    // work exactly on an integer division, as the least common multiple of
    // their rational denominators — capped at `maxDivisions`, past which
    // `convertToMusicXMLDivisions(_:_:)` rounds instead.
    private static func _divisions(parts: [Part<BeatTime, Pitch>],
                                   tempoMap: TempoMap,
                                   bars: [ExportBar]) -> Int {
        var result = Number(1)

        // Each value is in whole notes, so four times it is in quarter
        // notes.
        func fold(_ value: Number) {
            guard value.isRational
            else { return }

            result = lcm(result, (value * 4).denominator)
        }

        for part in parts {
            for note in part.mergedNoteTable {
                fold(note.attack.numberValue)
                fold(note.duration.numberValue)

                // A two-note tremolo is written as two halves.
                if case .pitches? = note.ornamentation?.ornament?.partner {
                    fold(note.duration.numberValue / 2)
                }
            }

            for entry in part.harpPedals {
                fold(entry.time.numberValue)
            }

            for entry in part.harpMuffles {
                fold(entry.time.numberValue)
            }
        }

        for entry in tempoMap {
            fold(entry.beatTime.numberValue)
        }

        for bar in bars {
            fold(bar.start.numberValue)
            fold(bar.length.numberValue)
        }

        return max(1, min(result.intValue, maxDivisions))
    }

    // A dynamic map's shapes as annotations: a mark as a `<dynamics>` mark,
    // and a ramp as a `<wedge>`.
    private static func _dynamicAnnotations(_ dynamicMap: DynamicMap<BeatTime>) -> [DynamicAnnotation] {
        DynamicShape.shapes(of: dynamicMap).map {
            switch $0 {
            case let .mark(time, dynamic, mark):
                .mark(time: time, dynamic: dynamic, mark: mark)

            case let .ramp(start, startDynamic, end, endDynamic):
                .ramp(start: start,
                      startDynamic: startDynamic,
                      end: end,
                      endDynamic: endDynamic,
                      kind: endDynamic > startDynamic ? .crescendo : .diminuendo)
            }
        }
    }

    //
    // Where the exported bars must reach: past the last note, and past any of a
    // part's pan, pedal, harp pedal or muffle entries after it, so that such an
    // entry keeps its time instead of being dropped. An entry exactly at the end
    // needs no bar of its own (see `_makeChunks`).
    //
    private static func _exportEnd(parts: [Part<BeatTime, Pitch>],
                                   notesEnd: BeatTime) -> BeatTime {
        let times = parts.flatMap { part in
            part.pedals.values.compactMap(\.last?.time)
                + [part.panMap.last?.time, part.harpPedals.timeRange?.upperBound, part.harpMuffles.timeRange?.upperBound].compactMap(\.self)
        }

        return max(notesEnd, times.max() ?? notesEnd)
    }

    private static func _firstRemark(_ remarks: [Remark],
                                     _ label: String) -> String? {
        remarks.first { $0.label == label }.map { singleLine($0.text) }
    }

    // One chunk per boundary interval, each either a tied note/chord fragment
    // or a rest, with any tempo/pan/pedal/dynamics `<direction>` scheduled at its
    // own start folded in ahead of it. Anything scheduled at the very end, such
    // as a final pedal release or a hairpin's stop, has no interval of its own,
    // so it goes in a last chunk of its own, after the final note of the last
    // measure. Dynamics travel exclusively through
    // `<direction>` marks and `<wedge>` hairpins here, never through a note's
    // own `dynamics` attribute: `MusicXML.Importer` builds a strand's map
    // from its notes' velocities whenever any carries one, in place of the
    // direction-level dynamics, so mixing the two channels would silently
    // drop every direction-level mark once any one note carried its own
    // velocity.
    private static func _makeChunks(slices: [ExportSlice],
                                    tempos: [(BeatTime, Tempo)],
                                    directions: [(BeatTime, MXLDirection)],
                                    annotations: [DynamicAnnotation],
                                    midBarKeys: [BeatTime: MXLMusicItem],
                                    divisions: Int,
                                    writer: OrnamentWriter) throws(MusicXML.Error) -> [(start: BeatTime, items: [MXLMusicItem])] {
        var chunks: [(start: BeatTime, items: [MXLMusicItem])] = []
        var tempoIndex = 0
        var directionIndex = 0
        var ramps: [BeatTime: Ramp] = [:]

        for annotation in annotations {
            if case let .ramp(start, startDynamic, end, endDynamic, kind) = annotation {
                ramps[start] = Ramp(end: end, endDynamic: endDynamic, kind: kind, startDynamic: startDynamic)
            }
        }

        for slice in slices {
            let start = slice.start
            var items = midBarKeys[start].map { [$0] } ?? []

            items += _makeDirectionItems(at: start,
                                         tempos: tempos,
                                         tempoIndex: &tempoIndex,
                                         directions: directions,
                                         directionIndex: &directionIndex,
                                         annotations: annotations,
                                         ramps: ramps)

            items += try makeSegmentItems(slice: slice, divisions: divisions, writer: writer)

            chunks.append((start, items))
        }

        if let end = slices.last?.end {
            let items = _makeDirectionItems(at: end,
                                            tempos: tempos,
                                            tempoIndex: &tempoIndex,
                                            directions: directions,
                                            directionIndex: &directionIndex,
                                            annotations: annotations,
                                            ramps: ramps)

            if !items.isEmpty {
                chunks.append((end, items))
            }
        }

        return chunks
    }

    // The `<direction>` items (tempo, pan, pedal, dynamics marks, wedge
    // start/stop) scheduled at one boundary's own start, folded in ahead of
    // that boundary's note or rest.
    private static func _makeDirectionItems(at start: BeatTime,
                                            tempos: [(BeatTime, Tempo)],
                                            tempoIndex: inout Int,
                                            directions: [(BeatTime, MXLDirection)],
                                            directionIndex: inout Int,
                                            annotations: [DynamicAnnotation],
                                            ramps: [BeatTime: Ramp]) -> [MXLMusicItem] {
        var items: [MXLMusicItem] = []

        while tempoIndex < tempos.count, tempos[tempoIndex].0 <= start {
            items.append(.direction(makeMusicXMLTempoDirection(tempos[tempoIndex].1)))
            tempoIndex += 1
        }

        while directionIndex < directions.count, directions[directionIndex].0 <= start {
            items.append(.direction(directions[directionIndex].1))
            directionIndex += 1
        }

        for annotation in annotations {
            guard case let .mark(time, dynamic, mark) = annotation,
                  time == start
            else { continue }

            if let mark {
                items.append(.direction(_makeDynamicsDirection(convertToMusicXMLDynamics(mark: mark))))
            } else if let item = convertToMusicXMLDynamics(dynamic) {
                items.append(.direction(_makeDynamicsDirection(item)))
            }
        }

        if let ramp = ramps[start] {
            items.append(_makeWedgeDirection(kind: ramp.kind, dynamic: ramp.startDynamic))
        }

        if let ramp = ramps.values.first(where: { $0.end == start }) {
            items.append(_makeWedgeDirection(kind: .stop, dynamic: ramp.endDynamic))
        }

        return items
    }

    private static func _makeDynamicsDirection(_ item: MXLDynamics.Item) -> MXLDirection {
        MXLDirection(kind: [MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [item])]))])
    }

    // Lays one part's notes onto the work's bars (see
    // `exportBars(_:through:)`), voice by voice (see `ExportLayout`): one
    // note, chord or rest per piece between boundaries (see `ExportSlice`),
    // with a note crossing a measure boundary, or held across another
    // note's attack or release, split into tied pieces. Where the layout
    // has several voices or staves, each note says which.
    //
    // Tempo is score-wide, not per-part, but `MusicXML.Importer` flattens
    // every part's tempo events into one `TempoMap`
    // (`results.flatMap(\.tempoEvents)`), so only the first part's first
    // voice carries it; pan and pedals, which belong to the part, go in its
    // first voice too, though the pedals in `hiddenPedals` are written
    // without marks (see `makeMusicXMLPedalDirections(_:hidden:)`), and so
    // do harp pedals and muffles, placed on the last staff. The
    // part's dynamics go in the first voice of the first strand that follows
    // them, with no `<staff>`, and a strand's own in its own first voice, on
    // its staff.
    private static func _makePartMeasures(part: Part<BeatTime, Pitch>,
                                          layout: ExportLayout,
                                          strandInstruments: [Int: String],
                                          index: Int,
                                          hiddenPedals: Set<Pedal>,
                                          frame: WorkFrame,
                                          keys: MusicXMLKeyPlacement,
                                          makeWriter: WriterFactory) throws(MusicXML.Error) -> [MusicXML.Score.Part.Measure] {
        let (bars, divisions) = (frame.bars, frame.divisions)
        let barTimes = bars.dropFirst().map(\.start)
        let endTime = bars.last?.end ?? .zero
        let partDynamicsVoice = layout.voices.firstIndex { part.strands[$0.strandIndex].dynamicMap == nil && $0.isFirstOfStrand }
        var voiceBars: [[[MXLMusicItem]]] = []
        var firstWriter: OrnamentWriter?

        for (voiceIndex, voice) in layout.voices.enumerated() {
            let isFirst = voiceIndex == 0
            let strand = part.strands[voice.strandIndex]
            let ownMap = voice.isFirstOfStrand ? strand.dynamicMap : nil
            let dynamicMap = ownMap ?? (voiceIndex == partDynamicsVoice ? part.dynamicMap : nil)
            let tones = ExportTone.tones(of: voice.noteTable)
            let annotations = dynamicMap.map(_dynamicAnnotations) ?? []
            let directions = isFirst ? _partDirections(part,
                                                       hiddenPedals: hiddenPedals,
                                                       keyTimes: frame.keyTimes,
                                                       layout: layout) : []
            let tempos = index == 0 && isFirst ? _tempoDirectives(frame.tempoMap) : []
            let midBarKeys = isFirst ? keys.midBarKeys : [:]
            let sortedBoundaries = _boundaries(tones: tones,
                                               tempos: tempos,
                                               directions: directions,
                                               annotations: annotations,
                                               barTimes: barTimes + keys.midBarKeys.keys,
                                               endTime: endTime)
            let slices = ExportSlice.slices(of: tones,
                                            at: sortedBoundaries)
            let writer = makeWriter(Set(slices.map(\.start)), Set(barTimes).union([endTime]), isFirst)
            let chunks = try _makeChunks(slices: slices,
                                         tempos: tempos,
                                         directions: directions,
                                         annotations: annotations,
                                         midBarKeys: midBarKeys,
                                         divisions: divisions,
                                         writer: writer)
            let placement = Placement(directionStaff: layout.staffCount > 1 && ownMap != nil ? MXLStaff(uintValue: UInt(voice.staff)) : nil,
                                      instrument: strandInstruments[voice.strandIndex].map(MXLInstrument.init(id:)),
                                      staff: layout.staffCount > 1 ? MXLStaff(uintValue: UInt(voice.staff)) : nil,
                                      voice: layout.writesVoices ? MXLVoice(voice: String(voice.number)) : nil)

            voiceBars.append(_binIntoBars(chunks: chunks, bars: bars).map { $0.map(placement.place) })

            if isFirst {
                firstWriter = writer
            }
        }

        return _assembleMeasures(voiceBars: voiceBars,
                                 layout: layout,
                                 bars: bars,
                                 divisions: divisions,
                                 barKeys: keys.barKeys,
                                 barTransposes: keys.barTransposes,
                                 writer: firstWriter)
    }

    // A `<direction>` requires at least one `<direction-type>` child even
    // when all it carries is a `<sound>` playback hint — an empty `<words>`
    // is the conventional, invisible placeholder for a direction with
    // nothing of its own to display.
    private static func _makeSoundDirection(_ sound: MXLSound) -> MXLDirection {
        MXLDirection(kind: [MXLDirection.Kind(content: .words(MXLFormattedTextID(value: "")))],
                     sound: sound)
    }

    private static func _makeWedgeDirection(kind: MXLWedge.Kind,
                                            dynamic: Dynamic) -> MXLMusicItem {
        var kinds: [MXLDirection.Kind] = []

        if let item = convertToMusicXMLDynamics(dynamic) {
            kinds.append(MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [item])])))
        }

        kinds.append(MXLDirection.Kind(content: .wedge(MXLWedge(kind: kind))))

        return .direction(MXLDirection(kind: kinds))
    }

    // A work with nothing in it has no `beatTimeRange` to derive a measure
    // count from — treated as one (empty, rest-filled) measure rather than
    // force-unwrapped away.
    // Entries at the same time are a step, so only the last of them is the
    // pan from then on.
    private static func _panDirectives(_ panMap: PanMap<BeatTime>) -> [(BeatTime, Pan)] {
        var directives: [(BeatTime, Pan)] = []

        for entry in panMap {
            if directives.last?.0 == entry.time {
                directives.removeLast()
            }

            directives.append((entry.time, entry.pan))
        }

        return directives
    }

    // A part's pan, pedal, harp pedal and harp muffle `<direction>`s, in time
    // order — pan first at any one time, then pedals, then harp pedals, then
    // muffles. Harp pedals and muffles go below the part's last staff, its
    // bass staff when it has several (see
    // `makeMusicXMLHarpPedalDirections(_:keyTimes:staff:)` and
    // `makeMusicXMLHarpMuffleDirections(_:staff:)`).
    private static func _partDirections(_ part: Part<BeatTime, Pitch>,
                                        hiddenPedals: Set<Pedal>,
                                        keyTimes: [BeatTime],
                                        layout: ExportLayout) -> [(BeatTime, MXLDirection)] {
        let pans = _panDirectives(part.panMap).map { ($0.0, _makeSoundDirection(convertToMusicXMLSound(pan: $0.1))) }
        let pedals = makeMusicXMLPedalDirections(part.pedals,
                                                 hidden: hiddenPedals)
        let harpStaff = layout.staffCount > 1 ? MXLStaff(uintValue: UInt(layout.staffCount)) : nil
        let harpPedals = makeMusicXMLHarpPedalDirections(part.harpPedals,
                                                         keyTimes: keyTimes,
                                                         staff: harpStaff)
        let harpMuffles = makeMusicXMLHarpMuffleDirections(part.harpMuffles,
                                                           staff: harpStaff)

        return (pans + pedals + harpPedals + harpMuffles)
            .enumerated()
            .sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }
            .map(\.element)
    }

    private static func _tempoDirectives(_ tempoMap: TempoMap) -> [(BeatTime, Tempo)] {
        var directives: [(BeatTime, Tempo)] = []

        for entry in tempoMap {
            directives.append((entry.beatTime, entry.tempo))
        }

        return directives
    }
}

// MARK: - ExporterProtocol

extension MusicXML.Exporter: ExporterProtocol {

    // MARK: Internal Instance Properties

    internal var supportedOptions: Set<ExportOptions.Key> {
        []
    }

    internal var writableFileFormats: [FileFormat] {
        [.musicXML,
         .mxl]
    }

    // MARK: Internal Instance Methods

    internal func write(works: [Work],
                        as fileFormat: FileFormat,
                        options: ExportOptions = .default,
                        warnings: WarningCollector = WarningCollector()) throws(MusicXML.Error) -> FileWrapper {
        switch fileFormat {
        case .musicXML,
             .mxl:
            guard !works.isEmpty
            else { throw MusicXML.Error.noWorksToExport }

            guard let work = works.first,
                  works.count == 1
            else { throw MusicXML.Error.multipleWorksNotSupported }

            let score = try convert(work, workIndex: 0, warnings: warnings)
            let document = MusicXML.Document(content: .scorePartwise(score))
            let data = try MusicXML.Formatter().format(document,
                                                       compressed: fileFormat == .mxl)

            return FileWrapper(regularFileWithContents: data)

        default:
            throw MusicXML.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension MusicXML.Exporter: Sendable {
}
