import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The next block, built to look at beside this one before it's planned.
@Suite("The next block on offer")
struct OfferedBlockTests {
    /// The block's last day but one, when its follower is offered.
    static let today = Day(year: 2026, month: 11, day: 28)

    /// The last days of a block that ends on 29 November, with what the person says of their eating, or Stadig Macro does.
    func snapshot(
        waiting: Bool = false, today: Day = Self.today, says phase: SelfReportedPhase? = .bulking, nutrition: NutritionSummary? = nil
    ) -> LiftSnapshot {
        let profile = Fixture.profile()
        var snapshot = LiftSnapshot(
            profile: profile, settings: LiftSettings(id: LiftSettings.singletonID, selfReportedPhase: phase), gym: Gym.preset(.fullGym, unit: .kg),
            catalog: Fixture.catalog, mesocycles: [], nutrition: nutrition, analysis: nil, bodyweightKg: 80, today: today)
        var current = snapshot.generate(kind: .standard, start: Day(year: 2026, month: 11, day: 2))
        current.block.loadingWeeks = 3
        snapshot.mesocycles = [current]
        if waiting { snapshot.mesocycles.append(snapshot.generate(kind: .standard, start: Day(year: 2026, month: 12, day: 7))) }
        snapshot.analysis = Analyst.analyse(
            LiftState(
                profile: profile, settings: snapshot.settings, gym: snapshot.gym, catalog: snapshot.catalog, mesocycles: snapshot.mesocycles,
                bodyweightKg: 80, nutrition: nutrition, today: today, now: today.date()))
        return snapshot
    }

    @Test func offered() throws {
        let block = try #require(snapshot().offeredNextBlock(sessions: []))
        #expect(block.block.kind == .standard && block.phase.kind == SelfReportedPhase.bulking.phase.kind)
        #expect(block.block.start == Day(year: 2026, month: 11, day: 30), "the day after this one")
    }

    @Test func notBeforeItsTimeNorWithOneWaiting() {
        #expect(snapshot(today: Self.today.adding(days: -7)).offeredNextBlock(sessions: []) == nil)
        #expect(snapshot(waiting: true).offeredNextBlock(sessions: []) == nil)
        var unread = snapshot()
        unread.analysis = nil
        #expect(unread.offeredNextBlock(sessions: []) == nil)
    }

    /// Stadig Macro's word is over the person's own, and while it has none the block suits any phase.
    @Test func forThePhaseStadigMacroSays() throws {
        let deciding = NutritionSummary(phase: nil, maintenanceKcal: nil, days: [])
        let neutral = try #require(snapshot(nutrition: deciding).offeredNextBlock(sessions: []))
        #expect(neutral.block.kind == .neutral && neutral.phase == .assumedMaintenance)
        let cutting = NutritionSummary(phase: NutritionPhase(kind: .cut, source: .macroTrack), maintenanceKcal: 2600, days: [])
        let block = try #require(snapshot(nutrition: cutting).offeredNextBlock(sessions: []))
        #expect(block.block.kind == .standard && block.phase.kind == .cut)
        #expect(snapshot(says: nil, nutrition: cutting).offeredNextBlock(sessions: [])?.phase.kind == .cut, "nothing left to ask")
    }

    /// Whether you're cutting or bulking is the sheet's to ask, and a block built without knowing would be another one.
    @Test func thePhaseToAskFirst() {
        #expect(snapshot(says: nil).offeredNextBlock(sessions: []) == nil)
    }
}
