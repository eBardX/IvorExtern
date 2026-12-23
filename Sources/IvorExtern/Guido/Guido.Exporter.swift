// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorGMN
internal import IvorInstrument
internal import IvorModel

private import IvorGeneralMIDI
private import IvorMIDI
private import IvorTiming
private import IvorTuning
private import XestiNumbers
private import XestiTools

extension Guido {

    // MARK: Internal Nested Types

    // Not a namespace: `ExporterProtocol`'s instance members live in the
    // following extension, invisible to this check from here.
    // swiftformat:disable:next enumNamespaces
    internal struct Exporter { // swiftlint:disable:this convenience_type

        // MARK: Private Nested Types

        private enum DynamicAnnotation {
            case mark(time: ScoreTime, dynamic: Dynamic, mark: String?)
            case ramp(start: ScoreTime, startMark: Dynamic?, end: ScoreTime, endMark: Dynamic?, direction: GMNDynamicRamp.Direction)
        }

        private struct Ramp {

            // MARK: Fileprivate Instance Properties

            fileprivate let direction: GMNDynamicRamp.Direction
            fileprivate let end: ScoreTime
            fileprivate let endMark: Dynamic?
            fileprivate let startMark: Dynamic?
        }
    }
}

// MARK: -

extension Guido.Exporter {

    // MARK: Internal Instance Methods

