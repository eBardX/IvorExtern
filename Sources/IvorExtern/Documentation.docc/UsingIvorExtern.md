# Using IvorExtern

Read works from external music notation files, write them back out, and turn
them into MIDI for playback.

## Overview

IvorExtern connects [IvorModel](https://github.com/eBardX/IvorModel) works to
files in other formats. Each format is handled by a lower-level Ivor package,
which IvorExtern drives on your behalf:

 Format                          | Filename extensions        | Time basis      | Pitch notation        | Built on
:-----                           |:------------------         |:----------      |:--------------        |:--------
 ABC File                        | `abc`                      | Score           | Standard              | IvorABC
 Guido Score File                | `gmn`                      | Score           | Standard              | IvorGMN
 JohnnySonic Score File          | `dkm`, `johnnysonic`       | Score           | Absolute, keyboard    | IvorDKM
 Standard MIDI File              | `mid`, `midi`, `smf`       | Score, wall     | Keyboard              | IvorSMF
 MusicXML Document               | `musicxml`, `xml`          | Score           | Standard              | IvorMXL
 Compressed MusicXML Document    | `mxl`                      | Score           | Standard              | IvorMXL

The core types are ``ImportFileFormat`` and ``ExportFileFormat``, which read
and write files, and ``WorkPerformance``, which turns a work into timed MIDI
channel messages.

## Finding a format

A format is looked up by a filename extension or a MIME type, such as a
document picker or a URL gives you:

```swift
let abc  = ImportFileFormat.importFileFormat(for: "abc")
let midi = ExportFileFormat.exportFileFormat(for: "audio/midi")
```

Each returns `nil` for a tag no format supports. The type properties
`supportedFilenameExtensions`, `supportedMIMETypes`, `supportedTimeBases`, and
`supportedPitchNotations` list what is supported across every format, and their
`preferred…` counterparts give one extension or MIME type per format, for
building a file type list. A format value also has a
``ImportFileFormat/displayName`` and its own extensions, MIME types, time bases,
and pitch notations.

## Importing

``ImportFileFormat/read(from:options:)`` reads every work a `FileWrapper` holds — an ABC
file can hold a whole tunebook — as an ``ImportResult``:

```swift
let result = try ImportFileFormat.importFileFormat(for: "abc")!
    .read(from: FileWrapper(url: url))
let works = result.works
```

Each work comes back in the time basis and pitch notation of its format, as
the table above shows. It holds whatever the file records of its parts, notes,
dynamics, instruments, and pan positions, and of its descriptive information —
titles, credits, rights, and remarks — in the work’s `info`. A work read from a
Standard MIDI File whose times were measured in SMPTE frames reports
``IvorModel/Work/hasMIDITimeCode``, so that writing it back keeps the same division.

``ImportOptions`` adjusts how a format reads: its
``ImportOptions/pedalSimplification`` simplifies each imported pedal table, and
its on-or-off options decide how staves and voices become parts and strands
(``ImportOptions/strandsFromVoices``, ``ImportOptions/joinBracedParts``,
``ImportOptions/joinTracksSharingChannel`` and
``ImportOptions/dropEmptyStavesAndVoices``) and whether repeats are played out
(``ImportOptions/playsRepeats``). Guido’s repeats are those of `\repeatBegin`,
`\repeatEnd` and `\volta`, and its jumps such as `\daCapo` are taken too, but a
`\repeatEnd` beside one that would only go back to the start isn’t. The ``ImportOptions/libraryInstruments`` are
the user’s own instrument definitions, to match a file’s instruments to. An
on-or-off option left `nil` takes the format’s own default
(``ImportFileFormat/defaultValue(for:)``). A format ignores any option it
doesn’t use, and ``ImportFileFormat/supportedOptions`` lists the ones it does.

### Parts and strands

A part is what one performer plays, and its strands are the lines within it.
MusicXML gives each `<score-part>` one part. A part on one staff gets a strand
per voice — Flutes 1 and 2 on one staff are one part with two strands — and a
part on several staves a strand per staff, each voice going to the staff most
of its notes are on, so a melody that dips onto the lower staff stays in the
upper hand. Strands from Voices gives a strand per voice whatever the staves,
for a fugue. Strands are unnamed.

ABC and Guido have no unit that marks a performer, so a brace marks a keyboard:
the voices in a top-level brace of a tune’s first `%%score`, or the staves in a
Guido `curlyBrace` accolade, become one part with a strand per staff, unless the
brace lies inside a bracket (as the standard’s Violins I and II do). Voices
sharing a staff — ABC’s parentheses, several Guido sequences on one `\staff` —
are one part with a strand per voice, and ABC’s `&` overlays are further voices
on their staff. Join Braced Parts is on by default for both, off for MusicXML,
whose `<score-part>` already marks the performer. A later `%%score` is ignored,
with a warning.

In MIDI a channel is one sound, so the tracks that play on a channel become one
part with a strand per track, the channel’s controllers (program and bank,
pedals, pan, expression) going to the part; several channels, even in one
track, are several parts. The part takes the words its tracks’ names start with
(“Piano RH” and “Piano LH” give “Piano”) and each strand what follows. Join
Tracks Sharing a Channel is on by default. Export writes a track per strand,
named “part, strand”, on its part’s channel or, by the channel rule, its own.
JohnnySonic has no grouping: a part per instrument name, one strand each.

Importers keep the layout as strand and note extras (`exportStaff`,
`exportClef`, `exportVoice`), so writing the part back gives the same staves,
clefs and voices. A part without them is laid out from its instrument: a
keyboard or harp (by General MIDI program) gets a staff per strand under a
brace, anything else one staff with a voice per strand. Each staff takes the
first of its instrument’s clefs that keeps most of its notes within three ledger
lines (a piano’s second staff tries the second clef first), as the clef would
show them, or failing that the one that keeps the most; an instrument with no
clefs gets a treble or bass clef from the notes. Where independent lines overlap within a
strand, each is written as a voice of its own, up to four on a staff, and the
later voices’ rests are hidden in MusicXML, ABC and Guido. So are those of a strand
imported from a staff’s later voice. A passage stays in one voice,
as tied chords, if it needs more voices than that, or if a slur would cross from
one voice to another.

Dynamics written for one staff become that strand’s own dynamic map, and maps
that come out the same as the part’s are dropped; dynamics written on the first
staff only serve every staff. Pedals, pan, the instrument and the MIDI channel
belong to the part.

The channel is kept as the part’s `midiChannel` extra, which playback doesn’t
read. So that it can be heard, ``ImportFileFormat/read(from:options:)`` gives a
work whose file names any part’s channel a second realization, named after the
file, that assigns each instrument such a part plays its channel, with the
patch it plays as anyway. Choosing that realization changes the channels and
nothing else.

Guido’s gradual tempo changes (`\accel`, `\rit`) become ramps in the tempo map.
One ends at the tempo the next `\tempo` gives, if that comes straight after it
and goes the same way, or else the one its own `after` text names, or else a
third faster or a quarter slower. A `\tempo` that’s only words, such as “a
tempo”, then returns to the tempo from before it. Export writes each ramp as an
`\accelBegin` or `\ritBegin` and its end, between the `\tempo` tags of its two
tempos.

### Instruments

An importer gives each work the instrument definitions its file names, one per
distinct name, short name, program and bank, so two parts that name the same
instrument with the same program share a definition and one named with two
programs gets two. The name comes from the file: a MIDI track’s instrument name
meta event, a MusicXML `<instrument-name>` (with `<instrument-abbreviation>` as
the short name), a Guido `\instr` tag, or a JohnnySonic note’s instrument, and
otherwise the General MIDI name of its unpitched note or program. The program
and bank come from a MIDI program change and the bank selects before it, a
MusicXML `<midi-program>` and `<midi-bank>`, an ABC `%%MIDI program` or `%%MIDI
voice instrument=… bank=…`, or a Guido tag’s `MIDI` parameter; a bank without a
program is dropped. Each work’s default definition is a fresh Vanilla, and it
plays wherever a part’s instrument table leaves a gap. A MusicXML
`<midi-instrument>` that sets only an unpitched note gives an entry with no
instrument of its own, so the default plays it; the unpitched note stays with
the entry as an extra (`midiUnpitched`). Export
writes each entry’s definition back: its name, short name, program and bank, as
the format allows.

An entry after the first is an instrument change. MusicXML export declares it
as a `<score-instrument>` of its own, which the notes after it name, and writes
an `<instrument-change>` where it happens. On import, a note that names another
instrument changes to it only if an `<instrument-change>` to it comes between
that note and the one before; otherwise the strand keeps the instrument most of
its notes name, as in a drum part whose notes each name their own, and that’s
reported. An `<instrument-change>` to the instrument the notes already name
starts a new definition there, if it gives a sound or program. ABC export writes a `%%MIDI program` where the change happens, and
import, like abc2midi, changes instrument at each `%%MIDI program` or `%%MIDI
voice` written after a voice’s music has started.

A strand’s balance goes out as channel volume (Control Change 7), scaled on
the same curve as velocity, in the score formats that have one. MusicXML gives
the strand a `<score-instrument>` of its own whose `<midi-instrument>`
`<volume>` is Control Change 7’s default of 100 scaled by the balance; ABC
starts each of the strand’s voices with a `%%MIDI control 7`. Volume can’t go
past its maximum, so a balance above +4 dB loses its top. Guido has no volume,
so it drops balance, and a Standard MIDI File carries it in its velocities.

On import, volume becomes balance, in whole decibels from that same default: a
MusicXML `<volume>`, an ABC `%%MIDI control 7`, or the Control Change 7 in force
at a MIDI channel’s first note. When a MIDI file’s loudest channel is above the
default, balances are measured from it instead, so that no strand is raised.
Balance goes down to −12 dB, so a lower volume, silence included, is raised to
that, reported as ``ExternWarning/Kind/clampedVolume``. It can’t change either,
so a later volume is ignored, reported as
``ExternWarning/Kind/ignoredVolumeChange``.

Each definition is matched first to ``ImportOptions/libraryInstruments``, by
name only, and then to IvorInstrument’s catalog: by a MusicXML
`<instrument-sound>`, if the file has one, and otherwise by name, with case,
diacritics, a trailing part number and the word “in” ignored, so “Clarinet”,
“clarinet 2” and “Clarinet in B♭” all name clarinets. Voices match by name only
with a voice’s sound, or where the part names look like a choir’s. A MusicXML
part that names no instrument is matched by its part name and then its
abbreviation, and gets a definition only if one matches. A transposition the
file states narrows the match (see
<doc:UsingIvorExtern#Transposing-instruments>), and of several entries left the
primary one wins: a plain “Clarinet” is the clarinet in B♭. Several library
definitions that match equally well don’t count, and the catalog is tried, but
they’re listed in ``ImportResult/ambiguousInstruments``, and reading the file
again with ``ImportOptions/instrumentChoices`` uses the ones chosen. A
matched definition is a copy of the one it matched, with the file’s name and
short name and the entry’s transposition. Where the file gives only a program
number, a library definition keeps its own name instead of taking the program’s:
a MIDI track called “Shawm” that plays the Oboe program matches your “Shawm”, and
is named that. A program the file names replaces the entry’s. So does
its sound ID, where that’s a closer description of the same kind of instrument:
a steel-string guitar matched by name keeps `pluck.guitar.steel-string`. A
MusicXML voice of no stated kind (`voice.vocals`, as most songs have) becomes
the voice whose range best fits its notes. A definition that matches nothing
holds what the file gives, transposition included.

A part’s players (`Part.players`) come from a MusicXML `<ensemble>`, if the file
has one. Otherwise a part is a section if its name is plural (“Violins I”), is
for a group (“Choir”) or numbers several players (“Oboe 1 & 2”), or if it’s a
voice’s in a work whose part names look like a choir’s; any other part has one
player. No export writes them.

## Exporting

A format can write a work only in a time basis and pitch notation it supports.
``ExportFileFormat/canWrite(_:)`` checks a work, and IvorModel’s
`convert(timeBasis:pitchNotation:context:dropsUnconvertibleNotes:appliesFermataHolds:)` converts
one that doesn’t fit:

```swift
let midi = ExportFileFormat.exportFileFormat(for: "mid")!
var work = works[0]                        // score time, standard pitch

if !midi.canWrite(work) {
    work = try work.convert(timeBasis: .score, pitchNotation: .keyboard)!
}

let file = try midi.write(works: [work]).file   // a FileWrapper
```

``ExportFileFormat/write(works:options:)`` writes one or more works to a `FileWrapper`,
ready to save or share, as an ``ExportResult``.

``ExportOptions`` adjusts how a format writes. The formats that write sound —
a Standard MIDI File and a JohnnySonic score — render the work first (see
IvorModel’s `Work.rendered(options:)`), so its grace notes, trills, mordents,
tremolos and rolls become the notes that sound, and its fermatas and caesuras
become time; ``ExportOptions/fermataMode`` says how, slowing the tempo over
each hold by default. A harp’s notes marked as harmonics are written an octave
up, where they sound. A Standard MIDI File also marks each fermata with a
marker meta event, in every mode. The ``MIDIExportOptions`` of a Standard MIDI
File give the ticks per quarter note for a score-time work, and the frame rate
and ticks per frame for a wall-time one. A format ignores any option it doesn’t
use, and ``ExportFileFormat/supportedOptions`` lists the ones it does.

### Note values and tuplets

MusicXML, ABC and Guido write each note and rest as note values (see IvorTiming’s
`NoteValue`), so that a score reads well in a notation app. One that no single
value can write, or that would hide a beat, becomes several tied notes, or
several rests: five eighths on the first beat of a 4/4 bar are a half note tied
to an eighth. The beats are the meter’s, so 2+2+3/8 shows its three, and a free
meter has none; or, where a meter table entry has a pulse set by hand, that one’s,
so a plain 7/8 can be written as 2+2+3. A pulse that only divides the meter’s beats
further, such as a 6/8 felt in six, changes nothing. A simple syncopation (eighth,
quarter, eighth) isn’t split.

Notes that share a tuplet are found together and written as one: with a bracket
in MusicXML, as `(3:2:3` in ABC, and as fractions in Guido, where a sextuplet
also gets a `\tuplet` tag. Nested tuplets aren’t recognized, and each of their notes
keeps a ratio of its own.

Notes shorter than a quarter are beamed by the meter’s beats in MusicXML and ABC.
Plain eighths are joined across half a 4/4 bar, or all of a 2/4 or 3/4 one. 5/8 is
beamed as 2+3 and 7/8 as 2+2+3; a meter written in groups, such as 3+2+2/8, keeps
its own, as does a pulse set by hand, and each part of 3/4+3/8 is beamed as it would
be by itself. With ``ExportOptions/beamsEighthsInPairs``, plain eighths are instead
joined a quarter at a time, as in many vocal scores; beats that aren’t whole
quarters, such as 6/8’s, keep their groupings. In MusicXML, only the first beam of
a run of 32nds crosses from one eighth to the next. A rest ends a beam,
unless it lies between two notes of one beat and is no longer than either. In free
meter, which has no beats, each run of short notes is joined a quarter at a time
from its start. Guido is mostly written without beams, since its renderer adds them by
the beat. They’re written only in the bars it would get wrong: those with a pulse set by
hand, a meter of several terms, or imported beams.

A score’s own beams are kept where they differ from these, such as a vocal line’s,
beamed by syllable. Importing MusicXML, ABC or Guido gives the notes of each such group an
`exportBeam` extra, and exporting beams them as it says, whatever the meter, pulse or
options. A group that no longer fits its notes, as after one is deleted or lengthened, is
beamed as usual instead, and so is one with a tied note or one that crosses a bar line.
ABC and Guido say only which notes are joined, not how their inner beams are broken. A
voice with no beams at all in MusicXML or ABC is taken as one whose beams were left out.

A length that no note value fits, such as 1/17, is written in MusicXML with its
`<duration>` but no `<type>`, in Guido as its fraction, and in ABC as the nearest
length ABC can write (see <doc:#Warnings>).

### Dynamic levels

A level between two standard ones, such as one between *p* and *mp*, is written as
the nearer mark, and MusicXML also gets the exact level, in a `<sound>`, so it reads
back unchanged. A level that would only repeat the mark before it gets no new mark.
The levels a MIDI file gives by its notes’ velocities aren’t marked, since they’d
put a mark at nearly every note.

### Warnings

Reading and writing both report what a format couldn’t carry over exactly, as
``ExternWarning`` values in ``ImportResult/warnings`` and
``ExportResult/warnings``: one per kind of loss in each work, with a count. ABC
has no figure after a note, for example, so writing one moves it before the next
note and reports ``ExternWarning/Kind/movedFigureAfterNote``; and it has no
caesura, so writing one drops it and reports
``ExternWarning/Kind/droppedCaesura``. A note length that ABC can’t write, such as
1/17, is rounded to the nearest one it can, and reported as
``ExternWarning/Kind/roundedNoteLength``. ABC has one denominator per meter, so it
writes 3/4+3/8 as (6+3)/8 and reports ``ExternWarning/Kind/mergedMeter``; MusicXML
and Guido write such a meter as it is, and MIDI as 9/8 with a marker that restores
it. A warning never stops a read or write.

What a file’s parser couldn’t use is reported too, for the file rather than for a
work: ``ExternWarning/Kind/lostContent`` counts what was passed over, and
``ExternWarning/Kind/repairedContent`` what was read as the nearest valid thing.
In MusicXML that’s a `<midi-program>` of 0, read as no program, and, for the work, a
`<backup>` past the start of its measure, read as going to the start. IvorMXL
repairs a few other mistakes, but nothing imported depends on them, so there’s no
warning.

### Ornaments in ABC

ABC reads and writes grace groups (with chords in braces, the slash, and a tie
into the main note), trills, both mordents, rolled chords, abcm2ps’s tremolo
marks (`!/!` to `!///!`, and `!trem1!` to `!trem4!` between two notes), and
fermatas — on a note, on a rest, or before a bar line, where it becomes a
fermata mark over the last event. A lone grace note is an eighth and each of a
group a sixteenth, whatever `L:` says, as the ABC renderers read them.

### Grace note timing in MusicXML

MusicXML says how much time each grace note takes, as a percentage of the note
before it (`steal-time-previous`) or after it (`steal-time-following`). Export
writes a grace figure’s timing that way, whether the figure gives a placement or
amounts, so it reads back as an amount on each grace note and sounds the same. A
figure with no timing of its own is written without any.

### Harmonics and brackets

MusicXML, ABC and Guido read and write a note’s mark as a harmonic. MusicXML
marks each note of a chord on its own. ABC and Guido mark only whole chords, so a
chord gets the mark if every note has it; otherwise it’s dropped, reported as
``ExternWarning/Kind/droppedHarmonic``. A harp’s harmonic is kept at the pitch of
its string, an octave below where it sounds. MusicXML export says that’s the
pitch written (`<base-pitch>`), and import moves a harp’s note marked
`<sounding-pitch>` down to its string.

A bracket that keeps a chord from being rolled is MusicXML’s `<non-arpeggiate>`,
which marks only the bracket’s two ends. Import puts every note between them, in
any of the part’s voices, under the bracket, and export writes the ends back.
One that’s missing an end, isn’t over at least two notes struck together, or is
over a rolled chord is dropped on import. ABC and Guido have no such bracket, so
export drops it. Either way it’s reported as
``ExternWarning/Kind/droppedNonArpeggiate``.

### Keys

A work’s key table comes in from every format that has keys and goes back out
to it. MIDI carries one in either time basis: a file imported as wall time keeps
its key signatures at their wall times, and a wall-time work writes them back
out. The other formats are score time only. Each entry is a `Key`: atonal, diatonic (with the mode the
source names, or none where it names none), or custom. A key a format records
but Ivor can’t represent (one with a double sharp or flat, or a microtonal
alteration) is left out on import, and so is one that only repeats the key
before it. Mode names are normalized on round trip: ABC’s `K:Aaeo` comes back
as `K:Am`, and MusicXML’s `<mode>ionian</mode>` as `<mode>major</mode>`.

 Format      | Reads                                       | Writes                                      | Loses
:------      |:-----                                       |:------                                      |:-----
 MIDI        | Key signature meta events of the first track that has any, each as major or minor | A meta event at each key, on the first track | A custom key, written as its nearest diatonic signature; modes other than minor, and no mode, which read back as major; an atonal key, written as C major
 MusicXML    | `<key>` of each part’s first staff, traditional or not, along the play order; `<mode>none</mode>` as atonal | `<key>` at each key, at a measure’s start or in the middle | `<key-octave>`
 ABC         | `K:` fields, in the header and inline, along the play order; `K:none` as atonal | `K:` and inline `[K:…]`, with every note’s accidental written against the key and the bar | No mode, written as major; no key at all, written as `K:C`
 Guido       | `\key`: a number of fifths (no mode), a key name (major or minor), or a free key | `\key`: a key name for major or minor, a number of fifths otherwise, or a free key for a custom key | Modes other than major and minor; an atonal key, written as no sharps or flats
 JohnnySonic | —                                           | —                                           | Every key

### Transposing instruments

A work holds its pitches as they sound; a part’s instruments say how its music
is written (see IvorModel’s `Work.WrittenPitchMap`). The score formats carry
the transposition both ways. MusicXML and ABC write a transposing part at
written pitch, in written keys: a clarinet in B♭ in concert C is written in D,
and a concert key that would need seven or more sharps or flats is written
enharmonically (concert B major for the clarinet is D♭ major). Reading them
back gives concert pitches and keys again. A strand whose instrument differs
from its part’s, so that its transposition does too, is written in its part’s,
with ``ExternWarning/Kind/mismatchedStrandTransposition``, in MusicXML; ABC
writes each strand as a voice of its own, in its own. An instrument that only
sounds an octave lower than written, such as a tenor or guitar, is written at
sounding pitch where the part’s clef, hinted or the instrument’s, already says
so: a treble clef with an 8 below it, or for a voice any clef but treble.

 Format      | Reads                                       | Writes                                      | Loses
:------      |:-----                                       |:------                                      |:-----
 MIDI        | —                                           | Sounding pitches                            | The transposition, though a matched name brings the catalog’s back
 MusicXML    | `<transpose>` (a `<double>` moving pitches an octave, down unless `above`), each change starting a new definition; in a concert score (`<concert-score>`), `<for-part>` instead, and a `<transpose>` there reports ``ExternWarning/Kind/ignoredConcertTranspose``; `<instrument-sound>` as the sound to match by, a malformed one reporting ``ExternWarning/Kind/droppedInstrumentSound`` | `<transpose>` at the part’s start and each change, with the written key; `<instrument-sound>` | The transposition of a strand’s instrument where it differs from its part’s
 ABC         | `transpose=` on a `V:` or `K:` field, as the interval of a matched entry with that many semitones, else the commonest one; `transpose=` beside `middle=`, and `octave=`, move pitches instead | `transpose=` on the voice’s `V:` field (on the `K:` field of a tune with no `V:` fields), the written key as an inline `[K:…]` at the start of the voice, and an inline `[K:… transpose=…]` at each change; a return to concert pitch names the voice’s clef, since ABC writes no `transpose=0` | The interval beyond its semitones: an augmented fourth and a diminished fifth both read back as an augmented fourth, unless a matched entry says otherwise
 Guido       | `\instr`’s `transp` as the pitch class written C sounds as, narrowing the match; with no match, a transposition down to it, within an octave | `transp` for a transposition down by less than an octave, at concert pitch, as guidolib transposes for display | Any other transposition, such as an octave or one upward
 JohnnySonic | —                                           | Sounding pitches                            | The transposition, though a matched name brings the catalog’s back

### Harp pedals

MusicXML alone carries a part’s harp pedal and muffle tables through a round
trip. Export writes a `<harp-pedals>` diagram of the full setting at the
table’s first entry and at every key change after it, and each other entry as
change text in a `<words>` direction: the right foot’s changes on one line over
the left foot’s (`E♭ F♯` over `C♮`). Both go below the part’s last staff. Import reads each
diagram as the pedals it lists, over the setting before it, and change text as
changes to the setting in force, once a diagram has given one; text counts as
changes only when every token has a sign, so a rehearsal letter isn’t read as
a natural. A round trip gives the table back.

Harp muffles go the same way, below the last staff. MusicXML has a mark for
damping all strings, `<damp-all>`, and a general one, `<damp>`: a muffle of all
strings is written as the first, of the bass strings as a bare `<damp>`, and of
a range or named strings as a `<damp>` with `<words>` naming them (`C2–G2`,
`D3 A3`). Import reads each back as written; a `<damp>` whose words aren’t
strings is the bass strings.

ABC and Guido have no signs for either, so export writes them as text, on the
part’s last voice, on the first note or rest at or after each one’s time: the
full setting (`D♮ C♮ B♭ | E♭ F♮ G♮ A♮`) where MusicXML would write a diagram,
the changes elsewhere, and each muffle as `damp` and what it damps (`damp all`,
`damp bass`, `damp C2–G2`). ABC writes each line as an annotation below the
staff; Guido writes a `\text` tag, its lines joined by ` / `. Import doesn’t
read the text back. The other formats drop harp pedals and muffles.

## Playing a work

A ``WorkPerformance`` is a work as a MIDI player plays it: every part’s channel
messages, each at its time in the work, in the order they are sent. It is made
from a work in keyboard pitch and wall time — the initializer returns `nil` for
any other — and, optionally, a realization from IvorModel that says what each
instrument sounds as. A performance plays the notes as they stand, so render
the work first, while it’s still in score time, then convert it:

```swift
let rendered    = try work.rendered().work
let playable    = try rendered.convert(timeBasis: .wall, pitchNotation: .keyboard)!
let performance = WorkPerformance(work: playable)!

performance.duration        // the time of the last event
performance.events          // bank selects, program changes, pan, expression, notes, …
```

Each instrument sounds as the realization assigns it; without an assignment, as
its definition’s default program and bank; without one, as the General MIDI
instrument its name matches; and otherwise as program 1. An entry with no
instrument of its own, and any time before a part’s first entry, plays the
work’s default definition the same way. Event times are exact `WallTime` values, never floating-point
seconds, so events at the same moment stay together; at the same time,
note-offs come first, then bank selects, program changes, pan, expression,
other controllers, and note-ons.

Each part plays on a channel of its own, given in
``WorkPerformance/partChannels``, unless an instrument’s assignment moves it.
A part’s strands share that channel, so one sustain pedal holds both hands of
a piano, except a strand with an instrument table or dynamic map of its own,
which gets a channel of its own; the part’s pan and pedals go out on all of
them. ``WorkPerformance/partChannelSets`` lists every channel each part plays
on. Each note event names its part and strand
(``WorkPerformance/Event/partIndex`` and ``WorkPerformance/Event/strandIndex``),
so a mixer can mute either.
Given an output for each part,
``WorkPerformance/channelOutputs(forPartOutputs:)`` returns an output for each
channel, in the form a MIDI router such as IvorConnect’s `MIDIRouter` takes.

## General MIDI helpers

IvorExtern also extends a few IvorInstrument, IvorModel and IvorMIDI types with the General MIDI
knowledge its formats need:

- ``IvorInstrument/Instrument/generalMIDIInstrument`` gives the General MIDI Level 1
  instrument whose name an instrument’s name matches, if any.
- ``IvorInstrument/Instrument/generalMIDIProgram`` gives the program, and bank, an
  instrument sounds as without an assignment: its default program, else the program its
  name matches.
- ``IvorModel/Patch/generalMIDIName`` gives the General MIDI name of a patch’s sound.
- ``IvorMIDI/MIDIPatch/init(instrument:)`` and ``IvorMIDI/MIDIPatch/init(patch:)`` give the bank and program
  that select an instrument or a patch.
- ``IvorMIDI/MIDIDeviceTuning/init(converter:name:)`` gives the tuning table that tunes a
  device’s keys as a keyboard converter does, such as one built from a work’s keyboard
  layout, for sending to a device with a `MIDITuningCodec`.

## Error handling

Thrown errors conform to `EnhancedError` (from
[XestiTools](https://github.com/eBardX/XestiTools)): each has a `category` of
`"IvorExtern"` and a human-readable `message`. Each also has a `cause`, holding
the error of the lower-level package that failed, if any.

 Type                         | Thrown by
:----                         |:---------
 ``ImportFileFormat/Error``   | ``ImportFileFormat/read(from:options:)``
 ``ExportFileFormat/Error``   | ``ExportFileFormat/write(works:options:)``

Looking up a format returns `nil` for an unsupported tag, and
``WorkPerformance/init(work:realization:partsWithoutExpression:)`` returns
`nil` for a work not in keyboard pitch and wall time.

## Concurrency

IvorExtern is built for Swift 6 strict concurrency. Every public type is a
value type, and every one but ``ExportResult`` — whose `FileWrapper` isn’t
`Sendable` — is `Sendable`, so instances can be freely shared across tasks and
actor boundaries.
