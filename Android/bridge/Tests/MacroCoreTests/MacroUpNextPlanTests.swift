import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// The plan's rows in Up next: that each is there with what its button is for, and gone once that's done. Their order is
    /// NutritionEngine's (`UpNextTests`), and what a button saves is `MacroPlanChangeTests`'.
    @Suite("The plan in Up next on Android")
    struct MacroUpNextPlanTests {
        private static let tap = HandLog.at(9, 30)

        private func row(_ app: MacroApp, _ kind: String, at millis: Int64 = HandLog.now) throws -> MacroUpNextItem? {
            try HandLog.more(app, at: millis).upNext.first { $0.kind == kind }
        }

        private func kinds(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> [String] {
            try HandLog.more(app, at: millis).upNext.map(\.kind)
        }

        // MARK: The week's check-in

        @Test func theWeeksCheckInIsNextWithItsChange() throws {
            let app = try HandPlan.gainingFast(own: false)
            _ = try HandPlan.change(app, "keepPlan", of: try #require(try HandPlan.plan(app).check?.checkIn))
            #expect(try row(app, "checkIn") == nil, "Keep my plan sees to the week's check-in too")

            let cut = try HandPlan.cutting()
            let more = try HandLog.more(cut)
            let next = try #require(more.upNext.first { $0.kind == "checkIn" })
            let stored = try PlanStored(cut).checkIns
            let newest = try #require(stored.last)
            let change = newest.kcal - (try #require(stored.dropLast().last)).kcal
            #expect(next.of == HandPlan.checkInID() && next.day == HandLog.today && next.said == "today" && next.actions == ["gotIt"])
            #expect(next.kcal == Int(newest.kcal.rounded()) && next.detail == newest.reason && next.title == nil)
            #expect(abs(change) >= 5 && next.change == Int(change.rounded()), "\(change)")
            #expect(more.revision == cut.revision, "a button that's been tapped waits for a page from after it")
        }

        /// By its weekday from the Tuesday, and as next week's when Sunday makes it.
        @Test func whichWeekItsForIsSaid() throws {
            let app = try HandPlan.cutting()
            _ = try HandLog.more(app)
            let tuesday = try #require(try row(app, "checkIn", at: HandLog.at(9, daysAgo: -1)))
            #expect(tuesday.said == "past" && tuesday.day == HandLog.today)
            let sunday = try #require(try row(app, "checkIn", at: HandLog.at(9, daysAgo: -6)))
            #expect(sunday.said == "nextWeek" && sunday.day == HandPlan.day(7).iso && sunday.of == HandPlan.checkInID(7))
        }

        /// A start's first targets couldn't be saved, and next week's check-in waits for them (`MacroPlanWritesTests`): what the analysis has
        /// of it is made from the numbers before. The one that's saved once the disk works has the same id.
        @Test func aCheckInTheStoreDoesntHaveIsLeftOut() throws {
            let app = try HandPlan.cutting(own: true)
            _ = try HandPlan.plan(app)
            let tapped = HandLog.at(18, daysAgo: -1)
            let offer = try #require(try HandPlan.replan(app, at: tapped)).id
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer, "maintenance", at: tapped) }

            let sunday = HandLog.at(20, daysAgo: -6)
            #expect(try row(app, "checkIn", at: sunday) == nil)
            let (records, analysed) = try app.analysed(at: HandLog.moment(sunday))
            guard case .targets(let unsaved, _) = analysed.analysis?.weekCheckIn else {
                Issue.record("nothing was left out")
                return
            }
            #expect(unsaved.day == HandPlan.day(7) && !records.checkIns.contains { $0.id == unsaved.id })

            app.mend()
            _ = try MacroAppTests.status(app, sunday + 60_000)
            let shown = try #require(try row(app, "checkIn", at: sunday + 60_000))
            let saved = try #require(try PlanStored(app).checkIns(on: HandPlan.day(7)).last)
            #expect(shown.of == saved.id.uuidString && shown.kcal == Int(saved.kcal.rounded()) && shown.detail == saved.reason)
            #expect(saved.id == unsaved.id && saved != unsaved)
        }

        /// Next week's is stored, and a start on the Sunday makes it again: the same id, with other numbers that couldn't be saved.
        @Test func aCheckInTheStoreHasWithOtherNumbersIsLeftOut() throws {
            let app = try HandPlan.cutting()
            _ = try HandPlan.plan(app)
            _ = try HandPlan.change(app, "gotIt", of: HandPlan.checkInID())
            let sunday = HandLog.at(18, daysAgo: -6)
            let offer = try #require(try HandPlan.replan(app, at: sunday)).id
            let stored = try #require(try PlanStored(app).checkIns(on: HandPlan.day(7)).last)
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer, "maintenance", at: sunday) }

            let later = sunday + 60_000
            let (records, analysed) = try app.analysed(at: HandLog.moment(later))
            guard case .targets(let unsaved, _) = analysed.analysis?.weekCheckIn else {
                Issue.record("nothing was left out")
                return
            }
            #expect(unsaved.id == stored.id && unsaved != stored && records.checkIns.contains(stored))
            #expect(try row(app, "checkIn", at: later) == nil)
        }

        @Test func aWeekThatHoldsHasNoChange() throws {
            let app = try HandPlan.cutting()
            _ = try HandLog.more(app)
            // The week before had the same numbers.
            var before = try #require(try PlanStored(app).checkIns(on: HandPlan.day(-7)).last)
            before.kcal = try #require(try PlanStored(app).checkIns.last).kcal + 4
            before.updatedAt = MacroAppTests.date(HandLog.now + 1)
            try app.put([before], try HandLog.moment(HandLog.now + 1))
            let held = try #require(try row(app, "checkIn", at: HandLog.now + 2))
            #expect(held.change == nil && held.kcal != nil)
        }

        @Test func gotItTakesItOffToday() throws {
            let app = try HandPlan.cutting()
            let id = try #require(try row(app, "checkIn")?.of)
            let result = try HandPlan.change(app, "gotIt", of: id, at: Self.tap)
            #expect(result.result == "saved")
            let more = try HandLog.more(app, at: Self.tap)
            #expect(more.upNext.allSatisfy { $0.kind != "checkIn" } && more.revision >= result.status.revision)
        }

        // MARK: Its questions

        /// On a deload's Monday, over what's under it in the order, until it has its three answers: they can still change the decision.
        @Test func whileItAsksItKeepsTheLastPlace() throws {
            let app = try HandPlan.deciding()
            // With a log, whose yesterday is empty: that would go before it.
            try app.database.save([HandLog.food("Dinner", 600, at: HandLog.at(19, daysAgo: 3))])
            app.records = nil
            #expect(try kinds(app) == ["decision", "checkIn"])
            let asked = try #require(try row(app, "checkIn")?.questions)
            #expect(asked == (try HandPlan.checkIns(app).rows.first?.questions) && asked.checkIn == HandPlan.checkInID())
            for (question, choice) in [("hunger", "some"), ("tiredness", "fine")] {
                #expect(try HandPlan.answer(app, question, choice, at: Self.tap).result == "saved")
            }
            let half = try #require(try row(app, "checkIn", at: Self.tap)?.questions)
            #expect(half.questions.map(\.chosen) == ["some", "fine", nil])
            #expect(try HandPlan.answer(app, "keepGoing", "yes", at: Self.tap).result == "saved")
            #expect(try kinds(app, at: Self.tap) == ["decision", "catchUp"], "answered in full, it's put away")
        }

        @Test func aGainsCheckInAsksNothing() throws {
            let gain = HandPlan.made([(.leanBulk, 12)], from: -14)
            let app = try HandPlan.app(gain, [-14, -7].map { HandPlan.checkIn($0, for: gain.phases[0], kcal: 2_800) }, weekly: 0.2)
            let next = try #require(try row(app, "checkIn"))
            #expect(next.questions == nil && next.actions == ["gotIt"])
        }

        /// With no questions waiting there's nothing to keep a place for.
        @Test func aGainsCheckInGivesWay() throws {
            let gain = HandPlan.made([(.leanBulk, 12)], from: -14, goals: [.stronger])
            let app = try HandPlan.app(gain, [-14, -7].map { HandPlan.checkIn($0, for: gain.phases[0], kcal: 2_800) }, weekly: 0.2)
            try app.database.save([HandLog.food("Dinner", 600, at: HandLog.at(19, daysAgo: 3))])
            app.records = nil
            #expect(try kinds(app) == ["goalsChanged", "catchUp"])
        }

        // MARK: What the plan has to say

        @Test func aPlanCheckIsReviewedOnPlan() throws {
            let app = try HandPlan.gainingFast(own: false)
            let next = try #require(try row(app, "planCheck"))
            #expect(next.detail == (try HandPlan.plan(app).check?.headline) && next.detail != nil && next.title == nil && next.actions == ["review"])
            #expect(try row(app, "checkIn") == nil, "it's the week's check-in that found it")
        }

        @Test func aDecisionTheDataMadeCanBeKeptFrom() throws {
            let app = try HandPlan.deciding()
            let decision = try #require(try HandPlan.plan(app).decision)
            let next = try #require(try row(app, "decision"))
            #expect(next.title == decision.title && next.detail == decision.detail && next.of == decision.plan && next.actions == ["keepCutting"])
            #expect(try HandPlan.change(app, "keepCutting", of: decision.plan, at: Self.tap).result == "saved")
            #expect(try row(app, "decision", at: Self.tap)?.actions == ["seePlan"], "explained while its week runs")
            #expect(try row(app, "decision", at: HandLog.at(9, daysAgo: -9)) == nil)
        }

        @Test func atTheFinishLineTwoActions() throws {
            let app = try HandPlan.finishing()
            let next = try #require(try row(app, "decision"))
            #expect(try next.of == HandPlan.plan(app).decision?.plan && next.actions == ["changeGoal", "notNow"])
            // For as long as it isn't answered, past its week too.
            let later = HandLog.at(9, daysAgo: -9)
            #expect(try row(app, "decision", at: later)?.actions == ["changeGoal", "notNow"])
        }

        @Test func afterNotNowItsGoneFromToday() throws {
            let app = try HandPlan.finishing()
            let plan = try #require(try row(app, "decision")?.of)
            #expect(try HandPlan.change(app, "notNow", of: plan, at: Self.tap).result == "saved")
            #expect(try row(app, "decision", at: Self.tap) == nil && row(app, "decision", at: HandLog.at(9, daysAgo: -9)) == nil)
            #expect(try HandPlan.plan(app, at: Self.tap).decision != nil, "Plan explains it still")
        }

        @Test func otherGoalsThanThePlansOfferReplan() throws {
            let app = try HandPlan.finishing()
            let plan = try #require(try row(app, "decision")?.of)
            #expect(try HandPlan.change(app, "changeGoal", of: plan, at: Self.tap).result == "saved")
            let next = try #require(try row(app, "goalsChanged", at: Self.tap))
            #expect(next.detail == (try HandPlan.plan(app, at: Self.tap).goals) && next.detail != nil && next.actions == ["replan"])
        }

        @Test func aPlanThatsReadyIsSeenOnPlan() throws {
            let app = try HandPlan.app()
            let next = try #require(try row(app, "plan"))
            #expect(next.title?.isEmpty == false && next.detail?.isEmpty == false && next.actions == ["seePlan"] && next.of == nil)
        }

        // MARK: Beside the rest

        @Test func whatM5bOfferedIsStillThere() throws {
            let app = try HandPlan.cutting(own: true)
            try app.database.save([
                HandLog.food("Chicken", 290, at: HandLog.at(19, daysAgo: 3)), HandLog.food("Lunch", 1_500, at: HandLog.at(12)),
            ])
            app.records = nil
            let next = try HandLog.more(app, at: HandLog.at(18)).upNext
            #expect(next.first?.kind == "catchUp" && next.first?.actions == ["catchUp"])
            _ = try HandPlan.change(app, "gotIt", of: HandPlan.checkInID(), at: HandLog.at(18))
            let fits = try #require(try HandLog.more(app, at: HandLog.at(18)).fits)
            #expect(fits.actions == ["log"] && fits.of == nil && fits.questions == nil && fits.said == nil)
        }
    }
}
