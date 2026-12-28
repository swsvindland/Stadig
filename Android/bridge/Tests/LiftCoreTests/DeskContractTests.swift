import Foundation
import Testing

@testable import LiftCore

extension LiftCoreSuites.ContractTests {
    /// Between them the files have every optional, so Kotlin's mirror has to name each of them.
    @Test func programsDeskMatchesTheContract() throws {
        try check(DeskRequest.contractAll, against: "desk-request.json")
        try check(DeskScreen.contractThis, against: "desk-screen.json")
        try check(DeskScreen.contractNext, against: "desk-screen-next.json")
        try check(DeskScreen.contractNone, against: "desk-screen-none.json")

        #expect(Set(try desks("desk-request.json").keys) == ["pane", "selected"])
        // What isn't there is left out, not written as null.
        #expect(Set(try desks("desk-screen-none.json").keys) == ["kind", "hasNext", "nextPlanned", "offersNextBlock"])
        let this = try desks("desk-screen.json")
        #expect(this["selected"] != nil)
        let desk = try #require(this["desk"] as? [String: Any])
        #expect(desk["deloadReason"] != nil && desk["heat"] != nil && desk["starts"] == nil)
        #expect((try desks("desk-screen-next.json")["desk"] as? [String: Any])?["starts"] != nil)
        let weeks = try #require(desk["weeks"] as? [[String: Any]])
        #expect(weeks.map { $0["state"] as? String } == ["done", "now", nil, "heaviest", "deload"])
        let days = try #require(desk["days"] as? [[String: Any]])
        #expect(days.map { $0["mobilityMinutes"] != nil } == [true, false] && days.map { $0["next"] != nil } == [true, false])
        #expect(days.map { $0["nextMinutes"] != nil } == [true, false])
        let rows = try #require(days[0]["rows"] as? [[String: Any]])
        for key in ["pair", "score", "estimate"] { #expect(rows.map { $0[key] != nil } == [true, false], "\(key)") }
        let cells = try rows.flatMap { try #require($0["cells"] as? [[String: Any]]) }
        let seen = Set(cells.flatMap(\.keys))
        #expect(
            seen == ["state", "sets", "reps", "load", "seconds", "ratings", "style", "styleTag", "change", "share"], "every optional of a cell")
        #expect(Set(cells.compactMap { $0["state"] as? String }) == ["done", "next", "planned", "missed"])
        #expect(Set(cells.compactMap { $0["styleTag"] as? String }) == ["pause", "drop"])
        let cardio = try #require(days[0]["cardio"] as? [[String: Any]])
        #expect(Set(cardio[0].keys) == ["slotID", "name", "summary", "short"])
    }

    @Test func aSlotMatchesTheContract() throws {
        try check(SlotRequest.contractAll, against: "slot-request.json")
        try check(SlotScreen.contractLift, against: "slot-screen.json")
        try check(SlotScreen.contractCardio, against: "slot-screen-cardio.json")
        try check(SlotScreen(slot: nil), against: "slot-screen-gone.json")

        #expect(Set(try desks("slot-request.json").keys) == ["mesocycleID", "dayID", "slotID", "minutes", "all"])
        #expect(try desks("slot-screen-gone.json").isEmpty)
        let (lift, ride) = (
            try #require(try desks("slot-screen.json")["slot"] as? [String: Any]),
            try #require(try desks("slot-screen-cardio.json")["slot"] as? [String: Any])
        )
        let optional: Set = ["next", "estimate", "reps", "styleLine", "fastLine", "rest", "filler"]
        #expect(optional.isSubset(of: lift.keys) && optional.isDisjoint(with: ride.keys))
        #expect((lift["next"] as? [String: Any])?["load"] != nil && (lift["refit"] as? [String: Any])?["minutes"] != nil)
        #expect((ride["refit"] as? [String: Any])?["minutes"] == nil)
    }

    @Test func theBlocksOverviewAndTheNextMatchTheContract() throws {
        try check(BlockOverviewScreen.contractFull, against: "block-overview.json")
        try check(NextBlockColumnScreen.contractPlanned, against: "next-block-column.json")

        let block = try #require(try desks("block-overview.json")["block"] as? [String: Any])
        #expect(block["confidence"] != nil && block["deloadReason"] != nil)
        #expect(try #require(block["calendar"] as? [[String: Any]]).map { $0["number"] as? Int } == [3, nil])
        let column = try desks("next-block-column.json")
        #expect(Set(column.keys) == ["title", "start", "block", "canPlan"] && (column["block"] as? [String: Any])?["confidence"] != nil)
    }

    @Test func theLibraryMatchesTheContract() throws {
        try check(LibraryRequest.contractAll, against: "library-request.json")
        try check(LibraryScreen.contractTwo, against: "library-screen.json")

        #expect(
            Set(try desks("library-request.json").keys)
                == ["query", "kind", "pattern", "equipment", "muscle", "easyOn", "inMyGym", "safe", "selected"])
        let rows = try #require(try desks("library-screen.json")["rows"] as? [[String: Any]])
        #expect(rows.map { $0["action"] as? String } == ["setAside", "allowBack", nil])
    }

