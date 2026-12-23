// © 2025–2026 John Gary Pusey (see LICENSE.md)

private import IvorTiming
private import IvorTuning

extension FileFormat {

    // MARK: Internal Type Properties

    internal static let midi = Self(displayName: "Standard MIDI File",
                                    filenameExtensions: ["midi",        // preferred goes 1st
                                                         "mid",
                                                         "smf"],
                                    mimeTypes: ["audio/midi",           // preferred goes 1st
                                                "audio/x-midi"],
                                    pitchNotations: [.keyboard],
                                    timeBases: [.score,
                                                .wall])
}
