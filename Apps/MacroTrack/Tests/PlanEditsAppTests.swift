import Foundation
import NutritionEngine
import Observation
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What choosing, keeping and changing a plan leaves in the store, through the app model. The rules
/// are NutritionEngine's (`PlanChoiceTests`, `PlanOffersTests`, `PlanEditsTests`); `PlanAppTests` and
/// `ManagedPlanAppTests` have what the person sees of them.
@MainActor
struct PlanEditsAppTests {
    /// Two hours from now, on another device's clock.
    let ahead = Date().addingTimeInterval(7_200).roundedToMilliseconds
    var justAfter: Date { ahead.addingTimeInterval(0.001).roundedToMilliseconds }

    // MARK: Edits over a copy stamped ahead

    /// The store keeps the newest, so each edit has to be later than the copy it changes.
    @Test func aSettingsEditIsLaterThanACopyStampedAhead() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        var copy = model.settings
        copy.updatedAt = ahead
        environment.store.save(copy)

        model.setFinishLine(cm: 86)
        let stored = try #require(environment.store.all(MacroSettings.self).first)
        #expect(stored.finishWaistCm == 86 && stored.updatedAt == justAfter)

        // Over one from the past, it's stamped now.
        let another = TestEnvironment()
        let second = another.model()
        SampleData.seedIfEmpty(second)
        let before = Date().roundedToMilliseconds
        second.setFinishLine(cm: 86)
        #expect(try #require(another.store.all(MacroSettings.self).first).updatedAt >= before)
    }

    @Test func keepingThePlanIsLaterThanACheckInStampedAhead() throws {
        let environment = TestEnvironment()
        let model = try WeekCheckInAppTests().cutting(environment, strength: .regressing)
        var copy = try #require(model.checkIns.last)
        #expect(copy.planCheck != nil)
        copy.updatedAt = ahead
        environment.store.save(copy)
        model.reload()

        model.keepPlan()
        let stored = try #require(environment.store.get(CheckIn.self, id: copy.id))
        var expected = copy
        expected.planCheck = nil
        expected.updatedAt = justAfter
        #expect(stored == expected, "only the change it found goes")
        #expect(model.settings.checkInPutAway == copy.day)
    }

    @Test func anAnswerIsLaterThanACheckInStampedAhead() throws {
        let environment = TestEnvironment()
        let model = try ManagedPlanAppTests().cutting(environment, managed: false, checkIns: [12, 2])
        var copy = try #require(model.checkIns.last)
        copy.updatedAt = ahead
        environment.store.save(copy)
        model.reload()

        model.answer(WeekAnswers(hunger: .aLot))
        var expected = copy
        expected.answers = WeekAnswers(hunger: .aLot)
        expected.updatedAt = justAfter
        #expect(environment.store.get(CheckIn.self, id: copy.id) == expected)
        #expect(model.settings.checkInPutAway == nil, "one of three leaves it on Today")
    }

    @Test func keepCuttingIsLaterThanAPlanStampedAhead() throws {
        let environment = TestEnvironment()
        let fixture = ManagedPlanAppTests()
        let model = try fixture.cutting(environment, managed: true, on: ManagedPlanAppTests.thursday)
        let falling = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: .regressing)])
        try fixture.publishDeload(environment, today: model.today, lift: falling)
        model.reload()
        var copy = try #require(model.plan)
        #expect(copy.decision?.offersKeepCutting == true)
        copy.updatedAt = ahead
        environment.store.save(copy)
        model.reload()

        model.keepCutting()
        let stored = try #require(environment.store.get(PhasePlan.self, id: copy.id))
        #expect(stored.decision?.keptCutting == true && stored.updatedAt == justAfter && stored.created == copy.created)
        #expect(model.plan == stored)

        // Asked again there's nothing to keep, so nothing is saved.
        let revision = environment.store.revision(of: PhasePlan.self)
        model.keepCutting()
        #expect(environment.store.revision(of: PhasePlan.self) == revision)
    }

    @Test func notNowIsLaterThanAPlanStampedAhead() throws {
        let environment = TestEnvironment()
        let model = try ManagedPlanAppTests().atTheFinish(environment)
        var copy = try #require(model.plan)
        copy.updatedAt = ahead
        environment.store.save(copy)
        model.reload()

        model.declineFinishOffer()
        var expected = copy
        expected.decision?.offerDeclined = true
        expected.updatedAt = justAfter
        #expect(environment.store.get(PhasePlan.self, id: copy.id) == expected, "the offer, and nothing else")
    }

    // MARK: Nothing to do

    @Test func withNothingToChangeNothingIsSaved() throws {
        let environment = TestEnvironment()
        let model = try ManagedPlanAppTests().cutting(environment, managed: false)
        #expect(model.checkIns.last?.planCheck == nil && model.plan?.decision == nil && model.planDecision == nil)
        func revisions() -> [Int] {
            [
                environment.store.revision(of: PhasePlan.self), environment.store.revision(of: CheckIn.self),
                environment.store.revision(of: MacroSettings.self),
            ]
        }
        let before = revisions()
        model.keepPlan()
        model.keepCutting()
        model.declineFinishOffer()
        #expect(revisions() == before)
    }

    // MARK: Choosing

    /// From a Monday, so the weeks are whole.
    @Test(arguments: [(PhaseKind.reverseDiet, 6), (.miniCut, 4), (.cut, 8), (.maintenance, 8), (.leanBulk, 8), (.recomp, 8)])
    func aPhaseChosenRunsItsWeeks(kind: PhaseKind, weeks: Int) throws {
        let monday = WeekCheckInAppTests.monday
        let environment = TestEnvironment()
        let model = environment.model(on: monday)
        environment.seedSteadyEater(since: monday.adding(days: -35), today: monday)
        model.reload()
        model.choose(kind, over: nil)
        let plan = try #require(model.plan)
        #expect(plan.phases.map(\.kind) == [kind] && plan.phases.first?.weeks == weeks && plan.phases.first?.start == monday)
        #expect(plan.phases.first?.end == monday.adding(days: weeks * 7 - 1))
        #expect(plan.headline == "\(kind.label), your choice.")
        #expect(plan.reasons == ["You picked this over the recommendation.", "Targets still adapt each week from your logs and weigh-ins."])
        #expect(plan.arc == "Revisited when the phase ends or the data says to." && plan.confidence == nil && !plan.isManaged)
    }

    @Test func theRecommendationIsQuotedInsideTheReason() throws {
        let thursday = ManagedPlanAppTests.thursday
        let environment = TestEnvironment()
        let model = environment.model(on: thursday)
        environment.seedSteadyEater(since: thursday.adding(days: -35), today: thursday)
        model.reload()
        func recommended(_ headline: String) -> PhasePlan {
            PhasePlan(phases: [], headline: headline, reasons: [], confidence: nil, arc: "")
        }
        model.choose(.leanBulk, over: recommended("Cut now, then see Stadig Lift."))
        let reasons = try #require(model.plan?.reasons)
        #expect(reasons.count == 3)
        #expect(reasons.first == "You picked this over the recommendation: cut now, then see Stadig Lift.")
        #expect(reasons.dropFirst().first == model.plan?.phases.first?.weeksNote, "a Thursday's says why it ends when it does")
        model.choose(.leanBulk, over: recommended("Maintain"))
        #expect(model.plan?.reasons.first == "You picked this over the recommendation: maintain.")
    }

    // MARK: What's offered

    @Test func replanOffersNothingWithoutAnAnalysis() {
        let model = TestEnvironment().model()
        model.showReplan = true
        #expect(model.analysis == nil && model.replanPlan == nil)
        #expect(model.recommendation == nil && model.nextPlan == nil && model.planGoalsChange == nil)
    }

    /// A plan whose one phase ended a fortnight ago.
    func finished(_ today: Day, _ headline: String) -> PhasePlan {
        PhasePlan(
            phases: [PlannedPhase(kind: .maintenance, weeks: 2, start: today.adding(days: -30))], headline: headline, reasons: [],
            confidence: nil, arc: "")
    }

    @Test("A plan started that's over too leaves the offer standing until its own analysis lands")
    func aSecondFinishedPlanKeepsTheOffer() async throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        model.start(finished(model.today, "Done"))
        let next = try #require(model.nextPlan)
        model.backgroundAnalysis = true

        let told = watchOffers(model)
        model.start(finished(model.today, "Done as well"))
        #expect(model.plan?.headline == "Done as well" && model.nextPlan == next && !told.wasTold)
        await model.analysisFinished(within: .seconds(30))
        #expect(model.nextPlan != nil && model.nextPlan?.id != next.id && told.wasTold, "worked out again with the analysis")
    }

    @Test("A plan set that rules no offer out doesn't redraw what shows them")
    func nothingRuledOutTellsNobody() async throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        model.start(try #require(model.recommendation))
        #expect(model.recommendation == nil && model.nextPlan == nil)
        model.backgroundAnalysis = true

        let told = watchOffers(model)
        model.choose(.maintenance, over: nil)
        #expect(model.plan?.phases.map(\.kind) == [.maintenance] && !told.wasTold)
        await model.analysisFinished(within: .seconds(30))
        #expect(model.nextPlan == nil && !told.wasTold, "nor does an analysis with nothing to offer")
    }

    /// Whether anything showing either offer has been told of a change since.
    func watchOffers(_ model: AppModel) -> Told {
        let told = Told()
        withObservationTracking {
            _ = model.recommendation
            _ = model.nextPlan
        } onChange: {
            told.once()
        }
        return told
    }

    @Test("What the deload decided is on Plan to the deload's last day")
    func theDecisionGoesWithItsWeek() throws {
        let environment = TestEnvironment()
        let fixture = ManagedPlanAppTests()
        let model = try fixture.cutting(environment, managed: true, on: ManagedPlanAppTests.thursday, answers: WeekAnswers(keepGoing: .no))
        try fixture.publishDeload(environment, today: model.today)
        model.reload()
        let decision = try #require(model.planDecision)
        let end = ManagedPlanAppTests.deload(model.today).end
        #expect(decision.deload.end == end)
        #expect(environment.model(on: end).planDecision == decision)
        #expect(environment.model(on: end.adding(days: 1)).planDecision == nil)
    }
}

/// Whether an observation has fired: its closure runs off no actor in particular.
nonisolated final class Told: @unchecked Sendable {
    private let lock = NSLock()
    private var told = false

    func once() { lock.withLock { told = true } }
    var wasTold: Bool { lock.withLock { told } }
}
