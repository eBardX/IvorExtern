// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

extension MXLDirection {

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
