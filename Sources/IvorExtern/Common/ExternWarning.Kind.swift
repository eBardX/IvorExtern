// © 2026 John Gary Pusey (see LICENSE.md)

extension ExternWarning {

    // MARK: Public Nested Types

    /// What an ``ExternWarning`` reports was dropped or approximated.
    public enum Kind: String {

        /// A caesura was dropped: the format has no caesura.
        case droppedCaesura

        /// How an ornament, grace figure, arpeggio or fermata is played — its execution — was
        /// dropped, keeping the sign: the format can’t say it.
        case droppedExecution

        /// A fermata mark that starts at no note or rest was dropped: the format can only put a
        /// fermata on a note or rest.
        case droppedFermata

        /// An instrument’s MusicXML sound ID was dropped: it isn’t one of MusicXML’s standard
        /// sounds.
        case droppedInstrumentSound

        /// A MusicXML `<non-arpeggiate>` bracket was dropped: it has no effect on playback, and
        /// the model doesn’t keep it.
        case droppedNonArpeggiate

        /// An ornament with no standard sign, such as a lower trill, was dropped: the format can
        /// only write signed ornaments.
        case droppedOrnament

        /// A grace figure lost its slash, the mark of an acciaccatura: the format has none.
        case droppedSlash

        /// A MusicXML `<transpose>` in a concert-pitch score was ignored: the score’s notes
        /// already sound as written.
        case ignoredConcertTranspose

        /// A later `%%score` or `%%staves` directive was ignored: only a tune’s first lays out
        /// its voices.
        case ignoredScoreLayout

        /// A strand whose instrument transposes differently from its part’s was written at the
        /// part’s transposition: the format writes one transposition per part or voice. It
        /// still sounds as it should when read back.
        case mismatchedStrandTransposition

        /// A strand’s notes named another instrument with no instrument change to it, and the
        /// strand was given the one most of them name: a strand plays one instrument at a time.
        case mixedStrandInstruments

        /// A grace figure after a note was written before the next note instead: the format has
        /// no figure after a note.
        case movedFigureAfterNote

        /// A rolled chord across a part’s strands was written as a roll in each voice: the format
        /// rolls a chord within one voice only.
        case splitArpeggio
    }
}

// MARK: - Hashable

extension ExternWarning.Kind: Hashable {
}

// MARK: - Sendable

extension ExternWarning.Kind: Sendable {
}
