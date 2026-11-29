// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel
internal import IvorTiming
internal import IvorTuning

//
// The strands of a part that play on one channel, under the channel rule: the strands with
// neither an instrument table nor a dynamic map of their own share the part's channel, and
// every other strand with notes gets a channel of its own. An empty strand with a table of
// its own plays nothing, so it gets none. A strand's balance needs no channel of its own,
// since it changes only its notes' velocities. (An assignment that names a channel can still move
// any of a group's instruments elsewhere.)
//
// A part's groups are in score order of their first strands. A part none of whose strands
// would get a channel still gets one group, of no strands, following the part's tables, so
// that every part has a channel for its pan and pedals.
//
internal struct ChannelGroup<TimeType: TimeProtocol, PitchType: PitchProtocol> {

    // MARK: Internal Initializers

    internal init(part: Part<TimeType, PitchType>,
                  strandIndices: [Int]) {
        var noteTable = NoteTable<TimeType, PitchType>()
        var strandOfNote: [NoteID: Int] = [:]

        for index in strandIndices {
            let strand = part.strands[index]

            noteTable.merge(with: strand.noteTable)

            for note in strand.noteTable {
                strandOfNote[note.noteID] = index
            }
        }

        let first = strandIndices.first.map { part.strands[$0] }

        self.balances = part.strands.map(\.balance)
        self.dynamicMap = first.map { part.dynamicMap(for: $0) } ?? part.dynamicMap
        self.instrumentTable = first.map { part.instrumentTable(for: $0) } ?? part.instrumentTable
        self.noteTable = noteTable
        self.strandIndices = strandIndices
        self.strandOfNote = strandOfNote
    }

    // MARK: Internal Instance Properties

    //
    // The dynamic map the group's notes follow: the part's for the shared group, a strand's
    // own (or the part's, if it has only its own instrument table) for a strand on its own.
    //
    internal let dynamicMap: DynamicMap<TimeType>

    //
    // The instrument table the group's notes follow, as `dynamicMap` is chosen.
    //
    internal let instrumentTable: InstrumentTable<TimeType>

    //
    // Every note of the group's strands, in time order.
    //
    internal let noteTable: NoteTable<TimeType, PitchType>

    //
    // The positions of the group's strands in their part, in score order.
    //
    internal let strandIndices: [Int]

    // MARK: Private Instance Properties

    private let balances: [Int]
    private let strandOfNote: [NoteID: Int]
}

// MARK: -

extension ChannelGroup {

    // MARK: Internal Type Methods

    //
    // `part`'s strands, grouped by the channel rule (see the type's comment).
    //
    internal static func groups(of part: Part<TimeType, PitchType>) -> [Self] {
        var sharedIndices: [Int] = []
        var groupIndices: [[Int]] = []

        for (index, strand) in part.strands.enumerated() {
            if strand.dynamicMap == nil, strand.instrumentTable == nil {
                if sharedIndices.isEmpty {
                    groupIndices.append([])     // the shared group's place, in score order
                }

                sharedIndices.append(index)
            } else if !strand.noteTable.isEmpty {
                groupIndices.append([index])
            }
        }

        if groupIndices.isEmpty {
            return [Self(part: part, strandIndices: [])]
        }

        return groupIndices.map { Self(part: part, strandIndices: $0.isEmpty ? sharedIndices : $0) }
    }

    // MARK: Internal Instance Methods

    //
    // The balance of the strand that holds the note with `noteID`, or `0` if no strand of the
    // group holds it.
    //
    internal func balance(of noteID: NoteID) -> Int {
        strandIndex(of: noteID).map { balances[$0] } ?? 0
    }

    //
    // The position in its part of the strand that holds the note with `noteID`.
    //
    internal func strandIndex(of noteID: NoteID) -> Int? {
        strandOfNote[noteID]
    }
}

// MARK: - Sendable

extension ChannelGroup: Sendable {
}
