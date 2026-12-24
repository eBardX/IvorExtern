// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation

private import IvorABC
private import XestiTools

extension ABC {

    // MARK: Internal Nested Types

    internal struct Parser {
    }
}

// MARK: -

extension ABC.Parser {

    // MARK: Internal Instance Methods

    internal func parse(_ data: Data,
                        warnings: WarningCollector = WarningCollector()) throws(ABC.Error) -> ABC.Tunebook {
        do {
            let (tunebook, diagnostics) = try ABC.BaseParser().parse(data)

            for diagnostic in diagnostics {
                if let kind = Self._warningKind(diagnostic) {
                    warnings.add(kind, workIndex: nil)
                }
            }

            return tunebook
        } catch let error as any EnhancedError {
            throw ABC.Error.parseFailure(error)
        } catch {
            throw ABC.Error.parseFailure(nil)
        }
    }

    // MARK: Private Type Methods

    // The warning for a diagnostic, or `nil` for one that doesn't affect
    // the music: most misplaced
    // lines are prose between tunes, as many tune collections have.
    private static func _warningKind(_ diagnostic: ABCParser.Diagnostic) -> ExternWarning.Kind? {
        switch diagnostic {
        case .duplicateCharset,
             .ignoredByteOrderMark,
             .malformedVersion,
             .misplacedLine,
             .unrecognizedVersion:
            nil

        case .invalidUTF8,
             .unrecognizedCharset:
            .repairedContent

        case .unrecognizedLine:
            .lostContent
        }
    }
}

// MARK: - Sendable

extension ABC.Parser: Sendable {
}
