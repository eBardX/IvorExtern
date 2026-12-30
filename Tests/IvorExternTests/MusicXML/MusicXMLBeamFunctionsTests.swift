// © 2026 John Gary Pusey (see LICENSE.md)

@testable import IvorExtern
import IvorModel
import IvorMXL
import Testing

struct MusicXMLBeamFunctionsTests {
}

// MARK: -

extension MusicXMLBeamFunctionsTests {
    @Test
    func convertToExportBeams_readsThemInOrder() throws {
        let one = try #require(MXLBeamLevel(uintValue: 1))
        let two = try #require(MXLBeamLevel(uintValue: 2))

        #expect(convertToExportBeams([MXLBeam(value: .backwardHook, number: two), MXLBeam(value: .end, number: one)]) == [.end, .backwardHook])
        #expect(convertToExportBeams([MXLBeam(value: .begin, number: two)]).isEmpty)
        #expect(convertToExportBeams([]).isEmpty)
    }

    @Test
    func convertToMusicXMLBeams_numbersEachBeam() {
        let beams = convertToMusicXMLBeams([.begin, .continue, .end, .forwardHook, .backwardHook])

        #expect(beams.map(\.value) == [.begin, .continue, .end, .forwardHook, .backwardHook])
        #expect(beams.map(\.number.uintValue) == [1, 2, 3, 4, 5])
    }

    // The chord's beam is on its first note alone.
    @Test
    func write_shortNotes_areBeamed() throws {
        let noteTable = try exportVoiceNotes("C5 0 2, E5 0 2, D5 2 1, E5 3 1, F5 4 12")
        let score = try MusicXML.Exporter().convert(standardScoreWork(parts: [Part(name: "P", noteTable: noteTable)]))
        let beams = score.parts.flatMap(\.measures).flatMap(\.items).compactMap { item -> [MXLBeamValue]? in
            guard case let .note(note) = item
            else { return nil }

            return note.beam.map(\.value)
        }

        #expect(beams == [[.begin], [], [.continue, .begin], [.end, .end], []])
    }
}
