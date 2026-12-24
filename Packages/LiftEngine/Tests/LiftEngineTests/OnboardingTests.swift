import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("Onboarding's rules")
struct OnboardingTests {
    static let now = Date(timeIntervalSince1970: 1_792_400_000)
    static let today = Day(year: 2026, month: 10, day: 20)

    func guide(reused: Bool = false, planned: Bool = false, health: Bool = true) -> OnboardingGuide {
        OnboardingGuide(reusedProfile: reused, nutritionPlanned: planned, healthAvailable: health)
    }

    @Test func aFirstSetupAsksEverything() {
        let g = guide()
        #expect(g.steps == OnboardingStep.allCases)
        #expect(g.count == 10)
    }

    @Test func macrosPlanDropsThePhase() {
        let g = guide(planned: true)
        #expect(!g.steps.contains(.phase))
        #expect(g.steps.count == 10)
    }

    @Test func aReusedProfileAsksOnlyLiftsOwn() {
        #expect(guide(reused: true).steps == [.welcome, .focus, .equipment, .phase, .health, .ready])
        #expect(guide(reused: true, planned: true).steps == [.welcome, .focus, .equipment, .health, .ready])
    }

    @Test func withoutHealthItsStepIsLeftOut() {
        let g = guide(health: false)
        #expect(!g.steps.contains(.health))
        #expect(g.count == 9)
    }

    @Test func positionIsByOrder() {
        let g = guide(planned: true)
        #expect(g.position(of: .phase) == g.position(of: .body))
        #expect(g.position(of: .welcome) == 0)
        #expect(guide().position(of: .phase) == 8)
    }

    @Test func movesGoByOrder() {
        let g = guide(planned: true)
        #expect(g.step(after: .body) == .health)
        #expect(g.step(after: .phase) == .health)
        #expect(g.step(before: .health) == .body)
        #expect(g.step(before: .welcome) == nil)
        #expect(g.step(after: .ready) == nil)
    }

    @Test func goalsNeedOne() {
        #expect(!OnboardingGuide.canContinue(.goals, goals: [OutcomeGoal]()))
        #expect(OnboardingGuide.canContinue(.goals, goals: [OutcomeGoal.leaner]))
        #expect(OnboardingGuide.canContinue(.body, goals: [OutcomeGoal]()))
    }

    @Test func theFocusHoldsTwo() {
        var focus: Set<PhysiqueRegion> = []
        focus = OnboardingGuide.toggling(.arms, in: focus)
        focus = OnboardingGuide.toggling(.glutes, in: focus)
        #expect(OnboardingGuide.toggling(.calves, in: focus) == focus)
        #expect(OnboardingGuide.toggling(.arms, in: focus) == [.glutes])
    }

    @Test func aThirdPickIsDropped() {
        #expect(OnboardingGuide.limitedFocus([.glutes, .arms, .glutes, .calves]) == [.glutes, .arms])
        #expect(OnboardingGuide.limitedFocus([]) == [])
    }

    @Test func theOptionsOffered() {
        #expect(OnboardingGuide.dayOptions == [1, 2, 3, 4, 5, 6])
        #expect(OnboardingGuide.minuteOptions == [30, 45, 60, 75, 90])
        #expect(RecurringActivity.editorMinutes == 15...240 && RecurringActivity.editorMinuteStep == 15)
        #expect(RecurringActivity.editorIntensity == 1...10)
        let a = RecurringActivity.starter
        #expect(a.activity == .bjj && a.weekdays == [.tuesday, .thursday] && a.minutes == 60)
        #expect(a.id != RecurringActivity.starter.id)
    }

    @Test func theGymIsThePresetWithTheRooms() {
        var expected = Gym.preset(.homeGym, unit: .lb).answeringRecovery([.sauna])
        let gym = OnboardingCompletion.gym(equipment: .homeGym, unit: .lb, rooms: [.sauna], now: Self.now)
        #expect(gym.name == EquipmentAccess.homeGym.label)
        expected.id = gym.id
        expected.name = gym.name
        expected.updatedAt = Self.now
        #expect(gym == expected)
    }

    @Test func noMeasurementsNoRecord() {
        #expect(OnboardingCompletion.measurements(weightKg: nil, waistCm: nil, shouldersCm: nil, on: Self.today) == nil)
    }

    @Test func aWeightAloneIsARecord() throws {
        let m = try #require(OnboardingCompletion.measurements(weightKg: 80, waistCm: nil, shouldersCm: nil, on: Self.today))
        // Over one the day already has, it sets what was given and leaves the rest.
        let stored = BodyMeasurements(day: Self.today, weightKg: 79, bodyFatPercent: 18, waistCm: 84, note: "Before breakfast")
        var over = stored
        over.weightKg = 80
        #expect(OnboardingCompletion.measurements(weightKg: 80, waistCm: nil, shouldersCm: nil, on: Self.today, over: stored) == over)
        (over.waistCm, over.shouldersCm) = (83, 120)
        #expect(OnboardingCompletion.measurements(weightKg: 80, waistCm: 83, shouldersCm: 120, on: Self.today, over: stored) == over)
        #expect(OnboardingCompletion.measurements(weightKg: nil, waistCm: nil, shouldersCm: nil, on: Self.today, over: stored) == nil)
        #expect(m.weightKg == 80)
        #expect(m.waistCm == nil && m.shouldersCm == nil)
        #expect(m.day == Self.today)
    }

    @Test func settingsAreUnderTheFixedID() throws {
        let gym = OnboardingCompletion.gym(equipment: .fullGym, unit: .kg, rooms: [], now: Self.now)
        let s = try #require(OnboardingCompletion.settings(LiftSettings(), gym: gym, stored: [], mesocycles: [], today: Self.today, now: Self.now))
        #expect(s.id == LiftSettings.singletonID)
        #expect(s.gymID == gym.id)
        #expect(s.onboardedAt == Self.now && s.updatedAt == Self.now)
        #expect(s.assessmentStart == Self.today)
        #expect(s.selfReportedPhaseSince == nil)
    }

    @Test func aBlockSyncedInSetsTheStart() throws {
        let start = Day(year: 2026, month: 10, day: 9)
        let m = Mesocycle(
            block: TrainingBlock(kind: .assessment, start: start, loadingWeeks: 2), split: .fullBody, days: [], priorities: [],
            rationale: Rationale(headline: ""), minutesPerSession: 60, phase: .assumedMaintenance)
        let gym = OnboardingCompletion.gym(equipment: .fullGym, unit: .kg, rooms: [], now: Self.now)
        let s = try #require(OnboardingCompletion.settings(LiftSettings(), gym: gym, stored: [], mesocycles: [m], today: Self.today, now: Self.now))
        #expect(s.assessmentStart == start)
    }

    @Test func aPhaseGivenIsDatedToday() throws {
        var answers = LiftSettings()
        answers.selfReportedPhase = .cutting
        let gym = OnboardingCompletion.gym(equipment: .fullGym, unit: .kg, rooms: [], now: Self.now)
        let s = try #require(OnboardingCompletion.settings(answers, gym: gym, stored: [], mesocycles: [], today: Self.today, now: Self.now))
        #expect(s.selfReportedPhaseSince == Self.today)
    }

    @Test func onboardedElsewhereSavesNoSettings() {
        var other = LiftSettings()
        other.onboardedAt = Self.now
        let gym = OnboardingCompletion.gym(equipment: .fullGym, unit: .kg, rooms: [], now: Self.now)
        #expect(OnboardingCompletion.settings(LiftSettings(), gym: gym, stored: [other], mesocycles: [], today: Self.today, now: Self.now) == nil)
    }
}
