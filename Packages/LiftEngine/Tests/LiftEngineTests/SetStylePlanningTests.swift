import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Rest-pause and drop sets in the plan: where the hard week puts them, what they do to the time,
/// and that the volume stays what it was.
@Suite("Set styles in today's plan")
struct SetStylePlanningTests {
    func hardWeek(experience: TrainingExperience = .intermediate, settings: LiftSettings = LiftSettings()) throws -> SessionPlan {
        try StyledDay(experience: experience, settings: settings).hardWeek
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

    @Test func theLatestQualifyingSlotsGetTheStyles() throws {
        var fixture = try StyledDay()
        let cap = FailurePolicy.capPerSession(experience: .intermediate, assessment: false)
        let qualifying = { (day: PlannedDay) in
            day.inSessionOrder(offeringMobility: true).blocks.filter { $0.kind == .accessory }.flatMap(\.slots).filter {
                $0.role == .accessory && SetStyles.style(for: Fixture.catalog.resolve($0.exerciseID)) != nil && $0.sets(week: 3) >= 2
            }.map(\.id)
        }
        // A day with more lifts the rule would style than the cap allows.
        fixture.day = try #require(fixture.mesocycle.days.first { qualifying($0).count > cap })
        let styled = fixture.hardWeek.items.filter { $0.workSets.contains { $0.style != nil } }.compactMap(\.slotID)
        #expect(styled == Array(qualifying(fixture.day).suffix(cap)))
    }

    @Test func weekOneGetsNone() throws {
        let fixture = try StyledDay()
        #expect(unstyled(fixture.plan(on: fixture.mesocycle.block.start)))
    }

    @Test func aDeloadGetsNone() throws {
        // The generated block always has one; a plan on its first day.
        let fixture = try StyledDay()
        #expect(unstyled(fixture.plan(on: try #require(fixture.mesocycle.block.deloadRange).start)))
    }

    @Test func stylesShortenTheEstimateButNotTheUnderTimeNote() throws {
        // Four evenings of BJJ leave a 90-minute day well short of its time (with no mobility block to
        // fill it), so the note is there to judge.
        let bjj = RecurringActivity(activity: .bjj, weekdays: [.monday, .tuesday, .thursday, .saturday], minutes: 90, intensity: 8)
        var settings = LiftSettings()
        settings.offersMobility = false
        var off = settings
        off.plansSetStyles = false
        let on = try StyledDay(settings: settings, minutes: 90, recurring: [bjj]).hardWeek
        let straight = try StyledDay(settings: off, minutes: 90, recurring: [bjj]).hardWeek
        #expect(on.estimatedMinutes < straight.estimatedMinutes)
        // Judged as if the sets were straight: the same minutes, not the styled day's fewer.
        let under = { (p: SessionPlan) in p.notes.first { $0.hasPrefix("About ") } }
        let note = try #require(under(straight))
        #expect(note.hasPrefix("About \(straight.estimatedMinutes) minutes today"))
        #expect(under(on) == note)
    }

    @Test func theVolumeStaysTheSame() throws {
        var off = LiftSettings()
        off.plansSetStyles = false
        let count = { (p: SessionPlan) in p.items.flatMap(\.workSets).map(\.volumeSets).reduce(0, +) }
        #expect(count(try hardWeek()) == count(try hardWeek(settings: off)))
    }
}
