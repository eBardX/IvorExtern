// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMIDI

private import IvorGeneralMIDI

// MARK: Internal Functions

// The General MIDI Level 1 name of a program: what an importer calls an instrument its file
// gives a program but no name.
internal func generalMIDIName(_ program: MIDIProgram) -> String {
    GM1Instrument(program: program).name
}
