// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

// `&` overlays: further voices in a bar, each read back from the bar's
// start into a note table of its own (see `Context.switchOverlay(to:)`).
extension ABC.Importer.Walker {

    // MARK: Internal Instance Methods

    // An `&` starts the next overlay voice of the bar, back at the bar's
    // start: the notes before it are written first.
    internal func beginOverlay(_ context: inout ABC.Importer.Context) throws(ABC.Error) {
        try Self.attachToBarLine(&context, rhythm: rhythm)
        try commitPending(&context)

        if context.overlayIndex == 0 {
            context.overlayMainEnd = context.currentScoreTime
        }

        context.switchOverlay(to: context.overlayIndex + 1)
        context.currentScoreTime = context.barStart
        context.lastEvent = nil
    }

    // At a bar line (or the end), an overlay being read gives way to the
    // voice's own notes again, at the end of the bar they reached.
    internal func endOverlays(_ context: inout ABC.Importer.Context) throws(ABC.Error) {
        guard context.overlayIndex > 0
        else { return }

        try Self.attachToBarLine(&context, rhythm: rhythm)
        try commitPending(&context)

        context.switchOverlay(to: 0)
        context.currentScoreTime = context.overlayMainEnd ?? context.currentScoreTime
        context.overlayMainEnd = nil
    }
}
