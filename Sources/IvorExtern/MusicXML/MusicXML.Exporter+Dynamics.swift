// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorMXL

// A level is written as its name, with the exact level in the `dynamics` of a `<sound>` beside it
// where the name alone doesn't say it. The importer goes by the `<sound>`.
extension MusicXML.Exporter {

    // MARK: Internal Type Methods

    // The `<direction>` for a mark: its own text if it has one (`sfz`), and otherwise the name of
    // its level. A text that names no level leaves the level as it was.
    internal static func makeDynamicsDirection(_ level: DynamicShape.Level,
                                               mark: String?) -> MXLDirection {
        guard let mark
        else { return _makeDirection([_levelContent(level)], sound: _sound(level)) }

        let item = convertToMusicXMLDynamics(mark: mark)
        let namedLevel = convertToDynamic(item)
        let isExact = namedLevel == nil || namedLevel == level.dynamic

        return _makeDirection([.dynamics([MXLDynamics(items: [item])])],
                              sound: isExact ? nil : makeMusicXMLDynamicsSound(level.dynamic))
    }

    // The level at one end of a ramp and what's written there, in one `<direction>`, if there's
    // either.
    internal static func makeRampItems(level: DynamicShape.Level?,
                                       content: MXLDirection.Kind.Content?) -> [MXLMusicItem] {
        guard level != nil || content != nil
        else { return [] }

        return [.direction(_makeDirection([level.flatMap(_levelContent), content], sound: level.flatMap(_sound)))]
    }

    // MARK: Private Type Methods

    private static func _levelContent(_ level: DynamicShape.Level) -> MXLDirection.Kind.Content? {
        level.name.map { .dynamics([MXLDynamics(items: [convertToMusicXMLDynamics(mark: $0)])]) }
    }

    // A `<direction>` has to hold something, so a `<sound>` alone goes behind empty words.
    private static func _makeDirection(_ contents: [MXLDirection.Kind.Content?],
                                       sound: MXLSound?) -> MXLDirection {
        let kinds = contents.compactMap(\.self).map { MXLDirection.Kind(content: $0) }

        return MXLDirection(kind: kinds.isEmpty ? [MXLDirection.Kind(content: .text(""))] : kinds,
                            sound: sound)
    }

    private static func _sound(_ level: DynamicShape.Level) -> MXLSound? {
        level.isExact ? nil : makeMusicXMLDynamicsSound(level.dynamic)
    }
}
