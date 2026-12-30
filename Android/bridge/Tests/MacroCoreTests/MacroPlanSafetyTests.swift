import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// The rules that keep a plan from asking too much of someone, through the calls Kotlin makes. They're NutritionEngine's, and tested
    /// there: these would show it being given the wrong weight, day, check-ins or answers. How long a mini-cut can be asked for is
    /// `MacroPlanStartTests`'.
    @Suite("A plan's safety on Android")
    struct MacroPlanSafetyTests {
        /// 70 kg at 70 years old, training twice a week. They burn so little that a cut's pace asks for less than they burn at rest.
        static let light = {
            var answers = MacroAppTests.answers
            answers.birthYear = 1956
            answers.daysPerWeek = 2
            answers.weightText = "70"
            return answers
        }()

        /// What's burned at rest, as the page's analysis has it.
        private func resting(_ app: MacroApp) throws -> Double { try #require(app.analysed?.analysis?.managedInput?.restingKcal) }

        /// Today's calories on Plan, and what's stored for them.
        private func kcal(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> Double {
            let shown = try HandPlan.plan(app, at: millis).targets?.kcal
            let set = try #require(try PlanStored(app).checkIns.last).kcal
            #expect(shown == Int(set.rounded()))
            return set
        }

        /// Two weeks into `kind`, on `set` kcal since the Monday before, with a maintenance found at 1,900.
        private func lightInPhase(_ kind: PhaseKind, on set: Double) throws -> MacroApp {
            let phase = HandPlan.made([(kind, 6)], from: -14)
            return try HandPlan.app(phase, [HandPlan.checkIn(-7, for: phase.phases[0], expenditure: 1_900, kcal: set)], answers: Self.light)
        }

        // MARK: The floor

        /// From over the floor the check-in goes no further than it, and from under it, it's back at it at once: not a week's step at a time.
        @Test(arguments: [1_700.0, 1_000]) func aCutNeverGoesUnderRestingBurn(set: Double) throws {
            let app = try lightInPhase(.cut, on: set)
            let now = try kcal(app)
            let floor = try resting(app)
            #expect(now >= floor && now < floor + 10, "\(now) over \(floor)")
        }

        @Test(arguments: [1_350.0, 900]) func aMiniCutStopsAtFourFifthsOfIt(set: Double) throws {
            let app = try lightInPhase(.miniCut, on: set)
            let now = try kcal(app)
            let floor = try resting(app) * 0.8
            #expect(now >= floor && now < floor + 10, "\(now) over \(floor)")
        }

        /// The same from the first day, when it's started here.
        @Test func aMiniCutStartsAtItsFloor() throws {
            let app = try HandPlan.app(answers: Self.light)
            let offer = try #require(try HandPlan.plan(app).recommendation)
            #expect(try HandPlan.start(app, offer.id, "weeks.4").result == "saved")
            let now = try kcal(app)
            let floor = try resting(app) * 0.8
            #expect(now >= floor && now < floor + 10, "\(now) over \(floor)")
        }

        // MARK: One step a week

        /// Four weeks after the last check-in the targets are a week's step on, 150 kcal or 7.5%, and not four. Three weeks after that,
        /// one more. The cut has some 500 kcal to come down and the slow gain a thousand to go up.
        @Test func weeksAwayMoveTheTargetsOneStep() throws {
            for (kind, set, first, second) in [(PhaseKind.cut, 2_700.0, 2_550.0, 2_400.0), (.leanBulk, 1_600, 1_720, 1_849)] {
                let plan = HandPlan.made([(kind, 20)], from: -56)
                let app = try HandPlan.app(plan, [HandPlan.checkIn(-28, for: plan.phases[0], kcal: set)])
                #expect(try kcal(app) == first)
                #expect(try kcal(app, at: HandLog.at(9, daysAgo: -21)) == second)
                #expect(try PlanStored(app).checkIns.map(\.day) == [-28, 0, 21].map(HandPlan.day))
            }
        }

        // MARK: How long a cut runs

        /// The Monday is in the last week of a block each time, the first, the second and the third.
        @Test(arguments: [-28, -63, -98]) func aThirdBlockEndsInASlowGain(begun: Int) throws {
            let cut = HandPlan.made([(.cut, 20)], from: begun, managed: true, goals: [.leaner])
            let app = try HandPlan.app(cut, stride(from: begun, to: 0, by: 7).map { HandPlan.checkIn($0, for: cut.phases[0]) })
            let decision = try #require(try HandPlan.plan(app).decision)
            let phases = try #require(try PlanStored(app).plans.first).phases
            if begun == -98 {
                #expect(phases[0].end == HandPlan.day(6) && phases[1].kind == .leanBulk && !decision.keepCutting)
                #expect(decision.detail.contains("three blocks of cutting, the most in a row"))
                #expect(try HandPlan.change(app, "keepCutting", of: decision.plan).result == "changed", "nor can it be asked for")
            } else {
                #expect(phases[0].range.contains(HandPlan.day(7)) && decision.detail == "Another block of cutting.")
            }
        }

        // MARK: What they say

        /// "Can you keep going?" three weeks and more from the next decision.
        @Test func sayingNoBringsAWeekAtMaintenance() throws {
            let app = try HandPlan.cutting(begun: -7)
            let cutting = try kcal(app)
            #expect(try HandPlan.answer(app, "keepGoing", "no").result == "saved")
            let page = try HandPlan.plan(app)
            let now = try #require(page.targets?.kcal)
            #expect(abs(now - (try #require(page.maintenance?.kcal))) <= 50 && Double(now) > cutting + 300)
            // For the week, and then the cut goes on.
            #expect(try PlanStored(app).plans.first?.breakWeek == DayRange(HandPlan.day(0), HandPlan.day(6)))
            #expect(try #require(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -7)).targets?.kcal) < now - 300)
        }

        /// The days eaten at maintenance stay as they were, and the rest of the week is the cut's again.
        @Test func takingItBackEndsIt() throws {
            let app = try HandPlan.cutting(begun: -7)
            let cutting = try kcal(app)
            _ = try HandPlan.answer(app, "keepGoing", "no")
            _ = try HandPlan.plan(app)
            let wednesday = HandLog.at(9, daysAgo: -2)
            #expect(try #require(try HandPlan.plan(app, at: wednesday).targets?.kcal) > Int(cutting) + 300)
            #expect(try HandPlan.answer(app, "keepGoing", nil, at: wednesday).result == "saved")
            #expect(try HandPlan.plan(app, at: wednesday).targets?.kcal == Int(cutting))
            #expect(try PlanStored(app).plans.first?.breakWeek == DayRange(HandPlan.day(0), HandPlan.day(1)))
        }

        /// In the last week of a block that would have gone on. One week of it doesn't, and nor does being merely tired.
        @Test(arguments: [("wipedOut", "wipedOut"), ("tired", "wipedOut"), ("wipedOut", "tired")])
        func twoWeeksWipedOutEndTheCut(last: String, this: String) throws {
            let app = try HandPlan.cutting(begun: -28)
            var before = try #require(try PlanStored(app).checkIns.last)
            #expect(before.day == HandPlan.day(-7))
            before.answers = WeekAnswers().setting("tiredness", to: last)
            before.updatedAt = MacroAppTests.date(HandLog.now - 1)
            try app.database.save([before])
            app.records = nil
            #expect(try HandPlan.plan(app).decision?.detail == "Another block of cutting.")
            #expect(try HandPlan.answer(app, "tiredness", this).result == "saved")
            let decision = try #require(try HandPlan.plan(app).decision)
            let phases = try #require(try PlanStored(app).plans.first).phases
            if (last, this) == ("wipedOut", "wipedOut") {
                #expect(phases[0].end == HandPlan.day(6) && phases[1].kind == .leanBulk && !decision.keepCutting)
            } else {
                #expect(phases[0].range.contains(HandPlan.day(7)) && decision.detail == "Another block of cutting.")
            }
        }

        /// The sheet turns its Save off under a thousand. A save that comes all the same, setup's too, is refused with nothing kept.
        @Test func ownTargetsUnderAThousandAreRefusedBySwiftToo() throws {
            let app = try HandPlan.cutting()
            let before = try PlanStored(app)
            for kcal in [0.0, 600, 999] {
                let few = MacroTargetNumbers(kcal: kcal, protein: kcal / 4, carbs: 0, fat: 0)
                #expect(throws: MacroCoreError.self) { try HandTargets.save(app, few) }
            }
            #expect(try PlanStored(app) == before)
            let enough = MacroTargetNumbers(kcal: 1_000, protein: 100, carbs: 82.5, fat: 30)
            #expect(try HandTargets.save(app, enough) == "saved")
        }

        // MARK: Days that aren't for cutting

        private func cutting(in mode: LifeModeKind) throws -> MacroPlanScreen {
            let app = try HandPlan.cutting()
            let began = MacroAppTests.date(HandLog.now - 1)
            try app.database.save([LifeModeRecord(LifeModePeriod(kind: mode, start: HandPlan.day(-1), createdBy: .macroTrack, updatedAt: began))])
            return try HandPlan.plan(app)
        }

        @Test func anIllDayHasNoCalories() throws {
            let ill = try #require(try cutting(in: .illness(.aboveNeck)).targets)
            #expect(ill.kcal == nil && ill.carbs == nil && ill.fat == nil && (ill.protein ?? 0) > 0)
            let away = try #require(try cutting(in: .vacation).targets)
            #expect(away.kcal == nil && away.protein == nil && away.carbs == nil && away.fat == nil)
        }

        @Test func aCrunchIsAtMaintenance() throws {
            let page = try cutting(in: .crunch(CrunchDials()))
            #expect(page.targets?.kcal != nil && page.targets?.kcal == page.maintenance?.kcal)
        }
    }
}
