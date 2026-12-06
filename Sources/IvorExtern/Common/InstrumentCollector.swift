// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel

//
// The instrument definitions an importer finds while it reads one work: one per distinct name,
// short name, program and bank, so two parts that name the same instrument with the same sound
// share a definition, and a name heard with two programs gives two. A fresh Vanilla is the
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
    // The identity of the definition with this name, short name, program (1–128) and bank (the
    // 0-based combined Bank Select value), made the first time they're seen; `nil` if the name
    // is empty once its whitespace is normalized. A program out of range is left out, and so
    // is a bank without one, or out of range.
    //
    internal func instrumentID(name: String,
                               shortName: String? = nil,
                               program: Int? = nil,
                               bank: Int? = nil) -> InstrumentID? {
        let defaultProgram = program.flatMap { program in
            Instrument.DefaultProgram(program: program,
                                      bank: bank.flatMap { Instrument.DefaultProgram.bankRange.contains($0) ? $0 : nil })
        }

        guard let instrument = Instrument(name: name,
                                          shortName: shortName,
                                          profile: Instrument.Profile(defaultProgram: defaultProgram))
        else { return nil }

        if let known = instrumentIDs[instrument] {
            return known
        }

        let instrumentID = InstrumentID()

        instrumentIDs[instrument] = instrumentID
        instruments[instrumentID] = instrument

        return instrumentID
    }
}
