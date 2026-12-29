// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorInstrument
internal import IvorModel

private import IvorABC
private import IvorTiming
private import IvorTuning
private import XestiTools

extension ABC {

    // MARK: Internal Nested Types

    internal struct Importer {
    }
}

// MARK: -

extension ABC.Importer {

    // MARK: Internal Instance Methods

    internal func convert(_ tunebook: ABC.Tunebook,
                          options: ImportOptions = .default,
                          warnings: WarningCollector = WarningCollector()) throws(ABC.Error) -> [Work] {
        do {
            return try Self._convert(tunebook, options: options, warnings: warnings)
        } catch let error as any EnhancedError {
            throw ABC.Error.convertFailure(error)
        } catch {
            throw ABC.Error.convertFailure(nil)
        }
    }

    // MARK: Private Type Aliases

    private typealias MIDIDirectives = (all: [ABCDirective],
                                        byVoice: [ABC.Voice.ID?: [ABCDirective]],
                                        header: [ABCDirective])

    // MARK: Private Type Properties

    // ABC's defaults for the on-or-off import options: a brace is the only
    // sign of a keyboard, so braced voices join, and repeats are played.
    private static let optionDefaults: [ImportOptions.Key: Bool] = [.joinBracedParts: true,
                                                                    .playsRepeats: true]

    // MARK: Private Type Methods

    // Each voice is read on its own, its `&` overlays as further voices on
    // its staff, and the voices are then made into parts by the tune's first
    // `%%score` (see `ABC.ScoreLayout` and `_groups`), each laid out by
    // `joinedVoiceParts`. A voice alone on its staff, in a part of its own,
    // is a part of one strand, as before.
    private static func _convert(_ tune: ABCTune,
                                 fileHeader: [ABCHeaderEntry],
                                 version: ABCVersion?,
                                 options: ImportOptions,
                                 warnings: WarningCollector,
                                 workIndex: Int) throws(ABC.Error) -> Work {
        let results = try Walker().walk(tune,
                                        fileHeader: fileHeader,
                                        playsRepeats: options.isOn(.playsRepeats, defaults: optionDefaults))
        let directives = _findMIDIDirectives(tune, fileHeader: fileHeader)
        let instruments = InstrumentCollector(isChoral: InstrumentCatalog.looksChoral(results.map { determinePartName($0.identity) }),
                                              options: options,
                                              warnings: warnings)
        var voices: [Part<ScoreTime, Pitch>] = []
        var clefs: [String?] = []
        var identities: [ABC.Voice?] = []
        var voiceIndices: [[Int]] = []
        var voiceIDs: [String: Int] = [:]

        for result in results {
            guard result.identity != nil || !_isEmptyImplicitVoice(result.context)
            else { continue }

            let balance = _makeBalance(voiceID: result.identity?.id,
                                       directives: directives,
                                       warnings: warnings,
                                       workIndex: workIndex)
            let (instrumentTable, extras) = _makeInstrumentTableAndExtras(voiceID: result.identity?.id,
                                                                          voiceName: determinePartName(result.identity),
                                                                          transpositionEvents: result.context.transpositionEvents,
                                                                          instrumentDirectives: result.context.instrumentDirectives,
                                                                          directives: directives,
                                                                          instruments: instruments)
            var indices = [voices.count]

            voices.append(Part(name: determinePartName(result.identity),
                               strands: [Strand(noteTable: result.context.noteTable, balance: balance)],
                               dynamicMap: DynamicMapBuilder.dynamicMap(of: result.context.dynamicEvents),
                               instrumentTable: instrumentTable,
                               pedals: [.sustain: result.context.sustainTable],
                               markTable: result.context.markTable,
                               extras: extras))
            clefs.append(result.identity?.clef.flatMap(convertToExportClef))
            identities.append(result.identity)

            for overlay in result.context.overlayNoteTables {
                indices.append(voices.count)
                voices.append(Part(name: "",
                                   strands: [Strand(noteTable: overlay, balance: balance)],
                                   instrumentTable: instrumentTable,
                                   extras: extras))
                clefs.append(nil)
                identities.append(nil)
            }

            if let id = result.identity?.id.stringValue {
                voiceIDs[id] = voiceIndices.count
            }

            voiceIndices.append(indices)
        }

        let (layout, ignoredCount) = _scoreLayout(tune, fileHeader: fileHeader)

        if ignoredCount > 0 {
            warnings.add(.ignoredScoreLayout, count: ignoredCount, workIndex: workIndex)
        }

        let strandsFromVoices = options.isOn(.strandsFromVoices, defaults: optionDefaults)
        let layoutParts = layout?.parts(joinsBraces: options.isOn(.joinBracedParts, defaults: optionDefaults)) ?? []
        let parts = _groups(layoutParts, voiceIndices: voiceIndices, voiceIDs: voiceIDs).map { staves in
            guard staves.count == 1, staves[0].count == 1
            else {
                let partName = voices[staves[0][0]].name
                let strandNames = identities.map { determineStrandName($0, partName: partName) }

                return joinedVoiceParts(voices,
                                        staves: staves,
                                        clefs: clefs,
                                        strandNames: strandNames,
                                        strandsFromVoices: strandsFromVoices)
            }

            var part = voices[staves[0][0]]

            if let clef = clefs[staves[0][0]] {
                part.modifyStrand(part.strandIDs[0]) { $0.extras = Extras(elements: [Extra(name: Extra.exportClef.name, values: [.string(clef)])]) }
            }

            return part
        }
        let tempoEvents = results.flatMap(\.context.tempoEvents)

        return Work(name: determineWorkName(tune),
                    content: .standardScore(markingSections(fillEmptyPartNames(parts), instruments: instruments),
                                            _makeTempoMap(tempoEvents),
                                            _makeMeterTable(results),
                                            _makeKeyTable(results)),
                    info: _makeInfo(tune,
                                    fileHeader: fileHeader,
                                    version: version),
                    instruments: instruments.instruments,
                    defaultInstrumentID: instruments.defaultInstrumentID)
    }

