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

    // MARK: A stored day

    @Test func aShownDayDropsPairsWithSupersetsOff() throws {
        var snapshot = snapshot(analysed: true, profile: Fixture.profile(minutes: 30))
        let block = snapshot.generate(kind: .standard, start: today)
        let day = try #require(block.days.first { $0.strengthSlots.contains { $0.supersetGroup != nil } })
        let on = snapshot.shown(day, minutes: 30)
        #expect(on == snapshot.inSessionOrder(day, minutes: 30), "as its session runs")
        #expect(on.slots.contains { $0.supersetGroup != nil })

        snapshot.settings.pairsSupersets = false
        let off = snapshot.shown(day, minutes: 30)
        #expect(off.slots.allSatisfy { $0.supersetGroup == nil })
        #expect(off.slots.map(\.id) == on.slots.map(\.id) && off.blocks.map(\.minutes) == on.blocks.map(\.minutes))
    }

    @Test func aSwapListLeavesOutWhatsSetAside() throws {
        var snapshot = snapshot(analysed: true)
        let before = snapshot.swapCandidates(for: "barbell-bench-press")
        #expect(before.count == 20 && !before.contains { $0.id == "barbell-bench-press" })
        #expect(snapshot.swapCandidates(for: "barbell-bench-press", limit: 3) == Array(before.prefix(3)))

        let first = try #require(before.first)
        snapshot.settings.avoid = [first.id]
        let after = snapshot.swapCandidates(for: "barbell-bench-press")
        #expect(!after.contains { $0.id == first.id })
        #expect(Array(after.prefix(3)) == Array(before.dropFirst().prefix(3)), "the next best leads")
    }

    @Test func aDaysLinesSayItsStylesAndItsFastSets() throws {
        let styled = try StyledDay()
        var day = styled.day
        let main = try #require(day.strengthSlots.first { $0.role == .main })
        for b in day.blocks.indices {
            for s in day.blocks[b].slots.indices where day.blocks[b].slots[s].id == main.id { day.blocks[b].slots[s].fastSets = 2 }
        }
        var snapshot = snapshot(analysed: true)
        snapshot.analysis?.history = styled.context.history

        let styles = snapshot.slotStyles(for: day, of: styled.mesocycle)
        let accessory = try #require(day.strengthSlots.first { styles[$0.id]?[3] != nil }, "week 4 ends an accessory in a style")
        #expect(styles[main.id] == nil, "a main lift is never styled")
        let said = snapshot.styleLines(for: day, of: styled.mesocycle)
        #expect(said[accessory.id]?.hasPrefix("Week") == true && said[main.id] == nil)
        let lines = snapshot.setLines(for: day, of: styled.mesocycle)
        #expect(lines[accessory.id] == said[accessory.id] && lines[main.id] == "Then 2 fast sets of 3")

        // Nothing analysed: no history to style by, and the fast sets are the slot's own.
        snapshot.analysis = nil
        #expect(snapshot.slotStyles(for: day, of: styled.mesocycle).isEmpty && snapshot.styleLines(for: day, of: styled.mesocycle).isEmpty)
        #expect(snapshot.setLines(for: day, of: styled.mesocycle) == [main.id: "Then 2 fast sets of 3"])
    }
}
