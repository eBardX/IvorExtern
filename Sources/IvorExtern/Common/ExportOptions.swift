// © 2026 John Gary Pusey (see LICENSE.md)

public import IvorModel

/// Options that adjust how an ``ExportFileFormat`` writes works.
///
/// The defaults (``default``) write a file just as an export without options does. A format
/// ignores any option it doesn’t use; ``ExportFileFormat/supportedOptions`` lists the ones it
/// does.
public struct ExportOptions {

    // MARK: Public Initializers

    /// Creates export options.
    ///
    /// - Parameter beamsEighthsInPairs:    Whether a format that writes notation joins plain
    ///                                     eighths a quarter at a time. Defaults to `false`.
    /// - Parameter fermataMode:            How a format that writes sound renders fermata holds
    ///                                     and caesura pauses. Defaults to
    ///                                     ``/IvorModel/RenderingOptions/FermataMode/tempoChanges``.
    /// - Parameter midi:                   The options for exporting a Standard MIDI File.
    public init(beamsEighthsInPairs: Bool = false,
                fermataMode: RenderingOptions.FermataMode = .tempoChanges,
                midi: MIDIExportOptions = MIDIExportOptions()) {
        self.beamsEighthsInPairs = beamsEighthsInPairs
        self.fermataMode = fermataMode
        self.midi = midi
    }

    // MARK: Public Instance Properties

    /// A Boolean value indicating whether a format that writes notation — MusicXML or ABC —
    /// joins plain eighths a quarter at a time, in pairs, as many vocal scores do.
    ///
    /// By default (`false`), plain eighths are joined across a half bar of an even number of
    /// quarters, a bar of three, or a beat of up to three quarters, so 4/4 is written in fours
    /// and 3/4 in sixes. Beats that aren’t whole quarters, such as 6/8’s or 7/8’s, keep their
    /// groupings either way, and so do shorter notes.
    public var beamsEighthsInPairs: Bool

    /// The way a format that writes sound — a Standard MIDI File or a JohnnySonic score —
    /// renders fermata holds and caesura pauses (see ``/IvorModel/Work/rendered(options:)``).
    ///
    /// The default, ``/IvorModel/RenderingOptions/FermataMode/tempoChanges``, slows the tempo
    /// over each held span, which keeps the bar grid.
    public var fermataMode: RenderingOptions.FermataMode

    /// The options for exporting a Standard MIDI File.
    public var midi: MIDIExportOptions
}

// MARK: -

extension ExportOptions {

    // MARK: Public Type Properties

    /// The default export options, which change nothing.
    public static let `default` = Self()
}

// MARK: - Equatable

extension ExportOptions: Equatable {
}

// MARK: - Sendable

extension ExportOptions: Sendable {
}
