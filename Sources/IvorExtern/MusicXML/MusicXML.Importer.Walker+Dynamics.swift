// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL
internal import IvorTiming

private import IvorModel

extension MusicXML.Importer.Walker {

    // MARK: Internal Type Methods

    // `<wedge>` carries only a crescendo/diminuendo direction, so where one
    // starts and ends is left to `DynamicMapBuilder`; it's recorded at its
    // stop, with both its times known. `type="continue"` (formatting a wedge
    // across a system break) is a transparent pass-through — neither opens
    // nor closes anything — and a `type="stop"` with no matching open, or one
    // that closes at the very beat it opened, is silently skipped: there is
    // nothing to ramp across. One that an `<offset>` moves to where it opened
    // stops where it's written instead.
    internal static func handleWedge(_ wedge: MXLWedge,
                                     at scoreTime: ScoreTime,
                                     writtenAt writtenTime: ScoreTime,
                                     staff: UInt?,
                                     _ context: inout MusicXML.Importer.Context) {
        switch wedge.kind {
        case .continue:
            break

        case .crescendo,
             .diminuendo:
            context.pendingWedges[wedge.number] = MusicXML.Importer.PendingWedge(kind: wedge.kind,
                                                                                 scoreTime: scoreTime,
                                                                                 staff: staff)

        case .stop:
            guard let pending = context.pendingWedges.removeValue(forKey: wedge.number)
            else { return }

            let end = scoreTime > pending.scoreTime ? scoreTime : writtenTime

            guard end > pending.scoreTime
            else { return }

            context.directionDynamicEvents.append(DynamicEvent(scoreTime: pending.scoreTime,
                                                               kind: .hairpin(direction: pending.kind == .crescendo ? .crescendo : .diminuendo,
                                                                              end: end),
                                                               staff: pending.staff))
        }
    }

    // A `<sound>`'s own `dynamics` — a MIDI-style playback hint, like the
    // note-level `dynamics` voices are preferred by elsewhere — takes
    // priority over the same direction's visual-only `<dynamics>` mark. The
    // mark's text is kept unless it's just the name of the level (as it isn't
    // for `p` played at some other level, or for `fp`), so that it can be
    // written again.
    internal static func recordDynamics(_ direction: MXLDirection,
                                        at scoreTime: ScoreTime,
                                        staff: UInt?,
                                        _ context: inout MusicXML.Importer.Context) {
        let kind: DynamicEvent.Kind

        if let dynamic = direction.sound.flatMap(convertToDynamic) ?? convertToDynamic(direction) {
            let text = notatedDynamicsText(direction)
            let isLevelName = text.map { convertToMusicXMLDynamics(mark: $0) } == convertToMusicXMLDynamics(dynamic)

            kind = .mark(dynamic, text: isLevelName ? nil : text)
        } else if let mark = dynamicMarkText(direction) {
            kind = .text(mark)
        } else {
            return
        }

        context.directionDynamicEvents.append(DynamicEvent(scoreTime: scoreTime, kind: kind, staff: staff))
    }

    internal static func recordWords(_ words: DynamicWords,
                                     at scoreTime: ScoreTime,
                                     staff: UInt?,
                                     _ context: inout MusicXML.Importer.Context) {
        if let level = words.level {
            context.directionDynamicEvents.append(DynamicEvent(scoreTime: scoreTime,
                                                               kind: .mark(level),
                                                               staff: staff))
        }

        context.directionDynamicEvents.append(DynamicEvent(scoreTime: scoreTime,
                                                           kind: .words(words.text, direction: words.direction),
                                                           staff: staff))
    }
}
