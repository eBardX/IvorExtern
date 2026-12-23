// © 2026 John Gary Pusey (see LICENSE.md)

public import IvorMIDI
public import IvorModel
public import IvorTiming

internal import IvorInstrument

private import IvorTuning
private import XestiNumbers

/// A work as a MIDI player plays it: every part’s channel messages, each at
/// its time in the work, in the order they are sent.
///
/// The times are kept exactly as the work has them — never as
/// floating-point seconds — so that events at the same time are ordered as
/// ``Event`` says, never by rounding.
///
/// Channels are given out by the channel rule. A part’s strands that have
/// neither an instrument table nor a dynamic map of their own share one
/// channel, so one sustain pedal holds both hands of a piano. Every other
/// strand with notes gets a channel of its own, so that two instruments can
/// sound at once and each strand’s expression can follow its own dynamics;
/// an empty strand of that kind gets none. Channels are given out in the
/// work’s order — parts, then each part’s channels in score order of their
/// strands — skipping channel 10, which General MIDI keeps for percussion,
/// until they run out, when they share.
///
/// Each of a part’s instrument definitions (a gap in a table counting as the
/// work’s default) sounds as the realization assigns it — the part’s own
/// assignment, else the realization’s default — and plays on the
/// assignment’s channel, if it names one, or, for a percussion patch, on
/// channel 10, or else on the channel its strands were given. A definition
/// the realization doesn’t assign sounds as
/// ``IvorMIDI/MIDIPatch/init(instrument:)`` has it: its default program,
/// else the General MIDI instrument its name matches, else program 1.
/// Every channel a part uses gets its first patch at the start, so an
/// instrument change that moves to another channel sends no program change
/// partway through; one that stays on the channel sends one, after a bank
/// select if the patch has a bank, or if the channel’s previous patch had
/// one, which is then reset to bank 0 (see
/// ``/IvorMIDI/MIDIPatch/selectionMessages(on:after:)``).
///
/// Each note sounds at the velocity of its strand’s dynamic level at its
/// attack (the strand’s own dynamic map, or else the part’s), so a
/// crescendo rises note by note — or, where an importer kept the note’s
/// exact velocity (its `attackVelocity` extra), at that. Either
/// way, the velocity carries the strand’s balance: a gain in decibels, on
/// the 40·log₁₀(v/127) velocity curve, kept to 1…127. Since it changes only
/// velocities, strands with different balances can still share a channel,
/// and the expression a channel follows is the same for all of them.
///
/// Pan and expression are per channel, so each channel takes those of the
/// first part that plays on it, and a later part that shares the channel
/// sends none. A part sends its pan on every channel it owns at the start,
/// and again at a pan-map entry or one of its attacks where the pan has
/// changed, and throughout a glide while a note sounds. An entry’s exact
/// 14-bit pan, where an importer kept one, is sent as it is.
///
/// A part also sends expression (CC 11) on every channel it owns except
/// percussion, starting at the start, following the dynamics of the strands
/// on each channel. Where strands share a channel (as an assignment can make
/// them), the first in score order owns its expression and the others play
/// plain velocities. Expression is sent so that a crescendo or diminuendo
/// reaches a note already sounding, wherever a held note would otherwise
/// drift audibly from the written level. The expression is relative to the
/// velocity: a note attacking during one has a higher velocity, so it still
/// sounds at the written level. Where an importer kept a file’s exact
/// expression (the `expressionValue` extra of a dynamic-map entry), that is
/// sent as it is instead. A part in ``partsWithoutExpression`` — one that
/// plays through an output that ignores CC 11 — sends no expression, and
/// its notes keep their plain velocities, so dynamics fall back on velocity
/// alone.
///
/// Pedals follow pan’s rule: a part sends its pedals on every channel it
/// owns, percussion included, and a later part sharing a channel sends none,
/// so a shared channel’s pedals hold every part’s notes on it. Each
/// pedal-table entry is sent exactly as stored, in table order, never
/// sampled, so a re-pedal (an Up then a Down at one time) lets the pedal up
/// and puts it down again. Muting mutes notes only, so a muted part’s
/// pedals are still sent. Portamento (CC 65) isn’t sent yet: a future
/// gliding-notes feature will send it, and decide who owns it.
///
/// Every note says which part, and which strand of it, it belongs to, so
/// that a mixer can mute one part or strand of several sharing a channel.
/// The performance itself sends no channel volume (CC 7), which it leaves
/// to the mixer.
///
/// For now a note that glides plays its start key only. Only a
/// keyboard-pitch, wall-time work can be made into a performance.
///
/// A performance plays the notes as they stand, and renders nothing itself:
/// grace notes, trills, mordents, tremolos and rolls, fermata holds and
/// caesura pauses sound only in a rendered work (see
/// ``/IvorModel/Work/rendered(options:)``). So a caller renders the work
/// first — while it’s still in score time, where tempo-relative defaults can
/// use its tempo map — then converts the rendered work to keyboard pitch and
/// wall time, and makes the performance from that. A rendered grace note is
/// a note like any other: it plays on its part’s channel, sounds under
/// whatever pedal is down at its own time, has its pan sent before its
/// attack, and, followed by the same key, is released before that key is
/// struck again (see ``Event``).
public struct WorkPerformance {

