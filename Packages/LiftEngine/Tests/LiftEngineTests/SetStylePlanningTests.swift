import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Rest-pause and drop sets in the plan: where the hard week puts them, what they do to the time,
/// and that the volume stays what it was.
@Suite("Set styles in today's plan")
struct SetStylePlanningTests {
    /// A day with an accessory the rule styles that has two sets or more in week 4, planned on `date`.
    func plan(
        experience: TrainingExperience = .intermediate, settings: LiftSettings = LiftSettings(), on date: (Mesocycle) -> Day
    ) throws -> SessionPlan {
        let profile = Fixture.profile(experience: experience)
        var input = Fixture.input(profile, settings: settings)
        input.loadingWeeks = 4
        let mesocycle = ProgramGenerator.generate(input)
        let day = try #require(
            mesocycle.days.first { day in
                day.strengthSlots.contains {
                    $0.role == .accessory && SetStyles.style(for: Fixture.catalog.resolve($0.exerciseID)) != nil && $0.sets(week: 3) >= 2
                }
            })
        let history = Dictionary(
            grouping: mesocycle.days.flatMap(\.strengthSlots).map(\.exerciseID).map { id in
                (0..<2).map { _ in
                    LoggedSet(
                        exerciseID: id, date: Fixture.start.adding(days: -7).date(), kind: .working, loadKg: 40, reps: 10, rating: .orange)
                }
            }.flatMap { $0 }, by: \.exerciseID)
        let context = PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(profile.equipment, unit: .kg), profile: profile, settings: settings,
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: LifeModeEffects(), history: history,
            bodyweightKg: 84, enduranceScore: 50, sessionIndexInWeek: 1)
        return SessionPlanner.plan(day, of: mesocycle, on: date(mesocycle), context: context)
    }

    func hardWeek(experience: TrainingExperience = .intermediate, settings: LiftSettings = LiftSettings()) throws -> SessionPlan {
        try plan(experience: experience, settings: settings) { $0.block.start.adding(weeks: 3) }
    }

    func unstyled(_ plan: SessionPlan) -> Bool { plan.items.allSatisfy { $0.workSets.allSatisfy { $0.style == nil } } }

    @Test func aHardWeekStylesTheLatestAccessories() throws {
        let plan = try hardWeek()
        let styled = plan.items.filter { $0.workSets.contains { $0.style != nil } }
        #expect((1...2).contains(styled.count))
        for item in styled {
            #expect(item.block == .accessory)
            let exercise = Fixture.catalog.resolve(item.exerciseID)
            #expect(item.workSets.last?.style == SetStyles.style(for: exercise))
            #expect(item.workSets.last?.parts?.isEmpty == false)
            #expect(item.workSets.dropLast().allSatisfy { $0.style == nil })
            #expect(item.note?.contains("Week 4: ") == true)
        }
    }

    @Test func noStylesForANoviceOrWithTheSettingOff() throws {
        #expect(unstyled(try hardWeek(experience: .novice)))
        var off = LiftSettings()
        off.plansSetStyles = false
        #expect(unstyled(try hardWeek(settings: off)))
    }

    @Test func weekOneGetsNone() throws {
        #expect(unstyled(try plan { $0.block.start }))
    }

    @Test func aDeloadGetsNone() throws {
        // The generated block always has one; a plan on its first day.
        #expect(unstyled(try plan { $0.block.deloadRange?.start ?? $0.block.end }))
    }

    @Test func stylesShortenTheEstimateButNotTheUnderTimeNote() throws {
        var off = LiftSettings()
        off.plansSetStyles = false
        let on = try hardWeek()
        let straight = try hardWeek(settings: off)
        #expect(on.estimatedMinutes < straight.estimatedMinutes)
        let under = { (p: SessionPlan) in p.notes.contains { $0.hasPrefix("About ") } }
        #expect(under(on) == under(straight))
    }

    @Test func theVolumeStaysTheSame() throws {
        var off = LiftSettings()
        off.plansSetStyles = false
        let count = { (p: SessionPlan) in p.items.flatMap(\.workSets).map(\.volumeSets).reduce(0, +) }
        #expect(count(try hardWeek()) == count(try hardWeek(settings: off)))
    }
}
