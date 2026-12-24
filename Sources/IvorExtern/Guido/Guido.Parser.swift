// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation

private import IvorGMN
private import XestiTools

extension Guido {

    // MARK: Internal Nested Types

    internal struct Parser {
    }
}

// MARK: -

extension Guido.Parser {

    // MARK: Internal Instance Methods

    internal func parse(_ data: Data,
                        warnings: WarningCollector = WarningCollector()) throws(Guido.Error) -> Guido.Score {
        do {
            let (score, diagnostics) = try Guido.BaseParser().parse(data)
            let (normalized, _) = GMNNormalizer().normalize(score)

            for diagnostic in diagnostics {
                if let kind = Self._warningKind(diagnostic) {
                    warnings.add(kind, workIndex: nil)
                }
            }

            return normalized
        } catch let error as any EnhancedError {
            throw Guido.Error.parseFailure(error)
        } catch {
            throw Guido.Error.parseFailure(nil)
        }
    }

    // MARK: Private Type Methods

    // The warning for a diagnostic, or `nil` for one that doesn't affect
    // the music.
    private static func _warningKind(_ diagnostic: GMNParser.Diagnostic) -> ExternWarning.Kind? {
        switch diagnostic {
        case .unrecognizedEscape,
             .vestigialCount:
            nil

        case .zeroDuration:
            .repairedContent
        }
    }
}

// MARK: - Sendable

extension Guido.Parser: Sendable {
}
