// © 2025–2026 John Gary Pusey (see LICENSE.md)

internal import Foundation
internal import IvorModel

internal protocol ImporterProtocol: Sendable {

    // MARK: Internal Instance Properties

    var optionDefaults: [ImportOptions.Key: Bool] { get }
    var readableFileFormats: [FileFormat] { get }
    var supportedOptions: Set<ImportOptions.Key> { get }

    // MARK: Internal Instance Methods

    func read(from file: FileWrapper,
              as fileFormat: FileFormat,
              options: ImportOptions,
              warnings: WarningCollector) throws -> [Work]
}

// MARK: -

extension ImporterProtocol {

    // MARK: Internal Instance Properties

    // The on-or-off options that are on unless asked otherwise (see `ImportOptions.isOn`).
    internal var optionDefaults: [ImportOptions.Key: Bool] {
        [:]
    }
}
