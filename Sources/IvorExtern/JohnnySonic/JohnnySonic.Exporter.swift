// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorInstrument
internal import IvorModel

private import IvorDKM
private import IvorTiming
private import IvorTuning
private import XestiNumbers
private import XestiText
private import XestiTools

extension JohnnySonic {

    // MARK: Internal Nested Types

    internal struct Exporter {
    }
}

// MARK: -

extension JohnnySonic.Exporter {

    // MARK: Internal Instance Methods

    // Pitches are always written as literal Hz. `JohnnySonic.Importer`
    // parses a `/Tuning` directive to convert scale-degree pitches into
    // absolute Hz; this exporter never emits `/Tuning`, so the
    // frequencies round-trip numerically but the declarative tuning-scale
    // context that produced them is permanently lost. Reconstructing it
    // would require the model to retain the originating scale, which is
    // out of scope — documented, not fixed.
    //
    // The work is rendered first (see `Work.rendered(options:)`): its
    // ornaments become the notes that sound, and its fermata holds and
    // caesura pauses become time as `fermataMode` says. In the default
    // tempo-changes mode, a hold is a step down in the tempo map and back,
    // which the tempo lines follow. A harp's harmonics are written an octave
    // up, where they sound, since a frequency can't say it's a harmonic.
    internal func convert(_ work: Work,
                          fermataMode: RenderingOptions.FermataMode = .tempoChanges) throws(JohnnySonic.Error) -> JohnnySonic.Score {
        do {
            let options = RenderingOptions(fermataMode: fermataMode,
                                           soundsHarpHarmonics: true)

            return try Self._convert(work: work.rendered(options: options).work)
        } catch let error as any EnhancedError {
            throw JohnnySonic.Error.convertFailure(error)
        } catch {
            throw JohnnySonic.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Methods

    private static func _convert(part: Part<ScoreTime, Frequency>,
                                 index: Int,
                                 work: Work) throws(JohnnySonic.Error) -> [DKMCommand] {
        var comment = "Part #\(index)"

        if !part.name.isEmpty {
            comment += ": " + part.name
        }

        var commands: [DKMCommand] = try _makeBoxed(comment: comment)

        // Each note's dynamic and instrument are its strand's,
        // and its volume carries the strand's balance.
        for (note, strand) in strandedNotes(of: part) {
            let startBeat  = convertToJohnnySonicBeat(note.attack)
            let duration   = convertToJohnnySonicDuration(note.duration)
            let volume     = min((intValue(note.extras, .attackVelocity).map { Double($0) / 12.7 }
                    ?? convertToJohnnySonicVolume(part.dynamicMap(for: strand)[note.attack])) * balanceFactor(strand.balance),
                                 10)
            let location   = convertToJohnnySonicLocation(part.panMap[note.attack])
            let startPitch = convertToJohnnySonicPitch(note.startPitch)
            let endPitch   = convertToJohnnySonicPitch(note.endPitch)
            let instrument = work.instrument(in: part, strand: strand, at: note.attack).name

            if duration > 0 {
                commands.append(.pitchesNote(DKMPitchesNote(startBeat: startBeat,
                                                            duration: duration,
                                                            volume: volume,
                                                            location: location,
                                                            startPitch: startPitch,
                                                            endPitch: endPitch,
                                                            instrument: instrument)))
            }
        }

        return commands
    }

    private static func _convert(part: Part<ScoreTime, NoteNumber>,
                                 index: Int,
                                 work: Work) throws(JohnnySonic.Error) -> [DKMCommand] {
        var comment = "Part #\(index)"

        if !part.name.isEmpty {
            comment += ": " + part.name
        }

        var commands: [DKMCommand] = try _makeBoxed(comment: comment)

        // Each note's dynamic and instrument are its strand's,
        // and its volume carries the strand's balance.
        for (note, strand) in strandedNotes(of: part) {
            let startBeat  = convertToJohnnySonicBeat(note.attack)
            let duration   = convertToJohnnySonicDuration(note.duration)
            let volume     = min((intValue(note.extras, .attackVelocity).map { Double($0) / 12.7 }
                    ?? convertToJohnnySonicVolume(part.dynamicMap(for: strand)[note.attack])) * balanceFactor(strand.balance),
                                 10)
            let location   = convertToJohnnySonicLocation(part.panMap[note.attack])
            let startPitch = convertToJohnnySonicPitch(note.startPitch)
            let endPitch   = convertToJohnnySonicPitch(note.endPitch)
            let instrument = work.instrument(in: part, strand: strand, at: note.attack).name

            if duration > 0 {
                commands.append(.pitchesNote(DKMPitchesNote(startBeat: startBeat,
                                                            duration: duration,
                                                            volume: volume,
                                                            location: location,
                                                            startPitch: startPitch,
                                                            endPitch: endPitch,
                                                            instrument: instrument)))
            }
        }

        return commands
    }

    private static func _convert(parts: [Part<ScoreTime, Frequency>],
                                 work: Work) throws(JohnnySonic.Error) -> [DKMCommand] {
        var commands: [DKMCommand] = []

        for (idx, part) in parts.enumerated() {
            commands += try _convert(part: part,
                                     index: idx + 1,
                                     work: work)
        }

        return commands
    }

    private static func _convert(parts: [Part<ScoreTime, NoteNumber>],
                                 work: Work) throws(JohnnySonic.Error) -> [DKMCommand] {
        var commands: [DKMCommand] = []

        for (idx, part) in parts.enumerated() {
            commands += try _convert(part: part,
                                     index: idx + 1,
                                     work: work)
        }

        return commands
    }

    private static func _convert(tempoMap: TempoMap,
                                 work: Work) throws(JohnnySonic.Error) -> [DKMCommand] {
        if tempoMap.isEmpty {
            let tempo = convertToJohnnySonicTempo(tempoMap.defaultTempo)

            return [.tempoLine(DKMTempoLine(startBeat: 0,
                                            duration: 1,
                                            startTempo: tempo,
                                            endTempo: tempo))]
        }

        var tmpSeq: [(ScoreTime, Tempo, Extras?)] = []

        for entry in tempoMap {
            tmpSeq.append((entry.scoreTime, entry.tempo, entry.extras))
        }

        var commands: [DKMCommand] = zip(tmpSeq.dropLast(),
                                         tmpSeq.dropFirst()).compactMap { elt in
            if let initial = doubleValue(elt.0.2, .rampStartTempo),
               let final = doubleValue(elt.0.2, .rampEndTempo),
               let duration = doubleValue(elt.0.2, .rampDuration).map({ $0 * 4 }) {
                return .tempoLine(DKMTempoLine(startBeat: convertToJohnnySonicBeat(elt.0.0),
                                               duration: duration,
                                               startTempo: initial,
                                               endTempo: final))
            }

            let startBeat  = convertToJohnnySonicBeat(elt.0.0)
            let endBeat    = convertToJohnnySonicBeat(elt.1.0)
            let duration   = endBeat - startBeat
            let startTempo = convertToJohnnySonicTempo(elt.0.1)
            let endTempo   = convertToJohnnySonicTempo(elt.1.1)

            if duration > 0 {
                return .tempoLine(DKMTempoLine(startBeat: startBeat,
                                               duration: duration,
                                               startTempo: startTempo,
                                               endTempo: endTempo))
            } else {
                return nil
            }
        }

        // The loop above only covers the intervals *between* consecutive
        // entries, dropping the segment from the last entry through the
        // end of the piece. Emit a trailing flat segment covering it,
        // reusing the same `work.scoreTimeRange` upper bound as
        // `_makeTrailer(work:)`.
        if let lastEntry = tmpSeq.last,
           let timeRange = work.scoreTimeRange {
            let startBeat = convertToJohnnySonicBeat(lastEntry.0)
            let endBeat   = convertToJohnnySonicBeat(timeRange.upperBound)
            let duration  = endBeat - startBeat
            let tempo     = convertToJohnnySonicTempo(lastEntry.1)

            if duration > 0 {
                commands.append(.tempoLine(DKMTempoLine(startBeat: startBeat,
                                                        duration: duration,
                                                        startTempo: tempo,
                                                        endTempo: tempo)))
            }
        }

        return commands
    }

    private static func _convert(work: Work) throws(JohnnySonic.Error) -> JohnnySonic.Score {
        var commands: [DKMCommand] = try _makeHeader(work: work)

        if let tempoMap = work.tempoMap {
            commands += try _convert(tempoMap: tempoMap,
                                     work: work)
        }

        switch work.content.cases {
        case let .absoluteScore(parts, _, _, _):
            commands += try _convert(parts: parts,
                                     work: work)

        case let .keyboardScore(parts, _, _, _):
            commands += try _convert(parts: parts,
                                     work: work)

        case .standardScore:
            throw JohnnySonic.Error.unsupportedPitchNotation(work.pitchNotation)

        default:
            throw JohnnySonic.Error.unsupportedTimeBasis(work.timeBasis)
        }

        commands += try _makeTrailer(work: work)

        return JohnnySonic.Score(commands: commands)
    }

    private static func _makeBoxed(comment: String) throws(JohnnySonic.Error) -> [DKMCommand] {
        var commands: [DKMCommand] = []

        let line = "+-" + "-".repeating(to: comment.count) + "-+"

        commands.append(.comment(line))
        commands.append(.comment("| " + comment + " |"))
        commands.append(.comment(line))

        return commands
    }

    private static func _makeHeader(work: Work) throws(JohnnySonic.Error) -> [DKMCommand] {
        var comment = "Work"

        if !work.name.isEmpty {
            comment += ": " + work.name
        }

        return try _makeBoxed(comment: comment) + convertToJohnnySonicComments(work.info).map { .comment($0) }
    }

    private static func _makeTrailer(work: Work) throws(JohnnySonic.Error) -> [DKMCommand] {
        var commands: [DKMCommand] = [.comment("")]

        let startBeat: JohnnySonic.Beat
        let endBeat: JohnnySonic.Beat

        if let timeRange = work.scoreTimeRange {
            startBeat = convertToJohnnySonicBeat(timeRange.lowerBound)
            endBeat   = convertToJohnnySonicBeat(timeRange.upperBound)
        } else {
            startBeat = 0
            endBeat   = 0
        }

        let duration = endBeat - startBeat

        if duration > 0 {
            commands.append(.mixLine(DKMMixLine(startBeat: startBeat,
                                                duration: duration,
                                                gainLossdB: 0,
                                                keepSoundBuffer: false,
                                                sign: 1,
                                                timeOffset: 0)))
        }

        commands.append(.end)

        return commands
    }
}

// MARK: - ExporterProtocol

extension JohnnySonic.Exporter: ExporterProtocol {

    // MARK: Internal Instance Properties

    internal var supportedOptions: Set<ExportOptions.Key> {
        [.fermataMode]
    }

    internal var writableFileFormats: [FileFormat] {
        [.dkm]
    }

    // MARK: Internal Instance Methods

    internal func write(works: [Work],
                        as fileFormat: FileFormat,
                        options: ExportOptions = .default,
                        warnings: WarningCollector = WarningCollector()) throws(JohnnySonic.Error) -> FileWrapper {
        switch fileFormat {
        case .dkm:
            guard !works.isEmpty
            else { throw JohnnySonic.Error.noWorksToExport }

            guard let work = works.first,
                  works.count == 1
            else { throw JohnnySonic.Error.multipleWorksNotSupported }

            let score = try convert(work, fermataMode: options.fermataMode)
            let data = try JohnnySonic.Formatter().format(score)

            return FileWrapper(regularFileWithContents: data)

        default:
            throw JohnnySonic.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension JohnnySonic.Exporter: Sendable {
}
