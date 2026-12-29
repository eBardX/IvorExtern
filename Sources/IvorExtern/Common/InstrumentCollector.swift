// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel

//
// The instrument definitions an importer finds while it reads one work: one per distinct
// definition, so two parts that name the same instrument with the same sound share one, and a
// name heard with two programs or transpositions gives two. A fresh Vanilla is the
// work's default, for the gaps a file leaves. A reference type, so the walkers and contexts it
// is handed to all add to the one set. `isChoral` says whether the work's part names look like a
// choir's (see `InstrumentCatalog.looksChoral(_:)`), which lets voices match by name. The
// user's own definitions, in `options`, are matched before the catalog; an instrument that
// several match equally well is reported to `warnings`.
//
internal final class InstrumentCollector {

    // MARK: Internal Initializers

    internal init(isChoral: Bool = false,
                  options: ImportOptions = .default,
                  warnings: WarningCollector = WarningCollector()) {
        let defaultInstrumentID = InstrumentID()

        self.choices = options.instrumentChoices
        self.defaultInstrumentID = defaultInstrumentID
        self.isChoral = isChoral
        self.instrumentIDs = [.vanilla: defaultInstrumentID]
        self.instruments = [defaultInstrumentID: .vanilla]
        self.libraryMatcher = InstrumentMatcher(library: options.libraryInstruments)
        self.warnings = warnings
    }

    // MARK: Internal Instance Properties

    internal let defaultInstrumentID: InstrumentID
    internal let isChoral: Bool

    //
    // Every definition found so far, with the default, as `Work.init` takes them.
    //
    internal private(set) var instruments: [InstrumentID: Instrument]

    // MARK: Private Instance Properties

    private let choices: [InstrumentLookup: Instrument.LibraryID]
    private let libraryMatcher: InstrumentMatcher
    private let warnings: WarningCollector

    private var instrumentIDs: [Instrument: InstrumentID]
}

// MARK: -

extension InstrumentCollector {

    // MARK: Internal Instance Properties

    //
    // The definitions whose sound is only known to be a voice's: they matched no catalog entry,
    // and their sound ID is the general one. One with a transposition isn't counted, nor is a
    // copy of a library definition, which has an origin: it's what the user wants played.
    //
    internal var genericVoiceIDs: Set<InstrumentID> {
        Set(instruments.filter { _, instrument in
            instrument.origin == nil
                && instrument.profile.transposition == nil
                && instrument.profile.soundID.map { Self.genericVoiceSounds.contains($0.stringValue) } ?? false
        }.keys)
    }

    // MARK: Internal Instance Methods

    //
    // The identity of a copy of `entry` that keeps the labels and default program of the
    // definition `instrumentID` names, for an instrument found to be that entry only after its
    // notes were read; `nil` if there's no such definition.
    //
    internal func instrumentID(copying entry: InstrumentCatalog.Entry,
                               labeledAs instrumentID: InstrumentID) -> InstrumentID? {
        guard let labeled = instruments[instrumentID]
        else { return nil }

        var instrument = Instrument(copying: entry,
                                    name: labeled.name,
                                    shortName: labeled.shortName)

        if let defaultProgram = labeled.profile.defaultProgram {
            instrument.profile.defaultProgram = defaultProgram
        }

        return _collect(instrument)
    }