    // Normalization rewrites the tunebook's version to the current one, so
    // the version the file declared is read off the parsed tunebook first:
    // `A:` means something different in an ABC 2.0 file (see
    // `_makeInfo`).
    private static func _convert(_ tunebook: ABC.Tunebook,
                                 options: ImportOptions,
                                 warnings: WarningCollector) throws -> [Work] {
        let version = tunebook.version
        let (normalized, _) = ABC.Normalizer().normalize(tunebook)
        let (validated, issues) = try ABC.Validator().validate(normalized)

        guard issues.isEmpty
        else { throw ABC.Error.validationFailure(issues) }

        var works: [Work] = []

        for (index, tune) in validated.tunes.enumerated() {
            try works.append(_convert(tune,
                                      fileHeader: validated.fileHeader,
                                      version: version,
                                      options: options,
                                      warnings: warnings,
                                      workIndex: index))
        }

        return works
    }

    // A tune's `%%MIDI` directives, grouped the way abc2midi applies them:
    // one in the body goes to the current voice — the one the last `V:`
    // field switched to, `nil` being the implicit voice — and one in a
    // header, where no voice is current yet, to every voice. `all` holds
    // them in the order written.
    private static func _findMIDIDirectives(_ tune: ABCTune,
                                            fileHeader: [ABCHeaderEntry]) -> MIDIDirectives {
        var all: [ABCDirective] = []
        var byVoice: [ABC.Voice.ID?: [ABCDirective]] = [:]
        var header: [ABCDirective] = []
        var currentID: ABC.Voice.ID?

        for entry in fileHeader + tune.header {
            if case let .directive(directive) = entry,
               _isMIDIDirective(directive) {
                all.append(directive)
                header.append(directive)
            }
        }

        for entry in tune.body {
            switch entry {
            case let .directive(directive) where _isMIDIDirective(directive):
                all.append(directive)
                byVoice[currentID, default: []].append(directive)

            case let .field(.voice(voice)):
                currentID = voice.id

            case let .symbols(symbols):
                for case let .inlineField(.voice(voice)) in symbols {
                    currentID = voice.id
                }

            default:
                break
            }
        }

        return (all, byVoice, header)
    }

