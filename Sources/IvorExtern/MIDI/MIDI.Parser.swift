// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation

private import IvorSMF
private import XestiTools

extension MIDI {

    // MARK: Internal Nested Types

    internal struct Parser {
    }
}

// MARK: -

extension MIDI.Parser {

    // MARK: Internal Instance Methods

    internal func parse(_ data: Data,
                        warnings: WarningCollector = WarningCollector()) throws(MIDI.Error) -> MIDI.Sequence {
        do {
            let (sequence, diagnostics) = try MIDI.BaseParser().parse(data)

            for diagnostic in diagnostics {
                if let kind = Self._warningKind(diagnostic) {
                    warnings.add(kind, workIndex: nil)
                }
            }

            return sequence
        } catch let error as any EnhancedError {
            throw MIDI.Error.parseFailure(error)
        } catch {
            throw MIDI.Error.parseFailure(nil)
        }
    }

    // MARK: Private Type Methods

    // The warning for a diagnostic, or `nil` for one that doesn't affect
    // the music: the MIDI
    // file specification says to ignore a chunk of an unknown type.
    private static func _warningKind(_ diagnostic: SMFParser.Diagnostic) -> ExternWarning.Kind? {
        switch diagnostic {
        case .chunkLengthClamped,
             .trackCountMismatch,
             .unknownFormatReadAsFormat1,
             .variableLengthQuantityClamped:
            .repairedContent

        case .dataAfterEndOfTrackSkipped,
             .invalidChunkTypeSkipped,
             .metaEventLengthInvalid,
             .truncatedEventSkipped:
            .lostContent

        case .metaEventLengthClamped,
             .strayRealTimeByteSkipped,
             .unrecognizedChunkSkipped:
            nil
        }
    }
}

// MARK: - Sendable

extension MIDI.Parser: Sendable {
}
