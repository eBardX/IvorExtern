// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import Testing

struct GuidoExporterBeamWriterTests {
}

// MARK: -

extension GuidoExporterBeamWriterTests {
    @Test
    func write_barsGuidoLibBeamsRight_haveNoBeams() throws {
        let work = try readGuido("[ \\meter<\"2/4\"> c1*1/8 d e f | g a b c ]")

        #expect(try !writeGuido(work).contains("beam"))
    }

    // guidolib draws no beam that starts with a grace note.
    @Test
    func write_graceNoteBeforeABeam_comesFirst() throws {
        let work = try readGuido("[ \\meter<\"2/4\"> \\beam(\\grace(g1*1/16) c1*1/8 d) \\beam(e f) ]")
        let text = try writeGuido(work)

        #expect(text.contains(") \\beamBegin:1 c1*1/8 d1*1/8 \\beamEnd:1"))
        #expect(try beamHints(readGuido(text)) == "b e b e")
    }

    // Only the hinted bar's beams are written, and guidolib joins none of its other notes.
    @Test
    func write_hintedBar_hasItsBeams() throws {
        let work = try readGuido("[ \\meter<\"2/4\"> \\beamsOff c1*1/8 \\beam(d e) f | \\beamsAuto g a b c2 ]")

        #expect(try writeGuido(work).contains("\\beamsOff c1*1/8 \\beamBegin:1 d1*1/8 e1*1/8 \\beamEnd:1 f1*1/8 | \\beamsAuto g1*1/8 a1*1/8"))
    }

    // guidolib leaves the last five notes of such a bar unjoined.
    @Test
    func write_meterOfSeveralTerms_writesItsBeams() throws {
        let work = try readGuido("[ \\meter<\"3/4+3/8\"> c1*1/8 d e f g a b c2 d | \\meter<\"2/4\"> c1*1/8 d e f ]")
        let text = try writeGuido(work)

        #expect(text.contains("a1*1/8 \\beamEnd:1 \\beamBegin:1 b1*1/8 c2*1/8 d2*1/8 \\beamEnd:1"))
        #expect(text.components(separatedBy: "beamBegin").count == 3)
    }

    @Test
    func write_pulseSetByHand_writesItsBeams() throws {
        var work = try readGuido("[ \\meter<\"7/8\"> c1*1/8 d e f g a b | c d e f g a b ]")
        let entryID = try #require(work.meterTable?.first?.entryID)
        let pulse = ["3/8", "1/4", "1/4"].compactMap { ScoreDuration(plain: $0) }

        _ = try work.modifyMeterTable { try? $0.update(entryID: entryID, meter: meter("7/8"), customPulse: pulse) }

        let text = try writeGuido(work)

        #expect(text.contains("\\beamsOff \\beamBegin:1 c1*1/8 d1*1/8 e1*1/8 \\beamEnd:1 \\beamBegin:1 f1*1/8 g1*1/8 \\beamEnd:1"))
        #expect(!text.contains("beamsAuto"))
    }
}
