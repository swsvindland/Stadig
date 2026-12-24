import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension HandPlan {
    /// A tap on a card's button, as Kotlin sends it.
    static func change(
        _ app: MacroApp, _ kind: String, of id: String, action: String = UUID().uuidString, at millis: Int64 = HandLog.now,
        zone: String = HandLog.newYork
    ) throws -> MacroPlanResult {
        let request = BridgeJSON.string(MacroPlanChange(action: action, kind: kind, of: id))
        return try HandLog.decode(app.changePlanJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    /// The id of the check-in dated `days` after the Monday.
    static func checkInID(_ days: Int = 0) -> String { CheckIn.id(for: day(days)).uuidString }

    /// A managed cut of five weeks in the week it's decided in, with a waist of 82 cm at the last two check-ins: under the 83 a man of
    /// 180 cm finishes at, so it ends there.
    static func finishing() throws -> MacroApp {
        let cut = made([(.cut, 10)], from: -28, managed: true, goals: [.leaner])
        let checkIns = zip([-28, -21, -14, -7], [88.0, 86, 82, 82]).map { start, cm in
            checkIn(start, for: cut.phases[0], waist: TapeReading(cm: cm, day: day(start)))
        }
        return try app(cut, checkIns)
    }
}

extension MacroCoreSuites {
    /// The buttons on the cards of Plan and Up next that change the plan, or see to the week's check-in: what each saves, once, and
    /// what a tap on a card that has gone comes to. What each edit is is NutritionEngine's (`PlanEditsTests`).
    @Suite("Changing a plan on Android")
    struct MacroPlanChangeTests {
        static let now = HandLog.now
        static let tap = HandLog.at(9, 30)
        static let retry = HandLog.at(9, 31)
        static let tuesday = HandLog.at(9, daysAgo: -1)
        static let sunday = HandLog.at(9, daysAgo: -6)
        static let kinds = ["keepPlan", "gotIt", "keepCutting", "notNow", "changeGoal"]

        private func date(_ millis: Int64) -> Date { MacroAppTests.date(millis) }

        /// Someone with the card `kind` is a button on, whose page has just been read, and what it's tapped on.
        private func card(_ kind: String) throws -> (app: MacroApp, id: String) {
            switch kind {
            case "keepPlan":
                let app = try HandPlan.gainingFast(own: false)
                return (app, try #require(try HandPlan.plan(app).check?.checkIn))
            case "gotIt":
                let app = try HandPlan.cutting()
                _ = try HandPlan.plan(app)
                #expect(try isShown(kind, app))
                return (app, HandPlan.checkInID())
            case "keepCutting":
                let app = try HandPlan.deciding()
                return (app, try #require(try HandPlan.plan(app).decision).plan)
            default:
                let app = try HandPlan.finishing()
                return (app, try #require(try HandPlan.plan(app).decision).plan)
            }
        }

        /// Whether the card is there, by the analysis Today and Plan are drawn from.
        private func isShown(_ kind: String, _ app: MacroApp) throws -> Bool {
            let analysis = try #require(app.analysed?.analysis)
            switch kind {
            case "keepPlan": return analysis.planCheck != nil
            case "gotIt": return if case .targets = analysis.weekCheckIn { true } else { false }
            case "keepCutting": return analysis.decision.map(DecisionOffer.init) == .keepCutting
            default: return analysis.decision.map(DecisionOffer.init) == .changeGoal
            }
        }

        /// What the store has of everything a change can touch.
        private struct Everything: Equatable {
            var plan: PlanStored
            var profile: SharedProfile?

            init(_ app: MacroApp) throws {
                plan = try PlanStored(app)
                profile = MacroReading.profile(try app.database.all(ProfileRecord.self))
            }

            /// For another app of the same person, whose plan has another id and whose taps came at other moments.
            var elsewhere: Everything {
                var same = self
                for index in same.plan.plans.indices {
                    same.plan.plans[index].id = CheckIn.id(for: HandPlan.day(0))
                    same.plan.plans[index].updatedAt = .distantPast
                }
                for index in same.plan.checkIns.indices { same.plan.checkIns[index].updatedAt = .distantPast }
                same.plan.settings?.updatedAt = .distantPast
                same.profile?.updatedAt = .distantPast
                return same
            }
        }

        // MARK: What each saves

        @Test func keepingThePlanPutsTheChangeAwayUntilNextWeek() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            #expect(try HandPlan.plan(app).check != nil)
            let before = try PlanStored(app)
            let result = try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(), at: Self.tap)
            #expect(result == MacroPlanResult(result: "saved", finished: [], status: app.status(try HandLog.moment(Self.tap))))

            var expected = before
            let newest = try #require(expected.checkIns.indices.last)
            expected.checkIns[newest].planCheck = nil
            expected.checkIns[newest].updatedAt = date(Self.tap)
            expected.settings?.checkInPutAway = HandPlan.day(0)
            expected.settings?.updatedAt = date(Self.tap)
            #expect(try PlanStored(app) == expected, "the change off the check-in, its day put away, and the plan as it was")
            #expect(try HandPlan.plan(app, at: Self.tap).check == nil && app.analysed?.analysis?.weekCheckIn == nil)
            #expect(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -5)).check == nil, "nor on Saturday")
            #expect(try HandPlan.plan(app, at: Self.sunday).check != nil, "Sunday's check-in looks again")
        }

        /// On Sunday the week's check-in is the one made for Monday, and the change it found is the one kept from.
        @Test func onSundayItsNextWeeksThatIsKeptFrom() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            _ = try HandPlan.plan(app)
            #expect(try HandPlan.plan(app, at: Self.sunday).check?.checkIn == HandPlan.checkInID(7), "the card says whose it is")
            #expect(try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(), at: Self.sunday).result == "changed")
            #expect(try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(7), at: Self.sunday).result == "saved")
            let stored = try PlanStored(app)
            #expect(stored.settings?.checkInPutAway == HandPlan.day(7) && stored.checkIns.last?.planCheck == nil)
            #expect(try HandPlan.plan(app, at: Self.sunday).check == nil)
        }

        /// Tapped as Sunday's check-in lands: that one hasn't been seen.
        @Test func gotItIsForTheCheckInOnScreen() throws {
            let app = try HandPlan.cutting()
            _ = try HandPlan.plan(app)
            let before = try PlanStored(app)
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: Self.tap).result == "saved")
            var expected = before
            expected.settings?.checkInPutAway = HandPlan.day(0)
            expected.settings?.updatedAt = date(Self.tap)
            #expect(try PlanStored(app) == expected && app.analysed?.analysis?.weekCheckIn == nil)

            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: Self.sunday).result == "changed")
            #expect(try PlanStored(app).settings == expected.settings)
            _ = try HandPlan.plan(app, at: Self.sunday)
            #expect(try isShown("gotIt", app), "next week's is still to be seen")
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(7), at: Self.sunday).result == "saved")
        }

        /// It's Sunday on Kiritimati while it's still Saturday in New York, whose zone the process has.
        @Test func theWeeksCheckInIsTheZones() throws {
            let app = try HandPlan.cutting()
            _ = try HandPlan.plan(app)
            let saturday = HandLog.at(12, daysAgo: -5)
            let there = "Pacific/Kiritimati"
            #expect(try HandLog.moment(saturday, zone: there).today == HandPlan.day(6))
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: saturday, zone: there).result == "changed")
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(7), at: saturday, zone: there).result == "saved")
            #expect(try PlanStored(app).settings?.checkInPutAway == HandPlan.day(7))
        }

        @Test func keepCuttingRunsOneMoreBlock() throws {
            let (app, id) = try card("keepCutting")
            let before = try PlanStored(app)
            let running = try #require(before.plans.first)
            let input = try #require(app.analysed?.analysis?.managedInput)
            #expect(try HandPlan.change(app, "keepCutting", of: id, at: Self.tap).result == "saved")
            let after = try PlanStored(app)
            var expected = before
            expected.plans = [try #require(PlanEdits.keptCutting(running, input: input, now: date(Self.tap)))]
            #expect(after == expected, "the plan under its id, and nothing else")
            #expect(after.plans.first?.phases.first?.end == running.phases.first?.end.adding(days: 35))
            let decision = try #require(try HandPlan.plan(app, at: Self.tap).decision)
            #expect(!decision.keepCutting && decision.plan == id, "explained while the week runs")
        }

        @Test func keepCuttingAfterItsWeekHasChanged() throws {
            let (app, id) = try card("keepCutting")
            let monday = HandLog.at(9, daysAgo: -7)
            _ = try HandPlan.plan(app, at: monday)
            let before = try PlanStored(app)
            #expect(try HandPlan.change(app, "keepCutting", of: id, at: monday).result == "changed")
            #expect(try PlanStored(app) == before)
        }

        @Test func notNowKeepsTheExplanationOnPlan() throws {
            let (app, id) = try card("notNow")
            let before = try PlanStored(app)
            #expect(try HandPlan.change(app, "notNow", of: id, at: Self.tap).result == "saved")
            var expected = before
            expected.plans[0].decision?.offerDeclined = true
            expected.plans[0].updatedAt = date(Self.tap)
            #expect(try PlanStored(app) == expected)
            #expect(try HandPlan.plan(app, at: Self.tap).decision != nil && !isShown("notNow", app))
        }

        /// The offer is there for as long as it isn't answered, past its week too.
        @Test(arguments: ["notNow", "changeGoal"]) func theFinishLinesOfferOutlastsItsWeek(kind: String) throws {
            let (app, id) = try card(kind)
            let later = HandLog.at(9, daysAgo: -9)
            #expect(try HandPlan.plan(app, at: later).decision == nil && isShown(kind, app))
            #expect(try HandPlan.change(app, kind, of: id, at: later).result == "saved")
            #expect(try !isShown(kind, app))
        }

        @Test func changingTheGoalOffersAPlanForTheNewOne() throws {
            let (app, id) = try card("changeGoal")
            let before = try Everything(app)
            let analysis = app.analyses
            let result = try HandPlan.change(app, "changeGoal", of: id, at: Self.tap)
            #expect(result.result == "saved" && result.status.analysis == analysis + 1, "analysed in the call, so Replan has the new goals")
            var expected = before
            expected.profile?.goals = [.biggerAndStronger]
            expected.profile?.updatedAt = date(Self.tap)
            #expect(try Everything(app) == expected && !isShown("changeGoal", app))
            let offer = try #require(try HandPlan.replan(app, at: Self.tap))
            #expect(app.offers.offer(offer.id)?.plan.goals == [.biggerAndStronger])
            #expect(try HandPlan.plan(app, at: Self.tap).goals != nil, "and Plan says the plan is for the old ones")
        }

        // MARK: Copies ahead of the clock, and other pages'

        @Test func aProfileStampedAheadStillTakesTheNewGoal() throws {
            let (app, id) = try card("changeGoal")
            var profile = try #require(app.records?.profile)
            profile.updatedAt = date(Self.tap + 2 * HandLog.hour)
            try app.database.save([ProfileRecord(profile)])
            app.records = nil
            #expect(try HandPlan.change(app, "changeGoal", of: id, at: Self.tap).result == "saved")
            let after = try #require(try Everything(app).profile)
            #expect(after.goals == [.biggerAndStronger])
            #expect(after.updatedAt.wholeMilliseconds == profile.updatedAt.wholeMilliseconds + 1)
        }

        /// Each saved from a clock two hours ahead.
        @Test(arguments: ["keepPlan", "gotIt", "keepCutting", "notNow"]) func whatsStampedAheadStillChanges(kind: String) throws {
            let (app, id) = try card(kind)
            let ahead = date(Self.tap + 2 * HandLog.hour)
            var stored = try PlanStored(app)
            stored.plans[0].updatedAt = ahead
            stored.checkIns[stored.checkIns.count - 1].updatedAt = ahead
            stored.settings?.updatedAt = ahead
            try app.database.save(stored.plans)
            try app.database.save(stored.checkIns)
            try app.database.save([try #require(stored.settings)])
            app.records = nil
            #expect(try HandPlan.change(app, kind, of: id, at: Self.tap).result == "saved")
            #expect(try !isShown(kind, app))
            let after = try PlanStored(app)
            let stamps = [after.plans[0].updatedAt, try #require(after.checkIns.last).updatedAt, try #require(after.settings).updatedAt]
            let past = stamps.map { $0.wholeMilliseconds - ahead.wholeMilliseconds }
            switch kind {
            case "keepPlan": #expect(past == [0, 1, 1])
            case "gotIt": #expect(past == [0, 0, 1])
            default: #expect(past == [1, 0, 0])
            }
        }

        /// What's edited is the store's copy: something else on it, saved since the records were read, stays.
        @Test func itsTheStoresCheckInThatIsKept() throws {
            let (app, id) = try card("keepPlan")
            var theirs = try #require(try PlanStored(app).checkIns.last)
            theirs.reason = "As another device has it."
            theirs.updatedAt = date(Self.tap)
            try app.database.save([theirs])
            #expect(try HandPlan.change(app, "keepPlan", of: id, at: Self.tap).result == "saved")
            let kept = try #require(try PlanStored(app).checkIns.last)
            #expect(kept.reason == theirs.reason && kept.planCheck == nil)
        }

        // MARK: Twice

        /// The same action gets its answer again, and saves nothing more. Another tap finds the same thing done, but for Change goal:
        /// the card it was on went with the old goal, and only what's saved opens Replan.
        @Test(arguments: kinds) func eachTwiceIsOnce(kind: String) throws {
            let (app, id) = try card(kind)
            let action = UUID().uuidString
            #expect(try HandPlan.change(app, kind, of: id, action: action, at: Self.tap).result == "saved")
            let stored = try Everything(app)
            let revision = app.revision
            #expect(try HandPlan.change(app, kind, of: id, action: action, at: Self.retry).result == "saved")
            #expect(try HandPlan.change(app, kind, of: id, at: Self.retry).result == (kind == "changeGoal" ? "changed" : "nothing"))
            #expect(try Everything(app) == stored && app.revision == revision)
            #expect(throws: MacroCoreError.self) { try HandPlan.change(app, kind, of: UUID().uuidString, action: action, at: Self.retry) }
        }

        // MARK: What's gone

        /// Whatever else is on the page, only what was tapped is changed.
        @Test(arguments: kinds) func aCardThatsGoneHasChanged(kind: String) throws {
            let (app, _) = try card(kind)
            let stored = try Everything(app)
            for id in [UUID().uuidString, "", HandPlan.checkInID(-7)] {
                #expect(try HandPlan.change(app, kind, of: id, at: Self.tap).result == "changed")
            }
            #expect(try Everything(app) == stored)
            // Nobody has set up, or nothing has been planned.
            let nobody = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(try HandPlan.change(nobody, kind, of: HandPlan.checkInID()).result == "changed")
            #expect(try Everything(nobody).profile == nil && PlanStored(nobody).settings == nil)
        }

        /// The other card's button on the same plan, and a plan that has neither.
        @Test func aButtonThatIsntOnTheCardHasChanged() throws {
            let (deciding, cut) = try card("keepCutting")
            for kind in ["notNow", "changeGoal"] { #expect(try HandPlan.change(deciding, kind, of: cut).result == "changed") }
            let (finishing, line) = try card("notNow")
            #expect(try HandPlan.change(finishing, "keepCutting", of: line).result == "changed")
            // Change goal first, and there's no offer left to turn down.
            #expect(try HandPlan.change(finishing, "changeGoal", of: line).result == "saved")
            #expect(try HandPlan.change(finishing, "notNow", of: line).result == "changed")
            #expect(try PlanStored(finishing).plans.first?.decision?.offerDeclined == nil)
            let running = try HandPlan.cutting()
            _ = try HandPlan.plan(running)
            let plan = try #require(running.records?.plan?.id.uuidString)
            for kind in ["keepCutting", "notNow", "changeGoal"] { #expect(try HandPlan.change(running, kind, of: plan).result == "changed") }
            #expect(try HandPlan.change(running, "keepPlan", of: HandPlan.checkInID()).result == "changed", "it found no change")
        }

        /// The two buttons on one card: whichever comes second finds that the card has gone, not that it's done.
        @Test func usingAChangeAndKeepingFromItRuleEachOtherOut() throws {
            let (used, week) = try card("keepPlan")
            let check = try #require(try HandPlan.plan(used).check)
            #expect(try HandPlan.start(used, check.id, at: Self.tap).result == "saved")
            let after = try PlanStored(used)
            #expect(try HandPlan.change(used, "keepPlan", of: week, at: Self.retry).result == "changed")
            #expect(try PlanStored(used) == after)

            let (kept, id) = try card("keepPlan")
            let other = try #require(try HandPlan.plan(kept).check)
            #expect(try HandPlan.change(kept, "keepPlan", of: id, at: Self.tap).result == "saved")
            let left = try PlanStored(kept)
            #expect(try HandPlan.start(kept, other.id, at: Self.retry).result == "changed")
            #expect(try PlanStored(kept) == left)
        }

        /// It's done for the check-in it was tapped on, while the plan is the one that was kept: not for the next one, whose change went
        /// some other way, and not under a plan that has taken its place.
        @Test func aPlanIsKeptOnce() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            _ = try HandPlan.plan(app)
            #expect(try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(), at: Self.tap).result == "saved")
            _ = try HandPlan.plan(app, at: Self.sunday)
            var next = try #require(try PlanStored(app).checkIns(on: HandPlan.day(7)).last)
            next.planCheck = nil
            next.updatedAt = date(Self.sunday)
            try app.database.save([next])
            app.records = nil
            #expect(try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(7), at: Self.sunday + 1_000).result == "changed")

            let (replanned, week) = try card("keepPlan")
            #expect(try HandPlan.change(replanned, "keepPlan", of: week, at: Self.tap).result == "saved")
            let offer = try #require(try HandPlan.replan(replanned, at: Self.tap))
            #expect(try HandPlan.start(replanned, offer.id, "maintenance", at: Self.tap + 1_000).result == "saved")
            #expect(try PlanStored(replanned).checkIns.last?.id.uuidString == week, "its own first targets took the day's place")
            #expect(try HandPlan.change(replanned, "keepPlan", of: week, at: Self.retry).result == "changed")
        }

        @Test func aButtonThereIsntIsRefused() throws {
            let (app, id) = try card("gotIt")
            let stored = try PlanStored(app)
            for kind in ["", "keep", "GotIt"] {
                #expect(throws: MacroCoreError.self) { try HandPlan.change(app, kind, of: id) }
            }
            #expect(throws: MacroCoreError.self) { try HandPlan.change(app, "gotIt", of: id, action: "again") }
            #expect(try PlanStored(app) == stored)
        }

        /// A second tap on the last Start finds it done only while the plan is as it left it.
        @Test func theLastStartHasChangedOnceItsPlanHas() throws {
            for kind in ["keepCutting", "notNow"] {
                let (app, id) = try card(kind)
                let started = PlansOnOffer.Tap(offer: UUID().uuidString, choice: nil)
                app.offers.planChanged(to: try #require(app.records?.plan), by: started, today: HandPlan.day(0))
                #expect(try HandPlan.start(app, started.offer, at: Self.tap).result == "nothing")
                #expect(try HandPlan.change(app, kind, of: id, at: Self.tap).result == "saved")
                #expect(try HandPlan.start(app, started.offer, at: Self.retry).result == "changed", "\(kind)")
            }
            // Seeing to the check-in under it leaves the plan as it was.
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.start(app, offer.id, at: Self.tap).result == "saved")
            _ = try HandPlan.plan(app, at: Self.sunday)
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(7), at: Self.sunday).result == "saved")
            #expect(try HandPlan.start(app, offer.id, at: Self.sunday + 1_000).result == "nothing")
        }

        // MARK: Failures

        @Test(arguments: kinds) func aFailedSaveLeavesTheOffer(kind: String) throws {
            let (app, id) = try card(kind)
            let before = try Everything(app)
            let action = UUID().uuidString
            for type in [CheckIn.self, PhasePlan.self, MacroSettings.self, ProfileRecord.self] as [any StoredRecord.Type] {
                let first: any StoredRecord.Type =
                    switch kind {
                    case "keepPlan": CheckIn.self
                    case "gotIt": MacroSettings.self
                    case "changeGoal": ProfileRecord.self
                    default: PhasePlan.self
                    }
                guard type == first else { continue }
                app.breakWrites(of: type)
            }
            #expect(throws: MacroCoreError.self) { try HandPlan.change(app, kind, of: id, action: action, at: Self.tap) }
            #expect(try Everything(app) == before && app.unfinished.isEmpty)
            app.mend()
            _ = try HandPlan.plan(app, at: Self.tap)
            #expect(try isShown(kind, app))
            #expect(try HandPlan.change(app, kind, of: id, action: action, at: Self.retry).result == "saved")
            #expect(try !isShown(kind, app))
        }

        /// The change is off the check-in, and the day isn't put away: the page shows the check-in, and trying again finishes it.
        @Test(arguments: [false, true]) func keepingAPlanThatFailedHalfWayIsPutAway(readSince: Bool) throws {
            let (app, id) = try card("keepPlan")
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.change(app, "keepPlan", of: id, action: action, at: Self.tap) }
            #expect(try PlanStored(app).checkIns.last?.planCheck == nil && PlanStored(app).settings?.checkInPutAway == nil)
            app.mend()
            if readSince {
                #expect(try HandPlan.plan(app, at: Self.tap).check == nil && isShown("gotIt", app))
                #expect(try HandPlan.change(app, "keepPlan", of: id, at: Self.tap).result == "nothing", "another tap has nothing to keep from")
            }
            #expect(try HandPlan.change(app, "keepPlan", of: id, action: action, at: Self.retry).result == "saved")
            #expect(try PlanStored(app).settings?.checkInPutAway == HandPlan.day(0) && !isShown("gotIt", app))
            #expect(app.unfinished.isEmpty)
        }

        /// Tried again once Sunday's check-in has been seen to: the week before's is over, and putting it away would bring this one back.
        @Test func aCheckInPutAwayLateLeavesTheNextOne() throws {
            let app = try HandPlan.gainingFast(own: false, through: 6)
            _ = try HandPlan.plan(app)
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(), action: action, at: Self.tap) }
            app.mend()
            _ = try HandPlan.plan(app, at: Self.sunday)
            #expect(try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(7), at: Self.sunday).result == "saved")
            let stored = try PlanStored(app)
            #expect(try HandPlan.change(app, "keepPlan", of: HandPlan.checkInID(), action: action, at: Self.sunday).result == "saved")
            #expect(try PlanStored(app) == stored && stored.settings?.checkInPutAway == HandPlan.day(7))
        }

        // MARK: After a half-saved start

        /// Replan's plan, started on the Tuesday over a cut begun the week before and whose first targets failed: it's in force on Monday's
        /// targets, and the page still asks about Monday's check-in. `whole` is the page after the same start with nothing failing.
        private func halfStarted() throws -> (app: MacroApp, offer: String, action: String, whole: MacroPlanScreen) {
            func opened() throws -> (app: MacroApp, offer: String) {
                // Two weeks in, a "No" would bring no week at maintenance.
                let app = try HandPlan.cutting(begun: -7)
                _ = try HandPlan.plan(app)
                return (app, try #require(try HandPlan.replan(app, at: Self.tuesday)).id)
            }
            let (whole, offered) = try opened()
            #expect(try HandPlan.start(whole, offered, at: Self.tuesday).result == "saved")
            let (app, offer) = try opened()
            let action = UUID().uuidString.lowercased()
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer, action: action, at: Self.tuesday) }
            #expect(try questions(app) == HandPlan.checkInID(), "the page asks about Monday's")
            return (app, offer, action, try HandPlan.plan(whole, at: Self.tuesday))
        }

        /// The check-in the page under Plan asks about, a while after the Tuesday's tap.
        private func questions(_ app: MacroApp) throws -> String? {
            try HandPlan.checkIns(app, at: Self.tuesday + 5_000).rows.compactMap(\.questions).first?.checkIn
        }

        /// The rest of the start goes in before the first answer, so there's no question left to answer, "No" to keeping going among them.
        /// Saved under the plan instead, the "No" would bring a week at maintenance that the start's own Try again took back, unsaid.
        @Test func aNoAfterAHalfSavedStartHasChanged() throws {
            let (app, offer, action, whole) = try halfStarted()
            app.mend()
            let answers = [("hunger", "aLot", [action]), ("tiredness", "wipedOut", []), ("keepGoing", "no", [])]
            for (index, (question, choice, finished)) in answers.enumerated() {
                let result = try HandPlan.answer(app, question, choice, at: Self.tuesday + 10_000 * Int64(index + 1))
                #expect(result.result == "changed" && result.finished == finished, "\(question)")
                let page = try HandPlan.plan(app, at: Self.tuesday + 10_000 * Int64(index + 1))
                #expect(page.targets == whole.targets && page.phase == whole.phase, "\(question)")
                #expect(try questions(app) == nil && PlanStored(app).plans.first?.breakWeek == nil, "\(question)")
            }
            #expect(try PlanStored(app).checkIns(on: HandPlan.day(0)).map(\.answers) == [nil], "none of it is said to be saved, and none is")
            #expect(app.unfinished.isEmpty)

            // Pressed as the message went, the start's own Try again has nothing left to do.
            let stored = try PlanStored(app)
            let again = try HandPlan.start(app, offer, action: action, at: Self.tuesday + 60_000)
            #expect(try again.result == "saved" && again.finished.isEmpty && PlanStored(app) == stored)
        }

        /// The rest of the start fails once more: nothing of the answer is saved, and its own Try again does both in the same order.
        @Test func nothingLaterIsSavedWhileTheStartCantBeFinished() throws {
            let (app, _, action, whole) = try halfStarted()
            let stored = try PlanStored(app)
            let no = UUID().uuidString
            for wait in [10_000, 20_000] as [Int64] {
                #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "keepGoing", "no", action: no, at: Self.tuesday + wait) }
                #expect(try PlanStored(app) == stored && app.unfinished.count == 1)
            }
            app.mend()
            let result = try HandPlan.answer(app, "keepGoing", "no", action: no, at: Self.tuesday + 30_000)
            #expect(result.result == "changed" && result.finished == [action])
            #expect(try HandPlan.plan(app, at: Self.tuesday + 30_000).targets == whole.targets && app.unfinished.isEmpty)
        }

        /// On the Monday the first targets take the place of the check-in itself, and starting has put it away: Got it has nothing left to
        /// do. Its questions are still there after a start, so a "No" is on the check-in for the new plan, and stays.
        @Test(arguments: [false, true]) func onTheMondayWhatsTappedIsForTheStartedPlan(answering: Bool) throws {
            func opened() throws -> (app: MacroApp, offer: String) {
                let app = try HandPlan.cutting(own: true)
                return (app, try #require(try HandPlan.replan(app)).id)
            }
            func tapped(_ app: MacroApp) throws -> MacroPlanResult {
                answering
                    ? try HandPlan.answer(app, "keepGoing", "no", at: Self.retry)
                    : try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: Self.retry)
            }
            let (whole, offered) = try opened()
            #expect(try HandPlan.start(whole, offered, at: Self.tap).result == "saved")
            let expected = try tapped(whole)
            #expect(expected.result == (answering ? "saved" : "nothing"))

            let (app, offer) = try opened()
            let action = UUID().uuidString
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer, action: action, at: Self.tap) }
            app.mend()
            #expect(try HandPlan.plan(app, at: Self.tap).targets?.own != nil, "which the plan's first targets are to take the place of")
            let later = try tapped(app)
            #expect(later.result == expected.result && later.finished == [action])
            let page = try HandPlan.plan(app, at: Self.retry)
            #expect(try page.targets == HandPlan.plan(whole, at: Self.retry).targets && page.targets?.own == nil)
            let stored = try PlanStored(app)
            #expect(stored.checkIns.last?.answers?.keepGoing == (answering ? .no : nil))
            #expect(stored.settings?.checkInPutAway == HandPlan.day(0) && app.unfinished.isEmpty)
            #expect(try HandPlan.start(app, offer, action: action, at: Self.retry + 60_000).result == "saved")
            #expect(try PlanStored(app) == stored && HandPlan.plan(app, at: Self.retry + 60_000).targets == page.targets)
        }

        /// Someone who has everything `kind` is a tap on, whose plan was started the week before with its settings still to save, and
        /// with `targets` its first targets too. `whole`, all of it is in. `tap` does it with the action it's given.
        private func overAHalfSavedStart(
            _ kind: String, targets: Bool = false, whole: Bool = false
        ) throws -> (app: MacroApp, action: String, tap: (String) throws -> MacroPlanResult) {
            let app: MacroApp
            let tap: (String) throws -> MacroPlanResult
            switch kind {
            case "answer":
                app = try HandPlan.cutting()
                _ = try HandPlan.checkIns(app)
                tap = { [app] in try HandPlan.answer(app, "keepGoing", "no", action: $0, at: Self.tap) }
            case "usedCheck":
                app = try HandPlan.gainingFast(own: false)
                let check = try #require(try HandPlan.plan(app).check)
                tap = { [app] in try HandPlan.start(app, check.id, action: $0, at: Self.tap) }
            default:
                let shown = try card(kind)
                app = shown.app
                tap = { try HandPlan.change(shown.app, kind, of: shown.id, action: $0, at: Self.tap) }
            }
            let stored = try PlanStored(app)
            let plan = try #require(stored.plans.last)
            var first = try #require(stored.checkIns(on: HandPlan.day(-7)).last)
            first.kcal += 40
            first.updatedAt += 1
            let id = UUID()
            if whole {
                if targets { try app.database.save([first]) }
                app.records = nil
                return (app, id.uuidString.lowercased(), tap)
            }
            var steps = PlanSteps(
                [.plan(plan)] + (targets ? [.firstTargets(first, next: nil)] : []) + [.settings],
                by: PlansOnOffer.Tap(offer: "its offer", choice: nil), on: HandPlan.day(-7))
            steps.done()
            app.unfinished[id] = UnfinishedChange(action: id.uuidString.lowercased(), asked: "its request", steps: steps)
            return (app, id.uuidString.lowercased(), tap)
        }

        /// Whatever is tapped next, the start is finished first, and the tap then does what it would have done after a whole one.
        @Test(arguments: kinds + ["answer", "usedCheck"], [false, true])
        func aStartIsFinishedBeforeWhateverIsTappedNext(kind: String, targets: Bool) throws {
            let (app, start, tap) = try overAHalfSavedStart(kind, targets: targets)
            let before = try Everything(app)
            let action = UUID().uuidString
            app.breakWrites(of: targets ? CheckIn.self : MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try tap(action) }
            #expect(try Everything(app) == before && app.unfinished.count == 1, "nothing of the tap is saved before the start is whole")
            app.mend()
            let result = try tap(action)
            #expect(result.result == "saved" && result.finished == [start])
            let (whole, _, sameTap) = try overAHalfSavedStart(kind, targets: targets, whole: true)
            #expect(try sameTap(action).result == "saved")
            #expect(try Everything(app).elsewhere == Everything(whole).elsewhere && app.unfinished.isEmpty)
            #expect(try tap(action).finished == [start], "the answer sent again is the same one")
            #expect(try tap(UUID().uuidString).finished.isEmpty, "and it's said once")
        }

        /// The start is finished and the tap's own write fails: nobody has been told of the first, so trying the tap again says it.
        @Test func aStartFinishedByATapThatFailedIsSaidByTheNextAnswer() throws {
            let (app, start, tap) = try overAHalfSavedStart("keepPlan")
            let action = UUID().uuidString
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try tap(action) }
            #expect(app.unfinished.isEmpty)
            app.mend()
            let result = try tap(action)
            #expect(result.result == "saved" && result.finished == [start])
        }

        /// An action that was another's is refused before anything is written. What a request asks for is looked at after: one with a
        /// question nobody knows, which no page sends, does have the start finished before it's refused.
        @Test func anActionSentForSomethingElseFinishesNothing() throws {
            let (app, start, _) = try overAHalfSavedStart("answer")
            #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "keepGoing", "no", action: start, at: Self.tap) }
            #expect(app.unfinished.count == 1)
            #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "somethingElse", "no", at: Self.tap) }
            #expect(app.unfinished.isEmpty && app.finishedUnsaid == [start])
        }

        /// A half-saved Keep my plan and a half-saved third answer have the check-in left to put away. Whatever puts it away first has
        /// done it for them, so what was said of them goes too.
        @Test(arguments: [("keepPlan", "gotIt"), ("answer", "gotIt"), ("answer", "answer")])
        func whatPutsTheCheckInAwayFinishesTheOther(half: String, next: String) throws {
            let (app, id) = try card(half == "answer" ? "gotIt" : half)
            let action = UUID().uuidString.lowercased()
            let tap: () throws -> MacroPlanResult = {
                half == "answer"
                    ? try HandPlan.answer(app, "keepGoing", "yes", action: action, at: Self.tap)
                    : try HandPlan.change(app, half, of: id, action: action, at: Self.tap)
            }
            if half == "answer" {
                for (question, choice) in [("hunger", "some"), ("tiredness", "fine")] {
                    #expect(try HandPlan.answer(app, question, choice, at: Self.tap).finished.isEmpty)
                }
            }
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try tap() }
            app.mend()
            let result =
                next == "answer"
                ? try HandPlan.answer(app, "hunger", "aLot", at: Self.retry)
                : try HandPlan.change(app, next, of: HandPlan.checkInID(), at: Self.retry)
            #expect(result.result == "saved" && result.finished == [action] && app.unfinished.isEmpty)
            let stored = try PlanStored(app)
            #expect(stored.settings?.checkInPutAway == HandPlan.day(0))
            #expect(try tap().result == "saved" && PlanStored(app) == stored)
        }

        /// A change that leaves the check-in on Today has finished nothing for a third answer that stopped half way.
        @Test func whatsLeftToPutAwayWaitsForWhatPutsItAway() throws {
            let (app, plan) = try card("keepCutting")
            for (question, choice) in [("hunger", "some"), ("tiredness", "fine")] {
                #expect(try HandPlan.answer(app, question, choice, at: Self.tap).result == "saved")
            }
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "keepGoing", "yes", action: action, at: Self.tap) }
            app.mend()
            let kept = try HandPlan.change(app, "keepCutting", of: plan, at: Self.retry)
            #expect(kept.result == "saved" && kept.finished.isEmpty && app.unfinished.count == 1)
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: Self.retry).finished == [action])
        }

        /// A phase chosen over a plan check starts in the running plan's place, so what a start of that one had left goes with it.
        @Test func aPhaseChosenOverACheckLetsGoOfTheStart() throws {
            let (app, start, _) = try overAHalfSavedStart("usedCheck")
            let check = try #require(try HandPlan.plan(app).check)
            let result = try HandPlan.start(app, check.id, "maintenance", at: Self.tap)
            #expect(result.result == "saved" && result.finished.isEmpty && app.unfinished.isEmpty)
            let held = try #require(UUID(uuidString: start))
            #expect((app.actions.answered(held)?.answer as? MacroPlanResult)?.result == "changed")
        }

        /// A change to the plan makes an earlier copy of it that's still to be saved wrong, and another plan in its place makes all of the
        /// rest wrong. What sees to a check-in does neither, and nothing does it to that.
        @Test func whatALaterChangeRulesOut() {
            let plan = HandPlan.made([(.cut, 8)], from: 0)
            let other = HandPlan.made([(.leanBulk, 8)], from: 0)
            let first = HandPlan.checkIn(0, for: plan.phases[0])
            func steps(_ steps: [PlanSteps.Step], done: Int = 0) -> PlanSteps {
                var made = PlanSteps(steps, by: nil, on: HandPlan.day(0))
                for _ in 0..<done { made.done() }
                return made
            }
            let started = steps([.plan(plan), .replaced([other.id]), .firstTargets(first, next: nil), .settings], done: 1)
            let check = steps([.planCheckUsed, .plan(plan), .settings], done: 1)
            let kept = steps([.planKept, .putAway(HandPlan.day(0))], done: 1)
            let edited = steps([.plan(plan)])
            let replacing = steps([.plan(other), .replaced([plan.id]), .settings])
            #expect(!started.isRuledOut(by: edited) && started.isRuledOut(by: replacing))
            #expect(check.isRuledOut(by: edited) && check.isRuledOut(by: replacing))
            #expect(!started.isRuledOut(by: kept) && !check.isRuledOut(by: kept))
            #expect(!kept.isRuledOut(by: edited) && !kept.isRuledOut(by: replacing) && !kept.isRuledOut(by: kept))
        }

        // MARK: A newer version's copies

        /// The settings are one a newer version of the app has saved. Keep my plan is in all the same: only putting it away is lost.
        @Test func aNewerAppsSettingsSayNotSaved() throws {
            for (kind, result) in [("gotIt", "notSaved"), ("keepPlan", "saved")] {
                let (app, id) = try card(kind)
                try app.putNewer(try #require(try PlanStored(app).settings), MacroSettings.kind)
                #expect(try HandPlan.change(app, kind, of: id, at: Self.tap).result == result)
                #expect(app.unfinished.isEmpty)
                if kind == "keepPlan" { #expect(try PlanStored(app).checkIns.last?.planCheck == nil) }
            }
        }

        /// A record this version can't read isn't there to change.
        @Test func aNewerAppsPlanOrCheckInHasChanged() throws {
            let (cutting, plan) = try card("keepCutting")
            try cutting.putNewer(try #require(try PlanStored(cutting).plans.first), PhasePlan.kind)
            #expect(try HandPlan.change(cutting, "keepCutting", of: plan, at: Self.tap).result == "changed")
            let (gaining, week) = try card("keepPlan")
            try gaining.putNewer(try #require(try PlanStored(gaining).checkIns.last), CheckIn.kind)
            #expect(try HandPlan.change(gaining, "keepPlan", of: week, at: Self.tap).result == "changed")
        }
    }
}
