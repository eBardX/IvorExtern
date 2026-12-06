// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
import IvorInstrument
import IvorMXL
import Testing

struct InstrumentCatalogSoundIDTests {
}

// MARK: -

extension InstrumentCatalogSoundIDTests {

    //
    // IvorMXL keeps its list of standard sounds to itself, so each catalog entry's sound is
    // checked the public way: declared on a `<score-instrument>` and run past the validator.
    //
    @Test
    func catalogSoundIDs_areStandardMusicXMLSounds() throws {
        let soundIDs = InstrumentCatalog.entries.compactMap { $0.profile.soundID?.stringValue }
        let scoreInstruments = soundIDs.enumerated().map { index, soundID in
            """
            <score-instrument id="P1-I\(index + 1)"><instrument-name>I\(index + 1)</instrument-name>\
            <instrument-sound>\(soundID)</instrument-sound></score-instrument>
            """
        }
        let musicXML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <score-partwise version="4.0">
            <part-list><score-part id="P1"><part-name>Catalog</part-name>
            \(scoreInstruments.joined(separator: "\n"))
            </score-part></part-list>
            <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>\
            <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>\
            </measure></part>
            </score-partwise>
            """
        let (parsed, diagnostics) = try MXLParser().parse(Data(musicXML.utf8), compressed: false)
        let (normalized, _) = MXLNormalizer().normalize(parsed)
        let (_, issues) = try MXLValidator().validate(normalized)
        let unknownSounds = issues.compactMap { issue -> String? in
            guard case let .unknownInstrumentSound(soundID) = issue
            else { return nil }

            return soundID
        }

        #expect(soundIDs.count == InstrumentCatalog.entries.count)
        #expect(diagnostics.isEmpty)
        #expect(unknownSounds.isEmpty)
    }
}
