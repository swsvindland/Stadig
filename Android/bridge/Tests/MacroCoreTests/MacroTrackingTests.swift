import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

/// Settings' Tracking and the cut-back's sheet as Kotlin asks for them.
enum HandTracking {
    static func page(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroTracking {
        try HandLog.decode(app.trackingJSON(nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func caffeine(_ app: MacroApp, from: Int? = nil, goal: Int? = nil, at millis: Int64 = HandLog.now) throws -> MacroCaffeineScreen {
        let request = BridgeJSON.string(MacroCaffeineRequest(from: from, goal: goal))
        return try HandLog.decode(app.caffeineJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    @discardableResult
    static func change(
        _ app: MacroApp, _ kind: String, on: Bool? = nil, _ value: Double? = nil, goal: Double? = nil, action: String = UUID().uuidString,
        at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroTrackingChange(action: action, kind: kind, on: on, value: value, goal: goal))
        return try HandLog.decode(app.changeTrackingJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }
}

extension MacroCoreSuites {
    /// The switches and the steppers of what's tracked, and the cut-back on caffeine. The steps and their ends, and what starting or stopping a
    /// cut-back does to the limit, are NutritionEngine's (`CutBackDraftTests`), so these are about what's written, over what, and in which
    /// order.
    @Suite("What Macro tracks")
    struct MacroTrackingTests {
        typealias Hand = HandTracking

        /// One change of each kind, from everything on with nothing else set, and what it does to the record.
        private static var one: [(kind: String, change: (MacroApp, Int64) throws -> MacroReceipt, does: (inout MacroSettings) -> Void)] {
            [
                ("supplements", { try Hand.change($0, "supplements", on: false, at: $1) }, { $0.tracksSupplements = false }),
                ("drinks", { try Hand.change($0, "drinks", on: false, at: $1) }, { $0.tracksDrinks = false }),
                ("mealTiming", { try Hand.change($0, "mealTiming", on: false, at: $1) }, { $0.tracksMealTiming = false }),
                ("water", { try Hand.change($0, "water", 2250, at: $1) }, { $0.waterTarget = 2250 }),
                ("caffeineLimit", { try Hand.change($0, "caffeineLimit", 200, at: $1) }, { $0.caffeineLimit = 200 }),
                ("bedtime", { try Hand.change($0, "bedtime", 30, at: $1) }, { $0.doseTimes = [.bedtime: 30] }),
                (
                    "cutBack", { try Hand.change($0, "cutBack", 400, goal: 200, at: $1) },
                    { $0.caffeineCutBack = CaffeineCutBack(start: HandTrackers.today, from: 400, goal: 200) }
                ),
            ]
        }

        // MARK: The page

        @Test func thePageHasWhatsOnAndWhatItsSetTo() throws {
            let app = try HandTrackers.app([HandTrackers.fishOil])
            let page = try Hand.page(app)
            #expect(page.supplements && page.stackCount == 1 && !page.allPaused && page.drinks && page.mealTiming && !page.fasting)
            #expect(page.today == HandLog.today && page.revision == app.revision && page.analysis == app.analyses)
            // A woman's water, until she has her own.
            let sex = try #require(app.records?.profile).sex
            let water = try #require(page.water)
            #expect(water.volume == MacroQuantity(ml: Hydration.target(sex: sex), ounces: false))
            #expect(water.less == Hydration.target(sex: sex) - 250 && water.more == Hydration.target(sex: sex) + 250)
            #expect(page.caffeineLimit == MacroStepped(value: 400, less: 375, more: 425))
            let own = try Hand.page(
                try HandTrackers.app {
                    $0.waterTarget = 6000
                    $0.caffeineLimit = 0
                })
            #expect(own.water?.volume == MacroQuantity(ml: 6000, ounces: false) && own.water?.more == nil && own.water?.less == 5750)
            #expect(own.caffeineLimit == MacroStepped(value: 0, less: nil, more: 25))
            #expect(own.stackCount == 0 && !own.allPaused && own.supplements)
        }

        @Test func whatsOffHasNoNumbers() throws {
            let app = try HandTrackers.app { ($0.tracksDrinks, $0.tracksSupplements, $0.tracksMealTiming) = (nil, nil, nil) }
            let page = try Hand.page(app)
            #expect(!page.supplements && !page.drinks && !page.mealTiming && page.water == nil && page.caffeineLimit == nil)
            let paused = try Hand.page(
                try HandTrackers.app([HandTrackers.supplement("Zinc", [Dose()], paused: true)]) { $0.tracksSupplements = nil })
            #expect(paused.supplements && paused.stackCount == 1 && paused.allPaused, "a pause is a break")
            let cutting = try Hand.page(
                try HandTrackers.app { $0.caffeineCutBack = CaffeineCutBack(start: HandTrackers.today, from: 400, goal: 200) })
            #expect(cutting.water != nil && cutting.caffeineLimit == nil, "the week's step is the limit")
            let nobody = try Hand.page(try MacroApp(path: "", catalogPath: "", inMemory: true))
            #expect(!nobody.supplements && !nobody.drinks && !nobody.mealTiming && nobody.stackCount == 0)
        }

        /// Who weighs in pounds drinks by the eight ounces.
        @Test func waterByTheOunce() throws {
            let app = try HandTrackers.app { $0.waterTarget = 2366 }
            var profile = try #require(try app.records(at: try HandLog.moment()).profile)
            profile.units = UnitPreference(weight: .lb, length: .inch)
            profile.updatedAt = MacroAppTests.date(HandLog.now + 1)
            try app.put([ProfileRecord(profile)], try HandLog.moment())
            let water = try #require(try Hand.page(app).water)
            #expect(water.volume == MacroQuantity(value: 80, unit: "fl oz"))
            #expect(try abs(#require(water.more) - 2602.6) < 0.001 && abs(#require(water.less) - 2129.4) < 0.001)
            try Hand.change(app, "water", water.more)
            #expect(try Hand.page(app).water?.volume == MacroQuantity(value: 88, unit: "fl oz"))
        }

        // MARK: What's changed

        @Test func aChangeIsKeptAndSaid() throws {
            for (kind, change, does) in Self.one {
                let app = try HandTrackers.app()
                var expected = try HandSettings.stored(app)
                let receipt = try change(app, HandLog.now)
                #expect(receipt.kind == "saved" && receipt.undo == nil && receipt.status.revision == app.revision, "\(kind)")
                does(&expected)
                expected.updatedAt = MacroAppTests.date(HandLog.now)
                #expect(try HandSettings.stored(app) == expected, "\(kind)")
            }
        }

        /// Asked for as it should be, a tap sent twice doesn't turn it back, nor does it write again.
        @Test func whatsSoAlreadyWritesNothing() throws {
            for (kind, change, _) in Self.one {
                let app = try HandTrackers.app()
                _ = try change(app, HandLog.now)
                let (stored, revision) = (try HandSettings.stored(app), app.revision)
                #expect(try change(app, HandLog.at(10)).kind == "nothing", "\(kind)")
                #expect(try HandSettings.stored(app) == stored && app.revision == revision, "\(kind)")
            }
            let app = try HandTrackers.app()
            let action = UUID().uuidString
            try Hand.change(app, "drinks", on: false, action: action)
            try Hand.change(app, "drinks", on: true)
            #expect(try Hand.change(app, "drinks", on: false, action: action).repeated == true)
            #expect(try Hand.page(app).drinks, "the same tap again isn't another")
        }

        @Test func aChangeOnAnOlderClockIsKept() throws {
            for (kind, change, does) in Self.one {
                let app = try HandTrackers.app()
                try HandSettings.put(app, at: HandLog.now + 3 * HandLog.hour) { $0.showAllMacros = false }
                var expected = try HandSettings.stored(app)
                _ = try change(app, HandLog.now)
                does(&expected)
                expected.updatedAt = MacroAppTests.date(HandLog.now + 3 * HandLog.hour + 1)
                #expect(try HandSettings.stored(app) == expected, "\(kind)")
            }
        }

        /// Another page changed something else since these were read, and this one doesn't put it back.
        @Test func aSettingChangedMeanwhileIsKept() throws {
            for (kind, change, does) in Self.one {
                let app = try HandTrackers.app()
                _ = try Hand.page(app)
                var other = try HandSettings.stored(app)
                other.showAllMacros.toggle()
                other.fastingScreenSeen = MacroAppTests.date(HandLog.at(8))
                other.updatedAt = MacroAppTests.date(HandLog.now - 1)
                try app.database.save([other])
                _ = try change(app, HandLog.now)
                does(&other)
                other.updatedAt = MacroAppTests.date(HandLog.now)
                #expect(try HandSettings.stored(app) == other, "\(kind)")
            }
        }

        /// The times of day a person has set stay, but for the one that's changed.
        @Test func bedtimeMovesTheLogsHours() throws {
            let app = try HandTrackers.app([HandTrackers.supplement("Magnesium", [Dose(time: .bedtime)])]) { $0.doseTimes = [.morning: 400] }
            let before = try HandSettings.page(app)
            #expect(try Hand.change(app, "bedtime", Double(20 * 60)).kind == "saved")
            #expect(try HandSettings.stored(app).doseTimes == [.morning: 400, .bedtime: 1200])
            let after = try HandSettings.page(app)
            #expect(after.automaticLast < before.automaticLast && after.automaticLast == LogHours.window(bed: 1200).upperBound)
            #expect(try Hand.caffeine(app).bedtimeMinutes == 1200)
        }

        /// Five years of food aren't read again for a tap on a stepper, and the page shows it at once.
        @Test func theStepperReadsNothingAgain() throws {
            try MacroAppTests.withFolder { path in
                let app = try HandTrackers.app(
                    [HandTrackers.fishOil], entries: [HandTrackers.drunk("Coffee", 240, caffeine: 95, at: HandLog.at(8))], path: path)
                _ = try HandLog.settle(app)
                app.beforeRead = { .storage("read again") }
                let analyses = app.analyses
                for (_, change, _) in Self.one { _ = try change(app, HandLog.now) }
                let page = try Hand.page(app)
                #expect(app.analyses == analyses, "nor analysed again while it waits for its answer")
                #expect(!page.drinks && !page.supplements && !page.mealTiming)
                var fresh = try Hand.page(try MacroApp(path: path, catalogPath: "", inMemory: false))
                (fresh.revision, fresh.analysis) = (page.revision, page.analysis)
                #expect(page == fresh)
            }
        }

        /// A setting the targets go by isn't one of these: the next page has it worked out.
        @Test func phaseOverrideIsWorkedOutAtOnce() throws {
            let app = try HandTrackers.app()
            _ = try HandLog.settle(app)
            let analyses = app.analyses
            for (_, change, _) in Self.one { _ = try change(app, HandLog.now) }
            _ = try HandLog.day(app)
            #expect(app.analyses == analyses, "these wait until the page is settled")
            try HandSettings.put(app, at: HandLog.at(10)) { $0.phaseOverride = .maintenance }
            _ = try HandLog.day(app, at: HandLog.at(10))
            #expect(app.analyses == analyses + 1)
        }

        // MARK: Meal timing

        @Test func offEndsTheFast() throws {
            let app = try HandFast.app([HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 1))])
            _ = try HandFast.start(app)
            #expect(try Hand.page(app).fasting)
            #expect(try Hand.change(app, "mealTiming", on: false, at: HandLog.at(9, 50)).kind == "saved")
            #expect(try HandFast.stored(app).map(\.end) == [MacroAppTests.date(HandLog.at(9, 50))])
            let page = try Hand.page(app, at: HandLog.at(10))
            #expect(!page.mealTiming && !page.fasting)
        }

        /// The fast first: the other way round it would go on with no page to show it, quieting the app.
        @Test func stoppedBetweenItsStillTrue() throws {
            let app = try HandFast.app([HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 1))])
            _ = try HandFast.start(app)
            let action = UUID().uuidString
            app.breakWrites(of: Fast.self)
            #expect(throws: MacroCoreError.self) { try Hand.change(app, "mealTiming", on: false, action: action, at: HandLog.at(9, 20)) }
            app.mend()
            #expect(try HandSettings.stored(app).tracksMealTiming == true && HandFast.stored(app).map(\.end) == [nil])
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try Hand.change(app, "mealTiming", on: false, action: action, at: HandLog.at(9, 30)) }
            app.mend()
            #expect(try HandFast.stored(app).map(\.end) == [MacroAppTests.date(HandLog.at(9, 30))])
            #expect(try Hand.page(app, at: HandLog.at(9, 40)).mealTiming)
            #expect(try Hand.change(app, "mealTiming", on: false, action: action, at: HandLog.at(9, 50)).kind == "saved")
            #expect(try HandFast.stored(app).map(\.end) == [MacroAppTests.date(HandLog.at(9, 30))], "when it was turned off")
            #expect(try !Hand.page(app, at: HandLog.at(9, 50)).mealTiming)
        }

        /// The tap that turned it off, sent again after it was turned on and a fast begun, ends nothing: it has its answer.
        @Test func anOffSentAgainEndsNothing() throws {
            let app = try HandFast.app([HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 1))])
            let action = UUID().uuidString
            try Hand.change(app, "mealTiming", on: false, action: action)
            try Hand.change(app, "mealTiming", on: true)
            _ = try HandFast.start(app)
            #expect(try Hand.change(app, "mealTiming", on: false, action: action).repeated == true)
            #expect(try Hand.page(app).fasting && HandFast.stored(app).map(\.end) == [nil])
        }

