import Foundation
import Testing

@testable import LiftCore

extension LiftCoreSuites.ContractTests {
    /// Three boards: a rated set beside a tape with a line of most kinds, the rest before a styled set, and a hold in a pair that warms up.
    /// Between them they have every optional, so Kotlin's mirror has to name each of them.
    @Test func theBoardMatchesTheContract() throws {
        try check(BoardScreen.contractSet, against: "board-set.json")
        try check(BoardScreen.contractRest, against: "board-rest.json")
        try check(BoardScreen.contractHold, against: "board-hold.json")

        let boards = try ["board-set.json", "board-rest.json", "board-hold.json"].map { name in
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
            let screen = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            return try #require(screen["board"] as? [String: Any])
        }
        func keys(_ path: String...) -> Set<String> {
            var found: [Any] = boards
            for step in path { found = found.compactMap { ($0 as? [String: Any])?[step] }.flatMap { $0 as? [Any] ?? [$0] } }
            return Set(found.compactMap { $0 as? [String: Any] }.flatMap(\.keys))
        }
        #expect(keys() == ["sessionID", "pane", "set", "rest", "logger", "tape"])
        #expect(
            keys("set") == [
                "itemID", "setID", "style", "superset", "block", "muscle", "exercise", "exercises", "name", "warmup", "fast", "number", "count",
                "placeBlock", "strip", "lastTime", "supersetLine", "prompt", "holdSeconds", "plates",
            ])
        #expect(keys("rest") == ["exercise", "exercises", "name", "nextPlates"] && keys("logger") == ["name", "instructions"])
        #expect(keys("tape") == ["stage", "blockWeek", "checkIn", "rows", "resting", "restAfterSeconds", "doneByMillis"])
        #expect(
            keys("tape", "rows") == ["itemID", "name", "startMillis", "warmups", "ticks", "line", "current", "shown", "done"]
                && keys("tape", "rows", "ticks") == ["state", "rating", "fast"])
        #expect(
            keys("tape", "rows", "line") == [
                "kind", "warmup", "fast", "number", "count", "style", "target", "words", "sets", "reps", "seconds", "styled", "load",
            ])
    }
}

extension BoardScreen {
    private static let session = "8D1E6A42-5B73-4C09-9F2D-71A0C4E8B35D"
    private static let bench = "2F6C0B1A-93D4-4E57-A8B1-0C5E7D9F1423"
    private static let curl = "B47A9E30-1C5F-4D82-8E66-D2F3A1B09C74"
    private static let fly = "61D5F8C2-7A0E-4B39-B5C4-3E9812AF6D07"
    private static let climb = "E90B3D7F-2846-4A1C-9D53-8F6A70C1B2E5"
    private static let stretch = "0A7C4E19-D3B6-4F28-8512-B6E9F0D47A3C"

    private static let kg725 = LoadView(kind: .external, amount: 72.5, unit: "kg")
    private static let kg45 = LoadView(kind: .external, amount: 45, unit: "kg")

    private static func value(_ load: LoadView?, _ reps: Int, seconds: Int? = nil) -> SetLineView {
        SetLineView(kind: seconds == nil ? "load" : "duration", seconds: seconds, reps: reps, load: load, parts: [], plus: false)
    }

    private static func line(
        _ kind: String, fast: Bool = false, place: (Int, Int)? = nil, style: String? = nil, target: SetLineView? = nil, words: String? = nil,
        sets: Int? = nil, reps: Int? = nil, seconds: Int? = nil, styled: String? = nil, load: LoadView? = nil
    ) -> TapeLineView {
        TapeLineView(
            kind: kind, warmup: false, fast: fast, number: place?.0, count: place?.1, style: style, target: target, words: words, sets: sets,
            reps: reps, seconds: seconds, styled: styled, load: load)
    }

    private static func row(
        _ id: String, _ name: String, start: Int64? = nil, warmups: [Bool] = [], _ ticks: [TickView], _ line: TapeLineView, current: Bool = false,
        shown: Bool = false, done: Bool = false
    ) -> TapeRowView {
        TapeRowView(
            itemID: id, name: name, startMillis: start, warmups: warmups, ticks: ticks, line: line, current: current, shown: shown, done: done)
    }

    private static func ticks(_ states: String...) -> [TickView] { states.map { TickView(state: $0, rating: nil, fast: false) } }

