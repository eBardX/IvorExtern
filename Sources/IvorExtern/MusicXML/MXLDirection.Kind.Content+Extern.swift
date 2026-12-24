// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

extension MXLDirection.Kind.Content {

    // MARK: Internal Type Methods

    // One `<words>` of plain text.
    internal static func text(_ value: String) -> Self {
        .words([.words(MXLFormattedTextID(value: value))])
    }
}
