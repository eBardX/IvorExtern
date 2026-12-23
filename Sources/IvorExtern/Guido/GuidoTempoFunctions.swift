// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorGMN
internal import IvorModel
internal import IvorTiming

private import Foundation
private import XestiTools

// MARK: Internal Functions

// A tempo map as tags: a `\tempo` for each entry, and around each ramp between
// two of them an `\accelBegin` or `\ritBegin` after the first's and its end
// before the second's. Tempos are compared as they're written, since a whole
// number of beats may hide a small difference.
internal func convertToGuidoTempoTags(_ tempoMap: TempoMap) -> [(ScoreTime, GMNTag)] {
    let tempos = tempoMap.compactMap { entry in
        convertToGuidoTempo(entry.tempo, text: stringValue(entry.extras, .tempoText)).map { (entry.scoreTime, $0) }
    }
    var tags: [(ScoreTime, GMNTag)] = []
    var identValue: UInt = 1

    for (index, (time, tempo)) in tempos.enumerated() {
        tags.append((time, .tempo(tempo)))

        guard index + 1 < tempos.count,
              case let (nextTime, next) = tempos[index + 1],
              nextTime > time,
              let speed = tempo.metronome.flatMap(convertToTempo)?.numberValue,
              let nextSpeed = next.metronome.flatMap(convertToTempo)?.numberValue,
              speed != nextSpeed,
              let ident = GMNTag.Ident(uintValue: identValue)
        else { continue }

        let direction: GMNTempoChange.Direction = nextSpeed > speed ? .accelerando : .ritardando

        tags.append((time, .tempoChange(GMNTempoChange(ident: ident, direction: direction, span: .begin).require())))
        tags.append((nextTime, .tempoChange(GMNTempoChange(ident: ident, direction: direction, span: .end).require())))

        identValue += 1
    }

    return tags
}

// The metronome mark written in a `\tempo` or tempo change's text, as
// guidolib draws one, with note values in brackets ("Moderato [1/4] = 90"),
// and the text without it; `nil` if there's none.
internal func convertToMetronome(text: String) -> (metronome: GMNTempo.Metronome, text: String)? {
    guard let match = text.firstMatch(of: /\[\s*(\d+\/\d+)\s*\]\s*=\s*(?:\[\s*(\d+\/\d+)\s*\]|(\d+))/),
          let right = match.output.2 ?? match.output.3,
          let metronome = GMNTempo.Metronome("\(match.output.1)=\(right)")
    else { return nil }

    return (metronome, text.replacingCharacters(in: match.range, with: "").normalizingWhitespace())
}

// What a `\tempo` tag says, at `scoreTime`. Its `bpm` is its tempo, or failing
// that a mark in its text (see `convertToMetronome(text:)`). `nil` for a note
// equivalence, which states no tempo, or a tag that says nothing.
internal func convertToTempoEvent(_ tag: GMNTempo,
                                  at scoreTime: ScoreTime) -> Guido.Importer.TempoEvent? {
    if let metronome = tag.metronome {
        return convertToTempo(metronome).map { Guido.Importer.TempoEvent(scoreTime: scoreTime, tempo: $0, text: tag.tempo.nilIfEmpty) }
    }

    if let mark = convertToMetronome(text: tag.tempo) {
        return convertToTempo(mark.metronome).map { Guido.Importer.TempoEvent(scoreTime: scoreTime, tempo: $0, text: mark.text.nilIfEmpty) }
    }

    return tag.tempo.nilIfEmpty.map { Guido.Importer.TempoEvent(scoreTime: scoreTime, tempo: nil, text: $0) }
}
