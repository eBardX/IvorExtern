// © 2026 John Gary Pusey (see LICENSE.md)

internal import Foundation

private import IvorDKM
private import XestiTools

extension JohnnySonic {

    // MARK: Internal Nested Types

    internal struct Parser {
    }
}

// MARK: -

extension JohnnySonic.Parser {

    // MARK: Internal Instance Methods

    internal func parse(_ data: Data,
                        warnings: WarningCollector = WarningCollector()) throws(JohnnySonic.Error) -> JohnnySonic.Score {
        do {
            let (score, diagnostics) = try JohnnySonic.BaseParser().parse(data)

            for diagnostic in diagnostics {
                if let kind = Self._warningKind(diagnostic) {
                    warnings.add(kind, workIndex: nil)
                }
            }

            return score
        } catch let error as any EnhancedError {
            throw JohnnySonic.Error.parseFailure(error)
        } catch {
            throw JohnnySonic.Error.parseFailure(nil)
        }
    }

    // MARK: Private Type Methods

    // The warning for a diagnostic, or `nil` for one that doesn't affect
    // the music.
    private static func _warningKind(_ diagnostic: DKMParser.Diagnostic) -> ExternWarning.Kind? {
        switch diagnostic {
        case .bandGainCountMismatch:
            nil

        case .truncatedIntegerParameter:
            .repairedContent
        }
    }
}

// MARK: - Sendable

extension JohnnySonic.Parser: Sendable {
}
