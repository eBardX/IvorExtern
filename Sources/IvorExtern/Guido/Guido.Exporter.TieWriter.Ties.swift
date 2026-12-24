// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

extension Guido.Exporter.TieWriter {

    // MARK: Internal Nested Types

    // The ties that start and end at one slice: those of the whole slice, and those of its tones
    // by index.
    internal struct Ties {

        // MARK: Internal Instance Properties

        // The tie from a grace note to the slice's own note, which starts and ends here.
        internal var grace: GMNTag.Ident?
        internal var toneBegins: [Int: GMNTag.Ident] = [:]
        internal var toneEnds: [Int: GMNTag.Ident] = [:]
        internal var wholeBegin: GMNTag.Ident?
        internal var wholeEnd: GMNTag.Ident?
    }
}
