import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The decisions made from what's known: a block, today's gym and today's session.
@Suite("Lift snapshot")
struct LiftSnapshotTests {
    let today = Fixture.start
    let now = Date(timeIntervalSince1970: 1_792_000_000)

    /// A 20-minute crunch with only a hotel gym, over `today`.
    var crunch: LifeModePeriod {
        LifeModePeriod(
            kind: .crunch(CrunchDials(minutesAvailable: 20, equipment: .hotelGym)), start: today, end: today.adding(days: 7), createdBy: .liftTrack)
    }

    func snapshot(analysed: Bool, profile: SharedProfile = Fixture.profile(), lifeModes: [LifeModePeriod] = []) -> LiftSnapshot {
        let gym = Gym.preset(profile.equipment, unit: .kg)
        var snapshot = LiftSnapshot(
            profile: profile, settings: LiftSettings(id: LiftSettings.singletonID), gym: gym, catalog: Fixture.catalog, mesocycles: [],
            nutrition: nil, analysis: nil, bodyweightKg: 80, today: today)
        guard analysed else { return snapshot }
        let block = snapshot.generate(kind: .assessment, start: today)
        let state = LiftState(
            profile: profile, settings: snapshot.settings, gym: gym, catalog: Fixture.catalog, mesocycles: [block], lifeModes: lifeModes,
            bodyweightKg: 80, today: today, now: now)
        snapshot.mesocycles = [block]
        snapshot.analysis = Analyst.analyse(state)
        return snapshot
    }

    @Test func anAssessmentRunsTheExperiencesWeeks() {
        let profile = Fixture.profile()
        let block = snapshot(analysed: false, profile: profile).generate(kind: .assessment, start: today)
        #expect(block.block.loadingWeeks == profile.experience.assessmentWeeks)
    }

    @Test func withoutAnAnalysisTrustIsTheExperiences() {
        let profile = Fixture.profile()
        let input = snapshot(analysed: false, profile: profile).generatorInput(
            profile: profile, gym: Gym.preset(profile.equipment, unit: .kg), kind: .standard, start: today, loadingWeeks: 5,
            phase: .assumedMaintenance)
        #expect(input.trust == TrustState(experience: profile.experience))
    }

    /// `SessionPlan.title` is the day's `name`, with a suffix only for a minimum dose or a deload;
    /// a loading week in the first block has neither.
    @Test func todaysPlanIsTheBlocksNextDay() throws {
        let snapshot = snapshot(analysed: true)
        let next = try #require(snapshot.analysis?.next)
        #expect(snapshot.plan()?.title == next.day.name)
    }

    @Test func fewerMinutesRefitTheDay() throws {
        let snapshot = snapshot(analysed: true)
        let full = try #require(snapshot.plan())
        let short = try #require(snapshot.plan(minutes: 30))
        #expect(short.estimatedMinutes < full.estimatedMinutes)
    }

    @Test func theFollowingPlanIsTheNextDayAfter() throws {
        let snapshot = snapshot(analysed: true)
        let next = try #require(snapshot.analysis?.next)
        #expect(snapshot.followingPlan()?.title == next.followingDay.name)
    }

    @Test func withoutAnAnalysisThereIsNoPlanAndTheGymIsTheSaved() {
        let snapshot = snapshot(analysed: false)
        #expect(snapshot.plan() == nil && snapshot.followingPlan() == nil)
        #expect(snapshot.gymForToday == snapshot.gym)
    }

    @Test func theSessionEnvironmentIsTheAnalysesWhereThereIsOne() throws {
        #expect(snapshot(analysed: false).environment() == nil)
        let snapshot = snapshot(analysed: true)
        let analysis = try #require(snapshot.analysis)
        let environment = try #require(snapshot.environment())
        #expect(environment.gym == snapshot.gymForToday)
        #expect(environment.bodyweightKg == 80)
        #expect(environment.history == analysis.history)
        #expect(environment.heat == analysis.heat)
        #expect(environment.enduranceScore == analysis.endurance.score)
        #expect(environment.heartRateGuidedRest == snapshot.settings.heartRateGuidedRest)
    }

    @Test func gymForTodayUnderALifeMode() throws {
        let plain = snapshot(analysed: true)
        #expect(plain.gymForToday == plain.gym)
        let snapshot = snapshot(analysed: true, lifeModes: [crunch])
        // Crunch mode turns the equipment down to the hotel's, as a gym of its own that the same call always gives back.
        #expect(snapshot.gymForToday.access == .hotelGym && snapshot.gymForToday.id != snapshot.gym.id)
        #expect(snapshot.gymForToday == snapshot.gymForToday)
        #expect(snapshot.gym.access == snapshot.profile.equipment)
        #expect(try #require(snapshot.environment()).gym == snapshot.gymForToday)
    }

    @Test func planIsCappedAtItsMaxMinutes() throws {
        let plain = snapshot(analysed: true)
        let full = try #require(plain.plan())
        #expect(full.estimatedMinutes > 20)
        // The cap holds against more minutes asked for, and against none.
        let capped = snapshot(analysed: true, lifeModes: [crunch])
        let asked = try #require(capped.plan(minutes: 45))
        let unasked = try #require(capped.plan())
        #expect(asked.estimatedMinutes <= 20 && unasked.estimatedMinutes <= 20)
        // Fewer minutes than the cap are still honoured.
        let shorter = try #require(capped.plan(minutes: 20))
        #expect(shorter.estimatedMinutes == asked.estimatedMinutes)
        // Asking for 45 under a 20-minute cap is asking for 20: the same day, refitted to the same minutes.
        func shape(_ plan: SessionPlan) -> [String] { plan.items.map { "\($0.exerciseID) \($0.sets.count)" } }
        #expect(shape(asked) == shape(shorter) && shape(unasked) == shape(shorter))
        // The cap is the budget the plan is made against: with the block's own hour, a quest for later would be offered.
        #expect(asked.quests.isEmpty && unasked.quests.isEmpty && shorter.quests.isEmpty)
        #expect(try #require(capped.plan(minutes: 90)).quests.isEmpty)
    }
}
