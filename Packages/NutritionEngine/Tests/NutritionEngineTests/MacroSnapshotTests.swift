import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What the widgets read: the snapshot at a moment, what's left today in words, and the fast.
struct MacroSnapshotTests {
    private static let english = Locale(identifier: "en_US")
    private let today = Day(year: 2027, month: 3, day: 9)
    private let calendar = TestZone.newYork.calendar

    /// Written for today at noon, with targets unless said otherwise.
    private func snapshot(kcal: Double = 1_240, target: Double? = 2_300, protein: Double = 96, later: [LaterFood]? = nil) -> MacroSnapshot {
        MacroSnapshot(
            day: today.iso, kcal: kcal, kcalTarget: target, protein: protein, proteinTarget: target == nil ? nil : 170, carbs: 130,
            carbsTarget: target == nil ? nil : 240, fat: 42, fatTarget: target == nil ? nil : 70, later: later,
            updated: Date(timeIntervalSince1970: 0))
    }

    private func food(_ date: Date, kcal: Double) -> LaterFood {
        LaterFood(date: date, nutrients: Nutrients(kcal: kcal, protein: kcal / 20, carbs: kcal / 10, fat: kcal / 40), isMeal: kcal >= 50)
    }

    private func read(_ snapshot: MacroSnapshot, at now: Date? = nil, in zone: TestZone = .newYork) -> LeftTodayReading {
        LeftTodayReading(snapshot, at: now ?? zone.at(today, 12), calendar: zone.calendar)
    }

    /// The number, the words over and under it, and the line that's read out.
    private func words(_ reading: LeftTodayReading) -> [String] {
        [
            reading.eyebrow, reading.number(locale: Self.english), reading.ofTarget(locale: Self.english), reading.line(locale: Self.english),
            reading.eatenLine(locale: Self.english),
        ]
    }

    // MARK: What's left today

    @Test func leftOverEatenLogged() {
        let left = read(snapshot())
        #expect(left.kind == .left && left.kcal == 1_060 && left.target == 2_300 && left.eaten == 1_240 && left.counted == .eaten)
        #expect(words(left) == ["Left today", "1,060", "kcal of 2,300", "1,060 kcal left", "1,240 eaten"])
        #expect(left.fraction == 1_240.0 / 2_300)
        let german = Locale(identifier: "de_DE")
        #expect(left.number(locale: german) == "1.060" && left.ofTarget(locale: german) == "kcal of 2.300")
        #expect(left.line(locale: german) == "1.060 kcal left" && left.eatenLine(locale: german) == "1.240 eaten")

        let over = read(snapshot(kcal: 2_450))
        #expect(over.kind == .over && over.kcal == 150)
        #expect(words(over) == ["Over today", "150", "kcal over 2,300", "150 kcal over", "2,450 eaten"])
        #expect(over.fraction ?? 0 > 1, "the ruler is full, however far past")

        let dinner = food(TestZone.newYork.at(today, 19), kcal: 600)
        let eaten = read(snapshot(target: nil))
        #expect(eaten.kind == .eaten && eaten.kcal == 1_240 && eaten.target == nil && eaten.fraction == nil)
        #expect(words(eaten) == ["Eaten today", "1,240", "kcal", "1,240 kcal eaten", "1,240 eaten"])
        let logged = read(snapshot(target: nil, later: [dinner]))
        #expect(logged.kind == .logged && logged.counted == .logged)
        #expect(words(logged) == ["Logged today", "1,840", "kcal", "1,840 kcal logged", "1,840 logged"])
        // With a target it's what's left either way, and only the day's own number says it's logged.
        let planned = read(snapshot(later: [dinner]))
        #expect(words(planned) == ["Left today", "460", "kcal of 2,300", "460 kcal left", "1,840 logged"])
    }

    /// Over by a whole calorie or more, so a fraction over never reads "0 over".
    @Test(arguments: [
        (2_300.0, "0 kcal left"), (2_300.4, "0 kcal left"), (2_300.99, "0 kcal left"), (2_301, "1 kcal over"), (2_299.4, "1 kcal left"),
    ])
    func overByLessThanOneIsLeft(kcal: Double, line: String) {
        #expect(read(snapshot(kcal: kcal)).line(locale: Self.english) == line)
    }