    // The first of `directives` that `convert` makes something of.
    private static func _first<T>(in directives: [ABCDirective],
                                  _ convert: (ABCDirective) -> T?) -> T? {
        directives.lazy.compactMap(convert).first
    }

    // `directives` grouped by their time, in order of time, each group in
    // the order written. The walk records them in order of time, except
    // inside a `&` overlay, which goes back in time, so they're sorted
    // (stably) all the same.
    private static func _groupedByTime(_ directives: [(scoreTime: ScoreTime, directive: ABCDirective)]) -> [(ScoreTime, [ABCDirective])] {
        var groups: [(ScoreTime, [ABCDirective])] = []

        for (time, directive) in directives.sorted(by: { $0.scoreTime < $1.scoreTime }) {
            if groups.last?.0 == time {
                groups[groups.count - 1].1.append(directive)
            } else {
                groups.append((time, [directive]))
            }
        }

        return groups
    }

    // The parts, each as its staves, each as indices into the voices read
    // (a voice's own index and its overlays'): those `layoutParts` lays out
    // first, by voice ID, then every voice it doesn't name, on its own.
    private static func _groups(_ layoutParts: [[[String]]],
                                voiceIndices: [[Int]],
                                voiceIDs: [String: Int]) -> [[[Int]]] {
        var used: Set<Int> = []
        var groups: [[[Int]]] = []

        for staves in layoutParts {
            let resolved = staves.map { ids in
                ids.compactMap { voiceIDs[$0] }.filter { used.insert($0).inserted }.flatMap { voiceIndices[$0] }
            }.filter { !$0.isEmpty }

            if !resolved.isEmpty {
                groups.append(resolved)
            }
        }

        for (voice, indices) in voiceIndices.enumerated() where !used.contains(voice) {
            groups.append([indices])
        }

        return groups
    }

    // `ABC.Importer.Walker._routed` always seeds an accumulator for the
    // implicit voice (no `V:` field has matched it yet) so that a plain,
    // voiceless tune still has somewhere to land — see that type's own
    // comment. When the tune *does* use `V:` fields, that seed is never
    // written to and would otherwise surface as a spurious, unnamed leading
    // `Part`; this is the check that lets `_convert` drop it instead. A
    // voiceless tune's sole accumulator is also nameless but never empty,
    // so it's unaffected by this check (the caller only consults it when
    // `identity == nil`).
    private static func _isEmptyImplicitVoice(_ context: ABC.Importer.Context) -> Bool {
        context.noteTable.timeRange == nil && context.dynamicEvents.isEmpty
    }

    private static func _isMIDIDirective(_ directive: ABCDirective) -> Bool {
        directive.name.stringValue.lowercased() == "midi"
    }

    // A voice's balance, from its own first `%%MIDI control 7` (see
    // `convertToChannelVolume(_:)`), or else the header's, measured from the
    // default volume. A balance can't change, so a voice with a later, different
    // one is reported.
    private static func _makeBalance(voiceID: ABC.Voice.ID?,
                                     directives: MIDIDirectives,
                                     warnings: WarningCollector,
                                     workIndex: Int) -> Int {
        let own = (directives.byVoice[voiceID] ?? []).compactMap(convertToChannelVolume)
        let volumes = own.isEmpty ? directives.header.compactMap(convertToChannelVolume) : own

        guard let volume = volumes.first
        else { return 0 }

        let (balance, isClamped) = importedBalance(volume: Double(volume),
                                                   reference: Double(defaultChannelVolume))

        if isClamped {
            warnings.add(.clampedVolume, workIndex: workIndex)
        }

        if volumes.contains(where: { $0 != volume }) {
            warnings.add(.ignoredVolumeChange, workIndex: workIndex)
        }

        return balance
    }

