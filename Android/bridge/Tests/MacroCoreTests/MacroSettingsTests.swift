import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// The Settings page's calls as Kotlin makes them.
enum HandSettings {
    static func page(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroSettingsScreen {
        try HandLog.decode(app.settingsJSON(nowMillis: millis, zoneID: HandLog.newYork))
    }

    @discardableResult
    static func change(_ app: MacroApp, _ change: MacroSettingChange, at millis: Int64 = HandLog.now) throws -> MacroSettingsScreen {
        try HandLog.decode(app.changeSettingJSON(requestJSON: BridgeJSON.string(change), nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func allMacros(_ on: Bool) -> MacroSettingChange { MacroSettingChange(name: "allMacros", on: on) }
    static func lately(_ choice: DietHistory) -> MacroSettingChange { MacroSettingChange(name: "lately", choice: choice.rawValue) }
    static func first(_ hour: Int?) -> MacroSettingChange { MacroSettingChange(name: "firstHour", hour: hour) }
    static func last(_ hour: Int?) -> MacroSettingChange { MacroSettingChange(name: "lastHour", hour: hour) }

    /// One change of each, from what everybody starts with, and what it does to the record.
    static var one: [(change: MacroSettingChange, does: (inout MacroSettings) -> Void)] {
        [
            (allMacros(false), { $0.showAllMacros = false }), (lately(.longCut), { $0.dietHistory = .longCut }),
            (first(5), { $0.logFirstHour = 5 }), (last(22), { $0.logLastHour = 22 }),
        ]
    }

    static func stored(_ app: MacroApp) throws -> MacroSettings { try #require(try PlanStored(app).settings) }

    /// Puts the person's settings in the store as another page of the app would have changed them.
    static func put(_ app: MacroApp, at millis: Int64 = HandLog.now - 1, _ change: (inout MacroSettings) -> Void) throws {
        var settings = try stored(app)
        change(&settings)
        settings.updatedAt = MacroCoreSuites.MacroAppTests.date(millis)
        try app.put([settings], try HandLog.moment(millis))
    }
}

extension MacroCoreSuites {
    /// Settings, one at a time. What an hour or a history does to a page is NutritionEngine's (`DayCardsTests`, `PlannerTests`), so these
    /// are about what's written, over what, and that every page has it at once.
    @Suite("Macro's settings on Android")
    struct MacroSettingsTests {
        private func date(_ millis: Int64) -> Date { MacroAppTests.date(millis) }

        // MARK: What's changed

        @Test func thePageHasWhatsSetAndWhatCanBe() throws {
            let app = try HandLog.app()
            let page = try HandSettings.page(app)
            #expect(page.allMacros && page.lately == "none" && page.firstHour == nil && page.lastHour == nil)
            #expect(page.automaticFirst == 7 && page.automaticLast == 20)
            #expect(page.latelyChoices == DietHistory.allCases.map { MacroChoice(id: $0.rawValue, label: $0.label) })
            #expect(try page.latelyChoices.count == 4 && page.status == app.status(HandLog.moment()))
            for (change, _) in HandSettings.one { try HandSettings.change(app, change) }
            let changed = try HandSettings.page(app)
            #expect(!changed.allMacros && changed.lately == "longCut" && changed.firstHour == 5 && changed.lastHour == 22)
        }

        /// Each is changed on the store's own copy with everything else set: what's tracked and its limits, the reading of who shouldn't
        /// fast, the check-in put away, the finish line. The answer is the page as it's read.
        @Test func settingOneKeepsTheOthers() throws {
            // Carbs and fat are hidden in what's set, so there it's showing them that's a change.
            let changes = HandSettings.one.dropFirst() + [(HandSettings.allMacros(true), { $0.showAllMacros = true })]
            for (change, does) in changes {
                let app = try HandLog.app()
                let new = try HandSettings.stored(app)
                try HandSettings.put(app) { $0 = Self.withEverySetting($0) }
                var expected = try HandSettings.stored(app)
                // One left as a new person has it could be dropped unseen, so a setting added later has to be set here too.
                for (setting, fresh) in zip(Mirror(reflecting: expected).children, Mirror(reflecting: new).children) {
                    let name = setting.label ?? ""
                    #expect(["id", "onboardedAt", "assessmentStart"].contains(name) || "\(setting.value)" != "\(fresh.value)", "\(name)")
                }
                let answer = try HandSettings.change(app, change, at: HandLog.at(10))
                does(&expected)
                expected.updatedAt = date(HandLog.at(10))
                #expect(try HandSettings.stored(app) == expected && app.records?.settings == expected, "\(change.name)")
                #expect(try answer == HandSettings.page(app, at: HandLog.at(10)), "\(change.name)")
            }
        }

        /// It's the store's copy that's changed, not the one held here: another handle on the file can have written since that was read.
        @Test func whatAnotherHandleWroteIsKept() throws {
            for (change, does) in HandSettings.one {
                let app = try HandLog.app()
                _ = try HandSettings.page(app)
                var theirs = try HandSettings.stored(app)
                theirs.caffeineLimit = 300
                theirs.doseTimes = [.bedtime: 23 * 60]
                theirs.updatedAt = date(HandLog.now - 1)
                try app.database.save([theirs])
                let page = try HandSettings.change(app, change)
                does(&theirs)
                theirs.updatedAt = date(HandLog.now)
                #expect(try HandSettings.stored(app) == theirs && page.automaticLast == 22, "\(change.name)")
            }
        }

        private static func withEverySetting(_ settings: MacroSettings) -> MacroSettings {
            var all = settings
            all.dietHistory = .bulking
            all.phaseOverride = .maintenance
            all.showAllMacros = false
            all.allowCloudAI = false
            all.saveToHealth = false
            all.tracksDrinks = true
            all.caffeineLimit = 300
            all.caffeineCutBack = CaffeineCutBack(start: HandPlan.day(-7), from: 400, goal: 200)
            all.waterTarget = 2_500
            all.doseTimes = [.morning: 7 * 60, .bedtime: 23 * 60]
            all.supplementReminders = true
            all.tracksMealTiming = true
            all.tracksSupplements = false
            all.fastAlerts = false
            all.fastingScreenSeen = MacroAppTests.date(HandLog.now - 5)
            all.checkInPutAway = HandPlan.day(-7)
            all.logFirstHour = 6
            all.logLastHour = 23
            all.finishWaistCm = 80
            return all
        }

        @Test func anHourCanBeAutomaticAgain() throws {
            let app = try HandLog.app()
            try HandSettings.change(app, HandSettings.first(5))
            try HandSettings.change(app, HandSettings.last(22))
            #expect(try HandSettings.change(app, HandSettings.first(nil)).firstHour == nil)
            var stored = try HandSettings.stored(app)
            #expect(stored.logFirstHour == nil && stored.logLastHour == 22, "the other as it was")
            #expect(try HandSettings.change(app, HandSettings.last(nil)).lastHour == nil)
            stored = try HandSettings.stored(app)
            #expect(stored.logFirstHour == nil && stored.logLastHour == nil)
            // Midnight is an hour, and not none.
            #expect(try HandSettings.change(app, HandSettings.first(0)).firstHour == 0 && HandSettings.stored(app).logFirstHour == 0)
            #expect(try HandSettings.change(app, HandSettings.last(23)).lastHour == 23)
        }

        /// The hour before bed is the last one while nothing's set, and what automatic would be stays on the page when something is.
        @Test func automaticFollowsBedtime() throws {
            let app = try HandLog.app()
            try HandSettings.put(app) { $0.doseTimes = [.bedtime: 23 * 60] }
            #expect(try HandSettings.page(app).automaticFirst == 7 && HandSettings.page(app).automaticLast == 22)
            try HandSettings.change(app, HandSettings.first(9))
            let set = try HandSettings.change(app, HandSettings.last(18))
            #expect(set.automaticFirst == 7 && set.automaticLast == 22 && set.firstHour == 9 && set.lastHour == 18)
            // Midnight and later are minutes after it, and run to the end of the day.
            for minutes in [0, 30] {
                try HandSettings.put(app, at: HandLog.now + 1 + Int64(minutes)) { $0.doseTimes = [.bedtime: minutes] }
                let late = try HandSettings.page(app)
                #expect(late.automaticFirst == 7 && late.automaticLast == 23, "\(minutes)")
            }
        }

        // MARK: What goes by it

        /// The Log tab shows the hours between the two, whichever is first, and the page shows them as they were set.
        @Test func hoursTheWrongWayRoundAreRead() throws {
            let app = try HandLog.app()
            func shown() throws -> [Int64] { try #require(try HandLog.day(app, HandLog.yesterday).items.first?.hours).shown }
            func hours(_ hours: ClosedRange<Int>) -> [Int64] { hours.map { HandLog.at($0, daysAgo: 1) } }
            #expect(try shown() == hours(7...20))
            try HandSettings.change(app, HandSettings.first(14))
            #expect(try shown() == hours(14...20))
            let page = try HandSettings.change(app, HandSettings.last(11))
            #expect(try shown() == hours(11...14) && page.firstHour == 14 && page.lastHour == 11)
        }

        @Test func carbsAndFatGoFromTodayLogAndPlan() throws {
            let app = try HandPlan.cutting()
            try app.database.save([HandLog.food("Eggs", 200, at: HandLog.at(8))])
            func shown() throws -> [Bool] {
                let today: MacroTodayScreen = try HandLog.decode(app.todayJSON(nowMillis: HandLog.now, zoneID: HandLog.newYork))
                let card = try #require(try HandLog.day(app).items.compactMap(\.meal).first)
                let targets = try #require(try HandPlan.plan(app).targets)
                #expect(card.protein == 8 && targets.protein != nil && today.hero.macros.first?.kind == "protein")
                return [today.hero.macros.count == 3, card.carbs != nil && card.fat != nil, targets.carbs != nil && targets.fat != nil]
            }
            #expect(try shown() == [true, true, true])
            #expect(try !HandSettings.change(app, HandSettings.allMacros(false)).allMacros && shown() == [false, false, false])
            #expect(try HandSettings.change(app, HandSettings.allMacros(true)).allMacros && shown() == [true, true, true])
        }

        /// Months of dieting call for eating up to maintenance before anything else. The plan that was on the page until then can't be
        /// started any more: nobody who's just said so means that one.
        @Test func latelyChangesWhatsRecommended() throws {
            let app = try HandPlan.app()
            let before = try #require(try HandPlan.plan(app).recommendation)
            #expect(before.phases.first?.label != PhaseKind.reverseDiet.label)
            try HandSettings.change(app, HandSettings.lately(.longCut))
            let page = try HandPlan.plan(app)
            let after = try #require(page.recommendation)
            #expect(after.phases.first?.label == PhaseKind.reverseDiet.label && after.id != before.id)
            #expect(try HandPlan.start(app, before.id).result == "changed" && PlanStored(app).plans.isEmpty)
            #expect(try HandPlan.start(app, after.id).result == "saved")
        }

        /// Straight after it too, with no page read between.
        @Test func aStartBeforeAnyPageIsReadGoesByLately() throws {
            let app = try HandPlan.app()
            let before = try #require(try HandPlan.plan(app).recommendation)
            try HandSettings.change(app, HandSettings.lately(.longCut))
            #expect(try HandPlan.start(app, before.id).result == "changed" && PlanStored(app).plans.isEmpty)
        }

        /// Eight weeks of check-ins know better than what the person said at setup.
        @Test func onceTheCheckInsKnowLatelyChangesNothing() throws {
            let cut = HandPlan.made([(.cut, 20)], from: -63, goals: [.leaner])
            let app = try HandPlan.app(cut, stride(from: -63, to: 0, by: 7).map { HandPlan.checkIn($0, for: cut.phases[0]) })
            let before = try #require(try HandPlan.replan(app))
            try HandSettings.change(app, HandSettings.lately(.bulking))
            #expect(try HandPlan.replan(app)?.phases == before.phases)
        }

        /// What a tap on offer logs is what it said, with any of them changed since: nothing on offer goes by a setting.
        @Test func whatsOnOfferStays() throws {
            let app = try HandLog.app((2...6).map { HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: $0)) })
            let chip = try #require(try HandLog.chips(app).first)
            let usual = try #require(try HandLog.offered(app).first)
            let tile = try #require(try HandLog.compose(app, "").tiles.first)
            for (change, _) in HandSettings.one { try HandSettings.change(app, change) }
            #expect(try HandLog.again(app, "usual", [usual.id], on: HandLog.yesterday).kind == "logged")
            #expect(try HandLog.again(app, "chip", [chip.id]).kind == "logged")
            #expect(try HandLog.send(app, "", tile: tile.id).receipt.kind == "logged")
            #expect(
                try [chip.kcal, usual.kcal, tile.kcal] == [320, 320, 320]
                    && HandLog.stored(app).map(\.nutrients.kcal) == Array(repeating: 320, count: 8))
        }

        // MARK: What it costs

        /// Five years of food aren't read again for a switch. What's only shown isn't analysed again either, and a page read after the
        /// change is what a handle that has just opened the store shows. Lately is analysed again, by the next page that needs it.
        @Test func aChangeReadsNothingAgain() throws {
            try MacroAppTests.withFolder { path in
                let app = try HandPlan.cutting(path: path)
                _ = try HandPlan.plan(app)
                app.beforeRead = { .storage("read again") }
                let analyses = app.analyses
                for (change, _) in HandSettings.one where change.name != "lately" { try HandSettings.change(app, change) }
                let page = try HandPlan.plan(app)
                _ = try HandLog.settle(app)
                #expect(app.analyses == analyses, "nothing to analyse")
                let fresh = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try page.targets == HandPlan.plan(fresh).targets && page.phase == HandPlan.plan(fresh).phase)
                #expect(try HandSettings.page(app).allMacros == false && HandSettings.page(fresh).firstHour == 5)

                try HandSettings.change(app, HandSettings.lately(.longCut))
                #expect(app.analyses == analyses, "not while the switch waits for its answer")
                _ = try HandPlan.plan(app)
                #expect(app.analyses == analyses + 1)
            }
        }

        // MARK: What's written

        /// The settings are stamped by a clock ahead of this one, or this one has been set back since: the change goes in over them.
        @Test func aChangeOnAnOlderClockIsKept() throws {
            for (change, does) in HandSettings.one {
                let app = try HandLog.app()
                try HandSettings.put(app, at: HandLog.now + 3 * HandLog.hour) { $0.tracksDrinks = true }
                var expected = try HandSettings.stored(app)
                try HandSettings.change(app, change)
                does(&expected)
                expected.updatedAt = date(HandLog.now + 3 * HandLog.hour + 1)
                #expect(try HandSettings.stored(app) == expected, "\(change.name)")
            }
        }

        /// Asked for as it should be, a tap sent twice doesn't turn it back, nor does it write again.
        @Test func whatsSoAlreadyWritesNothing() throws {
            let app = try HandLog.app()
            let starting = [HandSettings.allMacros(true), HandSettings.lately(.none), HandSettings.first(nil), HandSettings.last(nil)]
            let before = (try HandSettings.stored(app), try HandSettings.page(app))
            for change in starting { #expect(try HandSettings.change(app, change, at: HandLog.at(10)) == before.1, "\(change.name)") }
            #expect(try HandSettings.stored(app) == before.0)
            for (change, _) in HandSettings.one {
                let first = try HandSettings.change(app, change, at: HandLog.at(11))
                let stored = try HandSettings.stored(app)
                #expect(try HandSettings.change(app, change, at: HandLog.at(12)) == first && HandSettings.stored(app) == stored, "\(change.name)")
                #expect(first.status.revision == app.revision)
            }
        }

        /// The settings in force are the first set up, when a second phone was set up before the first one's had synced: they're the ones
        /// the page shows, and changes.
        @Test func theSettingsInForceAreChanged() throws {
            let app = try HandLog.app()
            let second = try HandSettings.stored(app)
            var first = second
            first.id = UUID()
            first.onboardedAt = try #require(second.onboardedAt).addingTimeInterval(-60)
            first.logFirstHour = 6
            try app.database.save([first])
            app.forgetRecords()
            #expect(try HandSettings.page(app).firstHour == 6)
            #expect(try HandSettings.change(app, HandSettings.first(5)).firstHour == 5)
            first.logFirstHour = 5
            first.updatedAt = date(HandLog.now)
            #expect(try app.database.all(MacroSettings.self).sorted { $0.logFirstHour ?? 0 > $1.logFirstHour ?? 0 } == [first, second])
        }

        // MARK: One record, and more than one that writes it

        /// Each of these ends by writing the settings, and stops just before. The person changes one on the Settings page and comes back to
        /// Try again: neither has written over the other, whichever was first.
        @Test(arguments: ["start", "ownTargets", "gotIt", "finishLine"], ["before", "after"])
        func aChangeBesideOneThatWaitsIsKept(_ waiting: String, _ when: String) throws {
            for (change, does) in HandSettings.one {
                let app = try waiting == "start" ? HandPlan.app() : waiting == "finishLine" ? HandPlan.deciding() : HandPlan.cutting()
                let offer = try HandPlan.plan(app).recommendation?.id
                let action = UUID().uuidString
                func tap() throws -> String {
                    switch waiting {
                    case "start": try HandPlan.start(app, try #require(offer), action: action).result
                    case "ownTargets": try HandTargets.save(app, HandTargets.coach, action: action)
                    case "gotIt": try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), action: action).result
                    default: try HandFinishLine.save(app, "86", action: action)
                    }
                }
                app.breakWrites(of: MacroSettings.self)
                if when == "before" {
                    // The switch is the one that waits.
                    #expect(throws: MacroCoreError.self) { try HandSettings.change(app, change) }
                    app.mend()
                    #expect(try tap() == "saved", "\(waiting) \(change.name)")
                } else {
                    #expect(throws: MacroCoreError.self) { try tap() }
                    app.mend()
                }
                let page = try HandSettings.change(app, change, at: HandLog.now + 1_000)
                if when == "after" { #expect(try tap() == "saved", "\(waiting) \(change.name)") }
                #expect(app.unfinished.isEmpty)

                let stored = try HandSettings.stored(app)
                var asked = stored
                does(&asked)
                #expect(stored == asked, "\(waiting) \(change.name): the switch is kept")
                #expect(waiting == "finishLine" ? stored.finishWaistCm == 86 : stored.checkInPutAway == HandPlan.day(0), "\(waiting) \(change.name)")
                #expect(try page.allMacros == HandSettings.page(app).allMacros && page.lately == HandSettings.page(app).lately)
            }
        }

        /// A life mode that couldn't be saved waits beside it, and brings nothing of the settings back when it's tried again.
        @Test func aChangeBesideALifeModeThatWaitsIsKept() throws {
            let app = try HandPlan.cutting()
            let sheet = try HandLife.sheet(app, start: "vacation")
            let action = UUID().uuidString
            app.breakWrites(of: LifeModeRecord.self)
            #expect(throws: MacroCoreError.self) { try HandLife.save(app, sheet.draft, action: action) }
            try HandSettings.change(app, HandSettings.allMacros(false))
            app.mend()
            #expect(try HandLife.save(app, sheet.draft, action: action) == "saved" && HandLife.stored(app).count == 1)
            #expect(try !HandSettings.stored(app).showAllMacros && !HandSettings.page(app).allMacros)
        }

        /// Setup writes the same record. Changed before it's there, one is kept by it; changed while a finish is half done, one is kept by the
        /// next try, which starts nothing again.
        @Test func aChangeBesideSetupIsKept() throws {
            for (change, does) in HandSettings.one {
                let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
                let early = try HandSettings.change(app, change, at: HandLog.now - 60_000)
                #expect(!early.status.onboarded, "a setting is no setup")
                app.breakWrites(of: WeighIn.self)
                #expect(throws: MacroCoreError.self) { try MacroAppTests.finish(app) }
                app.mend()
                let half = try HandSettings.stored(app)
                var asked = half
                does(&asked)
                #expect(half == asked && half.onboardedAt == date(HandLog.now) && half.assessmentStart == MacroAppTests.monday, "\(change.name)")

                let turned = HandSettings.allMacros(change.name == "allMacros")
                #expect(try !HandSettings.change(app, turned, at: HandLog.now + 1_000).status.onboarded, "still in setup")
                #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandLog.now + 60_000).onboarded)
                asked.showAllMacros = change.name == "allMacros"
                asked.updatedAt = date(HandLog.now + 1_000)
                #expect(try HandSettings.stored(app) == asked, "\(change.name)")
            }
        }

        // MARK: What isn't

        /// Every one that isn't on the page, or that says more than one thing: an hour that came without its number would be automatic.
        /// The refusal says nothing of what was sent.
        @Test func anHourNobodyHasIsRefused() throws {
            let app = try HandLog.app()
            let before = (try HandSettings.stored(app), try HandSettings.page(app))
            let refused = [
                HandSettings.first(24), HandSettings.first(-1), HandSettings.last(24), HandSettings.last(-1),
                MacroSettingChange(name: "lately"), MacroSettingChange(name: "lately", choice: "fasting"),
                MacroSettingChange(name: "lately", choice: "Eating normally"), MacroSettingChange(name: "allMacros"),
                MacroSettingChange(name: "allMacros", on: false, hour: 7), MacroSettingChange(name: "firstHour", on: false),
                MacroSettingChange(name: "lastHour", choice: "7"), MacroSettingChange(name: "lately", on: true, choice: "longCut"),
                MacroSettingChange(name: "bedtime", hour: 23), MacroSettingChange(name: "", on: false),
                MacroSettingChange(name: "showAllMacros", on: false),
            ]
            for change in refused {
                #expect(throws: MacroCoreError.invalidRequest("There's no such setting, or not one to set to that"), "\(change)") {
                    try HandSettings.change(app, change)
                }
            }
            #expect(throws: MacroCoreError.self) {
                try app.changeSettingJSON(requestJSON: #"{"name":"firstHour","hour":7.5}"#, nowMillis: HandLog.now, zoneID: HandLog.newYork)
            }
            #expect(try HandSettings.stored(app) == before.0 && HandSettings.page(app) == before.1)
        }

        /// The first thing asked after a launch, and nothing can be read any more once it's saved. That comes back as a failure, and the
        /// same again finds it saved.
        @Test func aSettingWhoseAnswerCantBeReadIsSaved() throws {
            let app = try HandLog.app()
            app.records = nil
            var isSaved = false
            app.beforeSave = { _ in isSaved = true }
            app.beforeRead = { isSaved ? .storage("disk I/O error") : nil }
            #expect(throws: MacroCoreError.storage("disk I/O error")) { try HandSettings.change(app, HandSettings.allMacros(false)) }
            app.mend()
            let (stored, revision) = (try HandSettings.stored(app), app.revision)
            #expect(!stored.showAllMacros)
            #expect(try !HandSettings.change(app, HandSettings.allMacros(false), at: HandLog.now + 1_000).allMacros)
            #expect(try HandSettings.stored(app) == stored && app.revision == revision, "nothing new is written")
        }

        /// The row goes back to what the store has, and the next tap goes in.
        @Test func aChangeThatFailsLeavesThePageAsItWas() throws {
            let app = try HandLog.app()
            let before = try HandSettings.page(app)
            for (change, _) in HandSettings.one {
                HandLog.failNextSave(app)
                #expect(throws: MacroCoreError.self) { try HandSettings.change(app, change) }
                #expect(try HandSettings.page(app) == before, "\(change.name)")
            }
            #expect(try !HandSettings.change(app, HandSettings.allMacros(false)).allMacros)
        }

        /// The store keeps settings only a newer version can read, whatever this one's stamp. The page mustn't look as if they'd changed.
        @Test func aNewerVersionsSettingsArentWrittenOver() throws {
            for (change, _) in HandSettings.one {
                let app = try HandLog.app()
                let before = try HandSettings.page(app)
                try app.putNewer(try HandSettings.stored(app), MacroSettings.kind)
                #expect(throws: MacroCoreError.storage("The setting wasn't saved"), "\(change.name)") { try HandSettings.change(app, change) }
                let after = try HandSettings.page(app)
                #expect(after.allMacros == before.allMacros && after.lately == before.lately && after.firstHour == before.firstHour)
            }
        }

        // MARK: Food data

        private func foodData(_ app: MacroApp) throws -> MacroFoodData { try HandLog.decode(app.foodDataJSON()) }

        /// What the licence asks to be shown, from the file itself and with nothing read from the store.
        @Test func theFoodListNamesItsLicence() throws {
            let app = try MacroApp(path: "", catalogPath: HandLog.usda, inMemory: true)
            app.beforeRead = { .storage("read for the food list") }
            let info = try #require(app.catalog.sources.first)
            let data = try foodData(app)
            let source = try #require(data.sources.first)
            #expect(data.sources.count == 1 && !data.packagedFoods)
            #expect(source.name == "USDA FoodData Central" && source.foods == info.foods && source.foods > 5_000)
            #expect(source.license == info.license && !source.license.isEmpty)
            #expect(source.attribution == info.attribution && source.attribution.contains("USDA"))
            #expect(source.links.isEmpty, "a notice with no address in it")
        }

        /// The addresses a licence asks to be reachable, as the catalog finds them in its notice.
        @Test func aFoodListsLinksAreItsNotices() throws {
            let links = [("Foods", "https://example.org/foods"), ("Licence", "https://example.org/licence")]
            let info = CatalogInfo(
                name: "Foods", version: "3", license: "Open", attribution: "Theirs.",
                links: try links.map { CatalogLink(title: $0.0, url: try #require(URL(string: $0.1))) }, source: "test", foods: 12)
            #expect(
                MacroFoodSource(info)
                    == MacroFoodSource(
                        name: "Foods", foods: 12, license: "Open", attribution: "Theirs.", links: links.map { MacroLink(title: $0.0, url: $0.1) }))
        }

        @Test func withoutTheFoodListThereAreNoSources() throws {
            let none = MacroFoodData(sources: [], packagedFoods: false)
            #expect(try foodData(MacroApp(path: "", catalogPath: "", inMemory: true)) == none)
            #expect(try foodData(MacroApp(path: "", catalogPath: "/no/such/usda.db", inMemory: true)) == none)
        }
    }
}