    private func desks(_ name: String) throws -> [String: Any] {
        let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
        return try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    }
}

// MARK: - The desk's

private enum DeskIDs {
    static let block = "8F4C2A17-5B9E-4D36-9C81-2A7E6F0B3D54"
    static let next = "7E1F4A93-2C5B-4D80-9E37-3B8C5E7A0214"
    static let days = ["3E1B7D90-64AF-4C28-B5D3-7F9A0C8E2B16", "A6D50C3F-9E72-4B81-8F14-D03B5E7C9A28"]
    static let (bench, raise) = ("5C9D2E71-0A8B-4F63-B7E4-1D6A3C5F8092", "E72F4B08-3C6D-4A95-8E1B-9F0D7A2C5B34")
    static let (bike, drill, squat) =
        ("0D6B8A3E-7F51-4C29-A4E6-C85D1B9F2073", "B31C7F92-4E8A-4D05-96B7-2F5E0A6D8C41", "6F0E9D24-B5A7-4183-8C3D-7A1B4E6F9250")
}

extension LoadView {
    fileprivate static func kg(_ amount: Double, _ kind: Kind = .external) -> LoadView {
        LoadView(kind: kind, amount: amount, unit: "kg")
    }
}

extension DeskCellView {
    fileprivate static func planned(_ sets: Int, _ reps: String) -> DeskCellView {
        DeskCellView(
            state: "planned", sets: sets, reps: reps, load: nil, seconds: nil, ratings: [], style: nil, styleTag: nil, change: nil, share: nil)
    }
}

extension DeskRequest {
    /// `desk-request.json`.
    static let contractAll = DeskRequest(pane: "this", selected: DeskIDs.bench)
}

