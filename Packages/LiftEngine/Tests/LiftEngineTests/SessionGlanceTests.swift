import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the Lock Screen and Android's notification say about a session. Each number in a session here is another's, so a set or a lift
/// taken for the one in front of the person shows.
@Suite("A session at a glance")
struct SessionGlanceTests {
    private func glance(_ live: LiveSession, unit: WeightUnit = .kg) -> SessionGlance {
        SessionGlance(live, catalog: Fixture.catalog, unit: unit)
    }

    private func load(_ kg: Double, _ id: String, reps: Int, unit: WeightUnit = .kg) -> SetLineFacts {
        let basis = Fixture.catalog.resolve(id).loadBasis
        return SetLineFacts(amount: .load(LoadReading(kg: kg, unit: unit, basis: basis), reps: reps), parts: [])
    }

    /// Two warm-ups, three sets of work and two fast ones, no two alike.
    private func squat() -> LiveSession {
        DockSupport.session([
            DockSupport.item(
                "barbell-back-squat",
                [
                    DockSupport.set(.warmup, 40, 8), DockSupport.set(.warmup, 70, 4), DockSupport.set(.working, 102.5, 5),
                    DockSupport.set(.working, 100, 6), DockSupport.set(.working, 97.5, 7), DockSupport.set(.fast, 62.5, 3),
                    DockSupport.set(.fast, 65, 2),
                ])
        ])
    }

    /// The count is there: whether it's said is the words'.
    @Test func aWarmupSaysWarmupWithoutACount() throws {
        let glance = glance(squat())
        #expect(glance.exerciseID == "barbell-back-squat" && glance.name == Fixture.catalog.resolve("barbell-back-squat").name)
        #expect(glance.short == nil)
        guard case .set(let place, let style, let line) = glance.up else { throw Missing() }
        #expect(place.isWarmup && !place.isFast && style == nil)
        #expect(line == load(40, "barbell-back-squat", reps: 8))
    }