    // MARK: Public Initializers

    /// Creates a `WorkPerformance` instance for the provided work, as the
    /// provided realization assigns its sounds, or `nil` if the work isn’t
    /// in keyboard pitch and wall time.
    ///
    /// - Parameter work:                       The work to perform.
    /// - Parameter realization:                The realization that assigns
    ///                                         the work’s sounds, or `nil` for
    ///                                         every instrument definition to
    ///                                         sound as its default program or
    ///                                         name picks.
    /// - Parameter partsWithoutExpression:     The indices, in the work’s
    ///                                         order, of the parts that send no
    ///                                         expression (CC 11). Defaults to
    ///                                         none.
    public init?(work: Work,
                 realization: Realization? = nil,
                 partsWithoutExpression: Set<Int> = []) {
        guard case let .keyboardWall(parts, _) = work.content.cases
        else { return nil }

        let partGroups = parts.map(ChannelGroup.groups(of:))
        var events: [Event] = []
        var groupSounds: [[Sounds]] = []
        var nextSlot = 0
        var ownedChannels: Set<MIDIChannel> = []
        var ownedChannelSets: [[MIDIChannel]] = []
        var partChannelSets: [[MIDIChannel]] = []
        var partChannels: [MIDIChannel] = []

        for (part, groups) in zip(parts, partGroups) {
            var patches: [MIDIChannel: MIDIPatch] = [:]
            var sounds: [Sounds] = []

            for group in groups {
                let channel = Self.channels[nextSlot % Self.channels.count]
                let (patchEvents, groupSound) = Self._patchEvents(for: group.instrumentTable,
                                                                  of: work,
                                                                  in: part.partID,
                                                                  on: channel,
                                                                  realization: realization,
                                                                  patches: &patches)

                if sounds.isEmpty {
                    partChannels.append(channel)
                }

                events += patchEvents
                nextSlot += 1

                sounds.append(groupSound)
            }

            groupSounds.append(sounds)
            partChannelSets.append(patches.keys.sorted())
        }

        for (index, part) in parts.enumerated() {
            let channels = partChannelSets[index].filter { ownedChannels.insert($0).inserted }
            var expressionChannels = partsWithoutExpression.contains(index) ? [] : Set(channels.filter { $0 != Self.percussionChannel })

            ownedChannelSets.append(channels)

            //
            // Each group sends expression on the channels it plays on that its part owns and
            // no earlier group of the part has taken; a group sharing a channel with an
            // earlier one plays plain velocities.
            //
            for (group, sounds) in zip(partGroups[index], groupSounds[index]) {
                let expressive = Set(sounds.values.map(\.0)).intersection(expressionChannels)
                let expression = Expression(dynamicMap: group.dynamicMap,
                                            noteTable: group.noteTable)

                expressionChannels.subtract(expressive)

                events += Self._noteEvents(for: group,
                                           at: index,
                                           sounds: sounds,
                                           defaultInstrumentID: work.defaultInstrumentID,
                                           expression: expression,
                                           on: expressive)
                events += expression.events(on: channels.filter(expressive.contains))
            }

            events += Self._panEvents(for: part,
                                      on: channels,
                                      expression: Expression(dynamicMap: part.dynamicMap,
                                                             noteTable: part.mergedNoteTable))
            events += Self._pedalEvents(for: part,
                                        on: channels)
        }

        self.duration = events.map(\.time).max() ?? .zero
        //
        // Events that `Event`'s order ranks equal keep the order they were
        // added in — a re-pedal's Up before its Down — explicitly, since
        // `sorted()` doesn't promise stability.
        //
        self.events = events.enumerated()
            .sorted { $0.element < $1.element || (!($1.element < $0.element) && $0.offset < $1.offset) }
            .map(\.element)
        self.ownedChannelSets = ownedChannelSets
        self.partChannels = partChannels
        self.partChannelSets = partChannelSets
        self.partsWithoutExpression = partsWithoutExpression
    }

    // MARK: Public Instance Properties

    /// The time of the last event, or zero for a work with no events.
    public let duration: WallTime

    /// The events, in the order they are sent.
    public let events: [Event]

