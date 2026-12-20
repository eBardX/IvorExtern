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

        // Makes a part's ornament writer for one voice from its marks, its
        // slices' starts, its bar times, and whether it reports the marks it drops
        // (only the first voice does, since every voice writes the part's).
        private typealias WriterFactory = (MarkTable<BeatTime>, Set<BeatTime>, Set<BeatTime>, Bool) -> OrnamentWriter

        // MARK: Private Nested Types

        private enum DynamicAnnotation {
            case mark(time: BeatTime, dynamic: Dynamic, mark: String?)
            case ramp(start: BeatTime, startDynamic: Dynamic, end: BeatTime, endDynamic: Dynamic, kind: MXLWedge.Kind)
        }

        // One part of the work, ready to be written once the divisions are
        // known.
        private struct PartFrame {

            // MARK: Fileprivate Instance Properties

            fileprivate let instruments: PartInstruments
            fileprivate let keys: MusicXMLKeyPlacement
            fileprivate let layout: ExportLayout
            fileprivate let part: IvorModel.Part<BeatTime, IvorTuning.Pitch>
            fileprivate let voices: [VoiceFrame]
        }

        private struct Ramp {

            // MARK: Fileprivate Instance Properties

            fileprivate let end: BeatTime
            fileprivate let endDynamic: Dynamic
            fileprivate let kind: MXLWedge.Kind
            fileprivate let startDynamic: Dynamic
        }

        // One voice of a part: what's written in it, in time order, and the
        // pieces its notes and rests are cut into.
        private struct VoiceFrame {

            // MARK: Fileprivate Instance Properties

            fileprivate let annotations: [DynamicAnnotation]
            fileprivate let directions: [(BeatTime, MXLDirection)]
            fileprivate let directionTimes: [BeatTime]
            fileprivate let hasOwnDynamics: Bool
            fileprivate let hidesRests: Bool
            fileprivate let markTable: MarkTable<BeatTime>
            fileprivate let pieces: [ExportPiece]
            fileprivate let sliceStarts: Set<BeatTime>
            fileprivate let tempos: [(BeatTime, Tempo)]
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

    // The sorted union of every time a voice's notes and rests are cut at:
    // `.zero` and the work's end, every time in `otherTimes` (each bar line,
    // mid-bar key signature change and instrument change), and every note's
    // attack and end. Cutting at bar lines is what splits a note crossing one
    // into per-measure, tied pieces, and each piece names the instrument that
    // plays it. Other directions don't cut anything (see
    // `makeInnerDirectionItems(_:directionTimes:divisions:makeItems:)`).
    private static func _boundaries(tones: [ExportTone],
                                    otherTimes: [BeatTime],
                                    endTime: BeatTime) -> [BeatTime] {
        var boundaries = Set(otherTimes + [.zero, endTime])

        for tone in tones {
            boundaries.insert(tone.attack)
            boundaries.insert(tone.end)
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
        let keyTimes = keyTable.map(\.time)

        let hiddenPedals = repeatedPedals(parts.map(\.pedals))
        // A roll never spans parts, and MusicXML writes one across a part's
        // voices whole, so none is split.
        let sharedRolls: [RollKey: Int] = [:]
        var scoreParts: [MusicXML.ScorePart] = []
        var partFrames: [PartFrame] = []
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
            let (scorePart, partInstruments) = makeScorePart(id: id, part: part, work: work)

            scoreParts.append(scorePart)
            partFrames.append(PartFrame(instruments: partInstruments,
                                        keys: keys,
                                        layout: layout,
                                        part: part,
                                        voices: _makeVoiceFrames(part: part,
                                                                 layout: layout,
                                                                 partInstruments: partInstruments,
                                                                 hiddenPedals: hiddenPedals[index],
                                                                 bars: bars,
                                                                 keyTimes: keyTimes,
                                                                 keys: keys,
                                                                 tempoMap: index == 0 ? tempoMap : nil)))
        }

        let frame = WorkFrame(bars: bars,
                              divisions: makeDivisions(parts: parts,
                                                       pieces: partFrames.flatMap(\.voices).flatMap(\.pieces),
                                                       directionTimes: partFrames.flatMap(\.voices).flatMap(\.directionTimes),
                                                       tempoMap: tempoMap,
                                                       bars: bars),
                              keyTimes: keyTimes,
                              tempoMap: tempoMap)

        for (index, partFrame) in partFrames.enumerated() {
            try xmlParts.append(MusicXML.Score.Part(id: "P\(index + 1)",
                                                    measures: _makePartMeasures(partFrame, frame: frame) {
                                                        OrnamentWriter(part: partFrame.part,
                                                                       markTable: $0,
                                                                       partIndex: index,
                                                                       sharedRolls: sharedRolls,
                                                                       sliceStarts: $1,
                                                                       barTimes: $2,
                                                                       reportsMarks: $3,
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

    // Every time a tempo, dynamic or other direction is written at, in order.
    private static func _directionTimes(tempos: [(BeatTime, Tempo)],
                                        directions: [(BeatTime, MXLDirection)],
                                        annotations: [DynamicAnnotation]) -> [BeatTime] {
        var times = Set(tempos.map(\.0) + directions.map(\.0))

        for annotation in annotations {
            switch annotation {
            case let .mark(time, _, _):
                times.insert(time)

            case let .ramp(start, _, end, _, _):
                times.formUnion([start, end])
            }
        }

        return times.sorted()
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

    // One chunk per piece, each either a tied note/chord fragment or a rest, with any tempo/pan/pedal/dynamics `<direction>` scheduled at its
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
    private static func _makeChunks(_ voiceFrame: VoiceFrame,
                                    midBarKeys: [BeatTime: MXLMusicItem],
                                    divisions: Int,
                                    writer: OrnamentWriter) throws(MusicXML.Error) -> [(start: BeatTime, items: [MXLMusicItem])] {
        let annotations = voiceFrame.annotations
        let directions = voiceFrame.directions
        let tempos = voiceFrame.tempos
        var chunks: [(start: BeatTime, items: [MXLMusicItem])] = []
        var tempoIndex = 0
        var directionIndex = 0
        var ramps: [BeatTime: Ramp] = [:]

        for annotation in annotations {
            if case let .ramp(start, startDynamic, end, endDynamic, kind) = annotation {
                ramps[start] = Ramp(end: end, endDynamic: endDynamic, kind: kind, startDynamic: startDynamic)
            }
        }

        for piece in voiceFrame.pieces {
            let start = piece.slice.start
            var items = midBarKeys[start].map { [$0] } ?? []

            items += _makeDirectionItems(at: start,
                                         tempos: tempos,
                                         tempoIndex: &tempoIndex,
                                         directions: directions,
                                         directionIndex: &directionIndex,
                                         annotations: annotations,
                                         ramps: ramps)

            items += makeInnerDirectionItems(piece, directionTimes: voiceFrame.directionTimes, divisions: divisions) { time in
                _makeDirectionItems(at: time,
                                    tempos: tempos,
                                    tempoIndex: &tempoIndex,
                                    directions: directions,
                                    directionIndex: &directionIndex,
                                    annotations: annotations,
                                    ramps: ramps)
            }

            items += try makeSegmentItems(piece: piece,
                                          divisions: divisions,
                                          hidesRests: voiceFrame.hidesRests,
                                          writer: writer)

            chunks.append((start, items))
        }

        if let end = voiceFrame.pieces.last?.slice.end {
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

        //
        // A wedge stops before the next one starts, since they share a number, and the level
        // where they meet is written once.
        //
        let endingRamp = ramps.values.first { $0.end == start }

        if let endingRamp {
            items.append(_makeWedgeDirection(kind: .stop, dynamic: endingRamp.endDynamic))
        }

        if let ramp = ramps[start] {
            items.append(_makeWedgeDirection(kind: ramp.kind,
                                             dynamic: ramp.startDynamic == endingRamp?.endDynamic ? nil : ramp.startDynamic))
        }

        return items
    }

    private static func _makeDynamicsDirection(_ item: MXLDynamics.Item) -> MXLDirection {
        MXLDirection(kind: [MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [item])]))])
    }

    // Writes one part's voices into the work's bars, each note saying which
    // voice and staff it's in where the layout has several, and which
    // instrument plays it (see `PartInstruments`).
    private static func _makePartMeasures(_ partFrame: PartFrame,
                                          frame: WorkFrame,
                                          makeWriter: WriterFactory) throws(MusicXML.Error) -> [MusicXML.Score.Part.Measure] {
        let bars = frame.bars
        let layout = partFrame.layout
        let barTimes = Set(bars.dropFirst().map(\.start)).union([bars.last?.end ?? .zero])
        var voiceBars: [[[MXLMusicItem]]] = []
        var firstWriter: OrnamentWriter?

        for (voiceIndex, (voice, voiceFrame)) in zip(layout.voices, partFrame.voices).enumerated() {
            let isFirst = voiceIndex == 0
            let writer = makeWriter(voiceFrame.markTable, voiceFrame.sliceStarts, barTimes, isFirst)
            let chunks = try _makeChunks(voiceFrame,
                                         midBarKeys: isFirst ? partFrame.keys.midBarKeys : [:],
                                         divisions: frame.divisions,
                                         writer: writer)
            let staff = layout.staffCount > 1 ? MXLStaff(uintValue: UInt(voice.staff)) : nil
            let placedChunks = chunks.map { chunk in
                let placement = Placement(directionStaff: voiceFrame.hasOwnDynamics ? staff : nil,
                                          instrument: partFrame.instruments.instrument(forStrand: voice.strandIndex, at: chunk.start),
                                          staff: staff,
                                          voice: layout.writesVoices ? MXLVoice(voice: String(voice.number)) : nil)

                return (start: chunk.start, items: chunk.items.map(placement.place))
            }

            voiceBars.append(_binIntoBars(chunks: placedChunks, bars: bars))

            if isFirst {
                firstWriter = writer
            }
        }

        return _assembleMeasures(voiceBars: voiceBars,
                                 layout: layout,
                                 bars: bars,
                                 divisions: frame.divisions,
                                 barKeys: partFrame.keys.barKeys,
                                 barTransposes: partFrame.keys.barTransposes,
                                 writer: firstWriter)
    }

    // Lays one part's notes onto the work's bars (see
    // `exportBars(_:through:)`), voice by voice (see `ExportLayout`): one
    // note, chord or rest per piece (see `ExportSpeller`), with a note
    // crossing a measure boundary, or held across another note's attack or
    // release, split into tied pieces.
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
    // its staff. A strand's instrument changes go in its first voice.
    private static func _makeVoiceFrames(part: Part<BeatTime, Pitch>,
                                         layout: ExportLayout,
                                         partInstruments: PartInstruments,
                                         hiddenPedals: Set<Pedal>,
                                         bars: [ExportBar],
                                         keyTimes: [BeatTime],
                                         keys: MusicXMLKeyPlacement,
                                         tempoMap: TempoMap?) -> [VoiceFrame] {
        let barTimes = bars.dropFirst().map(\.start)
        let endTime = bars.last?.end ?? .zero
        let partDynamicsVoice = layout.voices.firstIndex { part.strands[$0.strandIndex].dynamicMap == nil && $0.isFirstOfStrand }

        return layout.voices.enumerated().map { voiceIndex, voice in
            let isFirst = voiceIndex == 0
            let ownMap = voice.isFirstOfStrand ? part.strands[voice.strandIndex].dynamicMap : nil
            let dynamicMap = ownMap ?? (voiceIndex == partDynamicsVoice ? part.dynamicMap : nil)
            let tones = ExportTone.tones(of: voice.noteTable)
            let annotations = dynamicMap.map(_dynamicAnnotations) ?? []
            let directions = voiceDirections(part,
                                             voice: voice,
                                             isFirst: isFirst,
                                             partInstruments: partInstruments,
                                             hiddenPedals: hiddenPedals,
                                             keyTimes: keyTimes,
                                             layout: layout)
            let instrumentTimes = voice.isFirstOfStrand ? partInstruments.changes(forStrand: voice.strandIndex).map(\.0) : []
            let tempos = isFirst ? tempoMap.map(_tempoDirectives) ?? [] : []
            let slices = ExportSlice.slices(of: tones,
                                            at: _boundaries(tones: tones,
                                                            otherTimes: barTimes + keys.midBarKeys.keys + instrumentTimes,
                                                            endTime: endTime))

            return VoiceFrame(annotations: annotations,
                              directions: directions,
                              directionTimes: _directionTimes(tempos: tempos,
                                                              directions: directions,
                                                              annotations: annotations),
                              hasOwnDynamics: ownMap != nil,
                              hidesRests: voice.hidesRests,
                              markTable: voice.markTable(of: part),
                              pieces: ExportSpeller.pieces(of: slices, in: bars),
                              sliceStarts: Set(slices.map(\.start)),
                              tempos: tempos)
        }
    }

    private static func _makeWedgeDirection(kind: MXLWedge.Kind,
                                            dynamic: Dynamic?) -> MXLMusicItem {
        var kinds: [MXLDirection.Kind] = []

        if let item = dynamic.flatMap({ convertToMusicXMLDynamics($0) }) {
            kinds.append(MXLDirection.Kind(content: .dynamics([MXLDynamics(items: [item])])))
        }

        kinds.append(MXLDirection.Kind(content: .wedge(MXLWedge(kind: kind))))

        return .direction(MXLDirection(kind: kinds))
    }

    // A work with nothing in it has no `beatTimeRange` to derive a measure
    // count from — treated as one (empty, rest-filled) measure rather than
    // force-unwrapped away.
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