extension DeskScreen {
    /// A training block in its second week, a lift of it selected and the next block offered: `desk-screen.json`. Its raise is a hold too,
    /// and in both styles, as no real one is.
    static let contractThis = DeskScreen(
        kind: "this", hasNext: true, nextPlanned: false, offersNextBlock: true, selected: DeskIDs.bench,
        desk: DeskView(
            mesocycleID: DeskIDs.block, kind: "Training block", split: "Upper / lower", start: "2026-12-07", end: "2027-01-10", minutes: 60,
            headline: "Conditioning first: your engine lags your lifts.",
            deloadReason: "Your vacation lands near the planned deload, so it becomes the deload.", starts: nil, editable: true,
            weeks: [
                DeskWeekView(
                    kind: "week", number: 1, start: "2026-12-07", end: "2026-12-13", state: "done", load: 0.64, current: false, done: true),
                DeskWeekView(kind: "week", number: 2, start: "2026-12-14", end: "2026-12-20", state: "now", load: 0.76, current: true, done: false),
                DeskWeekView(kind: "week", number: 3, start: "2026-12-21", end: "2026-12-27", state: nil, load: 0.88, current: false, done: false),
                DeskWeekView(
                    kind: "week", number: 4, start: "2026-12-28", end: "2027-01-03", state: "heaviest", load: 1, current: false, done: false),
                DeskWeekView(
                    kind: "deload", number: nil, start: "2027-01-04", end: "2027-01-10", state: "deload", load: 0.46, current: false, done: false),
            ],
            days: [
                DeskDayView(
                    dayID: DeskIDs.days[0], name: "Upper A", lifts: 2, workSets: 6, minutes: 57, mobilityMinutes: 8, next: "today", nextMinutes: 55,
                    weeks: [
                        DeskDayWeekView(done: "2026-12-07", next: false, missed: false), DeskDayWeekView(done: nil, next: true, missed: false),
                        DeskDayWeekView(done: nil, next: false, missed: false), DeskDayWeekView(done: nil, next: false, missed: false),
                        DeskDayWeekView(done: nil, next: false, missed: false),
                    ],
                    rows: [
                        DeskLiftView(
                            slotID: DeskIDs.bench, exerciseID: "barbell-bench-press", name: "Barbell Bench Press", pair: "A", aside: false,
                            bars: [0.75, 0.75, 1, 1, 0.5], score: 54, estimate: .kg(91.5),
                            cells: [
                                DeskCellView(
                                    state: "done", sets: 3, reps: "7", load: .kg(70), seconds: nil, ratings: ["green", "orange", "red"], style: nil,
                                    styleTag: nil, change: ChangeView(same: true, more: false, amount: nil), share: 0.765),
                                DeskCellView(
                                    state: "next", sets: 3, reps: "7", load: .kg(72.5), seconds: nil, ratings: [], style: nil, styleTag: nil,
                                    change: ChangeView(same: false, more: true, amount: .kg(2.5)), share: 0.7925),
                                .planned(4, "5–8"), .planned(4, "5–8"), .planned(2, "5–8"),
                            ]),
                        DeskLiftView(
                            slotID: DeskIDs.raise, exerciseID: "db-lateral-raise", name: "Dumbbell Lateral Raise", pair: nil, aside: true,
                            bars: [1, 1, 1, 1, 0.67], score: nil, estimate: nil,
                            cells: [
                                DeskCellView(
                                    state: "missed", sets: 0, reps: "12–20", load: nil, seconds: nil, ratings: [], style: nil, styleTag: nil,
                                    change: nil, share: nil),
                                DeskCellView(
                                    state: "next", sets: 3, reps: "14", load: .kg(8, .perHand), seconds: nil, ratings: [], style: nil,
                                    styleTag: nil, change: ChangeView(same: false, more: false, amount: .kg(1)), share: nil),
                                DeskCellView(
                                    state: "planned", sets: 3, reps: "12–20", load: nil, seconds: nil, ratings: [], style: "Rest-pause",
                                    styleTag: "pause", change: nil, share: nil),
                                DeskCellView(
                                    state: "planned", sets: 3, reps: "12–20", load: nil, seconds: nil, ratings: [], style: "Drop set",
                                    styleTag: "drop", change: nil, share: nil),
                                DeskCellView(
                                    state: "planned", sets: 2, reps: "1", load: nil, seconds: 45, ratings: [], style: nil, styleTag: nil, change: nil,
                                    share: nil),
                            ]),
                    ],
                    cardio: [DeskLineView(slotID: DeskIDs.bike, name: "Bike", summary: "20 min · steady", short: "20 min")],
                    extras: [
                        DeskExtraView(
                            label: "Mobility", optional: true,
                            slots: [DeskLineView(slotID: DeskIDs.drill, name: "Couch Stretch", summary: nil, short: nil)])
                    ]),
                DeskDayView(
                    dayID: DeskIDs.days[1], name: "Lower A", lifts: 0, workSets: 0, minutes: 25, mobilityMinutes: nil, next: nil, nextMinutes: nil,
                    weeks: [
                        DeskDayWeekView(done: nil, next: false, missed: true), DeskDayWeekView(done: nil, next: false, missed: false),
                        DeskDayWeekView(done: nil, next: false, missed: false), DeskDayWeekView(done: nil, next: false, missed: false),
                        DeskDayWeekView(done: nil, next: false, missed: false),
                    ], rows: [], cardio: [], extras: []),
            ], order: [DeskIDs.bench, DeskIDs.raise, DeskIDs.bike, DeskIDs.drill],
            heat: PlanHeatView(exerciseID: "sauna", name: "Sauna", minutes: 10)))

    /// The block after it, planned and waiting for its day: `desk-screen-next.json`.
    static let contractNext = DeskScreen(
        kind: "next", hasNext: true, nextPlanned: true, offersNextBlock: false, selected: nil,
        desk: DeskView(
            mesocycleID: DeskIDs.next, kind: "Training block", split: "Full body", start: "2027-01-11", end: "2027-01-24", minutes: 45,
            headline: "Your legs get the extra sets.", deloadReason: nil, starts: "2027-01-11", editable: true,
            weeks: [
                DeskWeekView(
                    kind: "week", number: 1, start: "2027-01-11", end: "2027-01-17", state: "heaviest", load: 1, current: false, done: false),
                DeskWeekView(
                    kind: "deload", number: nil, start: "2027-01-18", end: "2027-01-24", state: "deload", load: 0.5, current: false, done: false),
            ],
            days: [
                DeskDayView(
                    dayID: DeskIDs.days[1], name: "Full body A", lifts: 1, workSets: 4, minutes: 41, mobilityMinutes: nil, next: nil,
                    nextMinutes: nil,
                    weeks: [
                        DeskDayWeekView(done: nil, next: false, missed: false), DeskDayWeekView(done: nil, next: false, missed: false),
                    ],
                    rows: [
                        DeskLiftView(
                            slotID: DeskIDs.squat, exerciseID: "barbell-back-squat", name: "Barbell Back Squat", pair: nil, aside: false,
                            bars: [1, 0.5], score: 62, estimate: .kg(128.5), cells: [.planned(4, "3–6"), .planned(2, "3–6")])
                    ], cardio: [], extras: [])
            ], order: [DeskIDs.squat], heat: nil))

