// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorMIDI
import IvorModel
import IvorSMF
import IvorSMPTE
import Testing
import XestiTools

struct MIDIImporterVolumesTests {
    private let channel1 = MIDIChannel(1)
    private let channel2 = MIDIChannel(2)
}

// MARK: -

extension MIDIImporterVolumesTests {
    @Test
    func read_volume_allLoud_isLeveled() throws {
        let (balances, warnings) = try midiVolumeBalances([[midiVolume(channel1, 127)] + midiVolumeNote(channel1),
                                                           [midiVolume(channel2, 127)] + midiVolumeNote(channel2)])

        #expect(balances == [[0], [0]])
        #expect(warnings.isEmpty)
    }

    @Test
    func read_volume_lastBeforeTheFirstNoteCounts() throws {
        let (balances, warnings) = try midiVolumeBalances([[midiVolume(channel1, 50), midiVolume(channel1, 71, at: 240)]
                + midiVolumeNote(channel1, at: 240)])

        #expect(balances == [[-6]])
        #expect(warnings.isEmpty)
    }

    @Test
    func read_volume_laterChangesAreReportedOnce() throws {
        let fade = stride(from: UInt(90), to: 10, by: -10).enumerated().map { midiVolume(channel1, $1, at: 10 + UInt($0)) }
        let (balances, warnings) = try midiVolumeBalances([[midiVolume(channel1, 100)] + midiVolumeNote(channel1) + fade])

        #expect(balances == [[0]])
        #expect(warnings.map(\.kind) == [.ignoredVolumeChange])
        #expect(warnings.map(\.count) == [1])
    }

    @Test
    func read_volume_loudBesideUnset_lowersTheUnset() throws {
        let (balances, _) = try midiVolumeBalances([[midiVolume(channel1, 127)] + midiVolumeNote(channel1),
                                                    midiVolumeNote(channel2)])

        #expect(balances == [[0], [-4]])
    }

    @Test
    func read_volume_onAChannelWithNoNotes_isIgnored() throws {
        let (balances, _) = try midiVolumeBalances([[midiVolume(channel1, 71), midiVolume(channel2, 127)] + midiVolumeNote(channel1)])

        #expect(balances.contains([-6]))
    }

    @Test(arguments: [true, false])
    func read_volume_onAnotherTrackOfTheChannel_reachesEveryStrand(joinsTracks: Bool) throws {
        let (balances, _) = try midiVolumeBalances([[midiVolume(channel1, 71)] + midiVolumeNote(channel1),
                                                    midiVolumeNote(channel1)],
                                                   options: ImportOptions(joinTracksSharingChannel: joinsTracks))

        #expect(balances == (joinsTracks ? [[-6, -6]] : [[-6], [-6]]))
    }

    @Test
    func read_volume_repeatedValueIsNoChange() throws {
        let (_, warnings) = try midiVolumeBalances([[midiVolume(channel1, 71)] + midiVolumeNote(channel1) + [midiVolume(channel1, 71, at: 100)]])

        #expect(warnings.isEmpty)
    }

    @Test(arguments: [0, 20] as [UInt])
    func read_volume_tooLow_isClampedAndReported(volume: UInt) throws {
        let (balances, warnings) = try midiVolumeBalances([[midiVolume(channel1, volume)] + midiVolumeNote(channel1)])

        #expect(balances == [[-12]])
        #expect(warnings.map(\.kind) == [.clampedVolume])
    }

    @Test
    func read_volume_wallTime() throws {
        let timeCode = try #require(SMFTimeCode(frameRate: .fps25, ticksPerFrame: 40))
        let sequence = midiVolumeSequence([[midiVolume(channel1, 71)] + midiVolumeNote(channel1)],
                                          division: .timeCode(timeCode))
        let work = try MIDI.Importer().convert(sequence)

        guard case let .keyboardWall(parts, _) = work.content.cases
        else { Issue.record("Expected keyboardWall content"); return }

        #expect(parts.map { $0.strands.map(\.balance) } == [[-6]])
    }

    @Test(arguments: [(100, 0), (50, -12), (71, -6)])
    func read_volume_withNoProgramChange_givesTheBalance(volume: UInt,
                                                         balance: Int) throws {
        let (balances, warnings) = try midiVolumeBalances([[midiVolume(channel1, volume)] + midiVolumeNote(channel1)])

        #expect(balances == [[balance]])
        #expect(warnings.isEmpty)
    }
}
