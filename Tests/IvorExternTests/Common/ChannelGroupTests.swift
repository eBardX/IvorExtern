// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct ChannelGroupTests {
}

// MARK: -

extension ChannelGroupTests {
    @Test
    func groups_emptyStrandWithItsOwnTable_getsNone() {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c4])),
                                  Strand(instrumentTable: violinTable())])

        #expect(ChannelGroup.groups(of: part).map(\.strandIndices) == [[0]])
    }

    @Test
    func groups_noStrandGetsAChannel_isOneEmptyGroupFollowingThePart() {
        var partDynamics = DynamicMap<ScoreTime>()

        partDynamics.insert(time: .zero, dynamic: .mf)

        let part = Part(name: "Violin",
                        strands: [Strand<ScoreTime, Pitch>(instrumentTable: violinTable())],
                        dynamicMap: partDynamics)
        let groups = ChannelGroup.groups(of: part)

        #expect(groups.map(\.strandIndices) == [[]])
        #expect(groups.first?.noteTable.isEmpty == true)
        #expect(groups.first?.dynamicMap.map(\.dynamic) == [.mf])
    }

    @Test
    func groups_sharedStrands_areOneGroup() {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5])),
                                  Strand(noteTable: quarterNotes([.c3]))])
        let groups = ChannelGroup.groups(of: part)

        #expect(groups.map(\.strandIndices) == [[0, 1]])
        #expect(groups.first?.noteTable.count == 2)
    }

    @Test
    func groups_strandWithItsOwnTable_getsItsOwnGroup_inScoreOrder() {
        let part = Part(name: "Duo",
                        strands: [Strand(noteTable: quarterNotes([.c5]), instrumentTable: violinTable()),
                                  Strand(noteTable: quarterNotes([.c4])),
                                  Strand(noteTable: quarterNotes([.c3]))])

        #expect(ChannelGroup.groups(of: part).map(\.strandIndices) == [[0], [1, 2]])
    }

    @Test
    func init_followsItsFirstStrandsTables() {
        var partDynamics = DynamicMap<ScoreTime>()
        var ownDynamics = DynamicMap<ScoreTime>()

        partDynamics.insert(time: .zero, dynamic: .f)
        ownDynamics.insert(time: .zero, dynamic: .p)

        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5])),
                                  Strand(noteTable: quarterNotes([.c3]), instrumentTable: violinTable(), dynamicMap: ownDynamics)],
                        dynamicMap: partDynamics)
        let shared = ChannelGroup(part: part, strandIndices: [0])
        let own = ChannelGroup(part: part, strandIndices: [1])

        #expect(shared.dynamicMap.map(\.dynamic) == [.f])
        #expect(shared.instrumentTable.isEmpty)
        #expect(own.dynamicMap.map(\.dynamic) == [.p])
        #expect(own.instrumentTable.map(\.instrumentID) == [instrumentID("Violin")])
    }

    @Test
    func init_mergesItsStrandsNotes() {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5, .d5])),
                                  Strand(noteTable: quarterNotes([.c3]))])
        let group = ChannelGroup(part: part, strandIndices: [0, 1])

        #expect(group.noteTable.map(\.startPitch).sorted() == [.c3, .c5, .d5])
        #expect(group.strandIndices == [0, 1])
    }

    @Test
    func strandIndex_noteInTheGroup_isItsStrand() throws {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5])),
                                  Strand(noteTable: quarterNotes([.c3]))])
        let group = ChannelGroup(part: part, strandIndices: [0, 1])
        let lower = try #require(part.strands[1].noteTable.first)

        #expect(group.strandIndex(of: lower.noteID) == 1)
    }

    @Test
    func strandIndex_noteNotInTheGroup_isNil() throws {
        let part = Part(name: "Piano",
                        strands: [Strand(noteTable: quarterNotes([.c5])),
                                  Strand(noteTable: quarterNotes([.c3]))])
        let group = ChannelGroup(part: part, strandIndices: [0])
        let lower = try #require(part.strands[1].noteTable.first)

        #expect(group.strandIndex(of: lower.noteID) == nil)
    }
}
