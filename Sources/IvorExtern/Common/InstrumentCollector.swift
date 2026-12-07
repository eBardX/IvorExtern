// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel

//
// The instrument definitions an importer finds while it reads one work: one per distinct
// definition, so two parts that name the same instrument with the same sound share one, and a
// name heard with two programs or transpositions gives two. A fresh Vanilla is the
// work's default, for the gaps a file leaves. A reference type, so the walkers and contexts it
// is handed to all add to the one set.
//
internal final class InstrumentCollector {

    // MARK: Internal Initializers

    internal init() {
        let defaultInstrumentID = InstrumentID()

        self.defaultInstrumentID = defaultInstrumentID
        self.instrumentIDs = [.vanilla: defaultInstrumentID]
        self.instruments = [defaultInstrumentID: .vanilla]
    }

    // MARK: Internal Instance Properties

    internal let defaultInstrumentID: InstrumentID

    //
    // Every definition found so far, with the default, as `Work.init` takes them.
    //
    internal private(set) var instruments: [InstrumentID: Instrument]

    // MARK: Private Instance Properties

    private var instrumentIDs: [Instrument: InstrumentID]
}

// MARK: -

extension InstrumentCollector {

    // MARK: Internal Instance Methods

    //
    // The identity of the definition for an imported instrument, made the first time an equal
    // one is seen; `nil` if the name is empty once its whitespace is normalized.
    //
    // The instrument is matched to the catalog by its sound ID, else its name or short name,
    // keeping only entries that agree with `hint`, what the file says about transposition
    // (`nil` when it says nothing); failing that, by `fallbackName`, another name the file
    // gives the instrument, such as the label of the staff it's on. A match gives a copy of
    // the entry under the file's labels (never `fallbackName`);
    // otherwise the definition is plain, holding `soundID` and `transposition`. Either way, a
    // program (1–128) and bank (the 0-based combined Bank Select value) the file names replace
    // the definition's; a program out of range is left out, and so is a bank without one, or out
    // of range.
    //
    internal func instrumentID(name: String,
                               shortName: String? = nil,
                               program: Int? = nil,
                               bank: Int? = nil,
                               soundID: Instrument.SoundID? = nil,
                               hint: InstrumentCatalog.TranspositionHint? = nil,
                               transposition: Instrument.Transposition? = nil,
                               fallbackName: String? = nil) -> InstrumentID? {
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

        let entry = InstrumentCatalog.match(name: instrument.name,
                                            soundID: soundID,
                                            transposition: hint) ?? _match(fallbackName,
                                                                           hint: hint)

        if let entry {
            instrument = Instrument(copying: entry,
                                    name: instrument.name,
                                    shortName: instrument.shortName)

            if let defaultProgram {
                instrument.profile.defaultProgram = defaultProgram
            }
        }

        if let known = instrumentIDs[instrument] {
            return known
        }

        let instrumentID = InstrumentID()

        instrumentIDs[instrument] = instrumentID
        instruments[instrumentID] = instrument

        return instrumentID
    }

    // MARK: Private Instance Methods

    private func _match(_ name: String?,
                        hint: InstrumentCatalog.TranspositionHint?) -> InstrumentCatalog.Entry? {
        guard let name
        else { return nil }

        return InstrumentCatalog.match(name: name,
                                       soundID: nil,
                                       transposition: hint)
    }
}