    /// The channels each part owns, in the work’s order: those of its
    /// ``partChannelSets`` that no earlier part plays on.
    ///
    /// Only a channel’s owner sends it pan and expression, and a mixer that
    /// sets a part’s volume should likewise set only these, so a part that
    /// owns none has no volume of its own.
    public let ownedChannelSets: [[MIDIChannel]]

    /// The channel each part’s first strands play on unless an assignment
    /// says otherwise, in the work’s order: the shared channel, if any of the
    /// part’s strands follow its tables, else its first strand’s own.
    public let partChannels: [MIDIChannel]

    /// Every channel each part plays on, in the work’s order: the one each
    /// of its strands’ instruments sounds on, which is the one the channel
    /// rule gives the strand unless an assignment moves the instrument.
    public let partChannelSets: [[MIDIChannel]]

    /// The indices, in the work’s order, of the parts that send no
    /// expression (CC 11), as given when the performance was made.
    public let partsWithoutExpression: Set<Int>
}

// MARK: -

extension WorkPerformance {

    // MARK: Public Instance Methods

    /// Returns which output each channel plays through, given each part’s.
    ///
    /// A channel goes where the first part that plays on it goes, and a
    /// channel no part plays on goes nowhere.
    ///
    /// - Parameter partOutputs:    Each part’s output, in the work’s order.
    ///
    /// - Returns:  Sixteen outputs, one for each channel from channel 1, as
    ///             a MIDI router takes them, with `nil` for a channel no part
    ///             plays on.
    public func channelOutputs<Output>(forPartOutputs partOutputs: [Output]) -> [Output?] {
        var outputs = [Output?](repeating: nil,
                                count: 16)

        for (channels, output) in zip(partChannelSets, partOutputs).reversed() {
            for channel in channels {
                outputs[Int(channel.uintValue) - 1] = output
            }
        }

        return outputs
    }

    // MARK: Private Type Aliases

    private typealias Sounds = [InstrumentID: (MIDIChannel, MIDIPatch)]

    // MARK: Private Type Properties

    private static let channels = (1...16).filter { $0 != 10 }.map { MIDIChannel(clamping: $0) }
    private static let defaultVelocity = MIDIData1Value(clamping: 64)
    private static let percussionChannel = MIDIChannel(clamping: 10)

    // MARK: Private Type Methods

    // A channel group's notes, each saying which part and strand it belongs to. An attack on
    // one of `expressiveChannels` takes account of the expression there.
    private static func _noteEvents(for group: ChannelGroup<WallTime, NoteNumber>,
                                    at partIndex: Int,
                                    sounds: Sounds,
                                    defaultInstrumentID: InstrumentID,
                                    expression: Expression,
                                    on expressiveChannels: Set<MIDIChannel>) -> [Event] {
        var events: [Event] = []

        for note in group.noteTable {
            guard let (channel, _) = sounds[group.instrumentTable[note.attack] ?? defaultInstrumentID]
            else { continue }

            let key = MIDIData1Value(clamping: note.startPitch.uintValue)
            let balance = group.balance(of: note.noteID)
            let dynamic = group.dynamicMap[note.attack]
            let exactVelocity = exactKeyVelocity(note.extras)
            let velocity = balancedKeyVelocity(exactVelocity ?? convertToMIDIKeyVelocity(dynamic) ?? defaultVelocity,
                                               balance: balance)
            let unroundedVelocity = (exactVelocity.map { Double($0.uintValue) } ?? max(1, dynamic.doubleValue * 127.0))
                * balanceFactor(balance)
            let expressiveVelocity = expressiveChannels.contains(channel)
                ? expression.velocity(unroundedVelocity, at: note.attack)
                : nil
            let strandIndex = group.strandIndex(of: note.noteID)

            events.append(Event(time: note.attack,
                                message: .noteOn(channel, key, expressiveVelocity ?? velocity),
                                partIndex: partIndex,
                                strandIndex: strandIndex))
            events.append(Event(time: note.release,
                                message: .noteOff(channel, key, MIDIData1Value(clamping: 0)),
                                partIndex: partIndex,
                                strandIndex: strandIndex))
        }

        return events
    }

    // A part's pan on `channels`, the ones it owns.
    private static func _panEvents(for part: Part<WallTime, NoteNumber>,
                                   on channels: [MIDIChannel],
                                   expression: Expression) -> [Event] {
        guard !channels.isEmpty
        else { return [] }

        let (times, exactPans) = _panTimes(for: part,
                                           expression: expression)

        var events: [Event] = []
        var previous: (msb: MIDIData1Value, lsb: MIDIData1Value?)?

        for time in times {
            let value: (msb: MIDIData1Value, lsb: MIDIData1Value?)

            if let midiPan = exactPans[time] {
                let raw = UInt(clamping: midiPan)

                value = (MIDIData1Value(clamping: raw >> 7), MIDIData1Value(clamping: raw & 0x7f))
            } else if let msb = convertToMIDIPanValue(part.panMap[time]) {
                value = (msb, nil)
            } else {
                continue
            }

            guard previous.map({ $0.msb != value.msb || $0.lsb != value.lsb }) ?? true
            else { continue }

            previous = value

            for channel in channels {
                events.append(Event(time: time,
                                    message: .controlChange(channel, .panMSB, value.msb)))

                if let lsb = value.lsb {
                    events.append(Event(time: time,
                                        message: .controlChange(channel, .panLSB, lsb)))
                }
            }
        }

        return events
    }

