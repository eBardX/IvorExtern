// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorInstrument
import IvorMIDI
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers
import XestiTools

// swiftlint:disable file_length

struct WorkPerformanceTests {
}

// MARK: -

extension WorkPerformanceTests {
    @Test
    func channelOutputs_channelGoesWhereItsFirstPartGoes() throws {
        let performance = try #require(WorkPerformance(work: makeKeyboardWallWork(Array(repeating: [(0, 1, 60)],
                                                                                        count: 16))))
        let outputs = performance.channelOutputs(forPartOutputs: Array(1...16))

        #expect(performance.partChannels.map(\.uintValue) == [1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 1])
        #expect(outputs == [1, 2, 3, 4, 5, 6, 7, 8, 9, nil, 10, 11, 12, 13, 14, 15])
    }

    @Test
    func channelOutputs_partOnSeveralChannels_takesThemAll() throws {
        let part = makeTwoInstrumentPart()
        let vanilla = try patchAssignment(.generalMIDI1(program: 20),
                                          channel: 3)
        let chocolate = try patchAssignment(.generalMIDI1(program: 41),
                                            channel: 4)
        let realization = Realization(partTables: [part.partID: PatchTable([vanillaID: vanilla,
                                                                            chocolateID: chocolate])])
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       realization: realization))
        let outputs = performance.channelOutputs(forPartOutputs: ["Synth"])

        #expect(performance.partChannelSets.map { $0.map(\.uintValue) } == [[3, 4]])
        #expect(outputs.enumerated().compactMap { $1 == nil ? nil : $0 + 1 } == [3, 4])
    }

    @Test
    func event_sameTime_ordersOffsBanksProgramsPansExpressionPedalsOns() {
        let time = makeWallTime(1)
        let ordered: [MIDIChannelMessage] = [.noteOff(1, 60, 0),
                                             .controlChange(1, .bankSelectMSB, 121),
                                             .controlChange(1, .bankSelectLSB, 1),
                                             .programChange(1, 20),
                                             .controlChange(1, .panMSB, 64),
                                             .controlChange(1, .panLSB, 8),
                                             .controlChange(1, .expressionControllerMSB, 100),
                                             .controlChange(1, .expressionControllerLSB, 3),
                                             .controlChange(1, .sustain, 0),
                                             .controlChange(1, .channelVolumeMSB, 90),
                                             .noteOn(1, 60, 100)]
        let events = ordered.reversed().map { WorkPerformance.Event(time: time, message: $0) }

        #expect(events.sorted().map(\.message) == ordered)
        #expect(WorkPerformance.Event(time: .zero, message: .noteOn(1, 60, 100))
            < WorkPerformance.Event(time: time, message: .noteOff(1, 60, 0)))
    }

    @Test
    func events_assignment_overridesGeneralMIDIName() throws {
        let part = Part<WallTime, NoteNumber>(name: "Part 1")
        let realization = try Realization(defaults: PatchTable([vanillaID: patchAssignment(.generalMIDI1(program: 20))]))
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       realization: realization))

        #expect(messagesWithoutExpression(performance) == [.programChange(1, 20),
                                                           .controlChange(1, .panMSB, 64)])
    }

    @Test
    func events_assignment_winsOverDefaultProgram() throws {
        let flute = instrumentID("Flute 1", program: 74)
        let realization = try Realization(defaults: PatchTable([flute: patchAssignment(.generalMIDI1(program: 20))]))
        let performance = try makeInstrumentPerformance([(.zero, flute)], realization: realization)

        #expect(programNumbers(performance) == [20])
    }

    @Test
    func events_assignmentChannels_sendEveryPatchAtStart() throws {
        let part = makeTwoInstrumentPart()
        let vanilla = try patchAssignment(.generalMIDI1(program: 20),
                                          channel: 3)
        let chocolate = try patchAssignment(.generalMIDI1(program: 41),
                                            channel: 4)
        let realization = Realization(partTables: [part.partID: PatchTable([vanillaID: vanilla,
                                                                            chocolateID: chocolate])])
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       realization: realization))
        let programs = performance.events.filter {
            if case .programChange = $0.message { true } else { false }
        }
        let noteOns = performance.events.compactMap { event -> UInt? in
            guard case .noteOn = event.message
            else { return nil }

            return event.message.channel.uintValue
        }

        #expect(Set(programs.map(\.time)) == [.zero])
        #expect(Set(programs.map(\.message)) == [.programChange(3, 20), .programChange(4, 41)])
        #expect(noteOns == [3, 4])
    }

    @Test
    func events_backToBackNotes_releaseBeforeRetriggering() throws {
        let performance = try #require(WorkPerformance(work: makeKeyboardWallWork([[(0, 1, 60), (1, 1, 60)]])))
        let atOne = performance.events.filter { $0.time == makeWallTime(1) }.map(\.message)

        #expect(atOne == [.noteOff(1, 60, 0), .noteOn(1, 60, 64)])
    }

    //
    // 29.381986 + 1.304348 in seconds is a hair over 30.686334, but the release is exact.
    //
    @Test
    func events_backToBackNotes_releaseBeforeRetriggeringDespiteRounding() throws {
        let performance = try #require(WorkPerformance(work: makeKeyboardWallWork([[(29.381986, 1.304348, 78),
                                                                                    (30.686334, 0.652174, 78)]])))
        let notes = performance.events.map(\.message).filter(isNoteMessage)

        #expect(notes == [.noteOn(1, 78, 64),
                          .noteOff(1, 78, 0),
                          .noteOn(1, 78, 64),
                          .noteOff(1, 78, 0)])
    }

    @Test
    func events_balance_scalesAnExactVelocityAndKeepsTo1Through127() throws {
        var notes = wallNotes([(0, 1, 60), (1, 1, 62)])

        for (note, velocity) in zip(notes.map(\.noteID), [77, 120]) {
            notes.updateExtras(noteID: note,
                               extras: Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(velocity)])]))
        }

        let quieter = Part(name: "Quieter", strands: [Strand(noteTable: notes, balance: -6)])
        let louder = Part(name: "Louder", strands: [Strand(noteTable: notes, balance: 12)])

        #expect(try noteOnVelocities(#require(WorkPerformance(work: Work(content: .keyboardWall([quieter], KeyTable()),
                                                                         instruments: testInstruments(),
                                                                         defaultInstrumentID: vanillaID)))) == [55, 85])
        #expect(try noteOnVelocities(#require(WorkPerformance(work: Work(content: .keyboardWall([louder], KeyTable()),
                                                                         instruments: testInstruments(),
                                                                         defaultInstrumentID: vanillaID)))) == [127, 127])
    }

    @Test
    func events_balance_scalesEachStrandsVelocitiesOnASharedChannel() throws {
        var piano = Part(name: "Piano",
                         strands: [Strand(name: "RH", noteTable: wallNotes([(0, 1, 72)]), balance: 6),
                                   Strand(name: "LH", noteTable: wallNotes([(0, 1, 48)]), balance: -12)])

        piano.dynamicMap.insert(time: .zero, dynamic: .mf)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([piano], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let velocities = Dictionary(uniqueKeysWithValues: performance.events.compactMap { event -> (UInt, UInt)? in
            guard case let .noteOn(_, key, velocity) = event.message
            else { return nil }

            return (key.uintValue, velocity.uintValue)
        })

        //
        // mf is 0.6, so 76 out of 127; +6 dB is ×10^(6/40) ≈ 1.41, and -12 dB ≈ ×0.5.
        //
        #expect(noteOnChannels(performance) == [1, 1])
        #expect(velocities == [72: 107, 48: 38])
    }

    @Test
    func events_customBank_splitsIntoMSBAndLSB() throws {
        let part = Part<WallTime, NoteNumber>(name: "Part 1")
        let assignment = try patchAssignment(.custom(program: 5,
                                                     bank: 15_489,
                                                     name: nil))
        let realization = Realization(defaults: PatchTable([vanillaID: assignment]))
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       realization: realization))
        let expected: [MIDIChannelMessage] = [.controlChange(1, .bankSelectMSB, 121),
                                              .controlChange(1, .bankSelectLSB, 1),
                                              .programChange(1, 5),
                                              .controlChange(1, .panMSB, 64)]

        #expect(messagesWithoutExpression(performance) == expected)
    }

    @Test
    func events_defaultProgram_winsOverName() throws {
        let performance = try makeInstrumentPerformance([(.zero, instrumentID("Church Organ", program: 74))])

        #expect(programNumbers(performance) == [74])
    }

    @Test
    func events_defaultProgramWithBank_selectsTheBankFirst() throws {
        let performance = try makeInstrumentPerformance([(.zero, instrumentID("Strings 1", program: 49, bank: 130))])
        let messages = performance.events.map(\.message).filter {
            switch $0 {
            case .controlChange(_, .bankSelectLSB, _),
                 .controlChange(_, .bankSelectMSB, _),
                 .programChange:
                true

            default:
                false
            }
        }

        #expect(messages == [.controlChange(1, .bankSelectMSB, 1),
                             .controlChange(1, .bankSelectLSB, 2),
                             .programChange(1, 49)])
    }

    @Test
    func events_durationIncludesAPedalUpAfterTheLastNote() throws {
        var parts = makeKeyboardWallParts([[(0, 1, 60)]])

        parts[0].pedals[.sustain] = wallSustainTable([(0, .down), (3, .up)])

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(performance.duration == makeWallTime(3))
    }

    @Test
    func events_dynamicRamp_risesNoteByNote() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 0.05, 60), (2, 0.05, 62), (4, 0.05, 64)]]).first)

        part.dynamicMap.insert(time: .zero, dynamic: .pp)
        part.dynamicMap.insert(time: makeWallTime(4), dynamic: .ff)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        //
        // pp is 0.3 and ff 0.8, so halfway is √(0.3 · 0.8), or 0.49: 38, 62 and 102 out of 127. No note lasts long enough to drift.
        //
        #expect(noteOnVelocities(performance) == [38, 62, 102])
        #expect(expressionValues(performance).map(\.value) == [127])
    }

    @Test
    func events_eachPartOnItsOwnChannel_skippingPercussion() throws {
        let performance = try #require(WorkPerformance(work: makeKeyboardWallWork(Array(repeating: [(0, 1, 60)],
                                                                                        count: 16))))
        let channels = performance.events.compactMap { event -> UInt? in
            guard case .noteOn = event.message
            else { return nil }

            return event.message.channel.uintValue
        }

        #expect(channels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 1])
    }

    @Test
    func events_emptyTable_playsTheDefaultsAssignment() throws {
        let realization = try Realization(defaults: PatchTable([vanillaID: patchAssignment(.generalMIDI1(program: 20))]))
        let performance = try makeInstrumentPerformance([], realization: realization)

        #expect(programNumbers(performance) == [20])
    }

    @Test
    func events_emptyTable_playsTheDefaultsProgram() throws {
        let organ = instrumentID("House Organ", program: 20)
        let performance = try makeInstrumentPerformance([], defaultInstrumentID: organ)

        #expect(programNumbers(performance) == [20])
    }

    @Test
    func events_exactVelocity_winsForItsNote() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 1, 60), (1, 1, 62)]]).first)
        let second = try #require(part.mergedNoteTable.first { $0.attack == makeWallTime(1) })

        part.dynamicMap.insert(time: .zero, dynamic: .f)
        part.strandNoteTable.updateExtras(noteID: second.noteID,
                                          extras: Extras(elements: [Extra(name: Extra.attackVelocity.name, values: [.int(77)])]))

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(noteOnVelocities(performance) == [89, 77])
    }

    // Each starts within a step or two of silence, where rounding would be many decibels.
    @Test(arguments: [(0.0, 0, 89), (0.01, 0, 89), (0.015, 0, 89), (0.05, 0, 89), (0.0, -6, 63), (0.0, 6, 126)])
    func events_expressionCrescendoFromNearSilence_peaksAtTheWrittenLevel(level: Double,
                                                                          balance: Int,
                                                                          velocity: UInt) throws {
        var part = Part(name: "Held", strands: [Strand(noteTable: wallNotes([(0, 7, 60)]), balance: balance)])

        try part.dynamicMap.insert(time: .zero, dynamic: #require(Dynamic(numberValue: Number(level))))
        part.dynamicMap.insert(time: makeWallTime(6), dynamic: .f)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(expressionValues(performance).last?.value == 127)
        #expect(noteOnVelocities(performance) == [velocity])
    }

    @Test
    func events_expressionCrescendoOverHeldNote_risesToUnity() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 6, 60), (3, 1, 67)]]).first)

        part.dynamicMap.insert(time: .zero, dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(6), dynamic: .f)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let values = expressionValues(performance)

        //
        // p is 0.4 and f 0.7, so the gain goes from 73 to 127, and every attack has the peak's velocity: 89.
        //
        #expect(values.first?.time == .zero)
        #expect(values.first?.value == 73)
        #expect(values.last?.value == 127)
        #expect(zip(values, values.dropFirst()).allSatisfy { $0.value < $1.value })
        #expect(noteOnVelocities(performance) == [89, 89])
    }

    @Test
    func events_expressionDiminuendo_letsGoAtTheNextAttack() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 6, 60), (8, 1, 62)]]).first)

        part.dynamicMap.insert(time: makeWallTime(2), dynamic: .f)
        part.dynamicMap.insert(time: makeWallTime(4), dynamic: .p)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let values = expressionValues(performance)

        //
        // Unity through the note's start, no change at its release at 6, and back to unity for the note at 8, whose
        // velocity is then the plain level.
        //
        #expect(values.first?.value == 127)
        #expect(values.last?.time == makeWallTime(8))
        #expect(values.last?.value == 127)
        #expect(try #require(values.dropLast().last).time <= makeWallTime(4))
        #expect(values.dropLast().last?.value == 73)
        #expect(noteOnVelocities(performance) == [89, 51])
    }

    @Test
    func events_expressionExactValuesPlayAsTheyAre() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 2, 60)]]).first)
        let extras = Extras(elements: [Extra(name: Extra.expressionValue.name, values: [.int(90 * 128 + 5)])])

        part.dynamicMap.insert(time: .zero, dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(1), dynamic: .p, extras: extras)
        part.dynamicMap.insert(time: makeWallTime(2), dynamic: .f)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let messages = performance.events.filter { $0.time == makeWallTime(1) }.map(\.message)

        #expect(messages == [.controlChange(1, .expressionControllerMSB, 90),
                             .controlChange(1, .expressionControllerLSB, 5)])
        #expect(expressionValues(performance).map(\.value) == [127, 90])
        #expect(noteOnVelocities(performance) == [51])
    }

    @Test
    func events_expressionPartWithoutExpression_dropsExactValues() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 2, 60)]]).first)
        let extras = Extras(elements: [Extra(name: Extra.expressionValue.name, values: [.int(90 * 128 + 5)])])

        part.dynamicMap.insert(time: .zero, dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(1), dynamic: .p, extras: extras)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       partsWithoutExpression: [0]))

        #expect(expressionValues(performance).isEmpty)
        #expect(noteOnVelocities(performance) == [51])
    }

    @Test
    func events_expressionPartWithoutExpression_sendsNoneAndKeepsPlainVelocities() throws {
        var parts = makeKeyboardWallParts([[(0, 6, 60)], [(0, 6, 64)]])

        for index in parts.indices {
            parts[index].dynamicMap.insert(time: .zero, dynamic: .p)
            parts[index].dynamicMap.insert(time: makeWallTime(6), dynamic: .f)
        }

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       partsWithoutExpression: [1]))
        let channels = Set(performance.events.compactMap { event -> UInt? in
            guard case let .controlChange(channel, .expressionControllerMSB, _) = event.message
            else { return nil }

            return channel.uintValue
        })

        //
        // The first part still sends expression, and attacks at the peak's velocity (89); the second sends none, and
        // attacks at p's (51).
        //
        #expect(performance.partsWithoutExpression == [1])
        #expect(channels == [1])
        #expect(noteOnVelocities(performance) == [89, 51])
    }

    @Test
    func events_expressionPercussionAndSharedChannels_sendNone() throws {
        var parts = makeKeyboardWallParts(Array(repeating: [(0, 2, 60)], count: 16))

        parts[15].dynamicMap.insert(time: .zero, dynamic: .p)
        parts[15].dynamicMap.insert(time: makeWallTime(2), dynamic: .f)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let channels = performance.events.compactMap { event -> UInt? in
            guard case let .controlChange(channel, .expressionControllerMSB, _) = event.message
            else { return nil }

            return channel.uintValue
        }

        #expect(channels.sorted() == [1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16])

        //
        // The last part shares channel 1, so its attack stays at its plain velocity: p, not the peak's.
        //
        #expect(noteOnVelocities(performance).contains(51))
        #expect(!noteOnVelocities(performance).contains(89))
    }

    @Test
    func events_expressionSpansInOneRun_shareAPeak() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 10, 60)]]).first)

        part.dynamicMap.insert(time: makeWallTime(1), dynamic: .f)
        part.dynamicMap.insert(time: makeWallTime(2), dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(5), dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(6), dynamic: .ff)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let values = expressionValues(performance)

        //
        // The peak is ff, 0.8, so f starts at 111, p is 64, and nothing jumps by more than a grid step's worth.
        //
        #expect(values.first?.value == 111)
        #expect(values.contains { $0.value == 64 })
        #expect(zip(values, values.dropFirst()).allSatisfy { abs(Int($0.value) - Int($1.value)) <= 2 })
        #expect(noteOnVelocities(performance) == [102])
    }

    @Test
    func events_expressionStepInsideASpan_fades() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 6, 60)]]).first)

        part.dynamicMap.insert(time: makeWallTime(1), dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(2), dynamic: .f)
        part.dynamicMap.insert(time: makeWallTime(3), dynamic: .f)
        part.dynamicMap.insert(time: makeWallTime(3), dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(4), dynamic: .f)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let values = expressionValues(performance)

        #expect(values.contains { $0.time > makeWallTime(2.96) && $0.time < makeWallTime(3) && (74..<127).contains($0.value) })
    }

    @Test
    func events_expressionUnmovingDynamics_sendUnityOnce() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 2, 60), (2, 2, 62)]]).first)

        part.dynamicMap.insert(time: .zero, dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(1), dynamic: .p)
        part.dynamicMap.insert(time: makeWallTime(1), dynamic: .f)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(expressionValues(performance).map(\.value) == [127])
        #expect(noteOnVelocities(performance) == [51, 89])
    }

    @Test
    func events_generalMIDI1AfterBank_resetsBank() throws {
        let part = makeTwoInstrumentPart()
        let vanilla = try patchAssignment(.generalMIDI2(program: 20,
                                                        variation: 1))
        let chocolate = try patchAssignment(.generalMIDI1(program: 41))
        let realization = Realization(partTables: [part.partID: PatchTable([vanillaID: vanilla,
                                                                            chocolateID: chocolate])])
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       realization: realization))
        let atTwo = performance.events.filter { $0.time == makeWallTime(2) }.map(\.message)

        #expect(atTwo == [.controlChange(1, .bankSelectMSB, 0),
                          .controlChange(1, .bankSelectLSB, 0),
                          .programChange(1, 41)])
    }

    @Test
    func events_generalMIDI2_sendsBankBeforeProgram() throws {
        let part = Part<WallTime, NoteNumber>(name: "Part 1")
        let realization = try Realization(defaults: PatchTable([vanillaID: patchAssignment(.generalMIDI2(program: 20,
                                                                                                         variation: 1))]))
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       realization: realization))

        #expect(messagesWithoutExpression(performance) == [.controlChange(1, .bankSelectMSB, 121),
                                                           .controlChange(1, .bankSelectLSB, 1),
                                                           .programChange(1, 20),
                                                           .controlChange(1, .panMSB, 64)])
    }

    //
    // A file's "Flute 1" names no General MIDI instrument, so before the definition kept the
    // file's program it played as a piano.
    //
    @Test
    func events_importedFluteWithItsProgram_soundsAsAFlute() throws {
        let work = try readMusicXML(header: "",
                                    scorePart: """
                                        <part-name>Flute</part-name>
                                        <score-instrument id="P1-I1"><instrument-name>Flute 1</instrument-name></score-instrument>
                                        <midi-instrument id="P1-I1"><midi-program>74</midi-program></midi-instrument>
                                        """)
        let wall = try #require(try work.convert(timeBasis: .wall, pitchNotation: .keyboard))
        let performance = try #require(WorkPerformance(work: wall))

        #expect(programNumbers(performance) == [74])
    }

    @Test
    func events_instrument_picksGeneralMIDIProgram() throws {
        var instrumentTable = InstrumentTable<WallTime>()

        instrumentTable.insert(time: .zero,
                               instrumentID: instrumentID("Violin"))
        instrumentTable.insert(time: makeWallTime(2),
                               instrumentID: instrumentID("Not a GM Name"))

        let part = Part<WallTime, NoteNumber>(name: "Part 1",
                                              instrumentTable: instrumentTable)
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let programs = performance.events.filter {
            if case .programChange = $0.message { true } else { false }
        }

        //
        // A name General MIDI doesn't know falls back to its first program, a piano.
        //
        #expect(programs == [WorkPerformance.Event(time: makeWallTime(0), message: .programChange(1, 41)),
                             WorkPerformance.Event(time: makeWallTime(2), message: .programChange(1, 1))])
    }

    @Test
    func events_nameMatch_withoutDefaultProgram() throws {
        let performance = try makeInstrumentPerformance([(.zero, instrumentID("Church Organ"))])

        #expect(programNumbers(performance) == [20])
    }

    @Test
    func events_nilEntry_playsTheDefaultsAssignment() throws {
        let flute = instrumentID("Flute 1", program: 74)
        let realization = try Realization(defaults: PatchTable([vanillaID: patchAssignment(.generalMIDI1(program: 20))]))
        let performance = try makeInstrumentPerformance([(.zero, flute), (makeWallTime(1), nil)], realization: realization)

        #expect(Set(programNumbers(performance)) == [20, 74])
    }

    @Test
    func events_notesSayWhichPartTheyBelongTo() throws {
        // The last of 16 parts shares channel 1 with the first.
        let performance = try #require(WorkPerformance(work: makeKeyboardWallWork(Array(repeating: [(0, 1, 60)],
                                                                                        count: 16))))
        let notes = performance.events.filter {
            switch $0.message {
            case .noteOff,
                 .noteOn:
                true

            default:
                false
            }
        }

        #expect(Set(notes.compactMap(\.partIndex)) == Set(0..<16))
        #expect(notes.allSatisfy { $0.partIndex != nil })
        #expect(performance.events.filter { $0.partIndex != nil }.count == notes.count)
    }

    @Test
    func events_panExact14Bit_sendsMSBThenLSB() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 1, 60)]]).first)

        part.panMap.insert(time: .zero,
                           pan: .center,
                           extras: Extras(elements: [Extra(name: Extra.midiPan.name, values: [.int(64 * 128 + 8)])]))

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(panMessages(performance) == [.controlChange(1, .panMSB, 64),
                                             .controlChange(1, .panLSB, 8)])
    }

    @Test
    func events_panGlide_streamsWhileNotesSoundAndSkipsRepeats() throws {
        var part = try #require(makeKeyboardWallParts([[(0, 1, 60), (2, 1, 62), (6, 1, 65)]]).first)

        part.panMap.insert(time: .zero, pan: .left)
        part.panMap.insert(time: makeWallTime(4), pan: .center)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([part], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let pans = performance.events.compactMap { event -> (WallTime, UInt)? in
            guard case let .controlChange(_, .panMSB, value) = event.message
            else { return nil }

            return (event.time, value.uintValue)
        }

        //
        // It moves through each note and sends nothing in the silences, except at the entry at 4.
        //
        #expect(pans.first?.0 == .zero)
        #expect(pans.first?.1 == 0)
        #expect(pans.last?.0 == makeWallTime(4))
        #expect(pans.last?.1 == 64)
        #expect(pans.contains { $0.0 > .zero && $0.0 < makeWallTime(1) })
        #expect(pans.contains { $0.0 > makeWallTime(2) && $0.0 < makeWallTime(3) })
        #expect(!pans.contains { $0.0 >= makeWallTime(1) && $0.0 < makeWallTime(2) })
        #expect(!pans.contains { $0.0 >= makeWallTime(3) && $0.0 < makeWallTime(4) })
        #expect(zip(pans, pans.dropFirst()).allSatisfy { $0.1 < $1.1 })
    }

    @Test
    func events_panSharedChannel_firstPartWins() throws {
        var parts = makeKeyboardWallParts(Array(repeating: [(0, 1, 60)], count: 16))

        parts[15].panMap.insert(time: .zero, pan: .right)

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let channelOnePans = panMessages(performance).filter { $0.channel == 1 }

        #expect(performance.partChannels[15] == 1)
        #expect(channelOnePans == [.controlChange(1, .panMSB, 64)])
    }

    @Test
    func events_pedalDownAtAnAttack_precedesTheNoteOn() throws {
        var parts = makeKeyboardWallParts([[(1, 1, 60)]])

        parts[0].pedals[.sustain] = wallSustainTable([(1, .down)])

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let messages = performance.events.filter { $0.time == makeWallTime(1) }.map(\.message)
        let pedalIndex = try #require(messages.firstIndex(of: .controlChange(1, .sustain, 127)))
        let noteOnIndex = try #require(messages.firstIndex { if case .noteOn = $0 { true } else { false } })

        #expect(pedalIndex < noteOnIndex)
    }

    @Test
    func events_percussion_playsOnChannel10() throws {
        let work = makeKeyboardWallWork([[(0, 1, 36)]])
        let realization = try Realization(defaults: PatchTable([vanillaID: patchAssignment(.generalMIDI1Percussion)]))
        let performance = try #require(WorkPerformance(work: work,
                                                       realization: realization))

        #expect(performance.events.map(\.message.channel.uintValue) == [10, 10, 10, 10])
        #expect(performance.partChannelSets.map { $0.map(\.uintValue) } == [[10]])
    }

    @Test
    func events_percussionChannel_getsPedals() throws {
        var parts = makeKeyboardWallParts([[(0, 1, 36)]])

        parts[0].pedals[.sustain] = wallSustainTable([(0, .down)])

        let work = Work(content: .keyboardWall(parts, KeyTable()),
                        instruments: testInstruments(),
                        defaultInstrumentID: vanillaID)
        let realization = try Realization(defaults: PatchTable([vanillaID: patchAssignment(.generalMIDI1Percussion)]))
        let performance = try #require(WorkPerformance(work: work,
                                                       realization: realization))

        #expect(pedalMessages(performance) == [.controlChange(10, .sustain, 127)])
    }

    @Test
    func events_portamento_isNotSent() throws {
        var parts = makeKeyboardWallParts([[(0, 1, 60)]])
        var portamento = PedalTable<WallTime>()

        portamento.insert(time: .zero, level: .down)
        parts[0].pedals[.portamento] = portamento

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(pedalMessages(performance).isEmpty)
    }

    @Test
    func events_renderedGraceNote_belongsToItsPart_andHasItsPanSent() throws {
        let performance = try renderedPerformance()
        let graceAttack = makeWallTime(1)
        let attacksThere = performance.events.filter {
            if case .noteOn = $0.message { $0.time == graceAttack } else { false }
        }
        let pansThere = performance.events.filter {
            if case .controlChange(_, .panMSB, _) = $0.message { $0.time == graceAttack } else { false }
        }

        #expect(attacksThere.map(\.partIndex) == [0])
        #expect(!pansThere.isEmpty)
    }

    @Test
    func events_renderedGraceNote_onItsMainNotesKey_isReleasedBeforeTheMainNoteIsStruck() throws {
        let performance = try renderedPerformance()
        let dEvents = performance.events.compactMap { event -> (time: WallTime, isOn: Bool)? in
            switch event.message {
            case let .noteOn(_, key, _) where key.uintValue == 62:
                (event.time, true)

            case let .noteOff(_, key, _) where key.uintValue == 62:
                (event.time, false)

            default:
                nil
            }
        }

        #expect(dEvents.map(\.isOn) == [true, false, true, false])
        #expect(dEvents[1].time == dEvents[2].time)
        #expect(dEvents[0].time == makeWallTime(1))
    }

    @Test
    func events_repedal_sendsOffThenOnAtOneTime() throws {
        var parts = makeKeyboardWallParts([[(0, 1, 60), (1, 1, 62)]])

        parts[0].pedals[.sustain] = wallSustainTable([(0, .down), (1, .up), (1, .down), (2, .up)])

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let atOne = performance.events.filter { $0.time == makeWallTime(1) }.map(\.message)

        #expect(pedalMessages(performance) == [.controlChange(1, .sustain, 127),
                                               .controlChange(1, .sustain, 0),
                                               .controlChange(1, .sustain, 127),
                                               .controlChange(1, .sustain, 0)])
        #expect(Array(atOne.dropLast()) == [.noteOff(1, 60, 0),
                                            .controlChange(1, .sustain, 0),
                                            .controlChange(1, .sustain, 127)])

        guard case .noteOn(1, 62, _)? = atOne.last
        else { Issue.record("Expected the note-on last"); return }
    }

    @Test
    func events_sharedChannel_firstPartWins() throws {
        var parts = makeKeyboardWallParts(Array(repeating: [(0, 1, 60)], count: 16))

        parts[15].pedals[.sustain] = wallSustainTable([(0, .down)])

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(performance.partChannels[15] == 1)
        #expect(pedalMessages(performance).isEmpty)
    }

    @Test
    func events_sustainEntries_becomeCC64OnEachOwnedChannel() throws {
        var parts = makeKeyboardWallParts([[(0, 1, 60)], [(0, 1, 64)]])

        parts[1].pedals[.sustain] = wallSustainTable([(0, .down), (2, .up)])

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall(parts, KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(pedalMessages(performance) == [.controlChange(2, .sustain, 127),
                                               .controlChange(2, .sustain, 0)])
    }

    @Test
    func events_unknownName_playsProgram1() throws {
        let performance = try makeInstrumentPerformance([(.zero, instrumentID("Theremin Ensemble"))])

        #expect(programNumbers(performance) == [1])
    }

    @Test
    func init_assignmentNamingAChannel_sharesIt_andTheSecondStrandPlaysPlainVelocities() throws {
        var hairpin = DynamicMap<WallTime>()

        hairpin.insert(time: .zero, dynamic: .p)
        hairpin.insert(time: makeWallTime(6), dynamic: .f)

        let violin = instrumentID("Violin")
        var lower = wallStrand("LH", [(0, 6, 48)], instrumentID: violin)

        lower.dynamicMap = hairpin

        let piano = Part(name: "Piano",
                         strands: [Strand(name: "RH", noteTable: wallNotes([(0, 6, 72)])), lower])
        let realization = try Realization(partTables: [piano.partID: PatchTable([violin: patchAssignment(.generalMIDI1(program: 41),
                                                                                                         channel: 1)])])
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([piano], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID),
                                                       realization: realization))
        let plain = try #require(convertToMIDIKeyVelocity(.p)).uintValue

        #expect(performance.partChannelSets.map { $0.map(\.uintValue) } == [[1]])
        #expect(noteOnChannels(performance) == [1, 1])
        #expect(noteOnVelocities(performance).last == plain)
        #expect(Set(channelExpressionValues(performance, on: 1)).count <= 1)
    }

    @Test
    func init_emptyStrandWithOwnTable_getsNoChannel() throws {
        let piano = Part(name: "Piano",
                         strands: [Strand(name: "RH", noteTable: wallNotes([(0, 1, 72)])),
                                   wallStrand("LH", [], instrumentID: instrumentID("Violin"))])
        let flute = Part(name: "Flute", noteTable: wallNotes([(0, 1, 84)]))
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([piano, flute], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(performance.partChannels.map(\.uintValue) == [1, 2])
    }

    @Test
    func init_keyboardWallWork_sortsNotesByTime() throws {
        let performance = try #require(WorkPerformance(work: makeKeyboardWallWork([[(1, 0.5, 62)],
                                                                                   [(0, 2, 50)]])))
        let notes = performance.events.filter { isNoteMessage($0.message) }

        #expect(performance.duration == makeWallTime(2))
        #expect(notes == [WorkPerformance.Event(time: makeWallTime(0), message: .noteOn(2, 50, 64), partIndex: 1, strandIndex: 0),
                          WorkPerformance.Event(time: makeWallTime(1), message: .noteOn(1, 62, 64), partIndex: 0, strandIndex: 0),
                          WorkPerformance.Event(time: makeWallTime(1.5), message: .noteOff(1, 62, 0), partIndex: 0, strandIndex: 0),
                          WorkPerformance.Event(time: makeWallTime(2), message: .noteOff(2, 50, 0), partIndex: 1, strandIndex: 0)])
    }

    @Test
    func init_matchingHands_shareOneChannelAndOneSustainPedal() throws {
        var piano = Part(name: "Piano",
                         strands: [Strand(name: "RH", noteTable: wallNotes([(0, 1, 72)])),
                                   Strand(name: "LH", noteTable: wallNotes([(0, 1, 48)]))])

        piano.pedals[.sustain] = wallSustainTable([(0, .down), (2, .up)])

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([piano], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))

        #expect(performance.partChannelSets.map { $0.map(\.uintValue) } == [[1]])
        #expect(noteOnChannels(performance) == [1, 1])
        #expect(pedalMessages(performance).map(channelNumber) == [1, 1])
    }

    @Test
    func init_noteEvents_sayWhichStrand_soAMixerCanMuteOne() throws {
        let piano = Part(name: "Piano",
                         strands: [Strand(name: "RH", noteTable: wallNotes([(0, 1, 72)])),
                                   Strand(name: "LH", noteTable: wallNotes([(1, 1, 48)]))])
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([piano], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let notes = performance.events.filter { isNoteMessage($0.message) }
        let unmuted = notes.filter { $0.strandIndex != 1 }

        #expect(notes.map(\.strandIndex) == [0, 0, 1, 1])
        #expect(notes.allSatisfy { $0.partIndex == 0 })
        #expect(unmuted.count == 2)
        #expect(performance.events.filter { !isNoteMessage($0.message) }.allSatisfy { $0.strandIndex == nil })
    }

    @Test
    func init_organ_threeOwnInstrumentStrands_takeThreeChannels_pedalsOnAll() throws {
        var organ = Part(name: "Organ",
                         strands: [wallStrand("Great", [(0, 1, 72)], instrumentID: instrumentID("Church Organ")),
                                   wallStrand("Swell", [(0, 1, 60)], instrumentID: instrumentID("Reed Organ")),
                                   wallStrand("Pedal", [(0, 1, 36)], instrumentID: instrumentID("Contrabass"))])

        organ.pedals[.sustain] = wallSustainTable([(0, .down), (2, .up)])

        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([organ], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let programChannels = performance.events.compactMap { event -> UInt? in
            guard case let .programChange(channel, _) = event.message
            else { return nil }

            return channel.uintValue
        }

        #expect(performance.partChannelSets.map { $0.map(\.uintValue) } == [[1, 2, 3]])
        #expect(performance.ownedChannelSets.map { $0.map(\.uintValue) } == [[1, 2, 3]])
        #expect(Set(programChannels) == [1, 2, 3])
        #expect(Set(pedalMessages(performance).map(channelNumber)) == [1, 2, 3])
        #expect(noteOnChannels(performance).sorted() == [1, 2, 3])
    }

    @Test
    func init_otherWork_isNil() {
        #expect(WorkPerformance(work: Work(content: .standardScore([], TempoMap(), MeterTable(), KeyTable()),
                                           instruments: testInstruments(),
                                           defaultInstrumentID: vanillaID)) == nil)
        #expect(WorkPerformance(work: Work(content: .keyboardScore([], TempoMap(), MeterTable(), KeyTable()),
                                           instruments: testInstruments(),
                                           defaultInstrumentID: vanillaID)) == nil)
    }

    @Test
    func init_strandWithOwnDynamics_getsItsOwnChannelAndExpression() throws {
        var hairpin = DynamicMap<WallTime>()

        hairpin.insert(time: .zero, dynamic: .p)
        hairpin.insert(time: makeWallTime(6), dynamic: .f)

        let piano = Part(name: "Piano",
                         strands: [Strand(name: "RH", noteTable: wallNotes([(0, 6, 72)])),
                                   Strand(name: "LH", noteTable: wallNotes([(0, 6, 48)]), dynamicMap: hairpin)])
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([piano], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let leftValues = channelExpressionValues(performance, on: 2)

        #expect(performance.partChannelSets.map { $0.map(\.uintValue) } == [[1, 2]])
        #expect(noteOnChannels(performance) == [1, 2])
        #expect(leftValues.count > 2)
        #expect(zip(leftValues, leftValues.dropFirst()).allSatisfy { $0 < $1 })
        #expect(Set(channelExpressionValues(performance, on: 1)).count <= 1)
    }

    @Test
    func init_velocityFollowsEachNotesStrand() throws {
        let performance = try #require(WorkPerformance(work: Work(content: .keyboardWall([ownStrandWallPart()], KeyTable()),
                                                                  instruments: testInstruments(),
                                                                  defaultInstrumentID: vanillaID)))
        let forte = try #require(convertToMIDIKeyVelocity(.f)).uintValue
        let piano = try #require(convertToMIDIKeyVelocity(.p)).uintValue

        #expect(noteOnVelocities(performance) == [forte, piano])
    }

    @Test
    func ownedChannelSets_leaveOutWhatAnEarlierPartPlaysOn() throws {
        let performance = try #require(WorkPerformance(work: makeKeyboardWallWork(Array(repeating: [(0, 1, 60)],
                                                                                        count: 16))))

        #expect(performance.ownedChannelSets.first?.map(\.uintValue) == [1])
        #expect(performance.ownedChannelSets.last?.isEmpty == true)
        #expect(performance.ownedChannelSets.count == 16)
    }
}

// swiftlint:enable file_length
