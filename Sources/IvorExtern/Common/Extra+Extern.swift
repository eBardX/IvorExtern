// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import XestiTools

extension Extra {

    // MARK: Internal Type Properties

    //
    // Two stand-ins for `Extra.harmonic` that say which pitch the note is at, used only while a
    // MusicXML file is read or written: the sounding one, on a note as read, and the string's, on a
    // harp's note to be written (see `Work.settlingHarmonics()` and `Work.statingHarpHarmonics()`).
    //
    internal static let harmonicAtSoundingPitch = Self(name: "harmonicAtSoundingPitch")
    internal static let harmonicAtStringPitch = Self(name: "harmonicAtStringPitch")

    // MARK: Internal Instance Properties

    internal var isAnyHarmonic: Bool {
        [Self.harmonic.name, Self.harmonicAtSoundingPitch.name, Self.harmonicAtStringPitch.name].contains(name)
    }
}
