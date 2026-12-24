// © 2026 John Gary Pusey (see LICENSE.md)

import Foundation
@testable import IvorExtern
import IvorGMN
import IvorModel
import IvorTiming
import IvorTuning
import Testing
import XestiNumbers

struct GuidoImporterWalkerRepeatsTests {
}

// MARK: -

extension GuidoImporterWalkerRepeatsTests {
    @Test(arguments: [("[ c d e ]", false),
                      ("[ c \\repeatEnd d ]", true),
                      ("[ c \\volta<\"1\">( d ) ]", true),
                      ("[ c d \\daCapo ]", true),
                      ("[ \\beam( c \\repeatBegin d ) ]", true),
                      ("[ \\slur( c \\repeatBegin d ) ]", false)])
    func hasRepeatMark(gmn: String,
                       expected: Bool) throws {
        #expect(try Guido.Importer.Walker(variables: [:]).hasRepeatMark(guidoVoice(gmn)) == expected)
    }

    // A tag or a variable is laid out in its place only if it holds a mark, and a tag that means
    // something for its notes never is.
    @Test(arguments: [("[ c \\repeatBegin d \\repeatEnd ]", ["note", "open", "note", "close"]),
                      ("[ c \\repeatEnd( d e ) ]", ["note", "note", "note", "close"]),
                      ("[ \\volta<\"1, 2\">( c ) ]", ["ending 1,2", "note", "endingEnd"]),
                      ("[ \\voltaBegin<\"1\"> c \\voltaEnd ]", ["ending 1", "note", "endingEnd"]),
                      ("[ c \\fine d ]", ["note", "jump", "note"]),
                      ("[ \\beam( c \\repeatEnd d ) ]", ["note", "close", "note"]),
                      ("[ \\beam( c d ) ]", ["other"]),
                      ("[ \\slur( c \\repeatEnd d ) ]", ["other"])])
    func repeatItems_layOutTheVoice(gmn: String,
                                    expected: [String]) throws {
        let items = try Guido.Importer.Walker(variables: [:]).repeatItems(guidoVoice(gmn))

        #expect(repeatItemSummary(items) == expected)
    }

    // What a note that gives no length or octave takes from the notes written before it.
    @Test
    func repeatItems_rememberWhatComesBeforeThem() throws {
        let items = try Guido.Importer.Walker(variables: [:]).repeatItems(guidoVoice("[ c1/4 \\repeatBegin d2/8 e ]"))

        #expect(items.map(\.start) == [.zero, scoreTime(1, 4), scoreTime(1, 4), scoreTime(3, 8)])
        #expect(items.map(\.hasLength) == [true, false, true, true])
        #expect(items.last?.lastDuration == Guido.Duration(numberValue: Number(numerator: 1, denominator: 8)))
        #expect(items.last?.lastOctave == GMNPitch.Octave(intValue: 2))
    }

    @Test
    func repeatItems_variable_isLaidOutOnlyIfItHoldsAMark() throws {
        let score = try Guido.Parser().parse(Data("$r = \"c \\repeatEnd\"; $n = \"c d\"; [ $r $n ]".utf8))
        let variables = Dictionary(uniqueKeysWithValues: score.variables.map { ($0.name, $0) })
        let walker = Guido.Importer.Walker(variables: variables)
        let items = try walker.repeatItems(#require(score.voices.first))

        #expect(repeatItemSummary(items) == ["note", "close", "other"])
    }

    @Test
    func walk_playsThePlansOrder() throws {
        let walker = Guido.Importer.Walker(variables: [:])
        let items = try walker.repeatItems(guidoVoice("[ c1/4 \\repeatBegin d e \\repeatEnd f ]"))
        let plan = try Guido.Importer.RepeatPlan([items])
        var context = Guido.Importer.Context()

        try walker.walk(items, plan: #require(plan), &context)
        try context.flushPendingNote()

        #expect(context.currentScoreTime == scoreTime(6, 4))
        #expect(context.noteTable.sorted { $0.attack < $1.attack }.map(\.startPitch) == [.c4, .d4, .e4, .d4, .e4, .f4])
    }

    // The second voice has no marks, and ends before the first does.
    @Test
    func walk_shorterVoice_waitsForTheOthers() throws {
        let walker = Guido.Importer.Walker(variables: [:])
        let marked = try walker.repeatItems(guidoVoice("[ c1/4 d \\repeatEnd e ]"))
        let shorter = try walker.repeatItems(guidoVoice("[ g1/4 ]"))
        let plan = try Guido.Importer.RepeatPlan([marked, shorter])
        var context = Guido.Importer.Context()

        try walker.walk(shorter, plan: #require(plan), &context)
        try context.flushPendingNote()

        #expect(context.noteTable.map(\.attack).sorted() == [.zero, scoreTime(2, 4)])
        #expect(context.currentScoreTime == scoreTime(4, 4))
    }
}