    // The times a part's pan may change, in order, and the exact pans among them.
    private static func _panTimes(for part: Part<WallTime, NoteNumber>,
                                  expression: Expression) -> ([WallTime], [WallTime: Int]) {
        var exactPans: [WallTime: Int] = [:]
        var times: Set<WallTime> = [.zero]

        for entry in part.panMap {
            times.insert(entry.time)

            if let midiPan = intValue(entry.extras, .midiPan) {
                exactPans[entry.time] = midiPan
            }
        }

        for note in part.mergedNoteTable {
            times.insert(note.attack)
        }

        for (start, end) in zip(part.panMap, part.panMap.dropFirst()) where start.time < end.time && start.pan != end.pan {
            times.formUnion(expression.gridTimes(from: start.time,
                                                 through: end.time))
        }

        return (times.sorted(), exactPans)
    }

    // A channel group's patch changes, and how each of its instrument definitions sounds, on
    // `groupChannel` unless an assignment says otherwise. A gap plays `work`'s default. Its
    // definitions are taken in the order they come in: each channel's first patch is sent at
    // the start, and a later one only if it differs from the channel's patch by then.
    // `patches` holds each channel's patch so far, across the groups of one part.
    private static func _patchEvents(for instrumentTable: InstrumentTable<WallTime>,
                                     of work: Work,
                                     in partID: PartID,
                                     on groupChannel: MIDIChannel,
                                     realization: Realization?,
                                     patches: inout [MIDIChannel: MIDIPatch]) -> ([Event], Sounds) {
        var resolved: Sounds = [:]

        func resolve(_ instrumentID: InstrumentID) -> (MIDIChannel, MIDIPatch) {
            if let known = resolved[instrumentID] {
                return known
            }

            let result = _resolve(instrumentID,
                                  of: work,
                                  in: partID,
                                  on: groupChannel,
                                  realization: realization)

            resolved[instrumentID] = result

            return result
        }

        var changes = [(time: WallTime.zero, instrumentID: work.resolvedInstrumentID(instrumentTable[.zero]))]

        for entry in instrumentTable where entry.time > .zero {
            changes.append((entry.time, work.resolvedInstrumentID(entry.instrumentID)))
        }

        var events: [Event] = []

        for (time, instrumentID) in changes {
            let (channel, patch) = resolve(instrumentID)
            let previous = patches[channel]

            guard previous != patch
            else { continue }

            let eventTime = previous == nil ? WallTime.zero : time

            for message in patch.selectionMessages(on: channel,
                                                   after: previous) {
                events.append(Event(time: eventTime,
                                    message: message))
            }

            patches[channel] = patch
        }

        return (events, resolved)
    }

    // A part's pedals on `channels`, the ones it owns: every entry of every
    // pedal table, in table order. Portamento is held back (see the type's
    // comment).
    private static func _pedalEvents(for part: Part<WallTime, NoteNumber>,
                                     on channels: [MIDIChannel]) -> [Event] {
        var events: [Event] = []

        for pedal in Pedal.allCases where pedal != .portamento {
            for entry in part.pedals[pedal] ?? PedalTable() {
                let value = convertToMIDIValue(entry.level)

                for channel in channels {
                    events.append(Event(time: entry.time,
                                        message: .controlChange(channel, controller(for: pedal), value)))
                }
            }
        }

        return events
    }

    private static func _resolve(_ instrumentID: InstrumentID,
                                 of work: Work,
                                 in partID: PartID,
                                 on partChannel: MIDIChannel,
                                 realization: Realization?) -> (MIDIChannel, MIDIPatch) {
        guard let assignment = realization?.assignment(for: instrumentID,
                                                       in: partID)
        else { return (partChannel, MIDIPatch(instrument: work.instrument(instrumentID) ?? work.defaultInstrument)) }

        let channel = if let channel = assignment.channel {
            MIDIChannel(clamping: channel)
        } else if assignment.patch.isPercussion {
            percussionChannel
        } else {
            partChannel
        }

        return (channel, MIDIPatch(patch: assignment.patch))
    }
}

// MARK: - Equatable

extension WorkPerformance: Equatable {
}

// MARK: - Sendable

extension WorkPerformance: Sendable {
}
