import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// The held records after a write are what reading the store again would give, without reading it.
    @Suite("Macro's records")
    struct MacroPatchTests {
        /// `body` with a handle on a store on disk, which another handle can read beside it.
        private func onDisk(
            _ entries: [FoodEntry], meals: [SavedMeal] = [], _ body: (MacroApp, _ fresh: (Int64) throws -> MacroRecords) throws -> Void
        ) throws {
            try MacroAppTests.withFolder { path in
                try body(try HandLog.app(entries, meals: meals, path: path)) { millis in
                    try MacroApp(path: path, catalogPath: "", inMemory: false).records(at: try HandLog.moment(millis))
                }
            }
        }

        @Test func aWriteReadsNothingAgain() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            _ = try HandLog.day(app)
            app.beforeRead = { .storage("read again") }
            let logged = try HandLog.again(app, "food", [soup.id.uuidString])
            #expect(try HandLog.day(app).summary.kcal == 310)
            _ = try HandLog.undo(app, logged.undo)
            #expect(try HandLog.day(app).summary.kcal == 0)
            let deleted = try HandLog.delete(app, [soup.id.uuidString])
            _ = try HandLog.undo(app, deleted.undo)
            _ = try app.update([soup], as: .saved, try HandLog.moment())
            _ = try HandLog.settle(app)
            #expect(try HandLog.day(app, HandLog.yesterday).summary.kcal == 310)
        }

        @Test func aPatchedReadEqualsAFreshOne() throws {
            let zone = try HandLog.moment().calendar
            var log = MacroLogTests.usualWeek()
            // One logged by a clock with a fraction of a millisecond, and three at one moment with one stamp.
            log.append(HandLog.food("Tea", 2, at: HandLog.at(8)))
            try onDisk(log) { app, fresh in
                var now = HandLog.now
                /// The next write's moment, a little later, after which the two are compared.
                func step(_ what: String, _ write: (Int64) throws -> Void) throws {
                    now += 61_000
                    try write(now)
                    let held = try app.records(at: try HandLog.moment(now))
                    let read = try fresh(now)
                    #expect(held.foodLog.all.map(\.id) == read.foodLog.all.map(\.id), "the order after \(what)")
                    #expect(held.foodLog.eaten == read.foodLog.eaten && held.foodLog.upcoming == read.foodLog.upcoming, "the split after \(what)")
                    #expect(held.foodLog.all == read.foodLog.all && held.savedMeals == read.savedMeals, "\(what)")
                }
                func food(_ name: String) throws -> FoodEntry { try #require(app.records?.foodLog.all.last { $0.name == name }) }
                _ = try HandLog.day(app)
                let usual = try HandLog.offered(app).map(\.id)
                try #require(!usual.isEmpty)

                var undo: Int?
                try step("a log") { _ = try HandLog.again(app, "food", [try food("Oatmeal").id.uuidString], at: $0) }
                try step("a meal") { _ = try HandLog.again(app, "allUsual", usual, on: HandLog.yesterday, at: $0) }
                try step("three at one moment") { now in
                    let made = (0...2).map { HandLog.food("Berry \($0)", 20, at: HandLog.at(8)) }
                    _ = try app.log(made, as: .foods, try HandLog.moment(now))
                }
                try step("food for later") { now in
                    _ = try app.log([HandLog.food("Dinner", 700, at: HandLog.at(19))], as: .foods, try HandLog.moment(now))
                }
                try step("a time with a fraction of a millisecond") { now in
                    var odd = HandLog.food("Odd", 30, at: HandLog.at(8))
                    odd.date = odd.date.addingTimeInterval(0.000_4)
                    odd.micros = ["caffeine": 1.0 / 3]
                    _ = try app.log([odd], as: .foods, try HandLog.moment(now))
                }
                try step("an edit") { now in
                    var tea = try food("Tea")
                    tea.nutrients.kcal = 40.1
                    undo = try app.update([tea], as: .saved, try HandLog.moment(now)).undo
                }
                try step("the edit's Undo") { undo = try HandLog.undo(app, undo, at: $0).undo }
                try step("a move past midnight") { now in
                    var berry = try food("Berry 1")
                    berry.date = berry.date.addingTimeInterval(-9 * 3_600)
                    let receipt = try app.update([berry], as: .moved, try HandLog.moment(now))
                    #expect(try food("Berry 1").day == Day(berry.date, calendar: zone) && receipt.kind == "moved")
                }
                try step("a delete") {
                    undo = try HandLog.delete(app, [try food("Berry 0").id.uuidString, try food("Dinner").id.uuidString], at: $0).undo
                }
                try step("the delete's Undo") { _ = try HandLog.undo(app, undo, at: $0) }
                now = HandLog.at(19)
                try step("dinner's time") { _ in }
            }
        }

        @Test func savedMealsAreKeptInStepToo() throws {
            func meal(_ name: String, at hour: Int) -> SavedMeal {
                let food = HandLog.food(name, 100, at: HandLog.at(hour, daysAgo: 1))
                return SavedMeal(name: name, from: [food], updatedAt: food.date)
            }
            let meals = [meal("Oats", at: 7), meal("Wrap", at: 8), meal("Bowl", at: 9)]
            try onDisk([], meals: meals) { app, fresh in
                let moment = try HandLog.moment()
                try app.records(at: moment)
                #expect(app.records?.savedMeals.map(\.name) == ["Bowl", "Wrap", "Oats"])
                var renamed = meals[0]
                renamed.name = "Porridge"
                try app.put([SavedMealEdits.stamped(renamed, at: moment.now)], moment)
                #expect(app.records?.savedMeals.map(\.name) == ["Porridge", "Bowl", "Wrap"])
                #expect(try app.records == fresh(HandLog.now))
                try app.delete(SavedMeal.self, ids: [meals[1].id], moment)
                #expect(app.records?.savedMeals.map(\.name) == ["Porridge", "Bowl"])
                #expect(try app.records == fresh(HandLog.now))
            }
        }

        @Test func theirOwnFoodsAreKeptInStepToo() throws {
            func food(_ id: String, _ kcal: Double) -> Food {
                Food(id: id, name: "Bar", basis: .g, nutrients: Nutrients(kcal: kcal, protein: 1.0 / 3, carbs: 0, fat: 0), source: .usda)
            }
            try onDisk([]) { app, fresh in
                var now = HandLog.now
                /// One write a little later, which is compared with a fresh read, and that has nothing to analyse.
                func step(_ what: String, _ write: (MacroApp.Moment) throws -> Void) throws {
                    now += 61_000
                    try write(try HandLog.moment(now))
                    #expect(try app.records?.ownRecords == fresh(now).ownRecords, "\(what)")
                }
                _ = try app.analysed(at: try HandLog.moment(), settling: true)
                app.beforeRead = { .storage("read again") }
                let analyses = app.analyses
                let oats = HandLog.granola(at: HandLog.at(8))
                try step("a food of their own") { try app.put([oats, HandLog.granola(300, at: HandLog.at(8, 30))], $0) }
                #expect(app.records?.own.foods.map(\.nutrients.kcal) == [300, 450])
                try step("one changed") { try app.put([HandLog.granola(460, id: oats.id, at: $0.now.wholeMilliseconds)], $0) }
                #expect(app.records?.own.foods.map(\.nutrients.kcal) == [460, 300])
                try step("one deleted") { try app.delete(CustomFoodRecord.self, ids: [oats.id], $0) }
                #expect(app.records?.own.foods.map(\.nutrients.kcal) == [300])

                try step("two corrections") { moment in
                    try app.put([1, 2].map { FoodCorrection(food: food("usda:\($0)", 100), updatedAt: moment.now) }, moment)
                }
                try step("one of them again") { try app.put([FoodCorrection(food: food("usda:1", 110), updatedAt: $0.now)], $0) }
                #expect(app.records?.own.corrections.mapValues(\.nutrients.kcal) == ["usda:1": 110, "usda:2": 100])
                #expect(app.records?.ownRecords.corrections.map(\.food.id) == ["usda:1", "usda:2"])
                try step("one taken away") { try app.delete(FoodCorrection.self, ids: [FoodCorrection.id(for: "usda:1")], $0) }
                #expect(app.records?.own.corrections.count == 1)

                try step("two stars") { moment in
                    try app.put(["usda:1", "off:2"].map { FavoriteRecord(foodID: $0, updatedAt: moment.now) }, moment)
                }
                #expect(app.records?.own.favorites == ["usda:1", "off:2"])
                try step("one taken off") { try app.delete(FavoriteRecord.self, ids: [FavoriteRecord.id(for: "off:2")], $0) }
                #expect(app.records?.own.favorites == ["usda:1"])
                _ = try app.analysed(at: try HandLog.moment(now), settling: true)
                #expect(app.analyses == analyses)
            }
        }

        /// What's due after each is as much as it changes: what's shown nothing, what's tracked can wait for a settling, and the rest can't.
        @Test func theSettingsAreKeptInStepToo() throws {
            try onDisk([]) { app, fresh in
                var now = HandLog.now
                /// `analyses` is how many a page makes after it, and how many a settling after that.
                func step(_ what: String, analyses: [Int], _ change: (inout MacroSettings) -> Void) throws {
                    _ = try app.analysed(at: try HandLog.moment(now), settling: true)
                    let before = app.analyses
                    app.beforeRead = { .storage("read again") }
                    now += 61_000
                    let moment = try HandLog.moment(now)
                    var settings = try #require(app.records?.settings)
                    change(&settings)
                    // A clock's fraction of a millisecond isn't in the store's copy.
                    settings.updatedAt = moment.now.addingTimeInterval(0.000_4)
                    try app.put([settings], moment)
                    #expect(try !app.stale && app.records?.settings == fresh(now).settings, "\(what)")
                    let made = try [false, true].map { settling in
                        _ = try app.analysed(at: moment, settling: settling)
                        return app.analyses - before
                    }
                    #expect(made == analyses, "\(what)")
                    app.beforeRead = nil
                }
                try step("carbs and fat", analyses: [0, 0]) { $0.showAllMacros = false }
                try step("Log's hours", analyses: [0, 0]) { ($0.logFirstHour, $0.logLastHour) = (5, 22) }
                try step("a bedtime", analyses: [0, 1]) { $0.doseTimes = [.bedtime: 23 * 60] }
                try step("Lately", analyses: [1, 1]) { $0.dietHistory = .longCut }
                try step("the finish line", analyses: [1, 1]) { $0.finishWaistCm = 80 }
                try step("the check-in put away", analyses: [1, 1]) { $0.checkInPutAway = HandPlan.day(0) }
            }
        }

        /// A record beside the one in force, or a change of which that is, or a deletion: all of it is read again.
        @Test func anotherRecordOfTheSettingsIsReadAgain() throws {
            for what in ["older", "later setup", "the same setup, changed before", "deleted"] {
                try onDisk([]) { app, fresh in
                    let moment = try HandLog.moment()
                    let mine = try app.records(at: moment).settings
                    var other = mine
                    other.id = UUID()
                    let apart: TimeInterval = what == "older" ? -60 : what.hasPrefix("the same") ? 0 : 60
                    other.onboardedAt = try #require(mine.onboardedAt).addingTimeInterval(apart)
                    other.logFirstHour = 5
                    other.updatedAt = what.hasPrefix("the same") ? mine.updatedAt.addingTimeInterval(-1) : moment.now
                    try app.put([other], moment)
                    #expect(try app.records(at: moment).settings.id == (what == "older" ? other.id : mine.id), "\(what)")
                    if what == "later setup" {
                        var moved = mine
                        moved.onboardedAt = other.onboardedAt?.addingTimeInterval(60)
                        moved.updatedAt = moment.now
                        try app.put([moved], moment)
                        #expect(try app.records(at: moment).settings.id == other.id)
                    } else if what == "deleted" {
                        try app.delete(MacroSettings.self, ids: [mine.id], moment)
                        #expect(try app.records(at: moment).settings.id == other.id)
                    }
                    #expect(try app.records(at: moment).settings == fresh(HandLog.now).settings, "\(what)")
                }
            }
        }

        @Test func weighInsAreKeptInStepToo() throws {
            func weighed(_ kg: Double, at millis: Int64) -> WeighIn {
                WeighIn(date: MacroAppTests.date(millis), kg: kg, updatedAt: MacroAppTests.date(millis))
            }
            try onDisk([]) { app, fresh in
                var now = HandLog.now
                func step(_ what: String, _ write: (MacroApp.Moment) throws -> Void) throws {
                    now += 61_000
                    try write(try HandLog.moment(now))
                    #expect(try app.records?.weighIns == fresh(now).weighIns, "\(what)")
                }
                // Setup's own, a month ago, is there already.
                try app.records(at: try HandLog.moment())
                let monday = weighed(81.4, at: HandLog.at(7))
                try step("a weigh-in") { try app.put([monday], $0) }
                #expect(app.records?.weighIns.map(\.kg) == [82, 81.4])
                try step("one for an earlier day") { try app.put([weighed(81.9, at: HandLog.at(7, daysAgo: 3))], $0) }
                #expect(app.records?.weighIns.map(\.kg) == [82, 81.9, 81.4])
                // The store has the later stamp first, and the date's order keeps that.
                try step("two at one moment") { moment in
                    var twin = weighed(81.6, at: HandLog.at(7))
                    twin.updatedAt = moment.now
                    try app.put([twin], moment)
                }
                #expect(app.records?.weighIns.map(\.kg) == [82, 81.9, 81.6, 81.4])
                try step("a time with a fraction of a millisecond") { moment in
                    var odd = weighed(81.2, at: HandLog.at(8))
                    odd.date = odd.date.addingTimeInterval(0.000_4)
                    try app.put([odd], moment)
                }
                try step("one ignored") { try app.put([WeighInForm.excluding(true, monday, at: $0.now)], $0) }
                #expect(app.records?.weighIns.first { $0.id == monday.id }?.excluded == true)
                try step("one deleted") { try app.delete(WeighIn.self, ids: [monday.id], $0) }
                #expect(app.records?.weighIns.contains { $0.id == monday.id } == false)
            }
        }

        @Test func daysMarksAreKeptInStepToo() throws {
            try onDisk([]) { app, fresh in
                var now = HandLog.now
                func mark(_ state: DayState?, daysAgo: Int = 0) throws {
                    now += 61_000
                    let moment = try HandLog.moment(now)
                    let held = try app.records(at: moment).dayStatus
                    let day = moment.today.adding(days: -daysAgo)
                    let change = try #require(DayStateEdit.change(to: state, on: day, today: moment.today, now: moment.now, stored: held))
                    if let save = change.save { try app.put([save], moment) }
                    try app.delete(DayStatus.self, ids: change.delete.filter { $0 != change.save?.id }, moment)
                    #expect(try app.records?.dayStatus == fresh(now).dayStatus)
                    #expect(app.records?.dayStatus.first { $0.day == day }?.state == state)
                }
                try mark(.complete, daysAgo: 1)
                try mark(.partial)
                #expect(app.records?.dayStatus.map(\.state) == [.partial, .complete])
                // Changed, it's the newest, and the first of the store's order.
                try mark(.partial, daysAgo: 1)
                #expect(app.records?.dayStatus.count == 2 && app.records?.dayStatus.first?.day == Day(iso: HandLog.yesterday))
                try mark(nil, daysAgo: 1)
                #expect(app.records?.dayStatus.count == 1)
            }
        }

        @Test func checkInsAreKeptInStepToo() throws {
            try onDisk([]) { app, fresh in
                var now = HandLog.now
                func step(_ what: String, _ write: (MacroApp.Moment, MacroAnalysis) throws -> Void) throws {
                    now += 61_000
                    let moment = try HandLog.moment(now)
                    let (held, analysed) = try app.analysed(at: moment)
                    try write(moment, try #require(analysed.analysis))
                    #expect(try app.records?.checkIns == fresh(now).checkIns, "\(what)")
                    #expect(app.records?.checkIns != held.checkIns, "\(what)")
                }
                func own(_ kcal: Double, daysAgo: Int, _ moment: MacroApp.Moment, _ analysis: MacroAnalysis) -> CheckIn {
                    var own = OwnTargets.record(
                        .grams(protein: 180, carbs: kcal / 10, fat: 60), analysis, today: moment.today.adding(days: -daysAgo))
                    // As from another device, which a day can have two from.
                    own.id = UUID()
                    own.updatedAt = moment.now
                    return own
                }
                try step("one for today") { try app.put([own(2_000, daysAgo: 0, $0, $1)], $0) }
                try step("one for an earlier day") { try app.put([own(2_100, daysAgo: 3, $0, $1)], $0) }
                try step("two on one day") { try app.put([own(2_200, daysAgo: 0, $0, $1)], $0) }
                #expect(app.records?.checkIns.count == 3)
                // The same moment too: the store's own order says which is in force.
                try step("two at one moment") { try app.put([own(2_300, daysAgo: 0, $0, $1), own(2_400, daysAgo: 0, $0, $1)], $0) }
                try step("one in place of the day's others") { moment, analysis in
                    let coach = own(1_900, daysAgo: 0, moment, analysis)
                    let outcomes = try app.save(CheckInSaves.own(coach, stored: try app.all(CheckIn.self)), moment)
                    #expect(outcomes.values.allSatisfy { $0 == .written })
                    #expect(app.records?.checkIns.map(\.id).last == coach.id && app.records?.checkIns.count == 2)
                }
            }
        }

        /// The week's check-in answered and put away, through the calls that do it. An answer reads nothing again. The settings are a kind
        /// that is read again, by the next call.
        @Test func anAnswerAndACheckInPutAwayAreInStepToo() throws {
            try MacroAppTests.withFolder { path in
                let app = try HandPlan.cutting(path: path)
                let first = try HandPlan.checkIns(app)
                var now = HandLog.now
                func step(_ what: String, _ write: (Int64) throws -> MacroPlanResult) throws {
                    now += 61_000
                    #expect(try write(now).result == "saved")
                    let moment = try HandLog.moment(now)
                    var held = try app.records(at: moment)
                    let fresh = try MacroApp(path: path, catalogPath: "", inMemory: false).records(at: moment)
                    // There's no food in it, and it says when it was last split.
                    held.foodLog = fresh.foodLog
                    #expect(held == fresh, "\(what)")
                }
                app.beforeRead = { .storage("read again") }
                try step("an answer") { try HandPlan.answer(app, "hunger", "aLot", at: $0) }
                try step("one taken back") { try HandPlan.answer(app, "hunger", nil, at: $0) }
                app.beforeRead = nil
                #expect(app.records?.checkIns.last?.id.uuidString == first.rows.first?.id && app.records?.settings.checkInPutAway == nil)
                try step("put away") { try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: $0) }
                #expect(app.records?.settings.checkInPutAway == HandPlan.day(0))
            }
        }

        /// A mark is analysed for once the writes stop, as food is: the page it was made on doesn't wait for it. A weigh-in and a
        /// check-in are analysed for by the next call, since the targets hang on them.
        @Test func aWeighInACheckInOrAMarkReadsNothingAgain() throws {
            let app = try HandLog.app([HandLog.food("Soup", 310, at: HandLog.at(8))])
            let before = try HandLog.settle(app)
            app.beforeRead = { .storage("read again") }
            let moment = try HandLog.moment()
            try app.put([WeighIn(date: moment.now, kg: 81.4, updatedAt: moment.now)], moment)
            #expect(try HandLog.day(app).analysis == before.analysis + 1)
            let analysis = try #require(app.analysed?.analysis)
            #expect(analysis.trend.latest?.scale == 81.4)
            try app.put([DayStatus(day: moment.today, state: .complete, updatedAt: moment.now)], moment)
            #expect(try HandLog.day(app).analysis == before.analysis + 1)
            #expect(try HandLog.settle(app).analysis == before.analysis + 2)

            var own = OwnTargets.record(.grams(protein: 180, carbs: 210, fat: 60), analysis, today: moment.today)
            own.updatedAt = moment.now
            try app.put([own], moment)
            // Food logged after it doesn't put it off.
            _ = try app.log([HandLog.food("Tea", 2, at: HandLog.now)], as: .foods, moment)
            #expect(try HandLog.day(app).analysis == before.analysis + 3)
            #expect(app.analysed?.analysis?.targets.kcal == 2_100)
        }

        /// A dose, a glass, a supplement and a fast: each tap's answer comes without the store being read, and what's held is what a new
        /// launch would read. Two of a kind at one moment come out in the same order.
        @Test func whatsTrackedIsKeptInStepToo() throws {
            typealias Hand = HandTrackers
            try onDisk([HandLog.food("Eggs", 210, at: HandLog.at(8))]) { app, fresh in
                var now = HandLog.now
                func step(_ what: String, _ write: (Int64) throws -> Void) throws {
                    now += 61_000
                    let before = try HandLog.settle(app, at: now - 60_000)
                    app.beforeRead = { .storage("read again") }
                    try write(now)
                    var (held, read) = (try app.records(at: try HandLog.moment(now)), try fresh(now))
                    // Analysed for once the writes stop, and by nobody's tap.
                    #expect(try Hand.page(app, at: now).analysis == before.analysis, "\(what)")
                    #expect(try HandLog.settle(app, at: now).analysis == before.analysis + 1, "\(what)")
                    // The food is the same, and says when it was last split.
                    #expect(held.foodLog.all == read.foodLog.all, "\(what)")
                    (held.foodLog, read.foodLog) = (FoodLog([], now: MacroAppTests.date(now)), FoodLog([], now: MacroAppTests.date(now)))
                    #expect(held == read, "\(what)")
                }
                func put<Record: StoredRecord>(_ records: [Record]) -> (Int64) throws -> Void {
                    { try app.put(records, try HandLog.moment($0)) }
                }
                try step("a stack") {
                    // The page has them by name, which is neither way round by when they were changed.
                    var stack = [Hand.supplement("Iron"), Hand.fishOil, Hand.gummy]
                    for n in stack.indices { stack[n].updatedAt = MacroAppTests.date($0 + Int64(n)) }
                    try put(stack)($0)
                }
                #expect(app.records?.supplements.map(\.name) == ["Fish oil", "Iron", "Vitamin gummies"])
                try step("settings") { _ in
                    try HandSettings.put(app) { ($0.tracksDrinks, $0.tracksSupplements, $0.tracksMealTiming) = (true, true, true) }
                }
                var undo: Int?
                try step("a glass") { undo = try Hand.water(app, at: $0).undo }
                try step("the glass's Undo") { _ = try HandLog.undo(app, undo, at: $0) }
                try step("one on a past day") { _ = try Hand.water(app, 500, on: Hand.day(2), at: $0) }
                let morning = Hand.ids(Hand.fishOil, 0) + Hand.ids(Hand.gummy)
                try step("a dose") { _ = try Hand.mark(app, Hand.ids(Hand.gummy), at: $0) }
                try step("the dose skipped") { _ = try Hand.mark(app, Hand.ids(Hand.gummy), "skipped", at: $0) }
                try step("the dose open") { _ = try Hand.mark(app, Hand.ids(Hand.gummy), "open", at: $0) }
                try step("take all") { undo = try Hand.mark(app, morning, time: "morning", at: $0).undo }
                try step("take all's Undo") { _ = try HandLog.undo(app, undo, at: $0) }
                try step("an extra dose") { _ = try Hand.extra(app, Hand.fishOil, at: $0) }
                try step("an extra dose deleted") { _ in _ = try Hand.delete(app, [try #require(app.records?.supplementLogs.last).id.uuidString]) }
                let fast = Hand.fast(from: HandLog.at(8, 30), hours: 16)
                try step("a fast") { try put([Hand.fast(from: HandLog.at(20, daysAgo: 3), hours: 16, end: HandLog.at(8, daysAgo: 2)), fast])($0) }
                #expect(app.records?.fasts.count == 2)
                try step("the fast deleted") { try app.delete(Fast.self, ids: [fast.id], try HandLog.moment($0)) }
                try step("the stack deleted") { try app.delete(Supplement.self, ids: [Hand.gummy.id], try HandLog.moment($0)) }
            }
        }

        /// A save the store passed over changes nothing here either.
        @Test func whatWasntWrittenIsntTakenIn() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(8))
            try onDisk([soup]) { app, fresh in
                let moment = try HandLog.moment()
                try app.records(at: moment)
                var older = soup
                older.name = "Stew"
                older.updatedAt = soup.updatedAt.addingTimeInterval(-1)
                #expect(try app.save([older], moment)[soup.id] == .notNewer)
                #expect(app.records?.foodLog.all == [soup])
                #expect(try app.records == fresh(HandLog.now))
            }
        }

        /// The store has a copy the held records were read before: passing over the save says so, and the next call reads it.
        @Test(arguments: [RecordOutcome.notNewer, .newerSchemaStored]) func whatWasPassedOverIsReadAgain(outcome: RecordOutcome) throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(8))
            let app = try HandLog.app([soup])
            _ = try HandLog.day(app)
            var theirs = soup
            theirs.nutrients.kcal = 400
            theirs.updatedAt = MacroAppTests.date(HandLog.at(9, daysAgo: -1))
            if outcome == .newerSchemaStored {
                let row = BackupRecord(
                    kind: FoodEntry.kind, uuid: soup.id, updatedAt: theirs.updatedAt, schemaVersion: FoodEntry.schemaVersion + 1,
                    payload: Data(#"{"plates":1}"#.utf8), deleted: false)
                let file = BackupFile(app: .macroTrack, created: theirs.updatedAt, records: [row])
                try app.database.importBackup(SystemJSON.encoder().encode(file), app: .macroTrack)
            } else {
                try app.database.save([theirs])
            }
            var reads = 0
            app.beforeRead = {
                reads += 1
                return nil
            }
            var mine = soup
            mine.name = "Broth"
            #expect(try app.update([mine], as: .saved, try HandLog.moment()).kind == "notSaved")
            #expect(reads == 0, "a write waits for no reading")
            // A copy only a newer version of the app can read isn't shown by this one.
            #expect(try HandLog.day(app).summary.kcal == (outcome == .notNewer ? 400 : 0))
            #expect(reads == 1)
            _ = try HandLog.day(app)
            #expect(reads == 1)
        }

        /// A kind that isn't kept in step is read again, once, by the next call that needs the records, and is analysed for at once.
        @Test func anyOtherKindIsReadAgain() throws {
            try onDisk([]) { app, fresh in
                let before = try HandLog.settle(app)
                var reads = 0
                app.beforeRead = {
                    reads += 1
                    return nil
                }
                let moment = try HandLog.moment()
                let plan = HandPlan.made([(.cut, 12)], from: 0)
                try app.put([plan], moment)
                #expect(reads == 0 && app.records?.plan == nil)
                #expect(try HandLog.day(app).analysis == before.analysis + 1)
                #expect(reads == 1 && app.records?.plan?.id == plan.id)
                _ = try HandLog.day(app)
                #expect(try reads == 1 && app.records == fresh(HandLog.now))
            }
        }
    }
}
