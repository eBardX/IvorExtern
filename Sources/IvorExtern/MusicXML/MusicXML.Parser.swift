// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation

private import IvorMXL
private import XestiTools

extension MusicXML {

    // MARK: Internal Nested Types

    internal struct Parser {
    }
}

// MARK: -

extension MusicXML.Parser {

    // MARK: Internal Instance Methods

    internal func parse(_ data: Data,
                        compressed: Bool,
                        warnings: WarningCollector = WarningCollector()) throws(MusicXML.Error) -> MusicXML.Document {
        do {
            let (document, diagnostics) = try MusicXML.BaseParser().parse(data,
                                                                          compressed: compressed)

            for diagnostic in diagnostics {
                if let kind = Self._warningKind(diagnostic) {
                    warnings.add(kind, workIndex: nil)
                }
            }

            return document
        } catch let error as any EnhancedError {
            throw MusicXML.Error.parseFailure(error)
        } catch {
            throw MusicXML.Error.parseFailure(nil)
        }
    }

    // MARK: Private Type Methods

    // The warning for a diagnostic, or `nil` for one that doesn't affect
    // the music. Chords and figured bass aren't imported, so repairing one
    // affects nothing; a program can decide the instrument.
    private static func _warningKind(_ diagnostic: MXLParser.Diagnostic) -> ExternWarning.Kind? {
        switch diagnostic {
        case .droppedElement("midi-program", _):
            .repairedContent

        case .defaultedVersion,
             .droppedAttribute,
             .droppedElement,
             .droppedZeroDuration,
             .malformedVersion,
             .repairedContainer,
             .replacedValue:
            nil

        case .ignoredAttribute,
             .ignoredElement:
            .lostContent
        }
    }
}

// MARK: - Sendable

extension MusicXML.Parser: Sendable {
}
