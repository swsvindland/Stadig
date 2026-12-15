import Foundation
import Testing

@testable import SystemCore

@Suite("Agility: tests with no tape measure")
struct AgilityTests {
    /// A Wednesday.
    static let today = Day(year: 2026, month: 12, day: 16)

    static func result(_ test: MobilityTest, _ value: Double, daysAgo: Int = 0, painful: Bool = false) -> MobilityResult {
        MobilityResult(test: test, day: today.adding(days: -daysAgo), value: value, painful: painful)
    }

    static func analyse(_ results: MobilityResult...) -> AgilityAnalysis { Agility.analyse(results, today: today) }

    // MARK: The tests

    @Test("six tests are offered, none of them measured with a tape")
    func theCurrentTests() {
        #expect(MobilityTest.current == [.hip9090, .deepSquatHold, .kneeToWallFist, .toeTouch, .overheadReach, .openBook])
        #expect(MobilityTest.current.allSatisfy { $0.measure != .centimetres && $0.replacement == nil })
        #expect(Set(MobilityTest.current.map(\.target)) == Set(MobilityTarget.allCases))
        #expect(MobilityTest.kneeToWall.replacement == .kneeToWallFist && MobilityTest.sitAndReach.replacement == .toeTouch)
        // Nothing is neither offered nor replaced.
        #expect(MobilityTest.allCases.allSatisfy { MobilityTest.current.contains($0) || $0.replacement != nil })
    }

