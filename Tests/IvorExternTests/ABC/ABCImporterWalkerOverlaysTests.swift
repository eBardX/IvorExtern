// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiTools

struct ABCImporterWalkerOverlaysTests {
}

// MARK: -

extension ABCImporterWalkerOverlaysTests {
    @Test
    func beginOverlay_isAnotherVoiceOnItsStaff() throws {
        let part = try onlyABCPart("""
            X:1
            T:Overlay
            M:4/4
            L:1/4
            K:C
            c d e f & C D E F|g4|
            """)

        #expect(part.strands.count == 2)
        #expect(part.strands[0].noteTable.map(\.startPitch) == [.c5, .d5, .e5, .f5, .g5])
        #expect(part.strands[1].noteTable.map(\.startPitch) == [.c4, .d4, .e4, .f4])
        #expect(part.strands[1].noteTable.map(\.attack) == part.strands[0].noteTable.prefix(4).map(\.attack))
    }

    @Test
    func beginOverlay_twice_givesTwoMoreVoices() throws {
        let part = try onlyABCPart("""
            X:1
            T:Overlays
            M:4/4
            L:1/4
            K:C
            c4 & E4 & G,4|
            """)

        #expect(part.strands.map { $0.noteTable.map(\.startPitch) } == [[.c5], [.e4], [.g3]])
        #expect(part.strands.allSatisfy { $0.noteTable.map(\.attack) == [.zero] })
    }

    @Test
    func endOverlays_resumesTheVoiceAtTheEndOfItsBar() throws {
        let part = try onlyABCPart("""
            X:1
            T:Overlay
            M:4/4
            L:1/4
            K:C
            c d e f & C D|g4|
            """)

        #expect(part.strands[0].noteTable.map(\.attack) == [.zero, scoreTime(1, 4), scoreTime(1, 2), scoreTime(3, 4), scoreTime(1)])
        #expect(part.strands[1].noteTable.map(\.startPitch) == [.c4, .d4])
    }
}
