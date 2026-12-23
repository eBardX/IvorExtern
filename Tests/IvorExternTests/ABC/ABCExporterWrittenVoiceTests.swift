// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct ABCExporterWrittenVoiceTests {
}

// MARK: -

extension ABCExporterWrittenVoiceTests {
    @Test
    func firstKey_noKeyAtTimeZero_isNil() throws {
        let work = try transposingWork([(0, .violin)], keys: [(1, 2)], pitches: [.c4])
        let voice = try writtenVoice(work)

        #expect(voice.firstKey == nil)
    }

    @Test
    func init_midVoiceChange_writesALaterTranspose() throws {
        let work = try transposingWork([(0, .clarinetInBFlat), (1, .violin)], keys: [(0, 0)], pitches: [.c4])
        let voice = try writtenVoice(work)

        #expect(voice.firstTranspose == -2)
        #expect(voice.laterTransposes == [ScoreTime.zero + .quarter * Number(4): 0])
        #expect(keySummary(voice.keyTable) == ["0 F# C#", "1 (no accidentals)"])
    }

    @Test
    func init_nonTransposing_keepsTheConcertKeys() throws {
        let work = try transposingWork([(0, .violin)], keys: [(0, 3)], pitches: [.c4])
        let concertKeys = try #require(work.scoreKeyTable)
        let voice = try writtenVoice(work)

        #expect(voice.firstTranspose == nil)
        #expect(voice.laterTransposes.isEmpty)
        #expect(keySummary(voice.keyTable) == keySummary(concertKeys))
        #expect(voice.firstKey == concertKeys.first?.key)
    }

    @Test
    func init_transposing_writesTheWrittenKey() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [(0, 0)], pitches: [.c4])
        let voice = try writtenVoice(work)

        #expect(voice.firstTranspose == -2)
        #expect(voice.laterTransposes.isEmpty)
        #expect(keySummary(voice.keyTable) == ["0 F# C#"])
        #expect(voice.part.mergedNoteTable.map(\.startPitch) == [.d4])
    }

    @Test
    func init_transposingWithNoKey_writesTheKeyCMajorWritesAs() throws {
        let work = try transposingWork([(0, .clarinetInBFlat)], keys: [], pitches: [.c4])
        let voice = try writtenVoice(work)

        #expect(keySummary(voice.keyTable) == ["0 F# C#"])
        #expect(voice.firstKey == voice.keyTable.first?.key)
    }
}
