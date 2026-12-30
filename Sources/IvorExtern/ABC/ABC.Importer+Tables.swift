// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming

// The tables of a work, from the walk of the first of a tune's voices that becomes a part.
extension ABC.Importer {

    // MARK: Internal Type Methods

    // The key is work-wide, so, like the meter, it's read from the
    // first voice that becomes a part. A `K:` at or after the end of that
    // voice's music is dropped, except at time 0.
    internal static func makeKeyTable(_ context: ABC.Importer.Context?) -> KeyTable<ScoreTime> {
        guard let context
        else { return KeyTable<ScoreTime>() }

        let end = context.currentScoreTime

        return IvorExtern.makeKeyTable(context.keyEvents
            .filter { $0.scoreTime < end || $0.scoreTime == .zero }
            .map { (time: $0.scoreTime, key: $0.key) })
    }

    // The meter is work-wide, so it's read from the first voice that becomes
    // a part. A bar line at or after the end of that voice's music starts no
    // bar, so it's dropped (the bar line that closes the tune would otherwise
    // make a short last bar a restart), except at time 0, where it still
    // states the meter. A tune with no `M:` field has no meter.
    internal static func makeMeterTable(_ context: ABC.Importer.Context?) -> MeterTable {
        guard let context
        else { return MeterTable() }

        let end = context.currentScoreTime

        return IvorExtern.makeMeterTable(context.barlines.filter { $0.scoreTime < end || $0.scoreTime == .zero })
    }
}
