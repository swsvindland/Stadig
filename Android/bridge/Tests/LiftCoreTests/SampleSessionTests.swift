import ExerciseLibrary
import Testing

@testable import LiftCore

@Suite("Sample session")
struct SampleSessionTests {
    /// 10 December 2025, 21:53 in Oslo: the instant both these tests and the Android ones start from.
    static let start: Int64 = 1_765_400_000_000
    static let zone = "Europe/Oslo"

    /// Every set's prompt, from the first to the last, logging each with one rating a minute and a half
    /// after the one before. SampleSessionBridgeTest runs the same loop on Android.
    static func run(_ session: SampleSession, rating: String) throws -> [SetPrompt] {
        var prompts: [SetPrompt] = []
        var prompt = session.current()
        var calls: Int64 = 0
        while let shown = prompt, calls < 200 {
            prompts.append(shown)
            calls += 1
            prompt = try session.log(rating: rating, nowMillis: start + calls * 90_000)
        }
        return prompts
    }

    @Test func runsToCompletion() throws {
        let session = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
        #expect(!session.title.isEmpty)
        #expect(!session.isComplete)
        let prompts = try Self.run(session, rating: "green")
        #expect(session.isComplete)
        #expect(session.current() == nil)
        #expect(prompts.count < 200)
        #expect(prompts.allSatisfy { !$0.exerciseName.isEmpty && $0.targetReps > 0 })
        #expect(prompts.allSatisfy { $0.setNumber >= 1 && $0.setNumber <= $0.setCount })
        #expect(session.setsDone == session.setsTotal)
        #expect(Int(session.setsTotal) == prompts.count)
        // A novice's first day finds its weights: each lift's warm-ups have a load, its first work set none
        // until one is logged, and the sets after it the weight that set found; the cardio and mobility after
        // the lifts have none. SampleSessionBridgeTest expects the same two counts on Android.
        #expect(prompts.filter { $0.loadKg == nil }.count == 15)
        #expect(prompts.filter { $0.loadKg != nil }.count == 12)
        #expect(prompts.first?.isWarmup == true && prompts.first?.loadKg == 20)
    }

    @Test func sameInputsGiveTheSamePrompts() throws {
        let first = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
        let second = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
        #expect(first.current() != nil)
        #expect(first.current() == second.current())
        #expect(first.title == second.title)
        let next = try first.log(rating: "orange", nowMillis: Self.start + 90_000)
        #expect(try second.log(rating: "orange", nowMillis: Self.start + 90_000) == next)
        #expect(first.setsDone == 1 && second.setsDone == 1)
    }

    @Test func unknownRatingThrows() throws {
        let session = try SampleSession(startMillis: Self.start, timeZoneID: Self.zone)
        let before = session.current()
        #expect(throws: LiftCoreError.unknownRating("purple")) {
            try session.log(rating: "purple", nowMillis: Self.start + 90_000)
        }
        #expect(session.current() == before)
        #expect(session.setsDone == 0)
    }

    /// The copy of library.json built into LiftCore, which Android reads in place of ExerciseLibrary's bundle,
    /// is the library itself.
    @Test func builtInLibraryIsTheBundledOne() {
        #expect(!SampleData.library.isEmpty)
        #expect(SampleData.library == ExerciseLibrary.bundled)
    }

    @Test func unknownTimeZoneThrows() {
        #expect(throws: LiftCoreError.unknownTimeZone("Mars/Base")) {
            try SampleSession(startMillis: Self.start, timeZoneID: "Mars/Base")
        }
    }
}
