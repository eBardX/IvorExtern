// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorInstrument
internal import IvorModel
internal import IvorMXL
internal import IvorTuning

extension MusicXML.Importer.Walker {

    // MARK: Internal Type Methods

    // The `<transpose>` active for a note's staff: the note's own staff
    // first, falling back to the part-wide (`number`-less) transpose.
    internal static func activeTranspose(for note: MXLNote,
                                         in context: MusicXML.Importer.Context) -> MXLTranspose? {
        context.transposes[note.staff?.uintValue] ?? context.transposes[nil]
    }

    // MARK: Internal Instance Methods

    // The sounding pitch of a note's `written` pitch, under the `<transpose>`
    // active for its staff. A transposition of whole semitones is read back
    // the way the written view writes it (see `Instrument.Transposition`'s
    // `concertPitch(forWritten:concertKey:)`), in the concert key in force,
    // then moved by any `<double>`; anything else, such as a microtonal
    // transpose or alteration, by the pitch arithmetic of `Transposer`.
    internal func soundingPitch(_ written: MXLPitch,
                                for note: MXLNote,
                                in context: MusicXML.Importer.Context,
                                label: @autoclosure () -> String) throws(MusicXML.Error) -> Pitch {
        let transpose = Self.activeTranspose(for: note, in: context)

        if let content = transpose?.content,
           let transposition = musicXMLTransposition(content),
           let writtenPitch = try? convertToStandardPitch(written),
           let concert = transposition.concertPitch(forWritten: writtenPitch,
                                                    concertKey: context.keyEvents.last?.key) {
            guard let double = content.double
            else { return concert }

            guard let doubled = concert.transposed(by: DirectedInterval(interval: Self.octave,
                                                                        direction: double.isAbove == true ? .ascending : .descending))
            else { throw MusicXML.Error.unrepresentablePitch(label()) }

            return doubled
        }

        return try convertToStandardPitch(transposer.transpose(written,
                                                               by: transpose,
                                                               context: label()))
    }

    // MARK: Private Type Properties

    private static let octave = Interval(plain: "P8")!     // swiftlint:disable:this force_unwrapping
}
