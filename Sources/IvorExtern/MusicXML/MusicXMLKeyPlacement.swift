// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL
internal import IvorTiming

// Where `placeMusicXMLKeys(_:in:)` puts each key and transposition: by bar
// index, in the opening `<attributes>` of the bar it starts, or by score time,
// as `<attributes>` of their own in the middle of a bar.
internal typealias MusicXMLKeyPlacement = (barKeys: [Int: MXLKey],
                                           barTransposes: [Int: MXLTranspose],
                                           midBarKeys: [ScoreTime: MXLMusicItem])
