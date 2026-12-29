// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorModel

private import IvorDKM
private import IvorTiming
private import IvorTuning
private import XestiTools

extension JohnnySonic {

    // MARK: Internal Nested Types

    internal struct Importer {
    }
}

// MARK: -

extension JohnnySonic.Importer {

    // MARK: Internal Instance Methods

    internal func convert(_ score: JohnnySonic.Score,
                          options: ImportOptions = .default,
                          warnings: WarningCollector = WarningCollector()) throws(JohnnySonic.Error) -> Work {
        do {
            return try Self._convert(score: score, options: options, warnings: warnings)
        } catch let error as any EnhancedError {
            throw JohnnySonic.Error.convertFailure(error)
        } catch {
            throw JohnnySonic.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Methods

    private static func _beatTempos(_ commands: [JohnnySonic.Command]) -> [Int: Double] {
        var beatTempos: [Int: Double] = [:]

        for command in commands {
            guard case let .tempoLine(line) = command
            else { continue }

            let startBeat = Int(line.startBeat.rounded())
            let duration = Int(line.duration.rounded())

            guard duration > 0
            else { continue }

            for i in 0...duration {
                let fraction = (Double(i) + 0.5) / Double(duration)

                beatTempos[startBeat + i] = line.startTempo + (line.endTempo - line.startTempo) * fraction
            }
        }

        return beatTempos
    }

    // An `/End` command terminates the score even if more commands follow —
    // parking material after it is a common DKM convention.
    private static func _commands(precedingEndIn commands: [JohnnySonic.Command]) -> [JohnnySonic.Command] {
        guard let endIndex = commands.firstIndex(where: { if case .end = $0 { true } else { false } })
        else { return commands }

        return Array(commands[..<endIndex])
    }

    // Whether a note was written as a keyboard pitch number, or a raw
    // frequency (negative pitch), and what that number was, is read
    // straight from the validated score — both branches walk
    // `activeCommands` directly, and neither goes through a resolver.
    private static func _convert(score: JohnnySonic.Score,
                                 options: ImportOptions,
                                 warnings: WarningCollector) throws -> Work {
        let (normalized, _) = JohnnySonic.Normalizer().normalize(score)
        let (validated, issues) = try JohnnySonic.Validator().validate(normalized)

        guard issues.isEmpty
        else { throw JohnnySonic.Error.validationFailure(issues) }

        let workName = determineWorkName(validated)
        let info = determineWorkInfo(validated)

        // An `/End` command terminates the score even if more commands
        // follow — parking material after it is a common DKM convention.
        let activeCommands = _commands(precedingEndIn: validated.commands)
        let tempoMap = _makeTempoMap(activeCommands)
        let instruments = InstrumentCollector(options: options,
                                              warnings: warnings)

        var hasPitchesNotes = false
        var hasAbsolutePitch = false

        for command in activeCommands {
            if case let .pitchesNote(note) = command {
                hasPitchesNotes = true

                if note.startPitch < 0 || note.endPitch < 0 {
                    hasAbsolutePitch = true
                    break
                }
            }
        }

        guard hasPitchesNotes
        else { return Work(name: workName,
                           content: .keyboardScore([],
                                                   tempoMap,
                                                   MeterTable(),
                                                   KeyTable()),
                           info: info,
                           instruments: instruments.instruments,
                           defaultInstrumentID: instruments.defaultInstrumentID) }

        if hasAbsolutePitch {
            let tuning = Tuning(activeCommands)
            let parts = markingSections(_convertAbsolute(activeCommands, tuning: tuning, instruments: instruments),
                                        instruments: instruments)

            return Work(name: workName,
                        content: .absoluteScore(parts,
                                                tempoMap,
                                                MeterTable(),
                                                KeyTable()),
                        info: info,
                        instruments: instruments.instruments,
                        defaultInstrumentID: instruments.defaultInstrumentID)
        } else {
            let parts = try markingSections(_convertKeyboard(activeCommands, instruments: instruments),
                                            instruments: instruments)

            return Work(name: workName,
                        content: .keyboardScore(parts,
                                                tempoMap,
                                                MeterTable(),
                                                KeyTable()),
                        info: info,
                        instruments: instruments.instruments,
                        defaultInstrumentID: instruments.defaultInstrumentID)
        }
    }

    private static func _convertAbsolute(_ commands: [JohnnySonic.Command],
                                         tuning: Tuning,
                                         instruments: InstrumentCollector) -> [Part<ScoreTime, Frequency>] {
        let (instrumentOrder, notesByInstrument) = _pitchesNotes(byInstrumentIn: commands)

        return instrumentOrder.map { _convertAbsolute(notesByInstrument[$0] ?? [], tuning: tuning, instruments: instruments) }
    }

    private static func _convertAbsolute(_ notes: [DKMPitchesNote],
                                         tuning: Tuning,
                                         instruments: InstrumentCollector) -> Part<ScoreTime, Frequency> {
        var noteTable = NoteTable<ScoreTime, Frequency>()
        var dynamicMap = DynamicMap<ScoreTime>()
        var panMap = PanMap<ScoreTime>()

        for note in notes.sorted(by: { $0.startBeat < $1.startBeat }) {
            guard let sfreq = convertToFrequency(tuning.frequency(forPitch: note.startPitch)),
                  let efreq = convertToFrequency(tuning.frequency(forPitch: note.endPitch))
            else { continue }

            let attack = convertToScoreTime(note.startBeat)
            let duration = convertToScoreDuration(note.duration)

            noteTable.insert(attack: attack,
                             duration: duration,
                             startPitch: sfreq,
                             endPitch: efreq,
                             extras: Extras(elements: [Extra(name: Extra.attackVelocity.name,
                                                             values: [.int(convertToVelocity(note.volume))])]))

            // A note's volume and location are steps, not the ends of ramps
            // from the note before, so the values in effect are reasserted
            // first; an unchanged value collapses into one entry.
            if let dynamic = convertToDynamic(note.volume) {
                if !dynamicMap.isEmpty {
                    dynamicMap.insert(time: attack,
                                      dynamic: dynamicMap[attack])
                }

                dynamicMap.insert(time: attack,
                                  dynamic: dynamic)
            }

            if let pan = convertToPan(note.location) {
                if !panMap.isEmpty {
                    panMap.insert(time: attack,
                                  pan: panMap[attack])
                }

                panMap.insert(time: attack,
                              pan: pan)
            }
        }

        return Part(name: normalizeName(notes.first?.instrument ?? ""),
                    noteTable: noteTable,
                    dynamicMap: dynamicMap,
                    instrumentTable: _makeInstrumentTable(notes,
                                                          instruments: instruments),
                    panMap: panMap)
    }

    private static func _convertKeyboard(_ commands: [JohnnySonic.Command],
                                         instruments: InstrumentCollector) throws(JohnnySonic.Error) -> [Part<ScoreTime, NoteNumber>] {
        let (instrumentOrder, notesByInstrument) = _pitchesNotes(byInstrumentIn: commands)
        var parts: [Part<ScoreTime, NoteNumber>] = []

        for instrument in instrumentOrder {
            try parts.append(_convertKeyboard(notesByInstrument[instrument] ?? [],
                                              instruments: instruments))
        }

        return parts
    }

    private static func _convertKeyboard(_ notes: [DKMPitchesNote],
                                         instruments: InstrumentCollector) throws(JohnnySonic.Error) -> Part<ScoreTime, NoteNumber> {
        var noteTable = NoteTable<ScoreTime, NoteNumber>()
        var dynamicMap = DynamicMap<ScoreTime>()
        var panMap = PanMap<ScoreTime>()

        for note in notes.sorted(by: { $0.startBeat < $1.startBeat }) {
            guard let snnum = convertToNoteNumber(note.startPitch),
                  let ennum = convertToNoteNumber(note.endPitch)
            else { throw JohnnySonic.Error.inconsistentPitchNotation }

            let attack = convertToScoreTime(note.startBeat)
            let duration = convertToScoreDuration(note.duration)

            noteTable.insert(attack: attack,
                             duration: duration,
                             startPitch: snnum,
                             endPitch: ennum,
                             extras: Extras(elements: [Extra(name: Extra.attackVelocity.name,
                                                             values: [.int(convertToVelocity(note.volume))])]))

            // A note's volume and location are steps, not the ends of ramps
            // from the note before, so the values in effect are reasserted
            // first; an unchanged value collapses into one entry.
            if let dynamic = convertToDynamic(note.volume) {
                if !dynamicMap.isEmpty {
                    dynamicMap.insert(time: attack,
                                      dynamic: dynamicMap[attack])
                }

                dynamicMap.insert(time: attack,
                                  dynamic: dynamic)
            }

            if let pan = convertToPan(note.location) {
                if !panMap.isEmpty {
                    panMap.insert(time: attack,
                                  pan: panMap[attack])
                }

                panMap.insert(time: attack,
                              pan: pan)
            }
        }

        return Part(name: normalizeName(notes.first?.instrument ?? ""),
                    noteTable: noteTable,
                    dynamicMap: dynamicMap,
                    instrumentTable: _makeInstrumentTable(notes,
                                                          instruments: instruments),
                    panMap: panMap)
    }

    // Every `/Pitches` line carries its own instrument name — instrument can
    // genuinely change from note to note — so this reads it off each note
    // individually rather than assuming one value for the whole part.
    // `_pitchesNotes(byInstrumentIn:)` happens to group notes so every note
    // reaching a given `Part` already shares one instrument, but that's a
    // property of the grouping, not of the format, and this stays correct
    // independent of it.
    //
    // Each name becomes a definition with no program, collected in
    // `instruments`; an empty one names none, and is skipped.
    //
    // Before its first entry, an `InstrumentTable` gives the work's default
    // instrument. Nothing sounds before the first note, so its instrument
    // starts at zero instead, and the default doesn't sound, or show up
    // among the part's instruments, for a leading rest.
    private static func _makeInstrumentTable(_ notes: [DKMPitchesNote],
                                             instruments: InstrumentCollector) -> InstrumentTable<ScoreTime> {
        var instrumentTable = InstrumentTable<ScoreTime>()

        for note in notes {
            guard let instrumentID = instruments.instrumentID(name: note.instrument)
            else { continue }

            instrumentTable.insert(time: instrumentTable.isEmpty ? .zero : convertToScoreTime(note.startBeat),
                                   instrumentID: instrumentID)
        }

        return instrumentTable
    }

    // The reference JohnnySonic player (`ProcessTempo` / `ConvertTempoToTime`
    // in the original C source) does *not* vary tempo continuously across a
    // `/Tempo` line: it holds a constant BPM for each whole beat, computed as
    // the ramp's midpoint-sampled average over that beat —
    // `startTempo + (endTempo - startTempo) * (i - startBeat + 0.5) /
    // duration` — then jumps instantly at the next beat boundary. Its loop
    // runs one beat past the line's declared range (`i <= startBeat +
    // duration`), so a contiguous next line's own first beat naturally
    // overwrites that trailing sample; an isolated line leaves it in effect
    // until whatever comes next. `_beatTempos` reproduces that table exactly
    // (last write wins for overlapping lines, matching the C array's
    // sequential overwrite), and `_makeTempoMap` renders it into `TempoMap`
    // as a true step function — reasserting the previously held tempo at
    // each beat where the value changes so `TempoMap` reads it as an instant
    // jump rather than interpolating across the boundary — with beats before
    // the first tempo line and gaps between non-contiguous lines holding the
    // reference's own default/previous tempo.
    private static func _makeTempoMap(_ commands: [JohnnySonic.Command]) -> TempoMap {
        let beatTempos = _beatTempos(commands)

        guard let lastBeat = beatTempos.keys.max()
        else { return TempoMap() }

        var rampsByStartBeat: [Int: (start: Double, end: Double, duration: Double)] = [:]

        for command in commands {
            guard case let .tempoLine(line) = command
            else { continue }

            rampsByStartBeat[Int(line.startBeat.rounded())] = (line.startTempo, line.endTempo, line.duration)
        }

        var tempoMap = TempoMap()
        var heldTempo = Tempo.default

        for beat in 0...lastBeat {
            guard let bpm = beatTempos[beat]
            else { continue }

            let tempo = convertToTempo(bpm)

            guard tempo != heldTempo
            else { continue }

            tempoMap.insert(scoreTime: convertToScoreTime(Double(beat)),
                            tempo: heldTempo)

            var extras: Extras?

            if let ramp = rampsByStartBeat[beat] {
                extras = Extras(elements: [Extra(name: Extra.rampStartTempo.name, values: [.double(ramp.start)]),
                                           Extra(name: Extra.rampEndTempo.name, values: [.double(ramp.end)]),
                                           Extra(name: Extra.rampDuration.name, values: [.double(ramp.duration / 4)])])
            }

            tempoMap.insert(scoreTime: convertToScoreTime(Double(beat)),
                            tempo: tempo,
                            extras: extras)

            heldTempo = tempo
        }

        return tempoMap
    }

    // Groups `.pitchesNote` commands by instrument, preserving each
    // instrument's first-appearance order — both note-table walks below
    // share this shape.
    private static func _pitchesNotes(byInstrumentIn commands: [JohnnySonic.Command]) -> (order: [String], byInstrument: [String: [DKMPitchesNote]]) {
        var notesByInstrument: [String: [DKMPitchesNote]] = [:]
        var instrumentOrder: [String] = []

        for command in commands {
            guard case let .pitchesNote(note) = command
            else { continue }

            if notesByInstrument[note.instrument] == nil {
                instrumentOrder.append(note.instrument)
            }

            notesByInstrument[note.instrument, default: []].append(note)
        }

        return (instrumentOrder, notesByInstrument)
    }
}

// MARK: - ImporterProtocol

extension JohnnySonic.Importer: ImporterProtocol {

    // MARK: Internal Instance Properties

    internal var readableFileFormats: [FileFormat] {
        [.dkm]
    }

    internal var supportedOptions: Set<ImportOptions.Key> {
        []
    }

    // MARK: Internal Instance Methods

    internal func read(from file: FileWrapper,
                       as fileFormat: FileFormat,
                       options: ImportOptions = .default,
                       warnings: WarningCollector = WarningCollector()) throws(JohnnySonic.Error) -> [Work] {
        switch fileFormat {
        case .dkm:
            guard let data = file.regularFileContents
            else { throw JohnnySonic.Error.parseFailure(nil) }

            let score = try JohnnySonic.Parser().parse(data, warnings: warnings)
            let work = try convert(score, options: options, warnings: warnings)

            return [work]

        default:
            throw JohnnySonic.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension JohnnySonic.Importer: Sendable {
}