    /// `desk-screen-none.json`.
    static let contractNone = DeskScreen(
        kind: "none", hasNext: false, nextPlanned: false, offersNextBlock: false, selected: nil, desk: nil)
}

// MARK: - The inspector's

extension SlotRequest {
    /// `slot-request.json`.
    static let contractAll = SlotRequest(
        mesocycleID: DeskIDs.block, dayID: DeskIDs.days[0], slotID: DeskIDs.bench, minutes: 30, all: true)
}

extension SlotScreen {
    /// The bench press of `DeskScreen.contractThis`, its day fitted to half an hour: `slot-screen.json`. It has a style and fast sets, as no
    /// real one has.
    static let contractLift = SlotScreen(
        slot: SlotView(
            exerciseID: "barbell-bench-press", name: "Barbell Bench Press", dayName: "Upper A", kindLine: "Barbell · Horizontal press",
            next: SlotNextView(today: true, sets: 3, reps: 7, load: .kg(72.5)),
            reason: "A main lift: the day's heaviest work, progressed first.", aside: false, lift: true,
            estimate: EstimateView(
                amount: 91.69, unit: "kg", sentence: "Up 5 kg in 21 days", tone: "good", beside: true, ratio: 1.15,
                line: [EstimatePointView(x: 0, y: 0.2), EstimatePointView(x: 1, y: 0.8)], scale: ["2026-11-23", "2026-12-04", "2026-12-14"],
                endsToday: false, score: EstimateScoreView(score: 54, fraction: 0.5406, level: "Novice", points: 6, nextLevel: "Intermediate")),
            weeks: [
                WeekSetsView(number: 1, deload: false, sets: 3), WeekSetsView(number: 2, deload: false, sets: 3),
                WeekSetsView(number: 3, deload: false, sets: 4), WeekSetsView(number: 4, deload: false, sets: 4),
                WeekSetsView(number: 5, deload: true, sets: 2),
            ], reps: "5–8", styleLine: "Weeks 3–4: 4 × 5–8, then a drop set", fastLine: "Then 2 fast sets of 3", rest: 120,
            filler: "Couch Stretch", partners: ["Dumbbell Lateral Raise"], canSwap: true,
            swaps: [
                SubstituteView(exerciseID: "db-bench-press", name: "Dumbbell Bench Press", kindLine: "Dumbbell · Horizontal press"),
                SubstituteView(exerciseID: "machine-chest-press", name: "Machine Chest Press", kindLine: "Machine · Horizontal press"),
            ], moreSwaps: true,
            refit: DayFitView(
                minutes: 30,
                blocks: [
                    DayFitBlockView(
                        label: "Main lifts", minutes: 18,
                        slots: [DayFitSlotView(name: "Barbell Bench Press", superset: true, sets: 3, reps: "5–8")]),
                    DayFitBlockView(
                        label: "Mobility", minutes: 8, slots: [DayFitSlotView(name: "Couch Stretch", superset: false, sets: nil, reps: nil)]),
                ], overflow: ["Easy cardio, 20 min"]),
            facts: ExerciseFactsView(
                joints: [JointLoadView(joint: "Shoulder", stress: "moderate", stressLabel: "moderate")], failure: "Fail with setup",
                wholeBody: "Moderate", local: "High", stimulus: "High", repsForSize: "5–12", repsForStrength: "1–5", restSeconds: 120,
                heavyRestSeconds: 180, eachSetSeconds: nil, oneSide: false, aliases: ["Flat bench"], helps: [])))

