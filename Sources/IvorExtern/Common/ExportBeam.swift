// © 2026 John Gary Pusey (see LICENSE.md)

// What one beam does at a note: the first beam joins eighths, the second
// sixteenths, and so on. A hook is a short beam that joins no other note. The
// raw values are those of an `exportBeam`.
internal enum ExportBeam: String {
    case backwardHook
    case begin
    case `continue`
    case end
    case forwardHook
}

// MARK: - Equatable

extension ExportBeam: Equatable {
}

// MARK: - Sendable

extension ExportBeam: Sendable {
}