    @Test func aFastSetAndAWorkingSet() {
        var live = squat()
        var said: [SessionGlance.Up?] = []
        for index in live.items[0].sets.indices {
            said.append(glance(live).up)
            live.items[0].sets[index].skipped = true
        }
        let id = "barbell-back-squat"
        #expect(
            said == [
                .set(SetPosition(isWarmup: true, number: 1, count: 2), nil, load(40, id, reps: 8)),
                .set(SetPosition(isWarmup: true, number: 2, count: 2), nil, load(70, id, reps: 4)),
                .set(SetPosition(isWarmup: false, number: 1, count: 3), nil, load(102.5, id, reps: 5)),
                .set(SetPosition(isWarmup: false, number: 2, count: 3), nil, load(100, id, reps: 6)),
                .set(SetPosition(isWarmup: false, number: 3, count: 3), nil, load(97.5, id, reps: 7)),
                .set(SetPosition(isWarmup: false, isFast: true, number: 1, count: 2), nil, load(62.5, id, reps: 3)),
                .set(SetPosition(isWarmup: false, isFast: true, number: 2, count: 2), nil, load(65, id, reps: 2)),
            ])
    }

    @Test func aStyledSetIsItsFirstSetAlone() {
        var curl = DockSupport.session([DockSupport.curl(), DockSupport.pulldown()])
        for set in 0..<2 { curl.items[0].sets[set].skipped = true }
        #expect(glance(curl).up == .set(SetPosition(isWarmup: false, number: 2, count: 2), .dropSet, load(45, "seated-leg-curl", reps: 12)))
        curl.items[0].sets[2].skipped = true
        curl.items[1].sets[0].skipped = true
        // In pounds, where the gym is: the plan's numbers are kilograms.
        #expect(
            glance(curl, unit: .lb).up
                == .set(SetPosition(isWarmup: false, number: 2, count: 2), .restPause, load(60, "lat-pulldown", reps: 12, unit: .lb)))
    }

    /// A pair takes turns, so the first lift with sets left isn't the one that's up.
    @Test func aSupersetsPartner() {
        var live = DockSupport.session([
            DockSupport.item("cable-row", [DockSupport.set(.working, 60, 8), DockSupport.set(.working, 55, 9)], group: 1),
            DockSupport.item("db-bench-press", [DockSupport.set(.working, 24, 11), DockSupport.set(.working, 22, 12)], group: 1),
        ])
        live.items[0].sets[0].skipped = true
        let glance = glance(live)
        #expect(glance.exerciseID == "db-bench-press" && glance.name == Fixture.catalog.resolve("db-bench-press").name)
        #expect(glance.up == .set(SetPosition(isWarmup: false, number: 1, count: 2), nil, load(24, "db-bench-press", reps: 11)))
    }

    @Test func cardioHasItsWordsAndItsShortOnes() throws {
        var (live, index) = try CardioSwapTests().session()
        for item in live.items.indices where item != index { live.skip(item: item) }
        let glance = glance(live)
        #expect(glance.exerciseID == live.items[index].exerciseID)
        #expect(glance.up == .words("Level 8 until 120 floors") && glance.short == "Level 8")
        // Kept from before a piece had a plan: its minutes, and nothing about a set.
        live.items[index].plan.conditioning = nil
        live.items[index].plan.seconds = 900
        #expect(self.glance(live).up == .words("15 min") && self.glance(live).short == "15 min")
    }

    @Test func aMobilityTest() throws {
        var (live, _) = try CardioSwapTests().session()
        let index = try #require(live.items.firstIndex { $0.plan.role == .mobility })
        live.items[index].exerciseID = MobilityTest.kneeToWall.exerciseID
        for item in live.items.indices where item != index { live.skip(item: item) }
        let glance = glance(live)
        #expect(glance.exerciseID == MobilityTest.kneeToWall.exerciseID && glance.name == MobilityTest.kneeToWall.label)
        #expect(glance.up == .mobilityTest && glance.short == nil)
    }

    @Test func nothingLeft() {
        var live = DockSupport.session([DockSupport.curl(), DockSupport.pulldown()])
        live.skip(item: 1, now: DockSupport.at(60))
        #expect(glance(live).exerciseID == "seated-leg-curl")
        live.skip(item: 0, now: DockSupport.at(90))
        let glance = glance(live)
        #expect(glance.exerciseID == nil && glance.name == nil && glance.up == nil && glance.short == nil)
        // It's still there to be finished.
        #expect(glance.openUntil == DockSupport.at(90 + 6 * 3600))
    }

    /// Counted from the last thing done, not from the start or the last set, and just as long as the file is taken up again and an app goes on
    /// with the one it holds.
    @Test func openForSixHoursAfterTheLastThingDone() throws {
        var live = squat()
        #expect(glance(live).openUntil == DockSupport.at(6 * 3600))
        live.log(item: 0, set: 0, reps: 8, loadKg: 40, rating: nil, environment: DockSupport.environment, now: DockSupport.at(300))
        #expect(glance(live).openUntil == DockSupport.at(300 + 6 * 3600))
        live.endRest(now: DockSupport.at(420))
        let until = glance(live).openUntil
        #expect(until == DockSupport.at(420 + 6 * 3600))
        #expect(!live.isLeft(now: until.addingTimeInterval(-0.001)) && live.isLeft(now: until) && live.isLeft(now: until + 86_400))
        #expect(!live.isLeft(now: DockSupport.at(-86_400)), "by a clock that was set back")

        let url = FileManager.default.temporaryDirectory.appending(path: "glance-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try LiveSessionFile.write(live, to: url)
        guard case .open = LiveSessionFile.read(url, now: until.addingTimeInterval(-1)) else { throw Missing() }
        guard case .left = LiveSessionFile.read(url, now: until) else { throw Missing() }
    }

    private struct Missing: Error {}
}
