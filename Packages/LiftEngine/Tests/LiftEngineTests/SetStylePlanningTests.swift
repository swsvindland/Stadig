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
        var fixture = try StyledDay(days: 6)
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

    @Test("A lift only ever warmed up has no weight to style, so it gets no style or Why?, and an earlier one takes the style")
    func warmUpsAloneAreNoHistory() throws {
        var fixture = try StyledDay(days: 6)
        let cap = FailurePolicy.capPerSession(experience: .intermediate, assessment: false)
        let qualifying = { (day: PlannedDay) in
            day.inSessionOrder(offeringMobility: true).blocks.filter { $0.kind == .accessory }.flatMap(\.slots).filter {
                $0.role == .accessory && SetStyles.style(for: Fixture.catalog.resolve($0.exerciseID)) != nil && $0.sets(week: 3) >= 2
            }
        }
        fixture.day = try #require(fixture.mesocycle.days.first { qualifying($0).count > cap })
        let slots = qualifying(fixture.day)
        let latest = try #require(slots.last)
        // Warmed up last week and then skipped or swapped away: no work set to anchor a weight on.
        fixture.context.history[latest.exerciseID] = (0..<2).map { _ in
            LoggedSet(
                exerciseID: latest.exerciseID, date: Fixture.start.adding(days: -7).date(), kind: .warmup, loadKg: 20, reps: 10,
                rating: nil)
        }
        let plan = fixture.hardWeek
        let item = try #require(plan.items.first { $0.slotID == latest.id })
        #expect(item.workSets.allSatisfy { $0.style == nil })
        #expect(item.note?.contains("Week 4: ") != true)
        // Its place in the cap goes to the qualifying lift before it.
        let styled = plan.items.filter { $0.workSets.contains { $0.style != nil } }.compactMap(\.slotID)
        #expect(styled == Array(slots.dropLast().map(\.id).suffix(cap)))
        // The Plan screens ask the same rule, so they agree.
        let byWeek = SetStyles.byWeek(
            fixture.day, of: fixture.mesocycle, catalog: Fixture.catalog, experience: .intermediate, settings: LiftSettings(),
            history: fixture.context.history)
        #expect(byWeek[latest.id]?[3] == nil)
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
        // A 45-minute block's day planned against an hour is well short of its time (with no mobility
        // block to fill it), so the note is there to judge.
        var settings = LiftSettings()
        settings.offersMobility = false
        var off = settings
        off.plansSetStyles = false
        func hardWeek(_ settings: LiftSettings) throws -> SessionPlan {
            var fixture = try StyledDay(settings: settings, minutes: 45)
            fixture.mesocycle.minutesPerSession = 60
            return fixture.hardWeek
        }
        let on = try hardWeek(settings)
        let straight = try hardWeek(off)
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

    @Test("A set the week's questions earned goes on first, and the styled set stands for the last two with it")
    func anEarnedSetBeforeTheStyle() throws {
        var fixture = try StyledDay()
        let hard = fixture.mesocycle.block.start.adding(weeks: 3)
        // Room for the extra set, so the time doesn't take it back.
        let plan = { (fixture: StyledDay) in
            SessionPlanner.plan(fixture.day, of: fixture.mesocycle, on: hard, context: fixture.context, budgetMinutes: 240)
        }
        let volume = { (item: PlannedItem) in item.workSets.reduce(0) { $0 + $1.volumeSets } }
        let base = plan(fixture)
        let styled = try #require(
            base.items.first { item in
                item.workSets.last?.style != nil
                    && fixture.day.slots.first { $0.id == item.slotID }.map { $0.sets(week: 3) < VolumeSteps.accessoryCap } == true
            })
        let name = Fixture.catalog.resolve(styled.exerciseID).name

        // Stalled, so the one step goes to it: a set more, and still one styled set at the end.
        fixture.context.volumeSteps = 1
        fixture.context.stalled = [styled.exerciseID]
        let more = plan(fixture)
        let after = try #require(more.items.first { $0.slotID == styled.slotID })
        #expect(volume(after) == volume(styled) + 1)
        #expect(after.workSets.count == styled.workSets.count + 1)
        #expect(after.workSets.last?.style == styled.workSets.last?.style && after.workSets.dropLast().allSatisfy { $0.style == nil })
        #expect(more.notes.contains("One more set on \(name): you've been recovering well."))
        #expect(after.note?.contains("Week 4: ") == true)

        // A slot of one set, which the rule passes over, is styled once it earns a second.
        var single = fixture
        let index = try #require(single.day.blocks.firstIndex { $0.slots.contains { $0.id == styled.slotID } })
        let slot = try #require(single.day.blocks[index].slots.firstIndex { $0.id == styled.slotID })
        single.day.blocks[index].slots[slot].sets = [1]
        single.context.volumeSteps = 0
        let one = try #require(plan(single).items.first { $0.slotID == styled.slotID })
        #expect(one.workSets.count == 1 && one.workSets[0].style == nil)
        single.context.volumeSteps = 1
        let two = try #require(plan(single).items.first { $0.slotID == styled.slotID })
        #expect(two.workSets.count == 1 && two.workSets[0].style == styled.workSets.last?.style && volume(two) == 2)
    }
}
