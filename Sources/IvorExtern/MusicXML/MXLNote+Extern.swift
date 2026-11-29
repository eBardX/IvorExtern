// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

extension MXLNote {

    // MARK: Internal Instance Methods

    // This note written in `voice` on `staff`, sounding `instrument`, where
    // each is given; anything left `nil` is kept as it is.
    internal func placed(voice: MXLVoice?,
                         staff: MXLStaff?,
                         instrument: MXLInstrument?) -> Self {
        Self(id: id,
             content: content,
             instrument: instrument.map { [$0] } ?? self.instrument,
             footnote: footnote,
             level: level,
             voice: voice ?? self.voice,
             kind: kind,
             dot: dot,
             accidental: accidental,
             timeModification: timeModification,
             stem: stem,
             notehead: notehead,
             noteheadText: noteheadText,
             staff: staff ?? self.staff,
             beam: beam,
             notations: notations,
             lyric: lyric,
             play: play,
             listen: listen,
             xPosition: xPosition,
             font: font,
             color: color,
             printout: printout,
             printsLeger: printsLeger,
             dynamics: dynamics,
             endDynamics: endDynamics,
             attack: attack,
             release: release,
             timeOnly: timeOnly,
             isPizzicato: isPizzicato)
    }
}
