// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing

struct ChannelRealizationFunctionsTests {
}

// MARK: -

extension ChannelRealizationFunctionsTests {
    @Test
    func addingChannelRealization_channel_addsANamedRealization() throws {
        let flute = instrumentID("Flute", program: 74)
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero, instrumentID: flute)

        let part = Part(name: "Flute",
                        noteTable: quarterNotes([.c5]),
                        instrumentTable: instrumentTable,
                        extras: channelExtras(3))
        let work = addingChannelRealization(standardScoreWork(parts: [part]), name: "Song")
        let realization = try #require(work.realizations.last)
        let assignment = realization[work.partIDs[0]][instrumentID: flute]

        #expect(work.realizations.map(\.name) == [Work.defaultRealizationName, "Song"])
        #expect(assignment?.channel == 3)
        #expect(assignment?.patch.kind == .generalMIDI1(program: 74))
    }

    @Test
    func addingChannelRealization_everyContent_addsTheRealization() {
        let extras = channelExtras(3)
        let contents: [Work.Content] = [.absoluteScore([Part(name: "A", extras: extras)], TempoMap(), MeterTable(), KeyTable()),
                                        .absoluteWall([Part(name: "B", extras: extras)], KeyTable()),
                                        .keyboardScore([Part(name: "C", extras: extras)], TempoMap(), MeterTable(), KeyTable()),
                                        .keyboardWall([Part(name: "D", extras: extras)], KeyTable()),
                                        .standardScore([Part(name: "E", extras: extras)], TempoMap(), MeterTable(), KeyTable()),
                                        .standardWall([Part(name: "F", extras: extras)], KeyTable())]

        for content in contents {
            let work = addingChannelRealization(Work(content: content), name: "Song")

            #expect(work.realizations.map(\.name) == [Work.defaultRealizationName, "Song"])
        }
    }

    @Test
    func addingChannelRealization_noChannels_returnsTheWorkUnchanged() {
        let part = Part(name: "Melody", noteTable: quarterNotes([.c4]))
        let work = addingChannelRealization(standardScoreWork(parts: [part]), name: "Song")

        #expect(work.realizations.map(\.name) == [Work.defaultRealizationName])
    }

    @Test
    func addingChannelRealization_noProgram_assignsProgramOne() throws {
        let wobble = instrumentID("Wobble")
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero, instrumentID: wobble)

        let part = Part(name: "Wobble",
                        noteTable: quarterNotes([.c4]),
                        instrumentTable: instrumentTable,
                        extras: channelExtras(7))
        let work = addingChannelRealization(standardScoreWork(parts: [part]), name: "Song")
        let realization = try #require(work.realizations.last)

        #expect(realization[work.partIDs[0]][instrumentID: wobble]?.patch.kind == .generalMIDI1(program: 1))
    }

    @Test
    func addingChannelRealization_partWithoutChannel_getsNoAssignments() throws {
        let flute = instrumentID("Flute", program: 74)
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero, instrumentID: flute)

        let withChannel = Part(name: "Flute",
                               noteTable: quarterNotes([.c5]),
                               instrumentTable: instrumentTable,
                               extras: channelExtras(3))
        let withoutChannel = Part(name: "Flute 2",
                                  noteTable: quarterNotes([.a4]),
                                  instrumentTable: instrumentTable)
        let work = addingChannelRealization(standardScoreWork(parts: [withChannel, withoutChannel]), name: "Song")
        let realization = try #require(work.realizations.last)

        #expect(realization[work.partIDs[0]][instrumentID: flute]?.channel == 3)
        #expect(realization[work.partIDs[1]].isEmpty)
    }

    @Test
    func addingChannelRealization_programAndBank_assignsACustomPatch() throws {
        let pad = instrumentID("Pad", program: 89, bank: 2)
        var instrumentTable = InstrumentTable<ScoreTime>()

        instrumentTable.insert(time: .zero, instrumentID: pad)

        let part = Part(name: "Pad",
                        noteTable: quarterNotes([.c4]),
                        instrumentTable: instrumentTable,
                        extras: channelExtras(5))
        let work = addingChannelRealization(standardScoreWork(parts: [part]), name: "Song")
        let realization = try #require(work.realizations.last)

        #expect(realization[work.partIDs[0]][instrumentID: pad]?.patch.kind == .custom(program: 89, bank: 2, name: nil))
    }
}
