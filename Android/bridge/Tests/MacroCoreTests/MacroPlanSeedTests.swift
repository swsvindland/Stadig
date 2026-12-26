import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// The debug launch's plans, which Plan and Today are looked at with. Each has to come to what it's named for whichever day of the
    /// week the app is launched on.
    @Suite("Macro's seeded plans")
    struct MacroPlanSeedTests {
        /// Eight in the evening on each day of a week from the Monday.
        static let evenings = (0..<7).map { MacroSampleTests.evening + Int64($0) * MacroAppTests.day }

        private func sample(at millis: Int64, _ change: (inout MacroDebugSeed) -> Void) throws -> (app: MacroApp, stored: PlanStored) {
            let app = try MacroSampleTests.app()
            try MacroSampleTests.run(MacroSampleTests.seed(change), on: app, at: millis)
            return (app, try PlanStored(app))
        }

        private func today(_ millis: Int64) -> Day { Day(MacroAppTests.date(millis), timeZone: TimeZone(identifier: MacroAppTests.newYork)!) }

        @Test func theWeeksCheckInIsNew() throws {
            for at in Self.evenings {
                let (app, stored) = try sample(at: at) {
                    $0.plan = true
                    $0.checkIn = true
                }
                let today = today(at)
                #expect(stored.plans.count == 1 && stored.plans.first?.isManaged == true, "\(today)")
                #expect(stored.checkIns.count == 2 && stored.checkIns.first?.day == today.adding(days: -10), "\(today)")
                #expect(stored.settings?.checkInPutAway == nil && app.analysed?.analysis?.weekCheckIn != nil, "\(today)")
            }
        }

        @Test func aPhaseOfTheirOwnStartsToday() throws {
            for at in Self.evenings {
                let (app, stored) = try sample(at: at) { $0.phase = "leanBulk" }
                let today = today(at)
                let plan = try #require(stored.plans.first)
                #expect(stored.plans.count == 1 && !plan.isManaged && plan.phases.map(\.kind) == [.leanBulk], "\(today)")
                #expect(plan.phases.first?.start == today && stored.checkIns.last?.reason.hasPrefix("Starting ") == true, "\(today)")
                #expect(plan.reasons.first?.hasPrefix("You picked this over the recommendation: ") == true, "\(today)")
                let page = try HandPlan.plan(app, at: at)
                #expect(page.phase?.label == "Lean bulk" && page.phase?.week == 1, "\(today)")
                // Over the plan recommended, in its place.
                let over = try sample(at: at) {
                    $0.plan = true
                    $0.phase = "maintenance"
                }
                #expect(over.stored.plans.map { $0.phases.map(\.kind) } == [[.maintenance]], "\(today)")
            }
        }

        /// A slip in the argument leaves the store empty, for the next launch to fill.
        @Test func aPhaseThatIsntOneIsRefusedBeforeAnythingIsSaved() throws {
            let app = try MacroSampleTests.app()
            #expect(throws: MacroCoreError.self) { try MacroSampleTests.run(MacroSampleTests.seed { $0.phase = "bulk" }, on: app) }
            #expect(try app.database.all(ProfileRecord.self).isEmpty && app.database.all(FoodEntry.self).isEmpty)
        }

        /// Three weeks in, with the week's check-in just made and its questions to answer.
        @Test func aManagedCutIsThreeWeeksIn() throws {
            for at in Self.evenings {
                let (app, stored) = try sample(at: at) { $0.managedCut = true }
                let today = today(at)
                let page = try HandPlan.plan(app, at: at)
                #expect(stored.plans.count == 1 && page.phase?.label == "Cut" && page.decision == nil && page.goals == nil, "\(today)")
                #expect(page.phase?.week == 4 && (page.year?.parts.count ?? 0) > 1, "\(today): the months after it")
                #expect(stored.checkIns.first?.waist?.cm == 89 && stored.checkIns.count == 2, "\(today)")
                #expect(stored.settings?.checkInPutAway == nil && app.analysed?.analysis?.weekCheckIn != nil, "\(today)")
            }
        }

        @Test func aCutsDecisionIsTheDatas() throws {
            for at in Self.evenings {
                let (app, stored) = try sample(at: at) { $0.cutDecision = true }
                let decision = try #require(stored.plans.first?.decision, "\(today(at))")
                #expect(decision.outcome == .slowGain && decision.offersKeepCutting, "\(today(at))")
                #expect(stored.checkIns.count > 2 && stored.checkIns.allSatisfy { $0.kcal <= $0.expenditure }, "\(today(at)): it's a cut")
                #expect(try HandPlan.plan(app, at: at).decision?.keepCutting == true, "\(today(at))")
            }
        }

        @Test func aFinishLineIsReached() throws {
            for at in Self.evenings {
                let (app, stored) = try sample(at: at) { $0.finishLine = true }
                #expect(stored.plans.first?.decision?.outcome == .finish, "\(today(at))")
                #expect(try HandPlan.plan(app, at: at).decision != nil, "\(today(at))")
            }
        }

        @Test func changedGoalsOfferReplan() throws {
            for at in Self.evenings {
                let (app, stored) = try sample(at: at) { $0.goalsChanged = true }
                #expect(stored.plans.first?.goals == [.leaner] && app.records?.profile?.goals == [.biggerAndStronger], "\(today(at))")
                #expect(try HandPlan.plan(app, at: at).goals != nil, "\(today(at))")
            }
        }

        /// A lean bulk of the person's own, ten days in and gaining faster than it's paced for.
        @Test func theWeeksCheckInFindsAChange() throws {
            for at in Self.evenings {
                let (app, stored) = try sample(at: at) { $0.planCheck = true }
                let today = today(at)
                let plan = try #require(stored.plans.first, "\(today)")
                #expect(stored.plans.count == 1 && !plan.isManaged && plan.phases.map(\.kind) == [.leanBulk], "\(today)")
                #expect(plan.phases.first?.start == today.adding(days: -10) && stored.checkIns.count == 2, "\(today)")
                let check = try #require(try HandPlan.plan(app, at: at).check, "\(today)")
                #expect(check.headline == "Weight is rising faster than planned, so the surplus comes down a little.", "\(today)")
                #expect(check.checkIn == stored.checkIns.last?.id.uuidString, "\(today)")
            }
        }

        @Test func aTripIsOfferedToAMiniCut() throws {
            for at in Self.evenings {
                let (app, _) = try sample(at: at) { $0.trip = true }
                let offer = try #require(try HandPlan.plan(app, at: at).recommendation, "\(today(at))")
                #expect(try HandPlan.chooser(app, over: offer.id, at: at).lengths.first?.id == "trip", "\(today(at))")
            }
        }

        /// The person's own numbers from today, over the plan, but not under a cut or a check-in that iOS seeds after them.
        @Test func ownTargetsGoWithThePlan() throws {
            func own(_ change: (inout MacroDebugSeed) -> Void) throws -> Bool {
                try sample(at: MacroSampleTests.evening) {
                    $0.ownTargets = true
                    change(&$0)
                }.app.analysed?.analysis?.own != nil
            }
            #expect(try own { $0.plan = true })
            #expect(
                try !own {
                    $0.plan = true
                    $0.checkIn = true
                })
            #expect(try !own { $0.managedCut = true })
        }
    }
}
