// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL
internal import XestiTools

// MARK: Internal Functions

// `beams` as `<beam>` elements, numbered from 1. MusicXML has eight at most.
internal func convertToMusicXMLBeams(_ beams: [ExportBeam]) -> [MXLBeam] {
    zip(1...8, beams).map { number, beam in
        let value: MXLBeamValue = switch beam {
        case .backwardHook:
            .backwardHook

        case .begin:
            .begin

        case .continue:
            .continue

        case .end:
            .end

        case .forwardHook:
            .forwardHook
        }

        return MXLBeam(value: value,
                       number: MXLBeamLevel(uintValue: UInt(number)).require())
    }
}
