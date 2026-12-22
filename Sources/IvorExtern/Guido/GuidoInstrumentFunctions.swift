// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN

// MARK: Internal Functions

// An `\instrument` at the start of a voice. guidolib draws its name on top of the clef unless
// it's told to position it, which puts it beside the staff. There's only room for one there, so
// any other is transparent: it's still there to read back.
internal func makeGuidoStaffName(_ name: String,
                                 transp: String? = nil,
                                 midi: Int? = nil,
                                 isShown: Bool) -> GMNInstrument {
    GMNInstrument(name: name,
                  transp: transp,
                  autopos: isShown ? "on" : nil,
                  midi: midi,
                  appearance: GMNTag.Appearance(color: isShown ? nil : "0x00000000"))
}
