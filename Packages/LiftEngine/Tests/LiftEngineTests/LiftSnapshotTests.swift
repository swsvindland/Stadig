import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The decisions made from what's known: a block, today's gym and today's session.
@Suite("Lift snapshot")
struct LiftSnapshotTests {
    let today = Fixture.start
    let now = Date(timeIntervalSince1970: 1_792_000_000)

    func snapshot(analysed: Bool, profile: SharedProfile = Fixture.profile()) -> LiftSnapshot {
        let gym = Gym.preset(profile.equipment, unit: .kg)
        var snapshot = LiftSnapshot(
            profile: profile, settings: LiftSettings(id: LiftSettings.singletonID), gym: gym, catalog: Fixture.catalog, mesocycles: [],
            nutrition: nil, analysis: nil, bodyweightKg: 80, today: today)
        guard analysed else { return snapshot }
        let block = snapshot.generate(kind: .assessment, start: today)
        let state = LiftState(
            profile: profile, settings: snapshot.settings, gym: gym, catalog: Fixture.catalog, mesocycles: [block], bodyweightKg: 80,
            today: today, now: now)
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
}
