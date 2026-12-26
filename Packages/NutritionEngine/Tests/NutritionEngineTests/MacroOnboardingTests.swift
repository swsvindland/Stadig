import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Setup's steps, what each allows, the starting point it ends on, and what finishing saves: over an
/// empty store, and over a setup that synced in from another device.
@Suite("Stadig Macro's onboarding")
struct MacroOnboardingTests {
    /// A Monday, in New York.
    let today = Day(year: 2026, month: 12, day: 14)
    let zone = TimeZone(identifier: "America/New_York") ?? .gmt
    var now: Date { today.at(hour: 8, minute: 0, timeZone: zone) }
    let kilograms = UnitPreference(weight: .kg, length: .cm)

    /// A man of 180 cm born in 1990, training 4 days a week.
    var man: SharedProfile {
        var profile = MacroOnboarding.fresh(units: kilograms, now: now)
        profile.goals = [.leaner]
        profile.sex = .male
        profile.heightCm = 180
        profile.birthYear = 1990
        profile.schedule.daysPerWeek = 4
        return profile
    }

    func profile(born year: Int?) -> SharedProfile {
        var profile = man
        profile.birthYear = year
        return profile
    }

    @Test func itStartsWithNoGoalsAndSomeTraining() {
        let units = UnitPreference(weight: .lb, length: .inch)
        let fresh = MacroOnboarding.fresh(units: units, now: now)
        #expect(
            fresh
                == SharedProfile(
                    goals: [], experience: .intermediate, units: units, createdBy: .macroTrack, createdAt: now, updatedAt: now))
        #expect(fresh.birthYear == nil && fresh.heightCm == nil && fresh.sex == .unspecified)
    }

    // MARK: Steps

    @Test func theWelcomeIsntCounted() {
        #expect(MacroOnboarding.counted(health: true) == [.about, .weight, .health, .start])
        #expect(MacroOnboarding.counted(health: false) == [.about, .weight, .start])
    }

    @Test(arguments: [true, false])
    func theWelcomeLeadsToAboutYouUnlessItsReused(health: Bool) {
        for hasStart in [true, false] {
            #expect(MacroOnboarding.next(after: .welcome, health: health, reused: false, hasStart: hasStart) == .about)
            #expect(MacroOnboarding.next(after: .welcome, health: health, reused: true, hasStart: hasStart) == .weight)
            #expect(MacroOnboarding.next(after: .about, health: health, reused: false, hasStart: hasStart) == .weight)
        }
    }

    @Test(arguments: [true, false])
    func theWeightLeadsToHealthOrTheStart(reused: Bool) {
        for hasStart in [true, false] {
            #expect(MacroOnboarding.next(after: .weight, health: true, reused: reused, hasStart: hasStart) == .health)
        }
        #expect(MacroOnboarding.next(after: .weight, health: false, reused: reused, hasStart: true) == .start)
        #expect(MacroOnboarding.next(after: .weight, health: false, reused: reused, hasStart: false) == nil, "nothing to show: done")
    }

    @Test(arguments: [true, false])
    func healthLeadsToTheStartOrFinishes(reused: Bool) {
        #expect(MacroOnboarding.next(after: .health, health: true, reused: reused, hasStart: true) == .start)
        #expect(MacroOnboarding.next(after: .health, health: true, reused: reused, hasStart: false) == nil, "nothing to show: done")
        #expect(MacroOnboarding.next(after: .start, health: true, reused: reused, hasStart: true) == nil)
        #expect(MacroOnboarding.next(after: .start, health: false, reused: reused, hasStart: true) == nil)
    }

    @Test(arguments: [true, false])
    func backGoesTheWayItCame(health: Bool) {
        for reused in [true, false] {
            #expect(MacroOnboarding.before(.welcome, health: health, reused: reused) == nil)
            #expect(MacroOnboarding.before(.about, health: health, reused: reused) == .welcome)
            #expect(MacroOnboarding.before(.health, health: health, reused: reused) == .weight)
            #expect(MacroOnboarding.before(.start, health: health, reused: reused) == (health ? .health : .weight))
        }
        #expect(MacroOnboarding.before(.weight, health: health, reused: false) == .about)
        #expect(MacroOnboarding.before(.weight, health: health, reused: true) == .welcome)
    }

    @Test func aboutYouNeedsAGoalAndAWeightMustBeOne() {
        func can(_ step: MacroOnboardingStep, goals: [OutcomeGoal] = [], weightTyped: Bool = false, weightKg: Double? = nil) -> Bool {
            MacroOnboarding.canContinue(step, goals: goals, weightTyped: weightTyped, weightKg: weightKg)
        }
        #expect(!can(.about))
        #expect(can(.about, goals: [.leaner]))
        #expect(can(.about, goals: [.leaner], weightTyped: true), "the weight is the next step's")
        #expect(can(.weight), "it's optional")
        #expect(!can(.weight, weightTyped: true))
        #expect(can(.weight, weightTyped: true, weightKg: 82))
        for step in [MacroOnboardingStep.welcome, .health, .start] { #expect(can(step)) }
    }

    /// Setup ends on calories worked out from the height, so one nobody could have is put right first. None at all is fine.
    @Test func aHeightTypedMustBeOne() {
        func can(_ step: MacroOnboardingStep, goals: [OutcomeGoal] = [.leaner], typed: Bool, cm: Double?) -> Bool {
            MacroOnboarding.canContinue(step, goals: goals, heightTyped: typed, heightCm: cm, weightTyped: false, weightKg: nil)
        }
        #expect(can(.about, typed: false, cm: nil) && can(.about, typed: true, cm: 180))
        #expect(!can(.about, typed: true, cm: nil))
        #expect(!can(.about, goals: [], typed: true, cm: 180), "and still a goal")
        for step in MacroOnboardingStep.allCases where step != .about { #expect(can(step, typed: true, cm: nil), "\(step)") }
    }

    // MARK: Answers

    @Test(
        arguments: [
            (nil, 1990), (1985, 1985), (1899, 1990), (2020, 1990), (1926, 1926), (1925, 1990), (2016, 2016), (2017, 1990),
        ] as [(Int?, Int)])
    func theYearShownIsOneSomeoneCouldBeBornIn(stored: Int?, shown: Int) {
        #expect(MacroOnboarding.birthYear(of: profile(born: stored), today: today) == shown)
    }

    @Test func aWeightIsOneAPersonCouldBe() throws {
        #expect(MacroOnboarding.weightKg(82, unit: .kg) == 82)
        #expect(abs(try #require(MacroOnboarding.weightKg(180, unit: .lb)) - 81.6466266) < 0.000001)
        for typed in [nil, 8.2, 20, 400] as [Double?] {
            #expect(MacroOnboarding.weightKg(typed, unit: .kg) == nil, "\(typed as Any)")
        }
    }

    @Test func aHeightAboveZeroReplacesTheProfiles() {
        #expect(MacroOnboarding.heightCm(180, unit: .cm, current: nil) == 180)
        #expect(MacroOnboarding.heightCm(71, unit: .inch, current: 170) == LengthUnit.inch.toCentimetres(71))
        // Empty, not a number, or none a person could have: the one there stays.
        for typed in [nil, 0, -180] as [Double?] {
            #expect(MacroOnboarding.heightCm(typed, unit: .cm, current: 170) == 170, "\(typed as Any)")
            #expect(MacroOnboarding.heightCm(typed, unit: .cm, current: nil) == nil, "\(typed as Any)")
        }
    }

    @Test func theStartingPointIsMaintenanceAndItsSplit() throws {
        let point = try #require(MacroOnboarding.startingPoint(profile: man, weightKg: 82, today: today))
        #expect(point.kcal == 2_670 && point.protein == 150 && point.carbs == 340 && point.fat == 80)
        let shares = point.shares
        #expect(abs(shares.protein - 0.2239) < 0.0001 && abs(shares.carbs - 0.5075) < 0.0001 && abs(shares.fat - 0.2687) < 0.0001)
        #expect(point.assessmentDays == 21)
        #expect(MacroOnboarding.startingPoint(profile: man, weightKg: nil, today: today) == nil, "no weight to start from")
    }

    @Test func theStartingPointTakesTheYearThePickerShows() {
        let point = MacroOnboarding.startingPoint(profile: profile(born: nil), weightKg: 82, today: today)
        #expect(point == MacroOnboarding.startingPoint(profile: man, weightKg: 82, today: today), "1990, never picked")
        // A reused profile's bad year is kept as it is, and means no age, not 1990's.
        #expect(
            MacroOnboarding.startingPoint(profile: profile(born: 1899), weightKg: 82, today: today)
                == StartingPoint.make(profile: profile(born: 1899), weightKg: 82, today: today))
    }

    @Test(
        arguments: [
            (false, nil, 1990), (false, 1985, 1985), (false, 1899, 1990), (true, nil, 1990), (true, 1985, 1985), (true, 1899, 1899),
        ] as [(Bool, Int?, Int)])
    func theYearSavedIsTheOneShownUnlessItsReused(reused: Bool, stored: Int?, saved: Int) {
        let answered = MacroOnboarding.answered(profile(born: stored), reused: reused, today: today)
        #expect(answered == profile(born: saved), "nothing else changes")
    }

    // MARK: Finishing

    /// Set up on another device three weeks ago.
    var elsewhere: MacroSettings {
        let start = today.adding(days: -21)
        let then = start.date(timeZone: zone)
        return MacroSettings(onboardedAt: then, assessmentStart: start, dietHistory: .bulking, updatedAt: then)
    }

    func finishing(weightKg: Double? = 82, hasProfile: Bool = false, settings: [MacroSettings] = [], weighIns: [WeighIn] = []) -> MacroSetup {
        let earlier = now.addingTimeInterval(-60)
        var answers = man
        answers.updatedAt = earlier
        return MacroSetup.finishing(
            answers, weightKg: weightKg, hasProfile: hasProfile, settings: settings, weighIns: weighIns, today: today, now: now,
            timeZone: zone)
    }

    @Test func anEmptyStoreGetsAllThree() throws {
        let setup = finishing()
        #expect(setup.profile == man, "saved now")
        let settings = try #require(setup.settings)
        #expect(
            settings == MacroSettings(id: MacroSettings.singletonID, onboardedAt: now, assessmentStart: today, updatedAt: now))
        let weighIn = try #require(setup.weighIn)
        #expect(weighIn.date == now && weighIn.kg == 82 && weighIn.source == .manual && !weighIn.excluded && weighIn.updatedAt == now)
    }

    @Test func withNoWeightTheresNoWeighIn() {
        let setup = finishing(weightKg: nil)
        #expect(setup.weighIn == nil)
        #expect(setup.profile != nil && setup.settings != nil)
    }

    @Test func settingsNeverSetUpAreFinishedNotReplaced() throws {
        var stored = elsewhere
        stored.onboardedAt = nil
        let settings = try #require(finishing(hasProfile: true, settings: [stored]).settings)
        var finished = stored
        finished.onboardedAt = now
        finished.assessmentStart = today
        finished.updatedAt = now
        #expect(settings == finished, "their id and choices stay")
    }

    @Test func aSetupThatSyncedInIsKept() {
        let yesterday = WeighIn(date: now.addingTimeInterval(-86_400), kg: 83, updatedAt: now)
        let setup = finishing(hasProfile: true, settings: [elsewhere], weighIns: [yesterday])
        #expect(setup.profile == nil && setup.settings == nil)
        #expect(setup.weighIn?.kg == 82, "today's weight is news all the same")

        // Beside this device's own settings, never set up: the ones set up are in force.
        let own = MacroSettings(id: MacroSettings.singletonID, updatedAt: now)
        #expect(finishing(hasProfile: true, settings: [own, elsewhere]).settings == nil)
    }

    @Test func aWeighInAlreadyTodayStands() {
        let early = WeighIn(date: today.at(hour: 0, minute: 5, timeZone: zone), kg: 81.5, updatedAt: now)
        #expect(finishing(weighIns: [early]).weighIn == nil)
        #expect(finishing(hasProfile: true, settings: [elsewhere], weighIns: [early]).weighIn == nil)
    }

    /// The zone given, not the process's: weighed at 09:00 UTC and finished at 10:30, which is past
    /// midnight on Kiritimati and still the same evening in Pago Pago.
    @Test(arguments: [("Pacific/Kiritimati", true), ("Pacific/Pago_Pago", false)])
    func aWeighInsDayIsTheOneInTheZoneGiven(name: String, saved: Bool) throws {
        let there = try #require(TimeZone(identifier: name))
        let finished = today.at(hour: 10, minute: 30, timeZone: .gmt)
        let weighed = WeighIn(date: finished.addingTimeInterval(-5_400), kg: 81.5, updatedAt: finished)
        let setup = MacroSetup.finishing(
            man, weightKg: 82, hasProfile: false, settings: [], weighIns: [weighed], today: Day(finished, timeZone: there), now: finished,
            timeZone: there)
        #expect((setup.weighIn != nil) == saved)
    }

    /// Settings set up elsewhere, whose profile hasn't arrived: both are saved, and the assessment
    /// starts today.
    @Test func settingsWithoutTheirProfileAreFinishedAgain() throws {
        let stored = elsewhere
        let setup = finishing(hasProfile: false, settings: [stored])
        #expect(setup.profile == man)
        var again = stored
        again.onboardedAt = now
        again.assessmentStart = today
        again.updatedAt = now
        #expect(try #require(setup.settings) == again)
    }
}
