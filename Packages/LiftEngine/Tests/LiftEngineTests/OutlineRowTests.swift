import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the session's outline, beside the exercise on a wide window, says of each one.
@Suite("The session's outline")
struct OutlineRowTests {
    let catalog = Fixture.catalog

    func words(_ progress: ItemProgress) -> String {
        switch progress {
        case .skipped: "Skipped"
        case .conditioning(let line): line
        case .block(let block): block.label
        case .sets(let done, let count): "\(done) of \(count) \(count == 1 ? "set" : "sets")"
        }
    }

    func says(_ item: LiveItem, _ expected: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(words(ItemProgress.reached(item, distance: .km)) == expected, sourceLocation: sourceLocation)
        #expect(ItemProgress.of(item, distance: .km) == ItemProgress.reached(item, distance: .km), sourceLocation: sourceLocation)
    }

    @Test func saysWhatItemProgressSays() throws {
        // A warm-up before three work sets, and two fast sets after them, none of which count.
        var fast = FastSetsTests.live()
        says(fast.items[0], "0 of 3 sets")
        FastSetsTests.log(&fast, through: 0)
        says(fast.items[0], "0 of 3 sets")
        FastSetsTests.log(&fast, through: 4)
        says(fast.items[0], "3 of 3 sets")
        says(fast.items[1], "0 of 1 set")

        // A drop set is one of two, and a skipped set is done with.
        var curl = DockSupport.session([DockSupport.curl()])
        says(curl.items[0], "0 of 2 sets")
        curl.skipSet(item: 0, set: 1, now: DockSupport.start)
        says(curl.items[0], "1 of 2 sets")

        // Nothing but a warm-up is its block, and so is a mobility test, whose set isn't sets and reps.
        says(LiveItem(plan: DockSupport.item("seated-leg-curl", [DockSupport.set(.warmup, 25, 10)])), "Accessories")
        says(MobilityLoggingTests.session(.hip9090).items[1], "Mobility")

        // Cardio is what was asked, then what was done.
        var (cardio, index) = try CardioSwapTests().session()
        says(cardio.items[index], try #require(cardio.items[index].plan.conditioning?.summary))
        cardio.logConditioning(
            item: index, minutes: 25, averageHeartRate: 142, zoneMinutes: [:],
            result: CardioResult(numbers: CardioNumbers(intensity: 8, amount: 50), rating: .orange), now: DockSupport.at(1500))
        says(cardio.items[index], "Level 8 · 50 floors · 25 min")
    }

    /// The outline has a mark for a skipped exercise and still says how far it got, where the phone's list says "Skipped".
    @Test func aSkippedOneSaysHowFarItGot() {
        var live = FastSetsTests.live()
        FastSetsTests.log(&live, through: 2)
        live.skip(item: 0, now: DockSupport.at(600))
        #expect(ItemProgress.reached(live.items[0], distance: .km) == .sets(done: 2, of: 3))
        #expect(ItemProgress.of(live.items[0], distance: .km) == .skipped)
    }

    /// "Instead of Bench Press", under an exercise swapped in: what the plan had, however often it's swapped.
    @Test func saysWhatItReplaced() {
        var live = DockSupport.session([DockSupport.item("barbell-bench-press", [DockSupport.set(.working, 80, 6)], block: .main)])
        func instead() -> Exercise? { live.items[0].instead(catalog: catalog) }
        #expect(instead() == nil)
        live.swap(item: 0, to: catalog.resolve("db-bench-press"), environment: DockSupport.environment, now: DockSupport.start)
        #expect(instead()?.id == "barbell-bench-press")
        live.swap(item: 0, to: catalog.resolve("push-up"), environment: DockSupport.environment, now: DockSupport.start)
        #expect(instead()?.id == "barbell-bench-press" && live.items[0].exerciseID == "push-up")
    }
}