    /// Its cardio, in a block that's only offered: `slot-screen-cardio.json`.
    static let contractCardio = SlotScreen(
        slot: SlotView(
            exerciseID: "bike-zone-2", name: "Bike", dayName: "Upper A", kindLine: "Bike · Conditioning", next: nil,
            reason: "Cardio for the engine, after the lifting.", aside: false, lift: false, estimate: nil, weeks: [], reps: nil, styleLine: nil,
            fastLine: nil, rest: nil, filler: nil, partners: [], canSwap: false, swaps: [], moreSwaps: false,
            refit: DayFitView(minutes: nil, blocks: [], overflow: []),
            facts: ExerciseFactsView(
                joints: [], failure: nil, wholeBody: nil, local: nil, stimulus: nil, repsForSize: nil, repsForStrength: nil, restSeconds: nil,
                heavyRestSeconds: nil, eachSetSeconds: 1200, oneSide: false, aliases: [], helps: ["Hips"])))
}

// MARK: - The overview's

extension BlockOverviewScreen {
    /// `block-overview.json`: a week of a block with a trip in it, and the deload's.
    static let contractFull = BlockOverviewScreen(
        block: BlockOverviewView(
            kind: "Training block", start: "2026-11-30", end: "2026-12-26", headline: "Conditioning first: your engine lags your lifts.",
            reasons: ["Upper / lower, 4 days a week, about 60 minutes each."], confidence: "Built on three weeks of sessions, so expect changes.",
            priorities: [
                PriorityView(label: "Conditioning", reason: "Your engine lags your lifts.", less: false, score: nil),
                PriorityView(label: "Chest", reason: "It leads the rest.", less: true, score: nil),
            ], deloadReason: "Your lifts dipped two sessions in a row, so it comes early.",
            calendar: [
                CalendarWeekView(
                    number: 3, deload: false,
                    days: (14...20).map { day in
                        CalendarDayView(
                            day: "2026-12-\(day)", inBlock: true, trained: day < 16, training: day == 17 || day == 18, vacation: day > 18,
                            deload: false, checkIn: false, today: day == 16)
                    }),
                CalendarWeekView(
                    number: nil, deload: true,
                    days: (21...27).map { day in
                        CalendarDayView(
                            day: "2026-12-\(day)", inBlock: day < 27, trained: false, training: day < 26 && day != 23, vacation: false, deload: true,
                            checkIn: day == 26, today: false)
                    }),
            ]))
}

extension NextBlockColumnScreen {
    /// A block that's planned, with the button for one that isn't, as no real answer has: `next-block-column.json`.
    static let contractPlanned = NextBlockColumnScreen(
        title: "starts", start: "2027-01-11",
        block: NextBlockColumnView(
            kind: "Training block", split: "Full body", loadingWeeks: 4, deload: true, headline: "Your legs get the extra sets.",
            reasons: ["Three days fit a full body split."], confidence: "Based on three weeks of sessions.",
            days: [
                PlanDayCard(
                    dayID: DeskIDs.days[1], name: "Full body A", minutes: 41, mobilityMinutes: nil, next: false,
                    lifts: [PlanLiftView(name: "Barbell Back Squat", sets: 4, reps: "3–6", line: nil)], extras: [], heat: nil)
            ]), canPlan: false)
}

// MARK: - The library's

extension LibraryRequest {
    /// Everything typed and picked at once: `library-request.json`.
    static let contractAll = LibraryRequest(
        query: "press", kind: "strength", pattern: "horizontalPress", equipment: "barbell", muscle: "chest", easyOn: "knee", inMyGym: true,
        safe: true,
        selected: "barbell-bench-press")
}

extension LibraryScreen {
    /// `library-screen.json`.
    static let contractTwo = LibraryScreen(
        shown: 3, total: 214,
        rows: [
            LibraryRowView(
                id: "barbell-bench-press", name: "Barbell Bench Press", kindLine: "Barbell · Horizontal press", inBlock: true, aside: false,
                ruledOut: false, action: "setAside"),
            LibraryRowView(
                id: "dip", name: "Dip", kindLine: "Bodyweight · Dip", inBlock: false, aside: true, ruledOut: true, action: "allowBack"),
            LibraryRowView(
                id: "bike-zone-2", name: "Bike", kindLine: "Bike · Conditioning", inBlock: false, aside: false, ruledOut: false, action: nil),
        ],
        kinds: [ChoiceOption(id: "strength", label: "Strength", detail: nil), ChoiceOption(id: "conditioning", label: "Conditioning", detail: nil)],
        patterns: [ChoiceOption(id: "horizontalPress", label: "Horizontal press", detail: nil)],
        equipment: [ChoiceOption(id: "barbell", label: "Barbell", detail: nil)], muscles: [ChoiceOption(id: "chest", label: "Chest", detail: nil)],
        joints: [ChoiceOption(id: "knee", label: "Knee", detail: "knee")], selectedIsShown: true)
}