    @Test("a retired test is for the same area as the one that replaced it")
    func replacementsKeepTheArea() {
        for test in MobilityTest.allCases { if let replacement = test.replacement { #expect(replacement.target == test.target) } }
    }

    @Test("every rated test has its own ratings, worst first, and the standard scores 100")
    func ratingsScore() {
        for test in MobilityTest.current where test.measure == .quality {
            #expect(test.ratings.count >= 4 && Set(test.ratings).count == test.ratings.count, "\(test)")
            #expect(test.score(0) == 0 && test.score(3) == 100, "\(test)")
            #expect(test.score(1) < test.score(2) && test.score(2) < 90, "\(test)")
        }
        #expect(MobilityTest.deepSquatHold.ratings.isEmpty)
    }

    @Test("toes are 100 on the toe touch, and palms flat counts no more")
    func toeTouchScore() {
        #expect(MobilityTest.toeTouch.ratings == ["Knees", "Shins", "Ankles", "Toes", "Palms flat"])
        #expect(MobilityTest.toeTouch.score(3) == 100 && MobilityTest.toeTouch.score(4) == 100)
    }

    @Test("a hold scores by its seconds, up to the minute")
    func holdScore() {
        #expect(MobilityTest.deepSquatHold.score(30) == 50)
        #expect(MobilityTest.deepSquatHold.score(60) == 100 && MobilityTest.deepSquatHold.score(95) == 100)
    }

    @Test("results from the centimetre tests still read and score")
    func oldResultsDecode() throws {
        for (name, value, score) in [("kneeToWall", 5.0, 50.0), ("sitAndReach", 5.0, 100.0)] {
            let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","test":"\#(name)","day":"2026-01-01","value":\#(value),"painful":false}"#
            let result = try JSONDecoder().decode(MobilityResult.self, from: Data(json.utf8))
            #expect(result.score == score)
        }
    }

    // MARK: What each test's score is

    @Test("a test's score is its best in the last 14 days, so a bad day doesn't drag it down")
    func theBestOfTwoWeeks() {
        let analysis = Self.analyse(Self.result(.deepSquatHold, 54, daysAgo: 13), Self.result(.deepSquatHold, 18, daysAgo: 0))
        #expect(analysis.score == 90)
        #expect(analysis.counted[.deepSquatHold]?.value == 54)
    }

    @Test("a real loss shows once the best is two weeks old")
    func aLossShowsWithinTwoWeeks() {
        let analysis = Self.analyse(Self.result(.deepSquatHold, 54, daysAgo: 14), Self.result(.deepSquatHold, 18, daysAgo: 2))
        #expect(analysis.score == 30)
    }

    @Test("with nothing that recent, the latest counts, however good an older one was")
    func elseTheLatest() {
        let analysis = Self.analyse(Self.result(.toeTouch, 3, daysAgo: 90), Self.result(.toeTouch, 1, daysAgo: 30))
        #expect(analysis.counted[.toeTouch]?.value == 1)
    }

    @Test("the newest of equally good results is the one shown")
    func equalBestsShowTheNewest() {
        let analysis = Self.analyse(Self.result(.hip9090, 2, daysAgo: 9), Self.result(.hip9090, 2, daysAgo: 1))
        #expect(analysis.counted[.hip9090]?.day == Self.today.adding(days: -1))
    }

    @Test("Agility is the average of the tests taken")
    func theAverage() {
        #expect(Self.analyse(Self.result(.deepSquatHold, 60), Self.result(.overheadReach, 0)).score == 50)
        #expect(Self.analyse().score == nil)
    }

    // MARK: The retired tests

    @Test("a centimetre result stands in until its replacement is taken")
    func retiredResultsStandIn() {
        let old = Self.result(.kneeToWall, 5, daysAgo: 60)
        let before = Self.analyse(old, Self.result(.deepSquatHold, 60))
        #expect(before.score == 75)
        #expect(before.counted[.kneeToWallFist] == old && before.counted[.kneeToWall] == nil)
        // The weak area comes from it, and the test to take for it is the new one.
        #expect(before.limiter == .ankles && before.limiterTest == .kneeToWallFist && before.nextTest == .kneeToWallFist)

        let after = Self.analyse(old, Self.result(.deepSquatHold, 60), Self.result(.kneeToWallFist, 3))
        #expect(after.score == 100 && after.limiter == nil)
    }

    @Test("even a better centimetre result from this week gives way to the new test")
    func theReplacementWins() {
        let analysis = Self.analyse(Self.result(.sitAndReach, 5, daysAgo: 3), Self.result(.toeTouch, 1, daysAgo: 0))
        #expect(analysis.counted[.toeTouch]?.test == .toeTouch)
    }

    // MARK: The upper back

    @Test("the upper back counts only once it has a result")
    func theUpperBackJoins() {
        let before = Self.analyse(Self.result(.deepSquatHold, 60), Self.result(.hip9090, 3))
        #expect(before.score == 100)
        let after = Self.analyse(Self.result(.deepSquatHold, 60), Self.result(.hip9090, 3), Self.result(.openBook, 0))
        #expect(after.score.map { Int($0.rounded()) } == 67)
        #expect(after.limiter == .thoracicSpine && after.nextTest == .openBook)
    }

    // MARK: The weak area, and the cycle

    @Test("the weak area is the lowest under 90, by its best of two weeks")
    func theWeakArea() {
        let analysis = Self.analyse(
            Self.result(.hip9090, 0, daysAgo: 1), Self.result(.hip9090, 3, daysAgo: 5), Self.result(.overheadReach, 2))
        #expect(analysis.limiter == .shoulders && analysis.limiterTest == .overheadReach && analysis.nextTest == .overheadReach)
    }

    /// Every area at its standard, measured on the days given.
    static func allClean(hips: Int, squat: Int, ankles: Int, hamstrings: Int, shoulders: Int, upperBack: Int) -> [MobilityResult] {
        [
            result(.hip9090, 3, daysAgo: hips), result(.deepSquatHold, 60, daysAgo: squat), result(.kneeToWallFist, 3, daysAgo: ankles),
            result(.toeTouch, 3, daysAgo: hamstrings), result(.overheadReach, 3, daysAgo: shoulders),
            result(.openBook, 3, daysAgo: upperBack),
        ]
    }

    @Test("with nothing under 90, the area measured longest ago is next")
    func theCycle() {
        func next(_ results: [MobilityResult]) -> MobilityTest? {
            let analysis = Agility.analyse(results, today: Self.today)
            #expect(analysis.limiter == nil && analysis.limiterTest == nil)
            return analysis.nextTest
        }
        #expect(next(Self.allClean(hips: 2, squat: 8, ankles: 3, hamstrings: 9, shoulders: 4, upperBack: 5)) == .toeTouch)
        // The hips count as measured by either of their tests, and it's the older of the two that's due.
        #expect(next(Self.allClean(hips: 5, squat: 9, ankles: 3, hamstrings: 2, shoulders: 4, upperBack: 1)) == .deepSquatHold)
        // On a tie, the first in order.
        #expect(next(Self.allClean(hips: 1, squat: 1, ankles: 4, hamstrings: 4, shoulders: 4, upperBack: 4)) == .kneeToWallFist)
    }

    @Test("an area never measured comes first, and with no results at all it's the hips")
    func neverMeasuredComesFirst() {
        #expect(Self.analyse().nextTest == .hip9090)
        let clean = Self.allClean(hips: 2, squat: 2, ankles: 30, hamstrings: 9, shoulders: 4, upperBack: 5).dropLast()
        #expect(Agility.analyse(Array(clean), today: Self.today).nextTest == .openBook)
    }

    @Test("after the weak area come the others, longest ago first, for a day an injury rules one out")
    func theOrderBehindTheWeakArea() {
        var results = Self.allClean(hips: 2, squat: 2, ankles: 3, hamstrings: 9, shoulders: 4, upperBack: 5)
        #expect(Agility.analyse(results, today: Self.today).testOrder.map(\.target) == [.hamstrings, .thoracicSpine, .shoulders, .ankles, .hips])
        results.append(Self.result(.kneeToWallFist, 1, daysAgo: 1))
        results.removeAll { $0.test == .kneeToWallFist && $0.value == 3 }
        #expect(
            Agility.analyse(results, today: Self.today).testOrder == [.kneeToWallFist, .toeTouch, .openBook, .overheadReach, .hip9090])
    }

    @Test("taking the test due each session goes round every area")
    func aCycleVisitsEveryArea() {
        var results: [MobilityResult] = []
        var visited: [MobilityTarget] = []
        for session in 0..<10 {
            let day = Self.today.adding(days: session * 2)
            guard let test = Agility.analyse(results, today: day).nextTest else {
                Issue.record("no test on session \(session)")
                return
            }
            visited.append(test.target)
            results.append(MobilityResult(test: test, day: day, value: test.measure == .seconds ? 60 : 3))
        }
        #expect(Array(visited.prefix(5)) == [.hips, .ankles, .hamstrings, .shoulders, .thoracicSpine])
        #expect(Array(visited.suffix(5)) == Array(visited.prefix(5)))
        #expect(Set(results.map(\.test)) == Set(MobilityTest.current))
    }

    // MARK: Pain, and getting worse

    @Test("a test that hurt last time goes to a physio, and no session asks for it again")
    func aPainfulTestIsntAskedFor() {
        let analysis = Self.analyse(Self.result(.overheadReach, 0, daysAgo: 1, painful: true), Self.result(.hip9090, 2))
        #expect(analysis.seePhysio == [.overheadReach])
        #expect(analysis.limiter == .hips)
        // The hips' other test isn't asked for either, nor are the hips worked on: the area hurts.
        let hurtHips = Self.analyse(Self.result(.hip9090, 1, daysAgo: 1, painful: true), Self.result(.deepSquatHold, 20, daysAgo: 1))
        #expect(hurtHips.limiter == nil && hurtHips.nextTest == .kneeToWallFist)
        #expect(!hurtHips.testOrder.contains { $0.target == .hips })
    }

    @Test("pain is over once a later result has none")
    func painClears() {
        let analysis = Self.analyse(Self.result(.overheadReach, 1, daysAgo: 8, painful: true), Self.result(.overheadReach, 1, daysAgo: 1))
        #expect(analysis.seePhysio.isEmpty && analysis.limiter == .shoulders)
    }

    @Test("three weeks' bests each worse than the last is a physio's question")
    func gettingWorseByTheWeek() {
        // Wednesday today, so the last three whole weeks ended 3, 10 and 17 days ago.
        let worse = Self.analyse(
            Self.result(.deepSquatHold, 50, daysAgo: 20), Self.result(.deepSquatHold, 40, daysAgo: 12), Self.result(.deepSquatHold, 30, daysAgo: 4))
        #expect(worse.seePhysio == [.deepSquatHold])
    }

    @Test("day-to-day noise isn't: three results down in a row inside a week or two say nothing")
    func noiseIsntGettingWorse() {
        let sameWeek = Self.analyse(
            Self.result(.deepSquatHold, 50, daysAgo: 9), Self.result(.deepSquatHold, 40, daysAgo: 8), Self.result(.deepSquatHold, 30, daysAgo: 7))
        #expect(sameWeek.seePhysio.isEmpty)
        // Each week ends low, but its best holds.
        let goodDays = Self.analyse(
            Self.result(.deepSquatHold, 50, daysAgo: 20), Self.result(.deepSquatHold, 50, daysAgo: 12), Self.result(.deepSquatHold, 20, daysAgo: 11),
            Self.result(.deepSquatHold, 50, daysAgo: 5), Self.result(.deepSquatHold, 10, daysAgo: 4))
        #expect(goodDays.seePhysio.isEmpty)
    }

    @Test("a week still running isn't judged until its Sunday")
    func thisWeekIsntOver() {
        let results = [
            Self.result(.deepSquatHold, 50, daysAgo: 16), Self.result(.deepSquatHold, 40, daysAgo: 9), Self.result(.deepSquatHold, 30, daysAgo: 1),
        ]
        #expect(Agility.analyse(results, today: Self.today).seePhysio.isEmpty)
        #expect(Agility.analyse(results, today: Self.today.endOfWeek).seePhysio == [.deepSquatHold])
    }

    @Test("a retired test's pain stands until the new one is taken")
    func retiredPainStands() {
        let old = Self.result(.kneeToWall, 5, daysAgo: 30, painful: true)
        #expect(Self.analyse(old).seePhysio == [.kneeToWallFist])
        #expect(Self.analyse(old, Self.result(.kneeToWallFist, 2)).seePhysio.isEmpty)
    }
}