        /// The other switches leave a fast alone, and so does meal timing turned on again.
        @Test func nothingElseEndsAFast() throws {
            let app = try HandFast.app([HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 1))])
            _ = try HandFast.start(app)
            for (kind, change, _) in Self.one where kind != "mealTiming" { _ = try change(app, HandLog.now) }
            #expect(try Hand.change(app, "mealTiming", on: true).kind == "nothing")
            #expect(try Hand.page(app).fasting && HandFast.stored(app).map(\.end) == [nil])
        }

        // MARK: Cutting back

        @Test func aGoalHasToBeUnderWhereItStarts() throws {
            let app = try HandTrackers.app()
            for (from, goal) in [(200.0, 200.0), (200, 300), (40, 0), (400, -25), (2_000_000, 200)] {
                #expect(throws: MacroCoreError.self, "\(from) to \(goal)") { try Hand.change(app, "cutBack", from, goal: goal) }
            }
            #expect(try HandSettings.stored(app).caffeineCutBack == nil)
            #expect(try Hand.change(app, "cutBack", 200, goal: 0).kind == "saved")
            #expect(try HandSettings.stored(app).caffeineCutBack == CaffeineCutBack(start: HandTrackers.today, from: 200, goal: 0))
        }

        @Test func oneCutBackAtATime() throws {
            let app = try HandTrackers.app()
            try Hand.change(app, "cutBack", 400, goal: 200)
            #expect(try Hand.change(app, "cutBack", 600, goal: 100, at: HandLog.at(10)).kind == "nothing")
            #expect(try HandSettings.stored(app).caffeineCutBack?.from == 400)
            // Nor is there a stepper for the limit while one runs, as on the iPhone: the week's own is what holds.
            #expect(throws: MacroCoreError.self) { try Hand.change(app, "caffeineLimit", 500, at: HandLog.at(10)) }
            #expect(try HandSettings.stored(app).caffeineLimit == nil)
            #expect(try Hand.change(app, "stopCutBack").kind == "saved" && Hand.change(app, "stopCutBack").kind == "nothing")
            #expect(try HandSettings.stored(app).caffeineCutBack == nil && HandSettings.stored(app).caffeineLimit == nil, "not there yet")
        }

        /// Stopping never allows more than there was that day.
        @Test func aGoalThatsReachedStays() throws {
            func stopped(_ days: Int, limit: Double? = nil) throws -> Double? {
                let app = try HandTrackers.app {
                    $0.caffeineCutBack = CaffeineCutBack(start: HandTrackers.today.adding(days: -days), from: 400, goal: 200)
                    $0.caffeineLimit = limit
                }
                try Hand.change(app, "stopCutBack")
                return try HandSettings.stored(app).caffeineLimit
            }
            // A fifth of 400 a week: the goal holds from the third.
            #expect(try stopped(14) == 200 && stopped(13) == nil && stopped(30, limit: 150) == 150 && stopped(13, limit: 350) == 350)
        }

        // MARK: The cut-back's sheet

        @Test func theSheetOpensOnTheAverage() throws {
            let none = try Hand.caffeine(try HandTrackers.app())
            #expect(none.average == nil && none.running == nil && none.canStart && none.today == HandLog.today)
            #expect(none.from == MacroStepped(value: 400, less: 390, more: 410) && none.goal == MacroStepped(value: 200, less: 175, more: 225))
            #expect(
                none.weeks == [
                    MacroCutBackWeek(day: HandLog.today, isThis: true, limit: 320),
                    MacroCutBackWeek(day: HandTrackers.day(-7), isThis: false, limit: 240),
                    MacroCutBackWeek(day: HandTrackers.day(-14), isThis: false, limit: 200),
                ])
            #expect(none.bedtimeMinutes == DoseTime.bedtime.defaultMinutes)
            func average(_ mg: Double) throws -> MacroCaffeineScreen {
                try Hand.caffeine(
                    try HandTrackers.app(entries: (1...3).map { HandTrackers.drunk("Coffee", 240, caffeine: mg, at: HandLog.at(8, daysAgo: $0)) }))
            }
            let some = try average(304)
            #expect(some.average == 304 && some.from?.value == 300 && some.goal?.value == 150)
            // Past what the stepper goes to, it can still be started from.
            let much = try average(1_500)
            #expect(much.from == MacroStepped(value: 1500, less: 1000, more: nil) && much.canStart)
            let app = try HandTrackers.app()
            #expect(try Hand.change(app, "cutBack", 1500, goal: 200).kind == "saved")
        }

        /// By the records, as the day's advice that leads there is: what's ticked off or logged for yesterday counts before it has settled.
        @Test func theAverageIsOfNow() throws {
            let powder = HandTrackers.supplement("Pre-workout", [Dose(time: .midday)], unit: "scoop", [("Caffeine", 300, "mg")])
            func coffee(_ mg: Double, daysAgo: Int) -> FoodEntry {
                HandTrackers.drunk("Coffee", 240, caffeine: mg, at: HandLog.at(8, daysAgo: daysAgo))
            }
            // A day logged in full with none on it counts too.
            let eggs = HandLog.food("Eggs", 900, at: HandLog.at(8, daysAgo: 4))
            let app = try HandTrackers.app([powder], entries: (1...3).map { coffee(500, daysAgo: $0) } + [eggs], complete: [4])
            #expect(try Hand.caffeine(app).average == 375)
            let analyses = app.analyses
            _ = try HandTrackers.mark(app, HandTrackers.ids(powder), on: HandLog.yesterday)
            #expect(try Hand.caffeine(app).average == 450 && Hand.caffeine(app).from?.value == 450)
            // A week back is in it, and the day before that isn't.
            try app.put([coffee(700, daysAgo: 7), coffee(5_000, daysAgo: 8)], try HandLog.moment())
            let page = try Hand.caffeine(app)
            #expect(page.average == 500 && page.from?.value == 500)
            #expect(try HandTrackers.page(app).drinks?.advice == MacroCaffeineAdvice(kind: "average", mg: 500))
            #expect(app.analyses == analyses, "nothing is analysed for it")
            _ = try HandLog.settle(app)
            #expect(try app.analyses > analyses && Hand.caffeine(app).average == 500)
        }

        @Test func aSheetSetUpByHand() throws {
            let app = try HandTrackers.app()
            let set = try Hand.caffeine(app, from: 100, goal: 75)
            #expect(set.from == MacroStepped(value: 100, less: 90, more: 110) && set.goal == MacroStepped(value: 75, less: 50, more: nil))
            #expect(set.canStart && set.weeks == [MacroCutBackWeek(day: HandLog.today, isThis: true, limit: 75)])
            // What's had now lowered under the goal: it can't be started, and a step down puts it right.
            let under = try Hand.caffeine(app, from: 100, goal: 200)
            #expect(!under.canStart && under.goal == MacroStepped(value: 200, less: 75, more: nil))
            #expect(try Hand.caffeine(app, from: 50, goal: 0).from == MacroStepped(value: 50, less: nil, more: 60))
            for (from, goal) in [(100, nil), (nil, 100), (0, 0), (-10, 0), (100, -1), (Int.max, 0)] as [(Int?, Int?)] {
                #expect(throws: MacroCoreError.self) { try Hand.caffeine(app, from: from, goal: goal) }
            }
            #expect(try HandSettings.stored(app).caffeineCutBack == nil, "none of it is kept")
        }

        @Test func whileOneRunsItsWeekIsSaid() throws {
            let app = try HandTrackers.app { $0.caffeineCutBack = CaffeineCutBack(start: HandTrackers.today.adding(days: -8), from: 400, goal: 200) }
            for (from, goal) in [(nil, nil), (300, 100)] as [(Int?, Int?)] {
                let page = try Hand.caffeine(app, from: from, goal: goal)
                #expect(page.running == MacroCutBack(start: HandTrackers.day(8), thisWeek: 240, goal: 200, reaches: HandTrackers.day(-6)))
                #expect(page.from == nil && page.goal == nil && page.weeks.isEmpty && !page.canStart)
            }
        }

        // MARK: What no page sends

        @Test func whatNoPageSendsIsRefused() throws {
            let app = try HandTrackers.app()
            let before = try HandSettings.stored(app)
            let changes: [(String, () throws -> MacroReceipt)] = [
                ("a kind", { try Hand.change(app, "7777") }), ("no switch", { try Hand.change(app, "drinks") }),
                ("a switch's value", { try Hand.change(app, "drinks", on: false, 7777) }),
                ("little water", { try Hand.change(app, "water", 777) }), ("much water", { try Hand.change(app, "water", 7777) }),
                ("no water", { try Hand.change(app, "water") }), ("a limit", { try Hand.change(app, "caffeineLimit", 7777) }),
                ("a limit under none", { try Hand.change(app, "caffeineLimit", -7777) }),
                ("a limit's goal", { try Hand.change(app, "caffeineLimit", 200, goal: 7777) }),
                ("a bedtime", { try Hand.change(app, "bedtime", 7777) }), ("half a minute", { try Hand.change(app, "bedtime", 77.77) }),
                ("the day's end", { try Hand.change(app, "bedtime", 1440) }), ("no goal", { try Hand.change(app, "cutBack", 777) }),
                ("a stop's value", { try Hand.change(app, "stopCutBack", 7777) }),
                ("an action", { try Hand.change(app, "drinks", on: false, action: "drinks") }),
            ]
            for (what, change) in changes {
                do {
                    _ = try change()
                    Issue.record("\(what) went through")
                } catch {
                    #expect(!"\(error)".contains("77"), "\(what): \(error)")
                }
            }
            #expect(try HandSettings.stored(app) == before)
        }
    }
}
