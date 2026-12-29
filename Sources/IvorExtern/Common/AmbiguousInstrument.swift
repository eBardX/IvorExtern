// © 2026 John Gary Pusey (see LICENSE.md)

public import IvorInstrument

/// An instrument in a file that several entries of the user’s library match equally well.
///
/// The catalog is used for it unless ``ImportOptions/instrumentChoices`` names one of its
/// ``candidates``.
public struct AmbiguousInstrument {

    // MARK: Public Instance Properties

    /// The library entries that match, in the library’s order.
    public let candidates: [Instrument.LibraryEntry]

    /// What the instrument was matched by, which a choice is made for.
    public let lookup: InstrumentLookup

    // MARK: Internal Initializers

    internal init(lookup: InstrumentLookup,
                  candidates: [Instrument.LibraryEntry]) {
        self.candidates = candidates
        self.lookup = lookup
    }
}

// MARK: - Hashable

extension AmbiguousInstrument: Hashable {
}

// MARK: - Sendable

extension AmbiguousInstrument: Sendable {
}