    // The descriptive fields of the file header apply to every tune in the
    // file (§2.2.2), so they're read ahead of the tune's own header. The
    // first `T:` of the tune header is the title and any later one an
    // alternative title (§3.1.2); a `T:` in the body names a section of the
    // tune and isn't read. Every other repeated field adds to the ones
    // before it rather than replacing them (§3).
    //
    // `A:` named the lyricist in ABC 2.0 (§10.1) but is the (deprecated)
    // area in every other version. `Z:` credits a transcriber unless its
    // prefix says otherwise (§3.1.10): `abc-copyright` is the copyright of
    // the *transcription*, not the tune, and `abc-edited-by` names an
    // editor. The ABC 2.0 `%%abc-copyright`/`%%abc-edited-by` directives
    // `Z:` replaced read the same way. An `N:` field labeled as a
    // dedication (see `parseDedicationText(_:)`) is the dedication. A remark
    // field (`r:`) is a remark with no label; the other string fields are
    // remarks labeled with what the field holds.
    private static func _makeInfo(_ tune: ABCTune,
                                  fileHeader: [ABCHeaderEntry],
                                  version: ABCVersion?) -> Work.Info {
        var info = Work.Info()

        for entry in tune.header {
            guard case let .field(.tuneTitle(text)) = entry
            else { continue }

            if info.title == nil {
                info.title = text.stringValue
            } else {
                info.alternateTitles.append(text.stringValue)
            }
        }

        func addRemark(_ text: ABCText, _ label: String?) {
            if let remark = Remark(text: text.stringValue, label: label) {
                info.remarks.append(remark)
            }
        }

        func addTranscription(_ value: String) {
            if let text = _strippingPrefix("abc-copyright", from: value) {
                if let notice = RightsNotice(text: text, scope: .transcription) {
                    info.rights.append(notice)
                }
            } else if let name = _strippingPrefix("abc-edited-by", from: value) {
                if let credit = Credit(name: name, role: .editor) {
                    info.credits.append(credit)
                }
            } else if let credit = Credit(name: _strippingPrefix("abc-transcription", from: value) ?? value,
                                          role: .transcriber) {
                info.credits.append(credit)
            }
        }

        for entry in fileHeader + tune.header {
            switch entry {
            case let .directive(directive):
                switch directive.name.stringValue.lowercased() {
                case "abc-copyright":
                    addTranscription("abc-copyright " + directive.value)

                case "abc-edited-by":
                    addTranscription("abc-edited-by " + directive.value)

                default:
                    break
                }

            case let .field(.area(text)):
                if version?.major == 2, version?.minor == 0 {
                    if let credit = Credit(name: text.stringValue, role: .lyricist) {
                        info.credits.append(credit)
                    }
                } else {
                    addRemark(text, RemarkLabel.area)
                }

            case let .field(.book(text)):
                addRemark(text, RemarkLabel.book)

            case let .field(.composer(text)):
                if let credit = Credit(name: text.stringValue, role: .composer) {
                    info.credits.append(credit)
                }

            case let .field(.discography(text)):
                addRemark(text, RemarkLabel.discography)

            case let .field(.fileURL(text)):
                addRemark(text, RemarkLabel.fileURL)

            case let .field(.group(text)):
                addRemark(text, RemarkLabel.group)

            case let .field(.history(text)):
                addRemark(text, RemarkLabel.history)

            case let .field(.notes(text)):
                if info.dedication == nil,
                   let dedication = parseDedicationText(text.stringValue) {
                    info.dedication = dedication
                } else {
                    addRemark(text, RemarkLabel.notes)
                }

            case let .field(.origin(text)):
                addRemark(text, RemarkLabel.origin)

            case let .field(.remark(text)):
                addRemark(text, nil)

            case let .field(.rhythm(text)):
                addRemark(text, RemarkLabel.rhythm)

            case let .field(.source(text)):
                addRemark(text, RemarkLabel.source)

            case let .field(.transcription(text)):
                addTranscription(text.stringValue)

            default:
                break
            }
        }

        return info
    }