    internal func convert(_ work: Work,
                          workIndex: Int? = nil,
                          warnings: WarningCollector = WarningCollector()) throws(Guido.Error) -> Guido.Score {
        do {
            return try Self._convert(work: work,
                                     workIndex: workIndex,
                                     warnings: warnings)
        } catch let error as any EnhancedError {
            throw Guido.Error.convertFailure(error)
        } catch {
            throw Guido.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Methods

    // The sorted union of every time this part's body needs to notice: `.zero`
    // and the work's end, every bar line, every key signature change, every
    // note's attack and end, and every tempo/instrument/pedal/dynamic
    // annotation's own time. Splitting a
    // note at one of these — even one with no note of its own — is what lets a
    // tempo change, instrument change, pedal change, or dynamic mark/ramp boundary land
    // exactly where the model says it should.
    private static func _boundaries(tones: [ExportTone],
                                    directives: [(ScoreTime, GMNTag)],
                                    tempos: [(ScoreTime, GMNTag)],
                                    annotations: [DynamicAnnotation],
                                    barTimes: Set<ScoreTime>,
                                    keyTimes: [ScoreTime],
                                    endTime: ScoreTime) -> [ScoreTime] {
        var boundaries: Set<ScoreTime> = [.zero, endTime]

        for barTime in barTimes {
            boundaries.insert(barTime)
        }

        for keyTime in keyTimes {
            boundaries.insert(keyTime)
        }

        for tone in tones {
            boundaries.insert(tone.attack)
            boundaries.insert(tone.end)
        }

        for (time, _) in directives {
            boundaries.insert(time)
        }

        for (time, _) in tempos {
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
                                 warnings: WarningCollector) throws(Guido.Error) -> Guido.Score {
        guard case let .standardScore(unstatedParts, tempoMap, meterTable, _) = work.content.cases
        else {
            guard work.pitchNotation == .standard
            else { throw Guido.Error.unsupportedPitchNotation(work.pitchNotation) }

            throw Guido.Error.unsupportedTimeBasis(work.timeBasis)
        }

        let parts = unstatedParts.map { ExportLayout.statingClefs(of: $0, in: work) }

        let bars = exportBars(meterTable,
                              through: work.scoreTimeRange?.upperBound ?? .zero)
        let layouts = parts.map { ExportLayout(part: $0, in: work) }
        let voiceGroups = zip(layouts, parts).map { $0.voiceParts(of: $1) }
        let voices = try _makeBody(work: work,
                                   voiceGroups: voiceGroups,
                                   layouts: layouts,
                                   leadTags: layoutTags(parts: parts, in: work),
                                   bars: bars,
                                   tempoMap: tempoMap,
                                   warnings: warnings,
                                   workIndex: workIndex)

        return Guido.Score(variables: [], voices: voices)
    }

    // A dynamic map's shapes as annotations: a mark as a `\intensity` mark,
    // and a ramp as a dynamic ramp.
    private static func _dynamicAnnotations(_ dynamicMap: DynamicMap<ScoreTime>) -> [DynamicAnnotation] {
        DynamicShape.shapes(of: dynamicMap).map {
            switch $0 {
            case let .mark(time, dynamic, mark):
                .mark(time: time, dynamic: dynamic, mark: mark)

            case let .ramp(ramp):
                .ramp(start: ramp.start,
                      startMark: ramp.startMark,
                      end: ramp.end,
                      endMark: ramp.endMark,
                      direction: ramp.direction == .crescendo ? .crescendo : .diminuendo)
            }
        }
    }

    // The tags opening the first voice (see `determineWorkInfo(_:)` for
    // the reverse mapping): `\title` for the title — or the work's name,
    // without one — and again for each subtitle and alternate title, GMN's
    // only kind of secondary title; `\composer` for each credit, with any
    // role other than composer spelled out, since it's GMN's only creator
    // tag; `\footer` for each rights notice and each remark labeled as a
    // footer; and a bodiless `\label` for each remark labeled as a label.
    // GMN has nothing to hold a parent work's title, a dedication, or any
    // other remark.
    // These tags hold a single line, so line breaks become spaces.
    private static func _infoTags(_ info: Work.Info,
                                  name: String) -> [GMNSymbol] {
        var tags: [GMNTag] = []

        for title in [info.title ?? name.nilIfEmpty].compactMap(\.self) + info.subtitles + info.alternateTitles {
            tags.append(.titleBlock(GMNTitleBlock(kind: .title, text: title)))
        }

        for credit in info.credits {
            let text = credit.role == .composer ? credit.name : describeCredit(credit)

            tags.append(.titleBlock(GMNTitleBlock(kind: .composer, text: text)))
        }

        for notice in info.rights {
            tags.append(.titleBlock(GMNTitleBlock(kind: .footer, text: singleLine(notice.text))))
        }

        for remark in info.remarks {
            switch remark.label {
            case RemarkLabel.footer:
                tags.append(.titleBlock(GMNTitleBlock(kind: .footer, text: singleLine(remark.text))))

            case RemarkLabel.label:
                tags.append(.text(GMNText(kind: .label, text: singleLine(remark.text))))

            default:
                break
            }
        }

        return tags.map { .tag($0) }
    }

    // The `\intensity` tag one `.mark` annotation at `start` should emit, if
    // any — a literal `dynamicMark` when the entry carried one, otherwise the
    // numeric-level conversion. `nil` for a `.ramp` annotation (ramps are
    // handled by `_wrapDynamicRamps` instead) or a `.mark` at a different
    // time, and for either a mark or a level with no `GMNIntensity`
    // equivalent.
    private static func _intensity(for annotation: DynamicAnnotation, at start: ScoreTime) -> GMNIntensity? {
        guard case let .mark(time, dynamic, mark) = annotation,
              time == start
        else { return nil }

        if let mark {
            return makeGuidoIntensity(mark)
        }

        return convertToGuidoIntensity(dynamic)
    }

    // A `\slurBegin:n` marker, written immediately before a note/chord's
    // own symbol(s) (and any articulation wrapping above), from the tones
    // attacked there. A `slurStart` extra with no
    // parseable `.string` id (e.g. one that originated from ABC's bare-flag
    // convention, carried across a cross-format conversion) is dropped
    // rather than guessed at: Guido's own slur pairing is ident-based, not
    // stack-based, so there's no positional fallback the way ABC's own
    // export has.
    private static func _leadingSlurStartSymbols(_ extrasList: [Extras?]) -> [GMNSymbol] {
        guard let idText = _unionElements(extrasList).first(where: { $0.name == Extra.slurStart.name }),
              case let .string(text)? = idText.values.first,
              let uintValue = UInt(text),
              let ident = GMNTag.Ident(uintValue: uintValue),
              let slur = GMNSlur(ident: ident, span: .begin)
        else { return [] }

        return [.tag(.slur(slur))]
    }

    // Every voice opens with the first bar's meter (see
    // `exportBars(_:through:)`) and its `leadTags` (see `_layoutTags`), and
    // writes every key, though the importer reads only the first voice's.
    // `voiceGroups` are each part's voices to write (see
    // `ExportLayout.voiceParts(of:)`), and `layouts` each part's layout.
    private static func _makeBody(work: Work,
                                  voiceGroups: [[Part<ScoreTime, Pitch>]],
                                  layouts: [ExportLayout],
                                  leadTags: [[GMNTag]],
                                  bars: [ExportBar],
                                  tempoMap: TempoMap,
                                  warnings: WarningCollector,
                                  workIndex: Int?) throws(Guido.Error) -> [Guido.Voice] {
        let firstMeter = bars.first.map { convertToGuidoMeter($0.meter, $0.extras) } ?? GMNMeter(type: "4/4")
        let parts = voiceGroups.flatMap(\.self)
        let sharedRolls = RollKey.sharedRolls(inGroups: voiceGroups)
        let hidesRests = layouts.flatMap(\.voices).map(\.hidesRests)
        let stems = layouts.flatMap { stemDirectives($0, bars: bars) }
        let isFirstOfPart = voiceGroups.flatMap { $0.indices.map { $0 == 0 } }
        var voices: [Guido.Voice] = []

        for index in parts.indices {
            let isNamed = !parts[index].name.isEmpty
                && !isFallbackPartName(parts[index].name, index: index, count: parts.count)
            var symbols: [GMNSymbol] = leadTags[index].map { .tag($0) } + [.tag(.meter(firstMeter))]

            if index == 0 {
                symbols += _infoTags(work.info, name: work.name)
            }

            // `\instrument`'s `name` is Guido's only per-voice identity
            // carrier — `determinePartName(_:)` reads the *first* one found
            // in the voice — so a non-empty part name always gets one, ahead
            // of any real instrument-table-driven tag below. When both land at
            // the same time the real tag's later `insert` simply overwrites
            // this one's entry in the recovered `InstrumentTable`, so neither
            // clobbers the other on round trip. A part with no name and no
            // instrument table entries emits nothing here, so it costs nothing
            // when there's nothing to preserve. Neither does a positional
            // "Voice N" fallback name: re-import regenerates it from
            // position, whereas writing it would come back as a spurious
            // "Voice N" instrument. It's the name shown beside the staff,
            // unless an earlier voice on the staff shows its own.
            if isNamed {
                symbols.append(.tag(.instrument(makeGuidoStaffName(parts[index].name, isShown: !hidesRests[index]))))
            }

            // Tempo is score-wide, not per-voice, but `Guido.Importer`
            // flattens every voice's `\tempo` events into one `TempoMap`
            // (`contexts.flatMap(\.tempoEvents)`) — writing it into every
            // voice would multiply each entry once per part. Only the first
            // voice carries it.
            symbols += try _makePartBody(voice: VoiceFrame(hidesRests: hidesRests[index],
                                                           part: parts[index],
                                                           showsInstrument: isFirstOfPart[index] && !isNamed,
                                                           stemDirectives: stems[index]),
                                         work: work,
                                         partIndex: index,
                                         bars: bars,
                                         tempoMap: index == 0 ? tempoMap : TempoMap(),
                                         sharedRolls: sharedRolls,
                                         warnings: warnings,
                                         workIndex: workIndex)

            voices.append(GMNVoice(symbols: symbols))
        }

        return voices
    }

    // Lays one part's notes onto the work's bars (see
    // `exportBars(_:through:)`): each of `pieces` is a note, chord or
    // rest, and every bar sums to its
    // actual length, so a pickup or a short bar is written short. A note or
    // chord that continues into the next piece (across a barline, say) is
    // tied to it (see `TieWriter`). A bar whose meter is written (other than the first,
    // whose `\meter` opens the voice) starts with a `\meter` tag, and a key
    // signature is a `\key` tag at its own time.
    //
    // A sextuplet is one chunk (see `SextupletWriter`).
    private static func _makeChunks(pieces: [ExportPiece],
                                    directives: [(ScoreTime, GMNTag)],
                                    tempos: [(ScoreTime, GMNTag)],
                                    annotations: [DynamicAnnotation],
                                    barTimes: Set<ScoreTime>,
                                    meterTags: [ScoreTime: GMNMeter],
                                    keyTags: [ScoreTime: GMNKey],
                                    writer: inout OrnamentWriter) throws(Guido.Error) -> [(start: ScoreTime, symbols: [GMNSymbol])] {
        var chunks: [(start: ScoreTime, symbols: [GMNSymbol])] = []
        var directiveIndex = 0
        var tempoIndex = 0
        var tieWriter = TieWriter()

        var sextuplets = SextupletWriter(rampEdges: _rampEdges(annotations))

        for (index, piece) in pieces.enumerated() {
            let slice = piece.slice
            let start = slice.start
            let end = slice.end
            var symbols: [GMNSymbol] = meterTags[start].map { [.tag(.meter($0))] } ?? []

            symbols += keyTags[start].map { [.tag(.key($0))] } ?? []

            while tempoIndex < tempos.count, tempos[tempoIndex].0 <= start {
                symbols.append(.tag(tempos[tempoIndex].1))
                tempoIndex += 1
            }

            while directiveIndex < directives.count, directives[directiveIndex].0 <= start {
                symbols.append(.tag(directives[directiveIndex].1))
                directiveIndex += 1
            }

            for annotation in annotations {
                if let intensity = _intensity(for: annotation, at: start) {
                    symbols.append(.tag(.intensity(intensity)))
                }
            }

            sextuplets.begin(at: index, of: pieces, after: &symbols)

            let segmentDuration = ScoreDuration(end.numberValue - start.numberValue)

            if slice.tones.isEmpty {
                symbols += try writer.wrapRest(makeRestSymbols(duration: segmentDuration, isHidden: writer.hidesRests), at: start)
            } else {
                symbols += try _segmentSymbols(slice: slice,
                                               duration: segmentDuration,
                                               tieWriter: &tieWriter,
                                               writer: &writer)
            }

            guard var chunk = sextuplets.chunk(of: piece, symbols)
            else { continue }

            if barTimes.contains(end) {
                chunk.symbols.append(writer.barLineSymbol(GMNBarLine(kind: .single), at: end))
            }

            chunks.append(chunk)
        }

        appendTrailingTempos(tempos[tempoIndex...], to: &chunks)

        return chunks
    }

    private static func _makePartBody(voice: VoiceFrame,
                                      work: Work,
                                      partIndex: Int,
                                      bars: [ExportBar],
                                      tempoMap: TempoMap,
                                      sharedRolls: [RollKey: Int],
                                      warnings: WarningCollector,
                                      workIndex: Int?) throws(Guido.Error) -> [GMNSymbol] {
        let part = voice.part
        let keyTable = work.scoreKeyTable ?? KeyTable()
        let tones = ExportTone.tones(of: part.mergedNoteTable)
        let directives = (instrumentDirectives(part.instrumentTable,
                                               work: work,
                                               showsFirst: voice.showsInstrument)
            + voice.stemDirectives
            + _pedalDirectives(part.pedals[.sustain])
            + harpDirectives(part, keyTimes: keyTable.map(\.time)))
            .enumerated()
            .sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }
            .map(\.element)
        let tempos = convertToGuidoTempoTags(tempoMap)
        let annotations = _dynamicAnnotations(part.dynamicMap)
        let barTimes = Set(bars.dropFirst().map(\.start))
        let endTime = bars.last?.end ?? .zero
        var meterTags: [ScoreTime: GMNMeter] = [:]

        for bar in bars.dropFirst() where bar.isMeterWritten {
            meterTags[bar.start] = convertToGuidoMeter(bar.meter, bar.extras)
        }

        var keyTags: [ScoreTime: GMNKey] = [:]

        for entry in keyTable where entry.time < endTime || entry.time == .zero {
            keyTags[entry.time] = convertToGuidoKey(entry.key)
        }

        let sortedBoundaries = _boundaries(tones: tones,
                                           directives: directives,
                                           tempos: tempos,
                                           annotations: annotations,
                                           barTimes: barTimes,
                                           keyTimes: Array(keyTags.keys),
                                           endTime: endTime)
        let slices = ExportSlice.slices(of: tones,
                                        at: sortedBoundaries)
        var writer = OrnamentWriter(markTable: part.markTable,
                                    partIndex: partIndex,
                                    hidesRests: voice.hidesRests,
                                    sharedRolls: sharedRolls,
                                    sliceStarts: Set(slices.map(\.start)),
                                    barTimes: barTimes.union([endTime]),
                                    warnings: warnings,
                                    workIndex: workIndex)
        let chunks = try _makeChunks(pieces: ExportSpeller.pieces(of: slices, in: bars),
                                     directives: directives,
                                     tempos: tempos,
                                     annotations: annotations,
                                     barTimes: barTimes,
                                     meterTags: meterTags,
                                     keyTags: keyTags,
                                     writer: &writer)

        var body = _wrapDynamicRamps(chunks: chunks, annotations: annotations)

        body.append(writer.barLineSymbol(GMNBarLine(kind: .final), at: endTime))

        return body
    }

    // Guido has only the damper pedal, so only the sustain table is written,
    // thresholded at `Pedal.Level.isDown`: `\pedalOn` where it goes down,
    // `\pedalOff` where it comes up, and `\pedalOff \pedalOn` for a re-pedal.
    // The other pedals are dropped. Each tag lands ahead of the note at its
    // time, after any instrument change there.
    private static func _pedalDirectives(_ table: PedalTable<ScoreTime>?) -> [(ScoreTime, GMNTag)] {
        var directives: [(ScoreTime, GMNTag)] = []
        var previous: Pedal.Level = .up

        for (time, levels) in groupedByTime(table ?? PedalTable()) {
            for isDown in pedalSwitches(after: previous, levels) {
                directives.append((time, .pedal(GMNPedal(kind: isDown ? .on : .off))))
            }

            previous = levels.last ?? previous
        }

        return directives
    }

    private static func _rampEdges(_ annotations: [DynamicAnnotation]) -> Set<ScoreTime> {
        Set(annotations.flatMap { annotation -> [ScoreTime] in
            guard case let .ramp(start, _, end, _, _) = annotation
            else { return [] }

            return [start, end]
        })
    }

    // One slice's own symbols: articulation-wrapped note/chord symbols,
    // with a leading `\slurBegin:n` from the tones attacked there and a
    // trailing `\slurEnd:n` from the tones released there.
    private static func _segmentSymbols(slice: ExportSlice,
                                        duration: ScoreDuration,
                                        tieWriter: inout TieWriter,
                                        writer: inout OrnamentWriter) throws(Guido.Error) -> [GMNSymbol] {
        let ties = tieWriter.advance(to: slice)
        var symbols: [GMNSymbol] = []
        let twoNoteTremolo = try writer.twoNoteTremoloSymbols(slice, duration: duration)
        var noteSymbols: [GMNSymbol] = if let twoNoteTremolo {
            twoNoteTremolo
        } else {
            try makeSymbols(tones: slice.tones,
                            duration: duration,
                            beginIdents: ties.toneBegins,
                            endIdents: ties.toneEnds)
        }
        let attackedTones = slice.attackedTones
        let releasedTones = slice.releasedTones

        if !attackedTones.isEmpty {
            noteSymbols = _wrapArticulations(noteSymbols, attackedTones.map(\.extras))
            noteSymbols = writer.wrapOrnaments(noteSymbols,
                                               attackedTones: attackedTones,
                                               start: slice.start,
                                               duration: duration,
                                               includesOrnament: twoNoteTremolo == nil)
            symbols += _leadingSlurStartSymbols(attackedTones.map(\.extras))
            symbols += try writer.graceSymbols(attackedTones)
        }

        symbols += makeTieSymbols(ties.wholeBegin, .begin) + noteSymbols + makeTieSymbols(ties.wholeEnd, .end)

        if !releasedTones.isEmpty {
            symbols += _trailingSlurEndSymbols(releasedTones.map(\.extras))
            symbols += _trailingBreathSymbols(releasedTones.map(\.extras))
            writer.carryFigureAfter(releasedTones)
        }

        return symbols
    }

    // A `\breathMark`, written after the note or chord it follows.
    private static func _trailingBreathSymbols(_ extrasList: [Extras?]) -> [GMNSymbol] {
        _unionElements(extrasList).contains { $0.name == Extra.breathMark.name } ? [.tag(.breathMark(GMNBreathMark()))] : []
    }

    // A `\slurEnd:n` marker, written immediately after a note/chord's own
    // symbol(s), from the tones released there. Same id-only
    // requirement as `_leadingArticulationSymbols(_:)`.
    private static func _trailingSlurEndSymbols(_ extrasList: [Extras?]) -> [GMNSymbol] {
        guard let idText = _unionElements(extrasList).first(where: { $0.name == Extra.slurEnd.name }),
              case let .string(text)? = idText.values.first,
              let uintValue = UInt(text),
              let ident = GMNTag.Ident(uintValue: uintValue),
              let slur = GMNSlur(ident: ident, span: .end)
        else { return [] }

        return [.tag(.slur(slur))]
    }

    // See `ABC.Exporter._unionElements(_:)` — same chord-wide-union
    // simplification, for the same reason (Guido's own tags apply to a
    // whole chord group, not one member note).
    private static func _unionElements(_ extrasList: [Extras?]) -> [Extra] {
        extrasList.compactMap { $0?.elements }.flatMap { $0 }
    }

    // Wraps `symbols` (a slice's own note/chord symbol(s)) one layer per
    // Tier 1/fingering extra present, innermost-first, from the
    // tones attacked there (a tie-continuation carries no repeated
    // wrapping). `body:`-form tags are the only
    // shape guidolib's own template gives most of these kinds — see
    // `convertToGuidoTag(_:body:)`.
    private static func _wrapArticulations(_ symbols: [GMNSymbol], _ extrasList: [Extras?]) -> [GMNSymbol] {
        _unionElements(extrasList).reduce(symbols) { wrapped, element in
            guard let tag = convertToGuidoTag(element, body: wrapped)
            else { return wrapped }

            return [.tag(tag)]
        }
    }

    // Replaces every run of chunks a ramp annotation covers with one chunk
    // holding a single `\crescendo`/`\diminuendo` tag whose `body` is that
    // run — per the module-wide rule that Guido dynamic ramps are
    // body-scoping, not flat markers. A hairpin alone carries no target
    // level (`GMNDynamicRamp` has only a direction), so an explicit
    // `\intensity` mark is nested at each end that has a level to write,
    // inside the ramp's own span, where reimport takes them as the levels it
    // starts from and ends at.
    private static func _wrapDynamicRamps(chunks: [(start: ScoreTime, symbols: [GMNSymbol])],
                                          annotations: [DynamicAnnotation]) -> [GMNSymbol] {
        var rampsByStart: [ScoreTime: Ramp] = [:]

        for annotation in annotations {
            if case let .ramp(start, startMark, end, endMark, direction) = annotation {
                rampsByStart[start] = Ramp(direction: direction,
                                           end: end,
                                           endMark: endMark,
                                           startMark: startMark)
            }
        }

        var symbols: [GMNSymbol] = []
        var index = 0

        while index < chunks.count {
            let chunk = chunks[index]

            guard let ramp = rampsByStart[chunk.start]
            else {
                symbols += chunk.symbols
                index += 1
                continue
            }

            var body: [GMNSymbol] = []

            if let startMark = ramp.startMark.flatMap({ convertToGuidoIntensity($0) }) {
                body.append(.tag(.intensity(startMark)))
            }

            while index < chunks.count, chunks[index].start < ramp.end {
                body += chunks[index].symbols
                index += 1
            }

            if let endMark = ramp.endMark.flatMap({ convertToGuidoIntensity($0) }) {
                body.append(.tag(.intensity(endMark)))
            }

            let dynamicRamp = makeGuidoDynamicRamp(ramp.direction, body: body)

            symbols.append(.tag(.dynamicRamp(dynamicRamp)))
        }

        return symbols
    }
}

// MARK: - ExporterProtocol

extension Guido.Exporter: ExporterProtocol {

    // MARK: Internal Instance Properties

    internal var supportedOptions: Set<ExportOptions.Key> {
        []
    }

    internal var writableFileFormats: [FileFormat] {
        [.gmn]
    }

    // MARK: Internal Instance Methods

    internal func write(works: [Work],
                        as fileFormat: FileFormat,
                        options: ExportOptions = .default,
                        warnings: WarningCollector = WarningCollector()) throws(Guido.Error) -> FileWrapper {
        switch fileFormat {
        case .gmn:
            guard !works.isEmpty
            else { throw Guido.Error.noWorksToExport }

            guard let work = works.first,
                  works.count == 1
            else { throw Guido.Error.multipleWorksNotSupported }

            let score = try convert(work, workIndex: 0, warnings: warnings)
            let data = try Guido.Formatter().format(score)

            return FileWrapper(regularFileWithContents: data)

        default:
            throw Guido.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension Guido.Exporter: Sendable {
}
