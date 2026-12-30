// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL
internal import XestiTools

// MARK: Internal Functions

// A note's `<beam>`s, from the first; none if they skip a number.
internal func convertToExportBeams(_ beams: [MXLBeam]) -> [ExportBeam] {
    let beams = beams.sorted { $0.number.uintValue < $1.number.uintValue }

    guard zip(1..., beams).allSatisfy({ $0 == $1.number.uintValue })
    else { return [] }

    return beams.map { beam in
        switch beam.value {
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
    }
}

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
