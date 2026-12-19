// © 2026 John Gary Pusey (see LICENSE.md)

// Guido music with gradual tempo changes, each with the tempo map it should read as, for the
// tempo map builder's tests.
extension Fixtures {

    // MARK: Internal Type Properties

    // Each entry as its time in quarter notes, its tempo in quarter notes per
    // minute, and its text. A score with no tempo starts at ♩ = 60. The first few
    // name no target: a quarter slower, or a third faster, and held.
    static let guidoTempoOneVoice: [(String, [String])] = [(#"\rit(c/4 d) e"#, ["0 60", "2 45"]),
                                                           (#"\accel(c/4 d) e"#, ["0 60", "2 80"]),
                                                           (#"\tempo<"","1/4=80"> c/4 \ritBegin d e \ritEnd f"#, ["0 80", "1 80", "3 60"]),
                                                           // The next numbered tempo, at the end or after a rest.
                                                           (#"\tempo<"","1/4=80"> \rit(c/4 d) \tempo<"Meno","1/4=50"> e"#, ["0 80", "2 50 Meno"]),
                                                           (#"\rit(c/4 d) _ \tempo<"Meno","1/4=25"> e"#, ["0 60", "2 25", "3 25 Meno"]),
                                                           (#"\rit(c/4 d) e \tempo<"Meno","1/4=25"> f"#, ["0 60", "2 45", "3 45", "3 25 Meno"]),
                                                           // One that goes the other way is where the music goes next.
                                                           (#"\rit(c/4 d) \tempo<"a tempo","1/4=60"> e"#, ["0 60", "2 45", "2 60 a tempo"]),
                                                           (#"\accel(c/4 d) \tempo<"","1/4=50"> e"#, ["0 60", "2 80", "2 50"]),
                                                           // The change's own text.
                                                           (#"\rit<after="[1/4]=30">(c/4 d) e"#, ["0 60", "2 30"]),
                                                           (#"\rit<after="[1/4]=100">(c/4 d) e"#, ["0 60", "2 45"]),
                                                           (#"\rit<after="[1/4]=30">(c/4 d) \tempo<"","1/4=25"> e"#, ["0 60", "2 25"]),
                                                           // Words return to the tempo before, at once or later, but only once.
                                                           (#"\rit(c/4 d) \tempo<"a tempo"> e"#, ["0 60", "2 45", "2 60 a tempo"]),
                                                           (#"\rit(c/4 d) e f \tempo<"a tempo"> e \tempo<"dolce"> f"#,
                                                            ["0 60", "2 45", "4 45", "4 60 a tempo"]),
                                                           (#"\rit(c/4) \rit(d) \tempo<"a tempo"> e"#, ["0 60", "1 45", "2 33.75", "2 60 a tempo"]),
                                                           (#"\rit(c/4) \tempo<"","1/4=30"> \tempo<"a tempo"> e"#, ["0 60", "1 30", "1 60 a tempo"]),
                                                           (#"\rit(c/4) \tempo<"","1/4=30"> d \rit(e) \tempo<"a tempo"> f"#,
                                                            ["0 60", "1 30", "2 30", "3 22.5", "3 30 a tempo"]),
                                                           (#"c/4 \tempo<"dolce"> d"#, []),
                                                           // The same tempo again is one entry, where a ramp can start.
                                                           (#"\tempo<"","1/4=80"> c/4 \tempo<"dolce","1/4=80"> \rit(d) e"#,
                                                            ["0 80", "1 80 dolce", "2 60"]),
                                                           // A tempo inside the span ends it; words there don't.
                                                           (#"\ritBegin c/4 d \tempo<"","1/4=30"> e \ritEnd f"#, ["0 60", "2 30"]),
                                                           (#"\ritBegin c/4 \tempo<"poco a poco"> d \ritEnd f"#, ["0 60", "2 45"]),
                                                           // Never ended.
                                                           (#"\ritBegin c/4 d"#, []),
                                                           // Numbers given only in the text.
                                                           (#"\tempo<"[1/4] = 66"> c/4"#, ["0 66"]),
                                                           (#"\tempo<"Moderato [1/4] = 90"> c/4"#, ["0 90 Moderato"]),
                                                           (#"\tempo<"[1/8] = [1/8]"> c/4"#, [])]

    static let guidoTempoSeveralVoices: [(String, [String])] = [(#"{ [ \rit(c/4 d) e ], [ \rit(c/4 d) e ] }"#, ["0 60", "2 45"]),
                                                                (#"{ [ \rit(c/4 d) e ], [ c/4 \rit(d e) ] }"#, ["0 60", "2 45"]),
                                                                (#"{ [ \rit(c/4 d) e ], [ \rit<after="[1/4]=30">(c/4 d) e ] }"#, ["0 60", "2 30"]),
                                                                (#"{ [ \rit(c/4 d) \tempo<"a tempo"> e ], [ c/4 d \tempo<"a tempo"> e ] }"#,
                                                                 ["0 60", "2 45", "2 60 a tempo"])]
}
