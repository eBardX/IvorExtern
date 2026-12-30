// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorTiming
internal import XestiTools

extension Guido.Exporter {

    // MARK: Internal Nested Types

    //
    // Writes the beams of the bars that guidolib wouldn't beam as they should be. It joins notes by
    // the meter alone, so those are the bars whose pulse shapes the notation, and those with a note
    // whose beams come from an `exportBeam`; and it leaves most notes of a meter of several terms,
    // such as 3/4+3/8, unjoined. There, a `\beamsOff` stops guidolib from joining any
    // others, and every group is written, as a `\beamBegin` and a `\beamEnd`, which can cross a tag
    // with a body where a `\beam` can't. A `\beamsAuto` starts the next other bar.
    //
    internal struct BeamWriter {

        // MARK: Internal Initializers

        internal init(_ pieces: [ExportPiece],
                      in bars: [ExportBar]) {
            var writesBeams: [ScoreTime: Bool] = [:]
            var index = 0

            for bar in bars {
                let first = index

                while index < pieces.count,
                      pieces[index].slice.start < bar.end {
                    index += 1
                }

                writesBeams[bar.start] = bar.shapingPulse != nil
                    || bar.meter.terms.count > 1
                    || pieces[first..<index].contains(where: \.isBeamHinted)
            }

            self.writesBeams = writesBeams
        }

        // MARK: Private Instance Properties

        // Whether the beams of the bar at each bar's start are written.
        private let writesBeams: [ScoreTime: Bool]

        private var isWriting = false
    }
}

// MARK: -

extension Guido.Exporter.BeamWriter {

    // MARK: Internal Instance Methods

    // The start of the beam `piece` begins, if any. It goes after any grace notes: guidolib draws no
    // beam that starts with one.
    internal func beginSymbols(_ piece: ExportPiece) -> [GMNSymbol] {
        isWriting && piece.beams.first == .begin ? [Self._symbol(.begin)] : []
    }

    // The end of the beam `piece` ends, if any.
    internal func endSymbols(_ piece: ExportPiece) -> [GMNSymbol] {
        isWriting && piece.beams.first == .end ? [Self._symbol(.end)] : []
    }

    // The change of beaming at the start of `piece`, if any.
    internal mutating func stateSymbols(before piece: ExportPiece) -> [GMNSymbol] {
        guard let writesBeams = writesBeams[piece.slice.start],
              writesBeams != isWriting
        else { return [] }

        isWriting = writesBeams

        return [.tag(.beamState(GMNBeamState(kind: writesBeams ? .off : .auto)))]
    }

    // MARK: Private Type Methods

    private static func _symbol(_ span: GMNTag.Span) -> GMNSymbol {
        .tag(.beam(GMNBeam(ident: GMNTag.Ident(uintValue: 1), kind: .normal, span: span).require()))
    }
}

// MARK: - Sendable

extension Guido.Exporter.BeamWriter: Sendable {
}