    @Test func eachMacrosWords() {
        var over = snapshot(protein: 190)
        over.carbs = 239.7
        let macros = read(over).macros
        #expect(macros.map(\.key) == [.protein, .carbs, .fat] && macros.map(\.kind) == [.left, .left, .left])
        #expect(macros.map(\.grams) == [0, 0, 28], "past its target there's nothing left of it, and no minus")
        #expect(macros.map(\.name) == ["Protein", "Carbs", "Fat"] && macros.map(\.letter) == ["P", "C", "F"])
        #expect(macros.map(\.sentence) == ["0 g protein left", "0 g carbs left", "28 g fat left"])
        #expect(macros.map(\.fraction) == [190.0 / 170, 239.7 / 240, 0.6])
        #expect(read(snapshot()).proteinLine == "74 g protein to go")
    }

    @Test func noTarget() {
        var bare = snapshot(target: nil)
        bare.badge = "Day 1 of 21"
        let eaten = read(bare)
        #expect(eaten.macros.map(\.sentence) == ["96 g protein eaten"], "protein always, the others where they have a target")
        #expect(eaten.macros.first?.fraction == nil && eaten.macros.first?.kind == .eaten)
        #expect(eaten.proteinLine == "Day 1 of 21" && eaten.badge == "Day 1 of 21")
        bare.later = [food(TestZone.newYork.at(today, 19), kcal: 600)]
        #expect(read(bare).macros.map(\.sentence) == ["126 g protein logged"])
        // Any one of them can be missing, and a target of nothing has no share.
        bare.fatTarget = 70
        #expect(read(bare).macros.map(\.key) == [.protein, .fat])
        #expect(read(snapshot(target: 0)).fraction == 0 && read(snapshot(target: 0)).kind == .over)
        // Before the app has written anything.
        let empty = read(.empty)
        #expect(words(empty) == ["Eaten today", "0", "kcal", "0 kcal eaten", "0 eaten"] && empty.proteinLine == nil && !empty.weighedToday)
    }

