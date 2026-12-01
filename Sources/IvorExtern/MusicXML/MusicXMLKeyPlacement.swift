// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL
internal import IvorTiming

// Where `placeMusicXMLKeys(_:in:)` puts each key: by bar index,
// in the opening `<attributes>` of the bar it starts, or by beat time, as
// `<attributes>` of its own in the middle of a bar.
internal typealias MusicXMLKeyPlacement = (barKeys: [Int: MXLKey], midBarKeys: [BeatTime: MXLMusicItem])
