// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorInstrument
internal import IvorModel

private import IvorMIDI
private import IvorSMF
private import IvorSMPTE
private import IvorTiming
private import IvorTuning
private import XestiNumbers
private import XestiTools

extension MIDI {

    // MARK: Internal Nested Types

    internal struct Importer {
    }
}

// MARK: -

extension MIDI.Importer {

    // MARK: Internal Instance Methods

    internal func convert(_ sequence: MIDI.Sequence,
                          options: ImportOptions = .default,
                          warnings: WarningCollector = WarningCollector()) throws(MIDI.Error) -> Work {
        do {
            return try Self._convert(sequence, options: options, warnings: warnings)
        } catch let error as any EnhancedError {
            throw MIDI.Error.convertFailure(error)
        } catch {
            throw MIDI.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Aliases

    // A voice, plus what it shares with every other voice split from the
    // same track: the track's Instrument Name events.
    private typealias TrackVoice = (voice: MIDI.Voice, instrumentNameEvents: [SMFEvent])

    // MARK: Private Type Properties

    // MIDI's defaults for the on-or-off import options: a channel is one
    // sound, so the tracks that play on it are one part.
    private static let optionDefaults: [ImportOptions.Key: Bool] = [.joinTracksSharingChannel: true]

    // MARK: Private Type Methods

    private static func _addSongInformation(name: String,
                                            value: String,
                                            to info: inout Work.Info) {
        let role: Credit.Role? = switch name.lowercased() {
        case "artist":
            .artist

        case "composer":
            .composer

        case "lyrics":
            .lyricist

        default:
            nil
        }

        if let role {
            if let credit = Credit(name: value, role: role) {
                info.credits.append(credit)
            }
        } else if name.lowercased() == "title" {
            if info.title == nil {
                info.title = value
            } else if info.title != value.normalizingWhitespace() {
                info.subtitles.append(value)
            }
        }
    }

    private static func _convert(_ sequence: MIDI.Sequence,
                                 options: ImportOptions,
                                 warnings: WarningCollector) throws -> Work {
        let (normalized, _) = MIDI.Normalizer().normalize(sequence)
        let (validated, issues) = try MIDI.Validator().validate(normalized)

        guard issues.isEmpty
        else { throw MIDI.Error.validationFailure(issues) }

        let timeline = _timeline(validated.tracks)
        let voices = try _makeVoices(validated.tracks)
        let instruments = InstrumentCollector(isChoral: InstrumentCatalog.looksChoral(voices.map(\.voice.name)),
                                              options: options,
                                              warnings: warnings)
        let (balances, volumeWarnings) = channelBalances(voices.map(\.voice))

        for (kind, count) in volumeWarnings {
            warnings.add(kind, count: count, workIndex: 0)
        }

        let content = try _convert(voices,
                                   balances,
                                   timeline,
                                   _keyEvents(validated.tracks),
                                   validated.division,
                                   options.isOn(.joinTracksSharingChannel, defaults: optionDefaults),
                                   instruments)

        return Work(name: determineWorkName(validated),
                    content: content,
                    smpteStartTime: _makeStartTime(timeline,
                                                   validated.division),
                    info: _makeInfo(validated),
                    extras: _makeExtras(validated.division),
                    instruments: instruments.instruments,
                    defaultInstrumentID: instruments.defaultInstrumentID)
    }

    private static func _convert(_ timeline: [MIDI.Event],
                                 _ scoreMap: MIDI.ScoreMap) -> TempoMap {
        var tempoMap = TempoMap()
        var prevTempo: Tempo = .default

        for event in timeline {
            guard case let .meta(eventTime, .tempo(tempo)) = event
            else { continue }

            let scoreTime = scoreMap[eventTime]
            let currTempo = convertToTempo(tempo)

            if scoreTime != .zero {
                tempoMap.insert(scoreTime: scoreTime,
                                tempo: prevTempo)
            }

            tempoMap.insert(scoreTime: scoreTime,
                            tempo: currTempo)

            prevTempo = currTempo
        }

        return tempoMap
    }

    private static func _convert<TimeMap: MIDI.ImportTimeMap>(_ voice: MIDI.Voice,
                                                              _ balance: Int,
                                                              _ instrumentNameEvents: [SMFEvent],
                                                              _ timeMap: TimeMap,
                                                              _ instruments: InstrumentCollector) -> Part<TimeMap.TimeType, NoteNumber> {
        var context = Self.Context(timeMap: timeMap)

        for note in voice.notes {
            context.handleNote(note)
        }

        var panLSB: UInt?

        for case let .midi(eventTime, message) in voice.panEvents.sorted(by: { $0.eventTime < $1.eventTime }) {
            switch message {
            case let .controlChange(_, .panLSB, value):
                panLSB = value.uintValue

            case let .controlChange(_, .panMSB, value):
                context.handlePan(eventTime, value, panLSB)

            default:
                continue
            }
        }

        for case let .midi(eventTime, .controlChange(_, controller, value)) in voice.pedalEvents {
            if let pedal = convertToPedal(controller) {
                context.handlePedal(eventTime, pedal, value)
            }
        }

        var exprMSB: UInt?
        var exprLSB: UInt?

        for case let .midi(eventTime, message) in voice.expressionEvents.sorted(by: { $0.eventTime < $1.eventTime }) {
            switch message {
            case let .controlChange(_, .expressionControllerLSB, value):
                exprLSB = value.uintValue

            case let .controlChange(_, .expressionControllerMSB, value):
                exprMSB = value.uintValue

            default:
                continue
            }

            if let exprMSB {
                context.handleExpression(eventTime, Int((exprMSB << 7) | (exprLSB ?? 0)))
            }
        }

        let instrumentTable = makeInstrumentTable(voice.programChangeEvents,
                                                  voice.bankSelectEvents,
                                                  instrumentNameEvents,
                                                  voice.name.nilIfEmpty,
                                                  timeMap,
                                                  instruments)
        let name = voice.name.nilIfEmpty ?? _makeUnnamedPartName(instrumentTable,
                                                                 instruments,
                                                                 hasInstrumentName: !instrumentNameEvents.isEmpty,
                                                                 channel: voice.channel)

        // A voice is split from its track by channel, so the channel
        // belongs to the part as a whole, where `MIDI.Exporter` finds it
        // whether or not the part has any instrument table entries.
        return Part(name: name,
                    strands: [Strand(noteTable: context.noteTable, balance: balance)],
                    dynamicMap: context.dynamicMap,
                    instrumentTable: instrumentTable,
                    panMap: context.panMap,
                    pedals: context.pedals,
                    extras: Extras(elements: [Extra(name: Extra.midiChannel.name,
                                                    values: [.int(Int(voice.channel.uintValue))])]))
    }

    // A file with a timecode division and no tempo events has no beats to
    // speak of — its ticks measure wall time alone — so it's imported as
    // wall time. Every other file is imported as score time. Either way, the
    // work's SMPTE start time comes from the file's SMPTE Offset (see
    // `_makeStartTime`), and its timecode division, if any, is recorded on
    // the work itself (see `_makeExtras`).
    private static func _convert(_ voices: [TrackVoice],
                                 _ balances: [MIDI.Channel: Int],
                                 _ timeline: [MIDI.Event],
                                 _ keyEvents: [MIDI.Event],
                                 _ division: MIDI.Division,
                                 _ joinsTracks: Bool,
                                 _ instruments: InstrumentCollector) throws(MIDI.Error) -> Work.Content {
        if case let .timeCode(timeCode) = division,
           !timeline.contains(where: { if case .meta(_, .tempo) = $0 { true } else { false } }) {
            let wallMap = MIDI.WallMap(timeCode: timeCode)

            return .keyboardWall(markingSections(_convert(voices,
                                                          balances,
                                                          wallMap,
                                                          joinsTracks: joinsTracks,
                                                          instruments: instruments),
                                                 instruments: instruments),
                                 _makeKeyTable(keyEvents,
                                               wallMap))
        }

        let scoreMap = try _makeScoreMap(division,
                                         timeline)

        return .keyboardScore(markingSections(_convert(voices,
                                                       balances,
                                                       scoreMap,
                                                       joinsTracks: joinsTracks,
                                                       instruments: instruments),
                                              instruments: instruments),
                              _convert(timeline,
                                       scoreMap),
                              _makeMeterTable(timeline,
                                              scoreMap),
                              _makeKeyTable(keyEvents,
                                            scoreMap))
    }

    // A part per channel, a strand per track that plays on it, in track order (with
    // `joinsTracks`; without, a part per track and channel). A channel is one sound, so its
    // controllers, from every track, go to the part: the part's tables are read from all of
    // them together, in time order, while each strand keeps its own notes, velocities and all,
    // at the channel's balance (see `channelBalances(_:)`). The part takes the words its
    // tracks' names start with, and each strand what follows them (see `_groupNames`).
    private static func _convert<TimeMap: MIDI.ImportTimeMap>(_ voices: [TrackVoice],
                                                              _ balances: [MIDI.Channel: Int],
                                                              _ timeMap: TimeMap,
                                                              joinsTracks: Bool,
                                                              instruments: InstrumentCollector) -> [Part<TimeMap.TimeType, NoteNumber>] {
        guard joinsTracks
        else { return voices.map { _convert($0.voice, balances[$0.voice.channel] ?? 0, $0.instrumentNameEvents, timeMap, instruments) } }

        var channels: [MIDI.Channel] = []
        var groups: [MIDI.Channel: [TrackVoice]] = [:]

        for voice in voices {
            if groups[voice.voice.channel] == nil {
                channels.append(voice.voice.channel)
            }

            groups[voice.voice.channel, default: []].append(voice)
        }

        return channels.compactMap { channel in
            guard let group = groups[channel]
            else { return nil }

            let balance = balances[channel] ?? 0

            guard group.count > 1
            else { return _convert(group[0].voice, balance, group[0].instrumentNameEvents, timeMap, instruments) }

            let (partName, strandNames) = groupNames(group.map(\.voice.name))

            func merged(_ events: KeyPath<MIDI.Voice, [SMFEvent]>) -> [SMFEvent] {
                group.flatMap { $0.voice[keyPath: events] }
                    .enumerated()
                    .sorted { ($0.element.eventTime, $0.offset) < ($1.element.eventTime, $1.offset) }
                    .map(\.element)
            }

            let channelVoice = MIDI.Voice(bankSelectEvents: merged(\.bankSelectEvents),
                                          channel: channel,
                                          expressionEvents: merged(\.expressionEvents),
                                          name: partName,
                                          notes: [],
                                          panEvents: merged(\.panEvents),
                                          pedalEvents: merged(\.pedalEvents),
                                          programChangeEvents: merged(\.programChangeEvents),
                                          volumeEvents: merged(\.volumeEvents))
            let tables = _convert(channelVoice, balance, group.flatMap(\.instrumentNameEvents), timeMap, instruments)
            //
            // Only each track's notes are kept, so its instruments, already read for the
            // channel as a whole, go to a collector of their own and are dropped.
            //
            let strands = zip(group, strandNames).map { trackVoice, name in
                Strand(name: name,
                       noteTable: _convert(trackVoice.voice, balance, [], timeMap, InstrumentCollector()).mergedNoteTable,
                       balance: balance)
            }

            return Part(name: tables.name,
                        strands: strands,
                        dynamicMap: tables.dynamicMap,
                        instrumentTable: tables.instrumentTable,
                        panMap: tables.panMap,
                        pedals: tables.pedals,
                        extras: tables.extras)
        }
    }

    // The key signature meta events of the conductor track — the first
    // track, in format 1 — or else of the first track that has any. Another
    // track's key signatures are dropped: the work has one key table, and
    // convention keeps them on the conductor track.
    private static func _keyEvents(_ tracks: [MIDI.Track]) -> [MIDI.Event] {
        for track in tracks {
            let events = track.events.filter {
                if case .meta(_, .keySignature) = $0 { true } else { false }
            }

            if !events.isEmpty {
                return events
            }
        }

        return []
    }

    // The file's timecode division, if any, describes the whole file, so
    // it's recorded in a `midiTimeCode` extra on the work itself, where
    // `MIDI.Exporter` finds it to write it back (see `determineTimeCode`).
    private static func _makeExtras(_ division: MIDI.Division) -> Extras? {
        guard case let .timeCode(timeCode) = division
        else { return nil }

        return Extras(elements: [Extra(name: Extra.midiTimeCode.name,
                                       values: [.string(timeCode.frameRate.description),
                                                .int(Int(timeCode.ticksPerFrame))])])
    }

    // An SMF has no meta event for most metadata, so this reads what the
    // conventions give it (RP-001): the first track's name is the title, as
    // `determineWorkName` already reads it; every Copyright event is a
    // rights notice, of no particular scope; and every Text event at tick
    // zero on the first track is a remark about the whole work, since its
    // text could be anything ("any amount of text describing anything") —
    // except one labeled as a dedication (see `parseDedicationText(_:)`),
    // which is the dedication.
    // Text later in the track, which is tied to a point in time, isn't read.
    // The RP-026 song information tags opening a track's lyrics are the
    // one place an SMF names a composer, lyricist, or artist, and can carry
    // a title too: one that differs from the first track's name is kept as
    // a subtitle (RP-026 has it hold "Song Title / Sub Title etc.").
    private static func _makeInfo(_ sequence: MIDI.Sequence) -> Work.Info {
        var info = Work.Info(title: determineWorkName(sequence))

        for event in sequence.tracks.flatMap(\.events) {
            switch event {
            case let .meta(_, .copyright(text)):
                if let notice = RightsNotice(text: text.stringValue) {
                    info.rights.append(notice)
                }

            case let .meta(_, .lyric(text)):
                for (name, value) in parseSongInformation(text.stringValue) {
                    _addSongInformation(name: name, value: value, to: &info)
                }

            default:
                break
            }
        }

        for text in sequence.tracks.first.map(_openingTexts) ?? [] {
            if info.dedication == nil,
               let dedication = parseDedicationText(text) {
                info.dedication = dedication
            } else if let remark = Remark(text: text) {
                info.remarks.append(remark)
            }
        }

        return info
    }

    // Every key signature event gives a diatonic key with a mode: minor when
    // `mi` is 1, otherwise major, taken at face value. Sequencers often leave
    // `mi` at major, so a minor key's name can be wrong, but the signature is
    // right. An event with `sf` outside −7…+7 is skipped.
    private static func _makeKeyTable<TimeMap: MIDI.ImportTimeMap>(_ events: [MIDI.Event],
                                                                   _ timeMap: TimeMap) -> KeyTable<TimeMap.TimeType> {
        makeKeyTable(events.compactMap { event in
            guard case let .meta(eventTime, .keySignature(smfKeySignature)) = event,
                  let bytes = smfKeySignature.bytesValue,
                  bytes.count == 2,
                  let key = Key.diatonic(fifths: Int(Int8(bitPattern: bytes[0])),
                                         mode: bytes[1] == 1 ? .minor : .major)
            else { return nil }

            return (timeMap.time(at: eventTime), key)
        })
    }

    // One barline per tick that has a time signature or an `Ivor meter`
    // marker (see `makeMeterMarker(_:)`), whose meter replaces the time
    // signature's there. A time signature's clocks per click and 32nds per
    // quarter are kept in a `midiTimeSignature` extra unless they're the
    // defaults. Time signatures never affect timing.
    private static func _makeMeterTable(_ timeline: [MIDI.Event],
                                        _ scoreMap: MIDI.ScoreMap) -> MeterTable {
        var ticks: [MIDI.EventTime] = []
        var timeSignatures: [MIDI.EventTime: MIDI.TimeSignature] = [:]
        var markers: [MIDI.EventTime: Meter] = [:]

        for event in timeline {
            switch event {
            case let .meta(eventTime, .marker(text)):
                guard let meter = parseMeterMarker(text.stringValue)
                else { continue }

                markers[eventTime] = meter

            case let .meta(eventTime, .timeSignature(timeSignature)):
                timeSignatures[eventTime] = timeSignature

            default:
                continue
            }

            if ticks.last != event.eventTime {
                ticks.append(event.eventTime)
            }
        }

        let barlines: [(scoreTime: ScoreTime, meter: Meter, extras: Extras?)] = ticks.compactMap { tick in
            let timeSignature = timeSignatures[tick]

            guard let meter = markers[tick] ?? timeSignature.flatMap(convertToMeter)
            else { return nil }

            return (scoreMap[tick], meter, timeSignature.flatMap(convertToMIDITimeSignatureExtras))
        }

        return makeMeterTable(barlines)
    }

    private static func _makeScoreMap(_ division: MIDI.Division,
                                      _ timeline: [MIDI.Event]) throws(MIDI.Error) -> MIDI.ScoreMap {
        var scoreMap = MIDI.ScoreMap(division: division)

        for event in timeline {
            switch event {
            case let .meta(eventTime, .tempo(tempo)):
                try scoreMap.append(eventTime: eventTime,
                                    tempo: tempo.uintValue)

            default:
                continue
            }
        }

        return scoreMap
    }

    // The work's SMPTE start time is the file's SMPTE Offset, if it has
    // one, or else the one its division implies.
    private static func _makeStartTime(_ timeline: [MIDI.Event],
                                       _ division: MIDI.Division) -> SMPTETime {
        _startOffset(timeline) ?? impliedSMPTEStartTime(division)
    }

    // A voice from an unnamed track is named after its first instrument —
    // an Instrument Name meta event's text, else the General MIDI program
    // name, or "Percussion" on channel 10, where the program number doesn't
    // pick a melodic instrument — but only when it has one. With no
    // Program Change, the voice falls back to "Channel N" alone. Either way
    // the channel itself is kept in the part's `midiChannel` extra (see
    // `_convert(_:_:_:)`), so the name is for display only.
    private static func _makeUnnamedPartName(_ instrumentTable: InstrumentTable<some TimeProtocol>,
                                             _ instruments: InstrumentCollector,
                                             hasInstrumentName: Bool,
                                             channel: MIDI.Channel) -> String {
        guard let firstEntry = instrumentTable.first
        else { return "Channel \(channel.uintValue)" }

        guard hasInstrumentName || channel.uintValue != 10
        else { return "Percussion" }

        let instrumentID = firstEntry.instrumentID ?? instruments.defaultInstrumentID

        return instruments.instruments[instrumentID]?.name ?? ""
    }

    private static func _makeVoice(channel: MIDI.Channel,
                                   name: String,
                                   events: [SMFEvent]) throws(MIDI.Error) -> MIDI.Voice {
        var pairer = NotePairer(channel: channel)

        for event in events.sorted(by: { $0.eventTime < $1.eventTime }) {
            try pairer.ingest(event)
        }

        return try pairer.makeVoice(name: name)
    }

    // One `MIDI.Voice` per (track, channel) pair actually used — not just
    // per channel — so that each track on a channel can become a strand of
    // that channel's part (see `_convert(_:_:joinsTracks:)`), or, without
    // Join Tracks Sharing a Channel, a part of its own. A track using more
    // than one channel splits per channel within itself; a track with no channel
    // events at all (a tempo/name-only track) contributes no voice.
    // Instrument Name meta events aren't channel-scoped — unlike Program
    // Change, MIDI has nowhere to attach one to a single channel within a
    // multi-channel track — so every voice split from a track shares that
    // track's own set of them, the same way a multi-channel track's voices
    // already share its one track name. A lone track's name isn't used for
    // its voices at all: `determineWorkName` has already taken it as the
    // work's title — the Format 0 convention — and repeating it on every
    // part ("My Song, Channel 1") would only mislabel them.
    private static func _makeVoices(_ tracks: [MIDI.Track]) throws(MIDI.Error) -> [TrackVoice] {
        var voices: [TrackVoice] = []

        for track in tracks {
            var channelEvents: [MIDI.Channel: [SMFEvent]] = [:]

            for event in track.events {
                guard case let .midi(_, message) = event
                else { continue }

                channelEvents[message.channel, default: []].append(event)
            }

            guard !channelEvents.isEmpty
            else { continue }

            let trackName = tracks.count > 1 ? determineTrackName(track) : nil
            let isMultiChannel = channelEvents.count > 1
            let instrumentNameEvents = track.events.filter {
                if case .meta(_, .instrumentName) = $0 { true } else { false }
            }

            for channel in channelEvents.keys.sorted() {
                let voice = try _makeVoice(channel: channel,
                                           name: makeVoiceName(trackName: trackName,
                                                               channel: channel,
                                                               isMultiChannel: isMultiChannel),
                                           events: channelEvents[channel] ?? [])

                voices.append((voice, instrumentNameEvents))
            }
        }

        return voices
    }

    // The text of a track's Text events at tick zero.
    private static func _openingTexts(_ track: MIDI.Track) -> [String] {
        track.events.compactMap {
            guard case let .meta(eventTime, .text(text)) = $0,
                  eventTime == .zero
            else { return nil }

            return text.stringValue
        }
    }

    // Only the first SMPTE Offset at tick zero counts: the SMF specification
    // requires the event to precede any nonzero delta time, and in a
    // format 1 file the one on the first track (the tempo map) applies to
    // them all.
    private static func _startOffset(_ timeline: [MIDI.Event]) -> SMPTETime? {
        for event in timeline {
            if case let .meta(eventTime, .smpteOffset(offset)) = event,
               eventTime == .zero {
                return offset
            }
        }

        return nil
    }

    // The tick-ordered timeline of every track's meta events (tempo, time
    // signature, and so on), gathered across all tracks since a Standard
    // MIDI File is free to carry one anywhere, though convention puts them
    // on track 0. End-of-track meta events and system exclusive events are
    // both dropped — the former is a track-boundary wire artifact, the
    // latter is never read.
    private static func _timeline(_ tracks: [MIDI.Track]) -> [MIDI.Event] {
        var timeline: [MIDI.Event] = []

        for track in tracks {
            for event in track.events {
                switch event {
                case .meta(_, .endOfTrack),
                     .midi,
                     .sysEx:
                    continue

                case .meta:
                    timeline.append(event)
                }
            }
        }

        timeline.sort { $0.eventTime < $1.eventTime }

        return timeline
    }
}

// MARK: - ImporterProtocol

extension MIDI.Importer: ImporterProtocol {

    // MARK: Internal Instance Properties

    internal var optionDefaults: [ImportOptions.Key: Bool] {
        Self.optionDefaults
    }

    internal var readableFileFormats: [FileFormat] {
        [.midi]
    }

    internal var supportedOptions: Set<ImportOptions.Key> {
        [.dropEmptyStavesAndVoices,
         .joinTracksSharingChannel,
         .pedalSimplification]
    }

    // MARK: Internal Instance Methods

    internal func read(from file: FileWrapper,
                       as fileFormat: FileFormat,
                       options: ImportOptions = .default,
                       warnings: WarningCollector = WarningCollector()) throws(MIDI.Error) -> [Work] {
        switch fileFormat {
        case .midi:
            guard let data = file.regularFileContents
            else { throw MIDI.Error.parseFailure(nil) }

            let sequence = try MIDI.Parser().parse(data, warnings: warnings)
            let work = try convert(sequence, options: options, warnings: warnings)

            return [work]

        default:
            throw MIDI.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension MIDI.Importer: Sendable {
}