    /// The second of two work sets of bench press, with a fast one to come: `board-set.json`.
    static let contractSet = BoardScreen(
        board: BoardView(
            sessionID: session, pane: "set",
            set: BoardSetView(
                itemID: bench, setID: "C3A81F56-04E7-49DB-A2C9-5D7E10B6F384", style: nil, superset: false, block: "Main lifts", muscle: "Chest",
                exercise: 1, exercises: 5, name: "Bench press", warmup: false, fast: false, number: 2, count: 2, placeBlock: nil,
                strip: ["done", "now"], lastTime: value(LoadView(kind: .external, amount: 70, unit: "kg"), 7), supersetLine: nil, prompt: "rate",
                holdSeconds: nil, plates: PlatesView(perSide: [25, 1.25], kilograms: [25, 1.25], side: 26.25, bar: 20, unit: "kg")),
            rest: nil, logger: nil,
            tape: TapeView(
                stage: "week", blockWeek: 2, checkIn: false,
                rows: [
                    row(
                        bench, "Bench press", warmups: [true, true],
                        [
                            TickView(state: "done", rating: "orange", fast: false), TickView(state: "now", rating: nil, fast: false),
                            TickView(state: "open", rating: nil, fast: true),
                        ], line("set", place: (2, 2), target: value(kg725, 8)), current: true, shown: true),
                    row(
                        curl, "Seated leg curl", start: 1_792_425_060_000, ticks("open", "open"),
                        line("sets", sets: 2, reps: 12, styled: "2 × 12, then a drop set", load: kg45)),
                    row(fly, "Plank", start: 1_792_425_600_000, ticks("open", "open"), line("sets", sets: 2, reps: 1, seconds: 45)),
                    row(climb, "Stair climber, zone 2", start: 1_792_425_900_000, ticks("open"), line("cardio", words: "20 min · steady")),
                    row(stretch, "Couch stretch", start: 1_792_427_100_000, ticks("open"), line("block", words: "Mobility")),
                ], resting: false, restAfterSeconds: 180, doneByMillis: 1_792_427_220_000)))

    /// Between two sets of a leg curl, the drop set next, with the bench press done and its fast set left: `board-rest.json`.
    static let contractRest = BoardScreen(
        board: BoardView(
            sessionID: session, pane: "rest", set: nil,
            rest: BoardRestView(
                exercise: 2, exercises: 3, name: "Seated leg curl",
                nextPlates: PlatesView(perSide: [45], kilograms: [20.41], side: 45, bar: 45, unit: "lb")),
            logger: nil,
            tape: TapeView(
                stage: "deload", blockWeek: nil, checkIn: true,
                rows: [
                    row(
                        bench, "Bench press", warmups: [true],
                        [TickView(state: "done", rating: "green", fast: false), TickView(state: "skipped", rating: nil, fast: true)], line("done"),
                        done: true),
                    row(
                        curl, "Seated leg curl",
                        [TickView(state: "done", rating: "red", fast: false), TickView(state: "next", rating: nil, fast: false)],
                        line("restThenSet", place: (2, 2), style: "dropSet"), current: true, shown: true),
                    row(fly, "Plank", ticks("skipped"), line("skipped"), done: true),
                ], resting: true, restAfterSeconds: 105, doneByMillis: 1_792_425_600_000)))

    /// A drill of a pair to hold, its clock not begun, and the tape outside a block: `board-hold.json`. The logger, which no board has
    /// beside a set, is a mobility test's, so the file has every part.
    static let contractHold = BoardScreen(
        board: BoardView(
            sessionID: session, pane: "set",
            set: BoardSetView(
                itemID: stretch, setID: "7E2D95B0-F1A3-4C68-B07E-94C6D1A8E235", style: "restPause", superset: true, block: nil, muscle: nil,
                exercise: 1, exercises: 2, name: "Couch stretch", warmup: false, fast: false, number: 1, count: 1, placeBlock: "Mobility",
                strip: [], lastTime: nil, supersetLine: "Warm up both, then alternate", prompt: "hold", holdSeconds: 45, plates: nil),
            rest: nil, logger: BoardLoggerView(name: "Hip 90/90", instructions: "Sit with both knees bent to 90°."),
            tape: TapeView(
                stage: nil, blockWeek: nil, checkIn: false,
                rows: [
                    row(stretch, "Couch stretch", ticks("now"), line("set", place: (1, 1), target: value(nil, 1, seconds: 45)), current: true),
                    row(
                        climb, "Stair climber, zone 2", start: 1_792_425_060_000, ticks("open"), line("cardio", words: "20 min · steady"), shown: true
                    ),
                ], resting: false, restAfterSeconds: nil, doneByMillis: nil)))
}