    //
    // The identity of the definition for an imported instrument, made the first time an equal
    // one is seen; `nil` if the name is empty once its whitespace is normalized.
    //
    // The instrument is matched to the library by its name (see `_libraryMatch(for:)`), then to the catalog by its sound ID
    // and its name; both try `fallbackName` next, another name the file gives the instrument,
    // such as the name of its part or the label of the staff it's on, and keep only definitions
    // that agree with `hint`, what the file says about transposition (`nil` when it says
    // nothing). A match gives a copy of the definition under the file's labels (never
    // `fallbackName`); otherwise the definition is plain, holding `soundID` and
    // `transposition`. When the file gives no name, and `name` is only what its program is
    // called (`isNamedByProgram`), a library match keeps the definition's own name, and its
    // short name unless the file gives one. Either way, a program (1–128) and bank (the 0-based combined Bank Select
    // value) the file names replace the definition's; a program out of range is left out, and
    // so is a bank without one, or out of range.
    //
    // A sound ID that a name match doesn't carry is kept on the copy if it's a closer
    // description of the same kind of sound (see `_refines(_:_:)`).
    //
    // With `requiresMatch`, for a name that may not be an instrument's, such as a part's, an
    // instrument that matches nothing gives `nil` and no definition.
    //
    internal func instrumentID(name: String,
                               shortName: String? = nil,
                               program: Int? = nil,
                               bank: Int? = nil,
                               soundID: Instrument.SoundID? = nil,
                               hint: InstrumentCatalog.TranspositionHint? = nil,
                               transposition: Instrument.Transposition? = nil,
                               fallbackName: String? = nil,
                               isNamedByProgram: Bool = false,
                               requiresMatch: Bool = false) -> InstrumentID? {
        let defaultProgram = program.flatMap { program in
            Instrument.DefaultProgram(program: program,
                                      bank: bank.flatMap { Instrument.DefaultProgram.bankRange.contains($0) ? $0 : nil })
        }

        guard var instrument = Instrument(name: name,
                                          shortName: shortName,
                                          profile: Instrument.Profile(soundID: soundID,
                                                                      defaultProgram: defaultProgram,
                                                                      transposition: transposition))
        else { return nil }

        let names = [instrument.name] + (fallbackName.map { [$0] } ?? [])
        let libraryInstrument = _libraryMatch(for: InstrumentLookup(names: names,
                                                                    soundID: soundID,
                                                                    transposition: hint,
                                                                    isChoral: isChoral))?.instrument()
        let match = libraryInstrument ?? InstrumentCatalog.match(names: names,
                                                                 soundID: soundID,
                                                                 transposition: hint,
                                                                 isChoral: isChoral)?.instrument()

        if var match {
            let matchSoundID = match.profile.soundID

            let keepsName = isNamedByProgram && libraryInstrument != nil

            if !keepsName {
                match.rename(to: instrument.name)
            }

            if !keepsName || instrument.shortName != nil {
                match.setShortName(instrument.shortName)
            }

            if let defaultProgram {
                match.profile.defaultProgram = defaultProgram
            }

            if let soundID,
               let matchSoundID,
               Self._refines(soundID, matchSoundID) {
                match.profile.soundID = soundID
            }

            instrument = match
        } else if requiresMatch {
            return nil
        }

        return _collect(instrument)
    }

    //
    // Drops a definition nothing refers to any more. The default is kept.
    //
    internal func remove(_ instrumentID: InstrumentID) {
        guard instrumentID != defaultInstrumentID,
              let instrument = instruments.removeValue(forKey: instrumentID)
        else { return }

        instrumentIDs[instrument] = nil
    }

    // MARK: Private Type Properties

    private static let genericVoiceSounds: Set<String> = ["voice", "voice.vocals"]

    // MARK: Private Type Methods

    //
    // Whether a file's sound ID should replace the one of the entry its instrument matched by
    // name: it shares the first two components, so it's the same kind of instrument
    // ("pluck.guitar"), and isn't the entry's or a more general form of it.
    //
    private static func _refines(_ soundID: Instrument.SoundID,
                                 _ entrySoundID: Instrument.SoundID) -> Bool {
        let components = soundID.stringValue.split(separator: ".")
        let entryComponents = entrySoundID.stringValue.split(separator: ".")

        return components.count >= 2
            && components.prefix(2) == entryComponents.prefix(2)
            && !entryComponents.starts(with: components)
    }

    // MARK: Private Instance Methods

    //
    // The identity of a definition, made the first time an equal one is seen.
    //
    private func _collect(_ instrument: Instrument) -> InstrumentID {
        if let known = instrumentIDs[instrument] {
            return known
        }

        let instrumentID = InstrumentID()

        instrumentIDs[instrument] = instrumentID
        instruments[instrumentID] = instrument

        return instrumentID
    }

    //
    // The library entry for an instrument, if just one matches it, or if several do and one of
    // them was chosen for it. Several are reported either way.
    //
    private func _libraryMatch(for lookup: InstrumentLookup) -> Instrument.LibraryEntry? {
        let matches = libraryMatcher.matches(names: lookup.names,
                                             soundID: lookup.soundID,
                                             transposition: lookup.transposition,
                                             isChoral: lookup.isChoral)

        guard matches.count > 1
        else { return matches.first }

        warnings.add(AmbiguousInstrument(lookup: lookup,
                                         candidates: matches))

        return choices[lookup].flatMap { choice in matches.first { $0.libraryID == choice } }
    }
}