    // A voice's instrument comes from its own `%%MIDI voice`, `%%MIDI
    // program` and `%%MIDI channel` directives, or failing those from a
    // header's — the first of each kind. A `%%MIDI voice` directive that
    // names this voice wins wherever it's written (one naming another voice
    // is skipped), and `%%MIDI voice` wins over `%%MIDI program`. A
    // `program` directive's own channel token wins over a standalone
    // `channel` directive, and that channel applies whichever directive gave
    // the instrument. It's kept in the part's own `midiChannel` extra rather
    // than on an instrument table entry, since it holds for the whole tune.
    // The program (and bank) go on the instrument definition `instruments`
    // collects for them, named after the program's General MIDI name.
    //
    // As in abc2midi, a `%%MIDI program` or `%%MIDI voice` written in the
    // voice's body after its music has started changes the instrument from
    // there (`instrumentDirectives`, timed by the walk); those written before
    // any music give the first instrument.
    //
    // `%%MIDI program` numbers count from `%%MIDI programbase`: 0 unless a
    // directive says 1, as in abc2midi, though the ABC standard counts from
    // 1. abc2midi keeps the last `programbase` it reads, so this does too.
    //
    // A voice whose `transpose=` makes it a transposing instrument (see
    // `ABC.Importer.Context.activeTransposition`) gets a definition for each transposition
    // in force, from where it takes effect, matched to the catalog with it; one with no
    // MIDI directive to name it is named after the voice, or after its transposition if the
    // voice has no name (see `instrumentName(transposition:)`). One a directive names is matched to the catalog by the
    // voice's name too, if the directive's name finds nothing, but keeps the directive's.
    // Instrument and transposition changes merge by time: each entry has the
    // instrument and the transposition in force there.
    private static func _makeInstrumentTableAndExtras(voiceID: ABC.Voice.ID?,
                                                      voiceName: String,
                                                      transpositionEvents: [(scoreTime: ScoreTime, transposition: Instrument.Transposition?)],
                                                      instrumentDirectives: [(scoreTime: ScoreTime, directive: ABCDirective)],
                                                      directives: MIDIDirectives,
                                                      instruments: InstrumentCollector) -> (InstrumentTable<ScoreTime>, Extras?) {
        let own = directives.byVoice[voiceID] ?? []
        let programBase = directives.all.compactMap(convertToProgramBase).last ?? 0
        let opening = instrumentDirectives.filter { $0.scoreTime == .zero }.map(\.directive)

        func first<T>(_ convert: (ABCDirective) -> T?) -> T? {
            _first(in: own, convert) ?? _first(in: directives.header, convert)
        }

        func firstOpening<T>(_ convert: (ABCDirective) -> T?) -> T? {
            _first(in: opening, convert) ?? _first(in: directives.header, convert)
        }

        func ownVoice(_ directive: ABCDirective) -> ABC.VoiceInstrument? {
            convertToVoiceInstrument(directive).flatMap { $0.voiceID == nil || $0.voiceID == voiceID ? $0 : nil }
        }

        let namedVoice = voiceID.flatMap { voiceID in
            _first(in: directives.all) { convertToVoiceInstrument($0).flatMap { $0.voiceID == voiceID ? $0 : nil } }
        }
        let openingVoice = namedVoice ?? firstOpening { convertToVoiceInstrument($0).flatMap { $0.voiceID == nil ? $0 : nil } }
        let openingSource: ABC.Importer.InstrumentSource? = if let openingVoice {
            .voice(openingVoice)
        } else {
            firstOpening { convertToProgram($0, programBase: programBase) }.map { .program(name: $0.name, program: $0.program) }
        }
        let channel = first { convertToProgram($0, programBase: programBase) }?.channel ?? first(convertToChannel)

        //
        // The later changes, one per moment: the moment's `%%MIDI voice` if it has one, or its
        // `%%MIDI program`.
        //
        var sourceChanges: [(time: ScoreTime, source: ABC.Importer.InstrumentSource)] = []

        for (time, group) in _groupedByTime(instrumentDirectives) where time > .zero {
            if let voice = _first(in: group, ownVoice) {
                sourceChanges.append((time: time, source: .voice(voice)))
            } else if let program = _first(in: group, { convertToProgram($0, programBase: programBase) }) {
                sourceChanges.append((time: time, source: .program(name: program.name, program: program.program)))
            }
        }

        var hintChanges: [(time: ScoreTime, hint: InstrumentCatalog.TranspositionHint?)] = transpositionEvents.map {
            (time: $0.scoreTime, hint: .exact($0.transposition))
        }

        if hintChanges.first.map({ $0.time > .zero }) ?? true {
            hintChanges.insert((time: .zero, hint: nil), at: 0)
        }

        let times = Set(hintChanges.map(\.time) + sourceChanges.map(\.time)).sorted()

        func instrumentID(_ hint: InstrumentCatalog.TranspositionHint?,
                          _ source: ABC.Importer.InstrumentSource?) -> InstrumentID? {
            let transposition: Instrument.Transposition? = if case let .exact(transposition) = hint { transposition } else { nil }

            //
            // A program names the instrument after its General MIDI name, which may not be
            // the catalog's ("French Horn" for "Horn in F"), so the voice's own name is tried
            // as well.
            //
            let fallbackName = voiceName.isEmpty ? nil : voiceName

            switch source {
            case let .program(name, program):
                return instruments.instrumentID(name: name,
                                                program: program,
                                                hint: hint,
                                                transposition: transposition,
                                                fallbackName: fallbackName,
                                                isNamedByProgram: true)

            case let .voice(voice):
                return instruments.instrumentID(name: voice.name,
                                                program: voice.program,
                                                bank: voice.bank,
                                                hint: hint,
                                                transposition: transposition,
                                                fallbackName: fallbackName,
                                                isNamedByProgram: true)

            case nil:
                guard !transpositionEvents.isEmpty
                else { return nil }

                return instruments.instrumentID(name: voiceName.isEmpty ? instrumentName(transposition: transposition) : voiceName,
                                                hint: hint,
                                                transposition: transposition)
            }
        }

        var instrumentTable = InstrumentTable<ScoreTime>()
        var previousID: InstrumentID?

        for (index, time) in times.enumerated() {
            let hint = hintChanges.last { $0.time <= time }?.hint
            let source = sourceChanges.last { $0.time <= time }?.source ?? openingSource
            let segmentID = instrumentID(hint, source)

            guard index == 0 ? segmentID != nil : segmentID != previousID
            else { continue }

            instrumentTable.insert(time: time,
                                   instrumentID: segmentID)

            previousID = segmentID
        }

        let extras = channel.map { Extras(elements: [Extra(name: Extra.midiChannel.name, values: [.int($0)])]) }

        return (instrumentTable, extras)
    }

