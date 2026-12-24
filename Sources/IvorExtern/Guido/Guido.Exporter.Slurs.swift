// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

private import IvorModel
private import XestiTools

extension Guido.Exporter {

    // MARK: Internal Nested Types

    // The slurs of a voice, each with an ident of its own for as long as it's open, since Guido
    // pairs a slur's ends by ident. A slur with a number pairs by it, and keeps it as its ident if
    // no other has it by then. One without, as ABC's are, nests, and is written only if it has
    // both ends. One that ends at a note pairs before any that starts there.
    internal struct Slurs {

        // MARK: Internal Initializers

        internal init(_ slices: [ExportSlice]) {
            var open: [String: [(tone: Int, ident: GMNTag.Ident)]] = [:]
            var usedValues: Set<UInt> = []

            for slice in slices {
                let attacked = slice.attackedTones

                for (number, tone) in Self._slurs(attacked, .slurEnd) {
                    if let start = open[number]?.popLast() {
                        ends[tone, default: []].append(start.ident)
                    } else if let value = UInt(number), !usedValues.contains(value), let ident = GMNTag.Ident(uintValue: value) {
                        ends[tone, default: []].append(ident)
                    }
                }

                for (number, tone) in Self._slurs(attacked, .slurStart) {
                    let ownValue = UInt(number).flatMap { $0 > 0 && !usedValues.contains($0) ? $0 : nil }
                    let value: UInt = ownValue ?? (1...).first { !usedValues.contains($0) } ?? 1

                    guard let ident = GMNTag.Ident(uintValue: value)
                    else { continue }

                    usedValues.insert(value)
                    begins[tone, default: []].append(ident)
                    open[number, default: []].append((tone, ident))
                }

                for tone in slice.releasedTones {
                    usedValues.subtract((ends[tone.index] ?? []).map(\.uintValue))
                }
            }

            for (number, starts) in open where UInt(number) == nil {
                for start in starts {
                    begins[start.tone]?.removeAll { $0 == start.ident }
                }
            }
        }

        // MARK: Private Instance Properties

        private var begins: [Int: [GMNTag.Ident]] = [:]
        private var ends: [Int: [GMNTag.Ident]] = [:]
    }
}

// MARK: -

extension Guido.Exporter.Slurs {

    // MARK: Internal Instance Methods

    // What goes before the note or chord of `attackedTones`.
    internal func beginSymbols(_ attackedTones: [ExportTone]) -> [GMNSymbol] {
        attackedTones.flatMap { begins[$0.index] ?? [] }.compactMap { Self._symbol($0, .begin) }
    }

    // What goes after the note or chord of `releasedTones`.
    internal func endSymbols(_ releasedTones: [ExportTone]) -> [GMNSymbol] {
        releasedTones.flatMap { ends[$0.index] ?? [] }.compactMap { Self._symbol($0, .end) }
    }

    // MARK: Private Type Methods

    // The slurs that start or end on a chord of `tones`, each by its number, or an empty string if
    // it has none, with the first tone that has it.
    private static func _slurs(_ tones: [ExportTone],
                               _ extra: Extra) -> [(number: String, tone: Int)] {
        var slurs: [(number: String, tone: Int)] = []

        for tone in tones {
            for element in tone.extras?.elements ?? [] where element.name == extra.name {
                let number = if case let .string(text)? = element.values.first { text } else { "" }

                if !slurs.contains(where: { $0.number == number }) {
                    slurs.append((number, tone.index))
                }
            }
        }

        return slurs
    }

    private static func _symbol(_ ident: GMNTag.Ident,
                                _ span: GMNTag.Span) -> GMNSymbol? {
        GMNSlur(ident: ident, span: span).map { .tag(.slur($0)) }
    }
}
