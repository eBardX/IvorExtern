// © 2026 John Gary Pusey (see LICENSE.md)

public import IvorInstrument

/// What an importer goes by to match one of a file’s instruments to a definition.
///
/// Every instrument a file describes in the same way has the same lookup, so an answer to an
/// ``AmbiguousInstrument`` applies to them all.
public struct InstrumentLookup {

    // MARK: Public Instance Properties

    /// A Boolean value indicating whether the work looks choral, which lets voices match by
    /// name.
    public let isChoral: Bool

    /// The names the file gives the instrument, most telling first. The first is the
    /// instrument’s own, and the next, if any, is another it can go by, such as its part’s.
    public let names: [String]

    /// The instrument’s sound ID in the file, or `nil` for none.
    public let soundID: Instrument.SoundID?

    /// What the file says about the instrument’s transposition, or `nil` if it says nothing.
    public let transposition: InstrumentCatalog.TranspositionHint?

    // MARK: Internal Initializers

    internal init(names: [String],
                  soundID: Instrument.SoundID?,
                  transposition: InstrumentCatalog.TranspositionHint?,
                  isChoral: Bool) {
        self.isChoral = isChoral
        self.names = names
        self.soundID = soundID
        self.transposition = transposition
    }
}

// MARK: - Hashable

extension InstrumentLookup: Hashable {
}

// MARK: - Sendable

extension InstrumentLookup: Sendable {
}
