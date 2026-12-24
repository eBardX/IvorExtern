// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

extension MXLDirection {

    // MARK: Internal Instance Properties

    // The text of all its `<words>`, joined by spaces: several in one direction are one text
    // whose parts look different.
    internal var joinedWords: String {
        kind.flatMap { kind -> [String] in
            guard case let .words(pieces) = kind.content
            else { return [] }

            return pieces.compactMap { piece in
                guard case let .words(text) = piece
                else { return nil }

                return text.value
            }
        }.joined(separator: " ")
    }

    // MARK: Internal Instance Methods

    // This direction placed on `staff`.
    internal func placed(staff: MXLStaff) -> Self {
        Self(id: id,
             kind: kind,
             offset: offset,
             footnote: footnote,
             level: level,
             voice: voice,
             staff: staff,
             sound: sound,
             listening: listening,
             placement: placement,
             isDirective: isDirective,
             system: system)
    }
}
