import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The setting that keeps a busy gym's short days from holding two stations: off, nothing is paired.
@Suite("Supersets on short days")
struct SupersetSettingTests {
    var off: LiftSettings {
        var settings = LiftSettings()
        settings.pairsSupersets = false
        return settings
    }

    func context(pairs: Bool) -> PlanningContext {
        let profile = Fixture.profile(days: 4, minutes: 30)
        var settings = LiftSettings()
        settings.pairsSupersets = pairs
        return PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(profile.equipment, unit: .kg), profile: profile,
            settings: settings, trust: TrustState(experience: profile.experience), phase: .assumedMaintenance,
            life: LifeModeEffects(), history: [:], bodyweightKg: 84, enduranceScore: 50, sessionIndexInWeek: 0)
    }

    var paired: Mesocycle { ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 30))) }

    @Test func shortDaysPairByDefault() {
        #expect(paired.days.contains { $0.strengthSlots.contains { $0.supersetGroup != nil } })
    }

    @Test func offNeverPairs() {
        let input = Fixture.input(Fixture.profile(days: 4, minutes: 30), settings: off)
        let m = ProgramGenerator.generate(input)
        #expect(m.days.allSatisfy { $0.strengthSlots.allSatisfy { $0.supersetGroup == nil } })
        let refit = ProgramGenerator.refit(m.days[0], minutes: 30, input: input)
        #expect(refit.strengthSlots.allSatisfy { $0.supersetGroup == nil })
    }

    @Test func thePlannerUnpairsAStoredPair() throws {
        let paired = paired
        let day = try #require(paired.days.first { $0.strengthSlots.contains { $0.supersetGroup != nil } })
        #expect(SessionPlanner.plan(day, of: paired, on: Fixture.start, context: context(pairs: true)).items.contains { $0.supersetGroup != nil })
        #expect(SessionPlanner.plan(day, of: paired, on: Fixture.start, context: context(pairs: false)).items.allSatisfy { $0.supersetGroup == nil })
    }

    @Test func replanAsksOnlyWhileOffAndPaired() {
        let paired = paired
        let unpaired = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 60)))
        let schedule30 = TrainingSchedule(daysPerWeek: 4, minutesPerSession: 30)
        let schedule60 = TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60)
        #expect(Replan.drift(paired, block: paired.block, schedule: schedule30, phases: [], settings: off) == [.supersets(minutes: 30)])
        #expect(Replan.drift(paired, block: paired.block, schedule: schedule30, phases: [], settings: LiftSettings()).isEmpty)
        #expect(Replan.drift(unpaired, block: unpaired.block, schedule: schedule60, phases: [], settings: off).isEmpty)
        #expect(PlanDrift.supersets(minutes: 30).text == "Your 30-minute days pair lifts as supersets, and supersets are now off.")
    }

    @Test func screensCanHideThePairs() throws {
        let day = try #require(paired.days.first { $0.strengthSlots.contains { $0.supersetGroup != nil } })
        #expect(day.showingSupersets(false).strengthSlots.allSatisfy { $0.supersetGroup == nil })
        #expect(day.showingSupersets(true) == day)
    }
}