    @Test(arguments: TestZone.both) func laterFoodCountsBeforeItsTime(_ zone: TestZone) {
        let dinner = zone.at(today, 18, 30)
        let written = snapshot(kcal: 1_000, protein: 60, later: [food(dinner, kcal: 800)])
        for (now, counted) in [(zone.at(today, 9), LeftTodayReading.Kind.logged), (dinner, .eaten), (zone.at(today, 23, 59), .eaten)] {
            let reading = read(written, at: now, in: zone)
            #expect(reading.kcal == 500 && reading.eaten == 1_800 && reading.counted == counted, "counted once, whenever it is")
            #expect(reading.macros.map(\.grams) == [70, 30, 8])
        }
        #expect(written.current(now: dinner, calendar: zone.calendar).later?.isEmpty == true)
        // It changes at the food's time and at midnight.
        #expect(
            LeftTodayReading.moments(from: zone.at(today, 12), snapshot: written, calendar: zone.calendar) == [
                zone.at(today, 12), dinner, zone.at(today.adding(days: 1), 0),
            ])
        #expect(LeftTodayReading.moments(from: dinner, snapshot: written, calendar: zone.calendar) == [dinner, zone.at(today.adding(days: 1), 0)])
    }

    @Test(arguments: TestZone.both) func tomorrowsFromMidnight(_ zone: TestZone) {
        let tomorrow = today.adding(days: 1)
        var written = snapshot(later: [food(zone.at(tomorrow, 0, 30), kcal: 100), food(zone.at(tomorrow, 18, 30), kcal: 700)])
        written.weighedToday = true
        written.badge = "Cut"
        let late = read(written, at: zone.at(today, 23, 59), in: zone)
        #expect(late.eaten == 1_240 && late.counted == .eaten && late.weighedToday, "it isn't today's")
        let next = read(written, at: zone.at(tomorrow, 0), in: zone)
        #expect(next.eaten == 800 && next.kcal == 1_500 && next.counted == .logged && !next.weighedToday, "nothing eaten yet, and all of it planned")
        #expect(next.macros.map(\.grams) == [130, 160, 50], "nor any of its macros")
        #expect(next.target == 2_300 && next.badge == "Cut", "until the app writes the new day's")
        #expect(read(written, at: zone.at(tomorrow, 20), in: zone).counted == .eaten)
        #expect(read(written, at: zone.at(tomorrow.adding(days: 1), 8), in: zone).eaten == 0)
        // Tomorrow's food isn't one of today's moments.
        #expect(
            LeftTodayReading.moments(from: zone.at(today, 12), snapshot: written, calendar: zone.calendar) == [
                zone.at(today, 12), zone.at(tomorrow, 0),
            ])
    }

    /// A widget that nobody writes again: today with dinner still to come, tomorrow with lunch planned, and a day nothing is known of.
    @Test(arguments: TestZone.both) func aheadToTheDayAfter(_ zone: TestZone) {
        let (tomorrow, calendar, noon) = (today.adding(days: 1), zone.calendar, zone.at(today, 12))
        let (dinner, lunch) = (zone.at(today, 18, 30), zone.at(tomorrow, 12))
        let written = snapshot(
            kcal: 1_000, later: [food(zone.at(today, 15), kcal: 100), food(dinner, kcal: 700), food(lunch, kcal: 500)])
        func through(_ days: Int, now: Date? = nil) -> [(from: Date, reading: LeftTodayReading)] {
            LeftTodayReading.through(today.adding(days: days), now: now ?? noon, snapshot: written, calendar: calendar)
        }
        #expect(through(0).map(\.from) == [noon, dinner], "at three there's still dinner to come, and nothing reads another way")
        #expect(through(0).map(\.reading.counted) == [.logged, .eaten] && through(0).map(\.reading.kcal) == [500, 500])
        #expect(through(1).map(\.from) == [zone.at(tomorrow, 0), lunch] && through(1).map(\.reading.eaten) == [500, 500])
        #expect(through(2).map(\.from) == [zone.at(tomorrow.adding(days: 1), 0)] && through(2)[0].reading.eaten == 0)
        for day in 0...2 {
            for (date, reading) in through(day) { #expect(reading == read(written, at: date, in: zone)) }
        }
        #expect(through(0, now: dinner).map(\.from) == [dinner])
    }

    /// New York's clocks go forward on 14 March 2027: midnight is 23 hours after the last.
    @Test func midnightOnTheDayTheClocksChange() {
        let zone = TestZone.newYork
        let sunday = Day(year: 2027, month: 3, day: 14)
        let moments = LeftTodayReading.moments(from: zone.at(sunday, 0), snapshot: snapshot(), calendar: zone.calendar)
        #expect(moments == [zone.at(sunday, 0), zone.at(sunday, 0).addingTimeInterval(23 * 3600)])
    }

    // MARK: The fast

    private func fasting(from start: Date, goal: Double = 16, later: [LaterFood]? = nil) -> MacroSnapshot {
        MacroSnapshot(
            day: today.iso, tracksMealTiming: true, fastStart: start, fastGoalHours: goal, lastMealEnd: start, later: later,
            updated: Date(timeIntervalSince1970: 0))
    }

    private func words(_ reading: FastReading?) -> [String]? {
        reading.map { [$0.title, $0.phaseTitle, $0.towardTitle, $0.line, $0.sentence, $0.symbol] }
    }

    @Test func intoAFast() throws {
        let start = TestZone.newYork.at(today, 20)
        func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }
        let snapshot = fasting(from: start)
        let half = try #require(FastReading.at(at(0.5), snapshot: snapshot))
        #expect(words(half) == ["Fasting", "Digesting", "16 h goal", "Fasting 30m · digesting", "Fasting 30m, digesting", "fork.knife"])
        let night = try #require(FastReading.at(at(13.9), snapshot: snapshot))
        #expect(words(night) == ["Fasting", "Fat burning", "16 h goal", "Fasting 13h · fat burning", "Fasting 13h, fat burning", "flame"])
        #expect(night.kind == .fasting && night.from == start && night.toward == at(16) && night.goalHours == 16 && night.phase == .fatBurning)
        #expect(abs(night.progress - 13.9 / 16) < 1e-9 && FastReading.at(at(20), snapshot: snapshot)?.progress == 1)
        #expect(
            FastReading.at(at(1), snapshot: snapshot)?.wholeHours == "1h"
                && FastReading.at(at(-1), snapshot: snapshot)?.wholeHours == "0m")
    }

    @Test func betweenMealsTowardFiveHours() throws {
        let eaten = TestZone.newYork.at(today, 12)
        func at(_ hours: Double) -> Date { eaten.addingTimeInterval(hours * 3600) }
        let snapshot = MacroSnapshot(day: today.iso, tracksMealTiming: true, lastMealEnd: eaten)
        let three = try #require(FastReading.at(at(3.5), snapshot: snapshot))
        #expect(words(three) == ["Since you ate", "Between meals", "Toward 5 h", "3h since you ate", "3h since you ate", "fork.knife"])
        #expect(three.kind == .since && three.from == eaten && three.toward == at(5) && three.goalHours == nil && three.progress == 0.7)
        // Thirteen hours without a fast started says no phase: meals may not have been logged.
        let thirteen = try #require(FastReading.at(at(13), snapshot: snapshot))
        #expect(thirteen.phase == nil && thirteen.symbol == "fork.knife" && thirteen.progress == 1)
    }

    @Test func offOrNothingToCountFrom() {
        let now = TestZone.newYork.at(today, 12)
        #expect(FastReading.at(now, snapshot: MacroSnapshot(day: today.iso, tracksMealTiming: true)) == nil)
        for off in [nil, false] {
            var snapshot = fasting(from: now.addingTimeInterval(-3600))
            snapshot.tracksMealTiming = off
            #expect(FastReading.at(now, snapshot: snapshot) == nil)
        }
        #expect(
            FastReading.moments(from: now, horizon: 86_400, every: 1_800, snapshot: MacroSnapshot(day: today.iso, tracksMealTiming: true)).isEmpty)
        // Nor does a meal logged for later start a clock that wasn't going, as on the iPhone.
        let planned = MacroSnapshot(day: today.iso, tracksMealTiming: true, later: [food(now, kcal: 700)])
        #expect(FastReading.at(now, snapshot: planned) == nil)
    }

    @Test func aMealForLaterEndsTheFast() throws {
        let zone = TestZone.newYork
        let dinner = zone.at(today, 18, 30)
        let start = zone.at(today, 9)
        let snapshot = fasting(from: start, later: [food(zone.at(today, 15), kcal: 2), food(dinner, kcal: 700)])
        let before = try #require(FastReading.at(dinner.addingTimeInterval(-1), snapshot: snapshot))
        #expect(before.kind == .fasting && before.from == start, "a coffee at three didn't")
        let after = try #require(FastReading.at(dinner, snapshot: snapshot))
        #expect(after.kind == .since && after.from == dinner && after.toward == dinner.addingTimeInterval(5 * 3600))
        #expect(snapshot.current(now: dinner, calendar: calendar).fastGoalHours == nil)
        // Between meals the clock starts again at it too.
        let gap = MacroSnapshot(day: today.iso, tracksMealTiming: true, lastMealEnd: start, later: [food(dinner, kcal: 700)])
        #expect(
            FastReading.at(dinner, snapshot: gap)?.from == dinner
                && FastReading.at(dinner.addingTimeInterval(-1), snapshot: gap)?.from == start)
    }

    @Test func whenAFastChanges() {
        let zone = TestZone.newYork
        let start = zone.at(today, 20)
        func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }
        let day = 86_400.0
        #expect(FastReading.moments(from: at(1), horizon: day, snapshot: fasting(from: start)) == [1, 4, 12, 16, 24].map(at))
        #expect(
            FastReading.moments(from: at(12), horizon: day, snapshot: fasting(from: start, goal: 72)) == [at(12), at(24)], "the goal is past a day")
        let lunch = fasting(from: start, later: [food(at(5), kcal: 2), food(at(17), kcal: 700), food(at(30), kcal: 700)])
        #expect(FastReading.moments(from: at(1), horizon: day, snapshot: lunch) == [1, 4, 5, 12, 16, 17, 24].map(at))
        let gap = MacroSnapshot(day: today.iso, tracksMealTiming: true, lastMealEnd: start)
        #expect(FastReading.moments(from: at(1), horizon: day, snapshot: gap) == [1, 4, 12, 24].map(at), "from the meal, without a fast")
        // Every half hour as well, for the ruler, to the end of the day but for its last moment.
        let steps = FastReading.moments(from: at(1), horizon: day, every: 1_800, snapshot: fasting(from: start))
        #expect(steps == (0..<48).map { at(1 + Double($0) / 2) })
        let between = FastReading.moments(from: at(1.25), horizon: day, every: 1_800, snapshot: fasting(from: start))
        #expect(between.count == 52 && Set([4, 12, 16, 24].map(at)).isSubset(of: between))
    }

    /// A fast nobody ended goes on counting on the iPhone until the app is opened. Told when it's over, the reading is the time since the
    /// last meal from then on.
    @Test func aForgottenFast() throws {
        let start = TestZone.newYork.at(today, 20)
        let snapshot = fasting(from: start)
        let over = Fasting.overAt(Fast(start: start, goalHours: 16), nextMeal: nil)
        #expect(over == start.addingTimeInterval(28 * 3600))
        #expect(FastReading.at(over, snapshot: snapshot)?.kind == .fasting, "without it, as on the iPhone")
        #expect(FastReading.at(over.addingTimeInterval(-1), snapshot: snapshot, over: over)?.kind == .fasting)
        let after = try #require(FastReading.at(over, snapshot: snapshot, over: over))
        #expect(after.kind == .since && after.from == start && after.goalHours == nil && after.phase == nil)
        var noMeal = snapshot
        noMeal.lastMealEnd = nil
        #expect(FastReading.at(over, snapshot: noMeal, over: over) == nil, "nothing to count from")
        let moments = FastReading.moments(from: start.addingTimeInterval(13 * 3600), horizon: 86_400, snapshot: snapshot, over: over)
        #expect(moments == [13, 16, 24, 28].map { start.addingTimeInterval($0 * 3600) })
    }

    // MARK: The file, and what's written

    /// A widget's file as Stadig Macro 1.2 wrote it, with everything it can have.
    @Test func aFileFromTheLastVersionReads() throws {
        let file = """
            {"fatTarget":70,"tracksMealTiming":true,"day":"2027-03-14","kcalTarget":2300.4,"kcal":1240,"fat":42.25,"fastGoalHours":16,\
            "carbs":130,"carbsTarget":240,"later":[{"isMeal":true,"date":826783200,"nutrients":{"kcal":700,"fat":20,"carbs":70,"protein":40,\
            "fiber":6}}],"badge":"Day 5 of 21","lastMealEnd":826711200,"proteinTarget":170,"fastStart":826711200,"weighedToday":true,\
            "protein":96.5,"updated":826761600}
            """
        // Noon in New York on 14 March 2027.
        let noon = Date(timeIntervalSinceReferenceDate: 826_761_600)
        let start = noon.addingTimeInterval(-14 * 3600)
        let expected = MacroSnapshot(
            day: "2027-03-14", kcal: 1_240, kcalTarget: 2_300.4, protein: 96.5, proteinTarget: 170, carbs: 130, carbsTarget: 240, fat: 42.25,
            fatTarget: 70, badge: "Day 5 of 21", weighedToday: true, tracksMealTiming: true, fastStart: start, fastGoalHours: 16,
            lastMealEnd: start,
            later: [
                LaterFood(
                    date: noon.addingTimeInterval(6 * 3600), nutrients: Nutrients(kcal: 700, protein: 40, carbs: 70, fat: 20, fiber: 6), isMeal: true)
            ], updated: noon)
        #expect(try JSONDecoder().decode(MacroSnapshot.self, from: Data(file.utf8)) == expected)
        // And what's written now has the same keys, for a version put back.
        let written = try JSONEncoder().encode(expected)
        #expect(
            try JSONSerialization.jsonObject(with: written) as? NSDictionary == JSONSerialization.jsonObject(with: Data(file.utf8)) as? NSDictionary)
        // One from before meal timing and food for later.
        let oldest = #"{"day":"2027-03-14","kcal":1240,"protein":96,"carbs":0,"fat":0,"weighedToday":false,"updated":0}"#
        let bare = try JSONDecoder().decode(MacroSnapshot.self, from: Data(oldest.utf8))
        #expect(bare.kcal == 1_240 && bare.kcalTarget == nil && bare.later == nil && bare.tracksMealTiming == nil)
    }

    /// Everything the app writes, half an hour into a fast from breakfast: a snack chained to that breakfast is no new meal, and dinner is.
    @Test func whatTheAppWrites() throws {
        let wrist = WristTests()
        let today = wrist.today
        let start = today.at(hour: 8, minute: 0)
        func later(_ hour: Int, _ minute: Int, day: Int = 0, kcal: Double) -> FoodEntry {
            FoodEntry(
                date: today.adding(days: day).at(hour: hour, minute: minute), name: "Food", amountLabel: "1",
                nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 20, fat: 5), source: .search, updatedAt: start)
        }
        var state = wrist.state()
        state.now = today.at(hour: 8, minute: 30)
        state.settings.tracksMealTiming = true
        state.fasts = [Fast(start: start, goalHours: 36, updatedAt: start)]
        state.upcoming = [later(8, 40, kcal: 200), later(19, 0, kcal: 800), later(9, 0, day: 1, kcal: 400), later(9, 0, day: 2, kcal: 400)]
        let analysis = MacroAnalyst.analyse(state)
        func snapshot(tracksMealTiming: Bool) -> MacroSnapshot {
            MacroSnapshot(
                analysis, today: today, weighIns: state.weighIns, log: FoodLog(state.entries + state.upcoming, now: state.now),
                tracksMealTiming: tracksMealTiming, calendar: .current, updated: state.now)
        }
        let targets = analysis.targets
        try #require(targets.kcal != nil && targets.protein != nil && targets.carbs != nil && targets.fat != nil && analysis.lastMeal != nil)
        let expected = MacroSnapshot(
            day: today.iso, kcal: 600, kcalTarget: targets.kcal, protein: 30, proteinTarget: targets.protein, carbs: 90, carbsTarget: targets.carbs,
            fat: 14, fatTarget: targets.fat, badge: "Cut", weighedToday: true, tracksMealTiming: true, fastStart: start, fastGoalHours: 36,
            lastMealEnd: analysis.lastMeal?.end,
            later: zip(state.upcoming, [false, true, true]).map { LaterFood(date: $0.date, nutrients: $0.nutrients, isMeal: $1) }, updated: state.now)
        #expect(snapshot(tracksMealTiming: true) == expected, "through tomorrow, and no further")
        var off = expected
        (off.tracksMealTiming, off.fastStart, off.fastGoalHours, off.lastMealEnd) = (nil, nil, nil, nil)
        #expect(snapshot(tracksMealTiming: false) == off)
    }

    /// A weigh-in's day is the one it has in the zone given, whatever this Mac's.
    @Test(arguments: TestZone.both) func weighedTodayInTheZoneGiven(_ zone: TestZone) {
        let analysis = MacroAnalyst.analyse(WristTests().state())
        func weighed(_ date: Date) -> Bool {
            MacroSnapshot(
                analysis, today: today, weighIns: [WeighIn(date: date, kg: 84)], log: FoodLog([], now: date), tracksMealTiming: false,
                calendar: zone.calendar, updated: date
            ).weighedToday
        }
        #expect(weighed(zone.at(today, 0, 10)) && weighed(zone.at(today, 23, 50)))
        #expect(!weighed(zone.at(today.adding(days: -1), 23, 50)) && !weighed(zone.at(today.adding(days: 1), 0, 10)))
    }

    @Test func theGallerysSamples() {
        let now = TestZone.newYork.at(today, 12)
        let left = LeftTodayReading(.sample(on: today, updated: now), at: now, calendar: calendar)
        #expect(left.line(locale: Self.english) == "1,060 kcal left" && left.macros.count == 3 && left.badge == nil && left.weighedToday)
        let fast = FastReading.at(now, snapshot: .fastSample(now: now, calendar: calendar))
        #expect(fast?.line == "Fasting 14h · fat burning" && fast?.towardTitle == "16 h goal")
    }

    // MARK: The Watch

    /// Six days as the app has them: the Watch's snapshot and the widgets' are made from the same analysis and say the same all through
    /// that day and the next, with neither app opened.
    @Test(arguments: 0..<6) func theWatchAndTheWidgetAgree(_ which: Int) throws {
        let wrist = WristTests()
        let today = wrist.today
        func at(_ hour: Int, day: Int = 0) -> Date { today.adding(days: day).at(hour: hour, minute: 0) }
        func entry(_ date: Date, kcal: Double) -> FoodEntry {
            FoodEntry(
                date: date, name: "Food", amountLabel: "1", nutrients: Nutrients(kcal: kcal, protein: kcal / 15, carbs: kcal / 9, fat: kcal / 30),
                source: .search, updatedAt: date)
        }
        var state = wrist.state()
        state.settings.tracksMealTiming = which != 5
        switch which {
        case 0: break
        case 1: state.entries.append(entry(at(12), kcal: 2_600))
        case 2: state.plan = nil
        case 3:
            state.fasts = [Fast(start: at(8), goalHours: 16, updatedAt: at(8))]
            state.upcoming = [entry(at(15), kcal: 3), entry(at(19), kcal: 800), entry(at(9, day: 1), kcal: 500)]
        case 4:
            state.fasts = [Fast(start: at(8), goalHours: 36, updatedAt: at(8))]
            state.weighIns.removeAll { $0.day == today }
        default: state.upcoming = [entry(at(12, day: 1), kcal: 700), entry(at(12, day: 2), kcal: 700)]
        }
        let analysis = MacroAnalyst.analyse(state)
        let log = FoodLog(state.entries + state.upcoming, now: state.now)
        let phone = MacroSnapshot(
            analysis, today: today, weighIns: state.weighIns, log: log, tracksMealTiming: state.settings.mealTiming, calendar: .current,
            updated: state.now)
        let watch = WristSnapshot(WristToday(state: state, analysis: analysis))
        #expect(phone.weighedToday == (which != 4) && (phone.fastStart != nil) == (which == 3 || which == 4) && phone.later == watch.later)
        #expect(phone.kcalTarget != nil || which == 2)
        for hours in stride(from: 13, through: 47, by: 0.5) {
            let now = today.date().addingTimeInterval(hours * 3600)
            let left = LeftTodayReading(phone, at: now, calendar: .current)
            let shown = watch.shown(at: now)
            #expect(left.eaten == Int(shown.kcal.eaten.rounded()) && left.counted.word == shown.kcal.countedWord && left.badge == shown.badge)
            #expect(left.kind == (shown.kcal.left == nil ? left.counted : shown.kcal.isOver ? .over : .left))
            #expect(left.kcal == Int((shown.kcal.left.map(abs) ?? shown.kcal.eaten).rounded()))
            #expect(left.macros.first?.grams == Int((shown.protein.left.map { max(0, $0) } ?? shown.protein.eaten).rounded()))
            let fast = FastReading.at(now, snapshot: phone)
            #expect(fast?.phase == shown.fast(at: now)?.phase)
            #expect(fast?.from == shown.fastStart ?? shown.lastMealEnd)
        }
    }
}
