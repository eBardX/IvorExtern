// © 2026 John Gary Pusey (see LICENSE.md)

public import IvorInstrument
public import IvorModel

/// Options that adjust how an ``ImportFileFormat`` reads works.
///
/// The defaults (``default``) read a file just as an import without options does. A format
/// ignores any option it doesn’t use; ``ImportFileFormat/supportedOptions`` lists the ones it
/// does. An on-or-off option left `nil` takes the format’s own default
/// (``ImportFileFormat/defaultValue(for:)``).
public struct ImportOptions {

    // MARK: Public Initializers

    /// Creates import options.
    ///
    /// - Parameter pedalSimplification:        How to simplify each imported pedal table, or
    ///                                         `nil` to keep the tables as read.
    /// - Parameter strandsFromVoices:          Whether each notated voice becomes a strand of
    ///                                         its own, or `nil` for the format’s default.
    /// - Parameter joinBracedParts:            Whether parts braced together become one part,
    ///                                         or `nil` for the format’s default.
    /// - Parameter joinTracksSharingChannel:   Whether the tracks that play on one MIDI channel
    ///                                         become one part, or `nil` for the format’s
    ///                                         default.
    /// - Parameter dropEmptyStavesAndVoices:   Whether staves and voices with no notes are
    ///                                         dropped, or `nil` for the format’s default.
    public init(pedalSimplification: Pedal.SimplifyMode? = nil,
                strandsFromVoices: Bool? = nil,
                joinBracedParts: Bool? = nil,
                joinTracksSharingChannel: Bool? = nil,
                dropEmptyStavesAndVoices: Bool? = nil) {
        self.dropEmptyStavesAndVoices = dropEmptyStavesAndVoices
        self.joinBracedParts = joinBracedParts
        self.joinTracksSharingChannel = joinTracksSharingChannel
        self.pedalSimplification = pedalSimplification
        self.strandsFromVoices = strandsFromVoices
    }

    // MARK: Public Instance Properties

    /// A Boolean value indicating whether a staff or voice with no notes is dropped, rather
    /// than kept as an empty strand (which keeps the layout through a round trip), or `nil` for
    /// the format’s default.
    ///
    /// Every format’s default is off.
    public var dropEmptyStavesAndVoices: Bool?

    /// A Boolean value indicating whether parts that the file braces together — a piano
    /// written as two parts, say — become one part, each braced part’s strands becoming the
    /// joined part’s, or `nil` for the format’s default.
    ///
    /// A brace doesn’t always mean one performer, so MusicXML’s default is off; ABC’s and
    /// Guido’s is on.
    public var joinBracedParts: Bool?

    /// A Boolean value indicating whether the tracks that play on one MIDI channel become one
    /// part, a strand per track, or `nil` for the format’s default.
    ///
    /// MIDI’s default is on.
    public var joinTracksSharingChannel: Bool?

    /// The way to simplify each imported pedal table, with
    /// ``/IvorModel/PedalTable/simplify(_:)``, or `nil` to keep the tables as read.
    ///
    /// The default is `nil`.
    public var pedalSimplification: Pedal.SimplifyMode?

    /// A Boolean value indicating whether each notated voice becomes a strand of its own,
    /// whatever the staves, or `nil` for the format’s default.
    ///
    /// By default, a part written on several staves gets a strand per staff, each voice going
    /// to the staff most of its notes are on; with this on, a fugue’s voices stay separate
    /// lines even as they cross staves. Every format’s default is off.
    public var strandsFromVoices: Bool?
}

// MARK: -

extension ImportOptions {

    // MARK: Public Type Properties

    /// The default import options, which change nothing.
    public static let `default` = Self()

    // MARK: Internal Instance Methods

    //
    // Whether the on-or-off option `key` is on: its value here, or else `defaults`' (off if
    // that has none either).
    //
    internal func isOn(_ key: Key,
                       defaults: [Key: Bool]) -> Bool {
        let value: Bool? = switch key {
        case .dropEmptyStavesAndVoices:
            dropEmptyStavesAndVoices

        case .joinBracedParts:
            joinBracedParts

        case .joinTracksSharingChannel:
            joinTracksSharingChannel

        case .pedalSimplification:
            nil

        case .strandsFromVoices:
            strandsFromVoices
        }

        return value ?? defaults[key] ?? false
    }
}

// MARK: - Equatable

extension ImportOptions: Equatable {
}

// MARK: - Sendable

extension ImportOptions: Sendable {
}
