// © 2026 John Gary Pusey (see LICENSE.md)

extension ExternWarning {

    // MARK: Public Nested Types

    /// The kind of loss or approximation an ``ExternWarning`` reports.
    public enum Kind: String {

        /// A voice, channel or strand whose volume is too low for a strand’s balance, given the
        /// lowest balance there is. A silent one is counted too.
        case clampedVolume

        /// A dropped caesura: the format has no caesura.
        case droppedCaesura

        /// A dropped execution — how an ornament, grace figure, arpeggio or fermata is played — with
        /// the sign kept: the format can’t say it.
        case droppedExecution

        /// A dropped fermata mark, one that starts at no note or rest and ends at no bar line: the
        /// format can only put a fermata on a note or rest, or before a bar line.
        case droppedFermata

        /// A chord whose marks of a harmonic were dropped, since only some of its notes have one: the
        /// format marks whole chords, and marking them all would change how the others sound.
        case droppedHarmonic

        /// A dropped MusicXML sound ID of an instrument: it isn’t in the form of a sound ID.
        case droppedInstrumentSound

        /// A dropped bracket that keeps a chord from being rolled: on export, the format has none;
        /// on import, a MusicXML `<non-arpeggiate>` that’s missing an end, isn’t over at least two
        /// notes struck together, or is over a rolled chord.
        case droppedNonArpeggiate

        /// A dropped ornament with no standard sign, such as a lower trill: the format can only
        /// write signed ornaments.
        case droppedOrnament

        /// A dropped slash of a grace figure, the mark of an acciaccatura: the format has none.
        case droppedSlash

        /// An ignored MusicXML `<transpose>` in a concert-pitch score: the score’s notes already
        /// sound as written.
        case ignoredConcertTranspose

        /// An ignored later `%%score` or `%%staves` directive: only a tune’s first lays out its
        /// voices.
        case ignoredScoreLayout

        /// A voice, channel or strand whose volume changes later on, kept at its first volume: a
        /// strand’s balance is fixed.
        case ignoredVolumeChange

        /// Content lost on reading: something the file’s parser had no use for where it was, or
        /// couldn’t make out.
        case lostContent

        /// A meter of several terms, such as 3/4+3/8, written as one over a single denominator, as
        /// (6+3)/8: the format can’t write several. Its bars are as long, but its beats differ when
        /// it’s read back.
        case mergedMeter

        /// A strand whose instrument transposes differently from its part’s, written at the part’s
        /// transposition: the format writes one transposition per part or voice. It still sounds as
        /// it should when read back.
        case mismatchedStrandTransposition

        /// A strand with notes that name another instrument with no instrument change to it, given
        /// the one most of them name: a strand plays one instrument at a time.
        case mixedStrandInstruments

        /// A grace figure after a note, written before the next note instead: the format has no
        /// figure after a note.
        case movedFigureAfterNote

        /// Content that wasn’t valid, read as the nearest thing that is, such as a Guido duration of
        /// zero, text in an unknown encoding, or a MusicXML `<backup>` past the start of its measure.
        case repairedContent

        /// A note or rest whose length the format can’t write, written at about the nearest length it
        /// can: later notes and rests make up the difference, so it doesn’t add up.
        case roundedNoteLength

        /// A rolled chord across a part’s strands, written as a roll in each voice: the format rolls
        /// a chord within one voice only.
        case splitArpeggio
    }
}

// MARK: - Hashable

extension ExternWarning.Kind: Hashable {
}

// MARK: - Sendable

extension ExternWarning.Kind: Sendable {
}
