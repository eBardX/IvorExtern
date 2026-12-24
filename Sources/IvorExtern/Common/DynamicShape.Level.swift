// © 2026 John Gary Pusey (see LICENSE.md)

internal import IvorModel

private import Foundation
private import XestiNumbers

extension DynamicShape {

    // MARK: Internal Nested Types

    // A level as a score can write it: with the name of the standard level nearest to it.
    internal struct Level {

        // MARK: Internal Initializers

        // `writtenName` is the last level written before this one, which needn't be written again
        // for a level that's only near it.
        internal init(_ dynamic: Dynamic,
                      after writtenName: String? = nil) {
            let nearest = Self._nearestName(to: dynamic)
            let isExact = DynamicShape.namedLevels[nearest] == dynamic

            self.dynamic = dynamic
            self.isExact = isExact
            self.name = isExact || nearest != writtenName ? nearest : nil
        }

        // MARK: Internal Instance Properties

        internal let dynamic: Dynamic

        // Whether the level is just what the standard one's name says.
        internal let isExact: Bool

        // The name to write, or `nil` if what's written before says as much.
        internal let name: String?
    }
}

// MARK: -

extension DynamicShape.Level {

    // MARK: Private Type Methods

    // The name of the standard level that sounds nearest: loudness goes by the ratio between
    // levels. Silence has the softest one's.
    private static func _nearestName(to dynamic: Dynamic) -> String {
        let nearest = DynamicShape.namedLevels.min {
            abs(log($0.value.doubleValue / dynamic.doubleValue)) < abs(log($1.value.doubleValue / dynamic.doubleValue))
        }

        return dynamic.doubleValue > 0 ? nearest?.key ?? "pppp" : "pppp"
    }
}

// MARK: - Equatable

extension DynamicShape.Level: Equatable {
}

// MARK: - Sendable

extension DynamicShape.Level: Sendable {
}
