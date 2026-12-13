// © 2026 John Gary Pusey (see LICENSE.md)

public import IvorMIDI
public import IvorTuning

private import XestiTools

extension MIDIDeviceTuning {

    // MARK: Public Initializers

    /// Creates a `MIDIDeviceTuning` instance that tunes each key as the provided converter does,
    /// for sending a work’s tuning to a device with a tuning table.
    ///
    /// A key the converter leaves unmapped is `MIDITuningFrequency.noChange`, so a
    /// device keeps its own tuning of it. A frequency outside the range of the MIDI Tuning
    /// format, about 8.1758–13,289.66 Hz, is clamped to it.
    ///
    /// - Parameter converter:  The converter from keys to frequencies, such as a
    ///                         `KeyboardToAbsolutePitchConverter`.
    /// - Parameter name:       The name of the tuning, or `nil` if it has none. Defaults to
    ///                         `nil`.
    public init<Converter: PitchConverter>(converter: Converter,
                                           name: String? = nil) where Converter.FromPitchType == NoteNumber,
                                                                      Converter.ToPitchType == Frequency {
        let frequencies = (UInt(0)...127).map { key in
            NoteNumber(uintValue: key)
                .flatMap { converter.convert($0) }
                .map { Self._clampedFrequency(hertz: $0.doubleValue) } ?? .noChange
        }

        self = Self(frequencies: frequencies, name: name).require()
    }

    // MARK: Private Type Methods

    private static func _clampedFrequency(hertz: Double) -> MIDITuningFrequency {
        if let frequency = MIDITuningFrequency(hertz: hertz) {
            return frequency
        }

        return MIDITuningFrequency(uintValue: hertz < 440 ? 0 : 2_097_150).require()
    }
}