    // The key is work-wide, so, like the meter, it's read from the
    // first voice that becomes a part. A `K:` at or after the end of that
    // voice's music is dropped, except at time 0.
    private static func _makeKeyTable(_ results: [(identity: ABC.Voice?, context: ABC.Importer.Context)]) -> KeyTable<ScoreTime> {
        guard let context = results.first(where: { $0.identity != nil || !_isEmptyImplicitVoice($0.context) })?.context
        else { return KeyTable<ScoreTime>() }

        let end = context.currentScoreTime

        return makeKeyTable(context.keyEvents
            .filter { $0.scoreTime < end || $0.scoreTime == .zero }
            .map { (time: $0.scoreTime, key: $0.key) })
    }

    // The meter is work-wide, so it's read from the first voice that becomes
    // a part (see `_isEmptyImplicitVoice(_:)`). A bar line at or after the
    // end of that voice's music starts no bar, so it's dropped (the bar line
    // that closes the tune would otherwise make a short last bar a restart),
    // except at time 0, where it still states the meter. A tune with no `M:`
    // field has no meter.
    private static func _makeMeterTable(_ results: [(identity: ABC.Voice?, context: ABC.Importer.Context)]) -> MeterTable {
        guard let context = results.first(where: { $0.identity != nil || !_isEmptyImplicitVoice($0.context) })?.context
        else { return MeterTable() }

        let end = context.currentScoreTime

        return makeMeterTable(context.barlines.filter { $0.scoreTime < end || $0.scoreTime == .zero })
    }

    // The same prev/curr double-insert step MIDI's and Guido's `TempoMap`
    // builders use: a `TempoMap` lookup finds the tempo active *at or before*
    // a beat, so the tempo that was in effect immediately before a change
    // has to be reasserted at the change's own beat position before the new
    // tempo is inserted there too — otherwise the lookup would report the
    // new tempo one instant too early.
    private static func _makeTempoMap(_ events: [(scoreTime: ScoreTime, tempo: Tempo, text: String?)]) -> TempoMap {
        var tempoMap = TempoMap()
        var previousTempo: Tempo = .default

        for event in events.sorted(by: { $0.scoreTime < $1.scoreTime }) {
            if event.scoreTime != .zero {
                tempoMap.insert(scoreTime: event.scoreTime, tempo: previousTempo)
            }

            let extras = event.text.map {
                Extras(elements: [Extra(name: Extra.tempoText.name, values: [.string($0)])])
            }

            tempoMap.insert(scoreTime: event.scoreTime, tempo: event.tempo, extras: extras)
            previousTempo = event.tempo
        }

        return tempoMap
    }

    // The tune's first `%%score` (or `%%staves`) layout, and how many later
    // ones are ignored.
    private static func _scoreLayout(_ tune: ABCTune,
                                     fileHeader: [ABCHeaderEntry]) -> (ABC.ScoreLayout?, Int) {
        let headerDirectives = (fileHeader + tune.header).compactMap { entry -> ABCDirective? in
            if case let .directive(directive) = entry { directive } else { nil }
        }
        let bodyDirectives = tune.body.compactMap { entry -> ABCDirective? in
            if case let .directive(directive) = entry { directive } else { nil }
        }
        let layouts = (headerDirectives + bodyDirectives).filter {
            ["score", "staves"].contains($0.name.stringValue.lowercased())
        }

        return (layouts.first.flatMap { ABC.ScoreLayout($0.value) }, max(0, layouts.count - 1))
    }

    // The rest of `value` after `prefix` and the whitespace following it,
    // or `nil` if `value` doesn't start with `prefix` as a whole word.
    private static func _strippingPrefix(_ prefix: String,
                                         from value: String) -> String? {
        guard value.hasPrefix(prefix)
        else { return nil }

        let rest = value.dropFirst(prefix.count)

        guard rest.isEmpty || rest.first?.isWhitespace == true
        else { return nil }

        return String(rest)
    }
}

// MARK: - ImporterProtocol

extension ABC.Importer: ImporterProtocol {

    // MARK: Internal Instance Properties

    internal var optionDefaults: [ImportOptions.Key: Bool] {
        Self.optionDefaults
    }

    internal var readableFileFormats: [FileFormat] {
        [.abc]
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
                       warnings: WarningCollector = WarningCollector()) throws(ABC.Error) -> [Work] {
        switch fileFormat {
        case .abc:
            guard let data = file.regularFileContents
            else { throw ABC.Error.parseFailure(nil) }

            let tunebook = try ABC.Parser().parse(data, warnings: warnings)

            return try convert(tunebook, options: options, warnings: warnings)

        default:
            throw ABC.Error.unsupportedFileFormat(fileFormat.displayName)
        }
    }
}

// MARK: - Sendable

extension ABC.Importer: Sendable {
}
