import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a cardio piece asks for next. The lifter here climbs 8 floors a minute at level 8 and a tenth of
/// that more for each level above it, so 120 floors at level 8 is 15 minutes.
@Suite("Cardio progression")
struct CardioProgressionTests {
    static let stairs = "stairmaster-zone-2"

    func numbers(_ intensity: Double, _ amount: Double) -> CardioNumbers { CardioNumbers(intensity: intensity, amount: amount) }

    /// "Level 8, 120 floors, just right", in the time that takes unless another is said.
    func log(
        _ level: Double, _ floors: Double, _ rating: SetRating?, asked: CardioNumbers? = nil, minutes: Double? = nil, counts: Bool = true
    ) -> ConditioningLog {
        log(Self.stairs, level, floors, rating, asked: asked, minutes: minutes ?? floors / (0.8 * (level + 2)), counts: counts)
    }

    func log(
        _ id: String, _ intensity: Double, _ amount: Double, _ rating: SetRating?, asked: CardioNumbers? = nil, minutes: Double,
        setting: Double? = nil, counts: Bool = true
    ) -> ConditioningLog {
        ConditioningLog(
            exerciseID: id, minutes: Int(minutes.rounded()), zone: 2, numbers: numbers(intensity, amount), setting: setting, rating: rating,
            seconds: Int((minutes * 60).rounded()), asked: asked, counts: counts)
    }

    /// A piece marked done, and nothing more said about it.
    func noNumbers(minutes: Int = 20) -> ConditioningLog { ConditioningLog(exerciseID: Self.stairs, minutes: minutes, zone: 2) }

    func plan(
        _ id: String = stairs, after logs: [ConditioningLog], window: ClosedRange<Int> = 10...20, slice: Int? = nil, easy: Bool = false,
        distance: DistanceUnit = .km
    ) -> ConditioningPlan {
        CardioProgression.plan(
            for: ExerciseLibrary.byID[id]!, slice: slice ?? window.upperBound, window: window, easy: easy, logs: logs, distance: distance)
    }

    func next(
        _ id: String = stairs, after logs: [ConditioningLog], window: ClosedRange<Int> = 10...20, slice: Int? = nil, easy: Bool = false,
        distance: DistanceUnit = .km
    ) -> CardioNumbers? {
        plan(id, after: logs, window: window, slice: slice, easy: easy, distance: distance).target?.numbers
    }

    @Test func theFirstTimeAsksForABaseline() {
        for logs in [[], [noNumbers()]] {
            let first = plan(after: logs)
            #expect(first.target?.kind == .baseline && first.target?.numbers == nil)
            #expect(first.target?.intensity == nil && first.target?.amount == nil)
            #expect(first.minutes == 20)
            #expect(first.style == .steady && first.zones == 2...2)
        }
        // There's nothing yet for an easy week to disturb, so it counts there too, and is short.
        let easy = plan(after: [], easy: true)
        #expect(easy.target?.kind == .baseline && easy.target?.counts == true)
        #expect(easy.minutes == 10)
    }

    @Test func aPieceWithNothingToMeasureIsForTheTime() {
        var plain = ExerciseLibrary.byID[Self.stairs]!
        plain.conditioning?.progression = nil
        let plan = CardioProgression.plan(for: plain, slice: 14, window: 10...20, easy: false, logs: [log(8, 120, .orange)], distance: .km)
        #expect(plan.target == nil && plan.minutes == 14)
    }

    @Test func justRightAddsAStep() {
        #expect(next(after: [log(8, 120, .orange, asked: numbers(8, 120))]) == numbers(8, 130))
        #expect(next(after: [log(8, 120, .orange)]) == numbers(8, 130))
        #expect(plan(after: [log(8, 120, .orange)]).minutes == 16)
        #expect(plan(after: [log(8, 120, .orange)]).target?.kind == .progress)
    }

    @Test func easyAddsTwo() {
        #expect(next(after: [log(8, 120, .green, asked: numbers(8, 120))]) == numbers(8, 140))
    }

    @Test func didntFinishHolds() {
        #expect(next(after: [log(8, 90, .red, asked: numbers(8, 120))]) == numbers(8, 120))
        // Stopping short holds however it felt.
        #expect(next(after: [log(8, 90, .green, asked: numbers(8, 120))]) == numbers(8, 120))
    }

    @Test func twiceAtTheSameTargetDropsAStep() {
        let miss = log(8, 90, .red, asked: numbers(8, 120))
        #expect(next(after: [miss, miss]) == numbers(8, 110))
        #expect(next(after: [miss, miss, log(8, 90, .red, asked: numbers(8, 110))]) == numbers(8, 110))
    }

    @Test func noRatingHoldsWhatWasAsked() {
        #expect(next(after: [log(8, 120, nil, asked: numbers(8, 120))]) == numbers(8, 120))
        #expect(next(after: [log(8, 120, nil)]) == numbers(8, 120))
    }

    @Test func aBaselineThatWasTooMuchAsksForWhatWasDone() {
        #expect(next(after: [log(8, 120, .red)]) == numbers(8, 120))
        // In round numbers, and never more than they managed.
        #expect(next(after: [log(8, 127, .red)]) == numbers(8, 120))
    }

    @Test func doingMoreCounts() {
        #expect(next(after: [log(8, 150, .orange, asked: numbers(8, 120))]) == numbers(8, 160))
    }

    @Test func doingMoreButNotFinishingHolds() {
        #expect(next(after: [log(8, 150, .red, asked: numbers(8, 120))]) == numbers(8, 120))
    }

    @Test func pastTheWindowTheLevelGoesUp() {
        // 170 floors is over 21 minutes, so level 9 from ten minutes' worth: 88 floors, to the nearest ten.
        #expect(next(after: [log(8, 160, .orange, asked: numbers(8, 160))]) == numbers(9, 90))
    }

    @Test func aHarderLevelYourselfCounts() {
        #expect(next(after: [log(9, 100, .orange, asked: numbers(8, 120))]) == numbers(9, 110))
        // Five minutes of it isn't the piece that was asked for.
        #expect(next(after: [log(9, 40, .orange, asked: numbers(8, 120))]) == numbers(8, 120))
        // Three of the treadmill's rounds are the window's bottom, at seven and a half minutes.
        let rounds = log("treadmill-intervals", 11.5, 3, .orange, asked: numbers(11, 4), minutes: 7.5)
        #expect(next("treadmill-intervals", after: [rounds], window: 8...12) == numbers(11.5, 4))
    }

    @Test func anEasierLevelTwiceIsTheirLevel() {
        let easier = log(7, 110, .orange, asked: numbers(8, 120))
        #expect(next(after: [easier]) == numbers(8, 120))
        #expect(next(after: [easier, easier]) == numbers(7, 120))
        // Not when even that was too much: then it's the target that comes down.
        #expect(next(after: [easier, log(7, 60, .red, asked: numbers(8, 120))]) == numbers(8, 110))
    }

    @Test func aPieceWithoutNumbersChangesNothing() {
        let miss = log(8, 90, .red, asked: numbers(8, 120))
        #expect(next(after: [log(8, 120, .orange), noNumbers()]) == numbers(8, 130))
        #expect(next(after: [miss, noNumbers(), miss]) == numbers(8, 110))
    }

    @Test func aRoundAddsUntilTheWindowIsFull() {
        let id = "stairmaster-intervals"
        let first = plan(id, after: [], window: 8...12)
        #expect(first.target?.kind == .baseline && first.target?.amount == 4 && first.target?.intensity == nil)
        #expect(first.minutes == 8 && first.style == .intervals && first.workSeconds == 60 && first.restSeconds == 60)

        // Three of the rower's four-minute rounds are nearest to ten minutes, and a ten-minute day has room for two.
        #expect(plan("rower-500m-repeats", after: []).target?.amount == 3)
        #expect(plan("rower-500m-repeats", after: [], slice: 10).target?.amount == 2)
        #expect(plan("rower-500m-repeats", after: [], slice: 3).target?.amount == 1)

        var logs = [log(id, 10, 4, .orange, minutes: 8, setting: 5)]
        for expected in [numbers(10, 5), numbers(10, 6), numbers(11, 4)] {
            let target = plan(id, after: logs, window: 8...12).target
            #expect(target?.numbers == expected)
            #expect(target?.setting == 5)
            logs.append(log(id, expected.intensity, expected.amount, .orange, asked: expected, minutes: expected.amount * 2))
        }
    }

    @Test func aWindowWithNoRoomForARoundGoesUpALevel() {
        // A block whose days all leave cardio nine minutes: a fifth round would take ten.
        let four = log("stairmaster-intervals", 10, 4, .orange, minutes: 8)
        #expect(next("stairmaster-intervals", after: [four], window: 8...9) == numbers(11, 4))
    }

    @Test func paceGetsFaster() {
        let row = log("rower-zone-2", 150, 4000, .orange, minutes: 20)
        #expect(next("rower-zone-2", after: [row]) == numbers(145, 2000))
    }

    @Test func anEasyWeekTakesTheBottomAndChangesNothing() {
        let logs = [log(8, 120, .orange)]
        let easy = plan(after: logs, easy: true)
        #expect(easy.target?.kind == .easy && easy.target?.counts == false)
        #expect(easy.target?.numbers == numbers(8, 80))
        #expect(easy.minutes == 10)
        #expect(next(after: logs + [log(8, 80, .green, asked: numbers(8, 80), counts: false)]) == numbers(8, 130))
        // The level they last did, not the new one they were about to try.
        #expect(next(after: [log(8, 160, .orange)], easy: true) == numbers(8, 80))
    }

    @Test func anEasyPieceFitsTheDay() {
        // Ten minutes at 3.6 floors a minute is nearest to 40, which takes eleven.
        let slow = plan(after: [log(4, 72, .orange, minutes: 20)], slice: 10, easy: true)
        #expect(slow.target?.numbers == numbers(4, 30) && slow.minutes == 8)
        // Three of the rower's rounds are twelve minutes.
        let rounds = log("rower-500m-repeats", 126, 4, .orange, minutes: 16)
        #expect(plan("rower-500m-repeats", after: [rounds], slice: 10, easy: true).target?.amount == 2)
        #expect(plan("rower-500m-repeats", after: [rounds], slice: 10, easy: true).minutes == 8)
        #expect(plan("rower-500m-repeats", after: [rounds], slice: 12, easy: true).target?.amount == 3)
    }

    @Test func aShortDayHoldsTheLevelForItsMinutes() {
        let logs = [log(8, 120, .orange)]
        let held = plan(after: logs, slice: 14)
        #expect(held.target?.kind == .held && held.target?.counts == false)
        #expect(held.target?.intensity == 8 && held.target?.amount == nil)
        #expect(held.minutes == 14)
        #expect(next(after: logs + [log(8, 112, .orange, counts: false)]) == numbers(8, 130))
    }

    @Test func aShortDaysRoundsAreTheOnesThatFit() {
        let logs = [log("stairmaster-intervals", 10, 5, .orange, minutes: 10)]
        let held = plan("stairmaster-intervals", after: logs, window: 8...12, slice: 9)
        #expect(held.target?.kind == .held && held.target?.numbers == numbers(10, 4))
        #expect(held.minutes == 8)
    }

    @Test func swappingMachinesUsesThatMachinesOwn() {
        let logs = [log("bike-zone-2", 10, 6000, .orange, minutes: 15), log(8, 120, .orange)]
        #expect(next("bike-zone-2", after: logs) == numbers(10, 6500))
        #expect(next(after: logs) == numbers(8, 130))
        #expect(plan("rower-zone-2", after: logs).target?.kind == .baseline)
    }

    @Test func tooHardALevelComesDown() {
        var logs = [log(8, 160, .orange)]
        logs += Array(repeating: log(9, 60, .red, asked: numbers(9, 90)), count: 2)
        #expect(next(after: logs) == numbers(9, 80))
        logs += Array(repeating: log(9, 60, .red, asked: numbers(9, 80)), count: 2)
        // Under seven minutes at level 9, so twice that at level 8 and not the twenty they once did there.
        #expect(next(after: logs) == numbers(8, 100))
        // Nearly there, and it's the piece they went up from.
        let nearly = [log(8, 110, .orange)] + Array(repeating: log(9, 79, .red, asked: numbers(9, 80)), count: 2)
        #expect(next(after: nearly) == numbers(8, 120))
        // Never under the window's bottom.
        let barely = [log(8, 160, .orange)] + Array(repeating: log(9, 20, .red, asked: numbers(9, 80)), count: 2)
        #expect(next(after: barely) == numbers(8, 80))
    }

    @Test func oneRoundTwiceMissedComesDownALevel() {
        // The window's bottom is one round of this, and there's nothing less to ask.
        let id = "rower-500m-repeats"
        let miss = log(id, 120, 1, .red, asked: numbers(120, 1), minutes: 4)
        #expect(next(id, after: [miss, miss], window: 5...9) == numbers(122, 1))
    }

    @Test func aLevelNeverFinishedStartsFromWhatTheyManage() {
        // A baseline picked far too high: they last under seven minutes at level 13. Twenty minutes at level 12 would be
        // weeks of misses, so it's the minutes they get to.
        var logs = [log(13, 90, .red)]
        logs += Array(repeating: log(13, 80, .red, asked: numbers(13, 90)), count: 2)
        #expect(next(after: logs) == numbers(12, 70))
    }

    @Test func missingByFarComesDownFaster() {
        // Back from a month off, they get to half of it. A step at a time would be five more misses.
        let miss = log(8, 80, .red, asked: numbers(8, 160))
        #expect(next(after: [log(8, 150, .orange), miss]) == numbers(8, 160))
        #expect(next(after: [log(8, 150, .orange), miss, miss]) == numbers(8, 100))
    }

    @Test func piecesCutShortDontGoUnderTheWindow() {
        let cut = log(8, 20, .red, asked: numbers(8, 150))
        #expect(next(after: [cut, cut]) == numbers(8, 80))
    }

    @Test func theTopLevelStays() {
        // 17.6 floors a minute: 352 in twenty.
        #expect(next(after: [log(20, 350, .orange, asked: numbers(20, 350))]) == numbers(20, 350))
    }

    @Test func theEasiestThereIsStays() {
        let miss = log(1, 10, .red, asked: numbers(1, 10))
        #expect(next(after: [miss, miss]) == numbers(1, 10))
    }

    @Test func aShorterSessionBringsTheTargetIntoItsWindow() {
        let logs = [log(8, 140, .orange), log(8, 100, .red, asked: numbers(8, 150))]
        let target = plan(after: logs, window: 8...12).target
        #expect(target?.kind == .progress && target?.counts == true)
        #expect(target?.numbers == numbers(8, 90))
        // What was asked of a longer session wasn't a slip: just short of it still asks for the same again, as much as fits.
        #expect(next(after: [log(8, 140, .orange), log(8, 140, .orange, asked: numbers(8, 150))], window: 8...12) == numbers(8, 90))
        let run = log("outdoor-run", 360, 3200, .orange, asked: numbers(360, 3300), minutes: 19.2)
        #expect(next("outdoor-run", after: [run], window: 8...12) == numbers(360, 2000))
        // And it goes on from there.
        #expect(next(after: logs + [log(8, 90, .orange, asked: numbers(8, 90))], window: 8...12) == numbers(9, 70))
    }

    @Test func aClockLeftRunningDoesntShrinkTheTarget() {
        let logs = [log(8, 100, .orange), log(8, 110, .orange), log(8, 120, .orange, minutes: 60)]
        #expect(next(after: logs) == numbers(8, 130))
        #expect(plan(after: logs).minutes == 16)
        // Nor with only one other piece at that level to go by, or none, or no other piece at all.
        #expect(next(after: [log(8, 110, .orange), log(8, 120, .orange, minutes: 45)]) == numbers(8, 130))
        // Nor does it make the next piece, properly timed, look like a slip.
        #expect(next(after: [log(8, 120, .orange, minutes: 60), log(8, 160, .orange)]) == numbers(9, 90))
        let newLevel = [log(8, 150, .orange), log(8, 160, .orange), log(9, 90, .orange, asked: numbers(9, 90), minutes: 31)]
        #expect(next(after: newLevel) == numbers(9, 100))
        #expect(plan(after: newLevel).minutes == 11)
        #expect(next(after: [noNumbers(), log(8, 150, .orange, minutes: 60)]) == numbers(9, 80))
    }

    @Test func aSlipInTheNumbersHeals() throws {
        // 500 floors typed for 50, and the next time they do what they can.
        var logs = [log(8, 500, .orange, asked: numbers(8, 50), minutes: 10)]
        let wrong = try #require(next(after: logs))
        logs.append(log(8, 55, .red, asked: wrong, minutes: 10))
        // It's back to what they did, in round numbers, and goes on from there.
        #expect(next(after: logs) == numbers(8, 50))
        logs.append(log(8, 50, .orange, asked: numbers(8, 50), minutes: 9))
        #expect(next(after: logs) == numbers(8, 60))
    }

    @Test func aRateThatWandersASecondDoesntMoveTheTarget() {
        // 160 floors took twenty minutes and a few seconds this time; it's still the twenty-minute piece it was.
        let logs = [log(8, 150, .orange), log(8, 155, .red, asked: numbers(8, 160), minutes: 19.6)]
        let target = plan(after: logs).target
        #expect(target?.numbers == numbers(8, 160) && target?.kind == .progress)
    }

    // MARK: Numbers that can't be right

    /// 8/100, 8/110 and 8/120 in their real time, then one more at level 8.
    func climbs(then floors: Double, minutes: Double) -> [ConditioningLog] {
        [100, 110, 120].map { log(8, $0, .orange) } + [log(8, floors, .orange, asked: numbers(8, 130), minutes: minutes)]
    }

    @Test(arguments: [500, 230]) func aSlipInTheAmountIsAPieceWithoutNumbers(typed: Double) {
        // For a real 130, with the clock to show it.
        let logs = climbs(then: typed, minutes: 16)
        #expect(next(after: logs) == numbers(8, 130))
        #expect(plan(after: logs).minutes == 16)
        // Nor is it a piece they've finished, when the level above turns out too hard.
        let miss = log(9, 79, .red, asked: numbers(9, 80))
        #expect(next(after: logs + [miss, miss]) == numbers(8, 130))
    }

    @Test func aLongClimbIsBelievedWhenTheClockAgrees() {
        // 230 floors in 28 minutes is more than was asked, and past the window: up a level.
        #expect(next(after: climbs(then: 230, minutes: 28)) == numbers(9, 90))
    }

    @Test func aSlipInADistanceIsJudgedByItsPace() {
        // 20 km typed for 2.
        let runs = [log("outdoor-run", 360, 2000, .orange, minutes: 12), log("outdoor-run", 360, 20000, .orange, minutes: 13)]
        #expect(next("outdoor-run", after: runs) == numbers(360, 2200))
    }

    @Test(arguments: [SetRating.orange, .red]) func aSlipsTargetGoesWithIt(rating: SetRating) throws {
        // 50 km typed for 5, which the next target was built on. Then they ride what they can.
        let id = "bike-zone-2"
        var rides = [log(id, 10, 10000, .orange, minutes: 20), log(id, 11, 50000, .orange, asked: numbers(11, 5000), minutes: 10)]
        let ride = try #require(next(id, after: rides))
        #expect(ride == numbers(11, 50500))
        rides.append(log(id, 11, 6000, rating, asked: ride, minutes: 12))
        #expect(next(id, after: rides) == numbers(11, rating == .red ? 6000 : 6500))

        var climbs = [log(8, 160, .orange), log(9, 300, .orange, asked: numbers(9, 90), minutes: 10)]
        climbs.append(log(9, 100, rating, asked: next(after: climbs)))
        #expect(next(after: climbs) == numbers(9, rating == .red ? 100 : 110))
        // The slip put right afterwards leaves the target it led to, and that goes too.
        climbs[1] = log(9, 90, .orange, asked: numbers(9, 90))
        #expect(next(after: climbs) == numbers(9, rating == .red ? 100 : 110))
    }

    @Test func onlyACountingPieceAtItsLevelCallsASlip() {
        // An easy ride or climb, and a held one with its clock left running, are no measure of a piece that counts.
        let climbed = log(8, 160, .orange)
        #expect(next(after: [climbed, log(8, 80, .green, minutes: 16, counts: false)]) == numbers(9, 90))
        let rode = log("bike-zone-2", 10, 9500, .orange, minutes: 19)
        let easy = log("bike-zone-2", 10, 3000, .green, minutes: 10, counts: false)
        #expect(next("bike-zone-2", after: [rode, easy]) == numbers(10, 10000))
        #expect(next(after: [log(8, 140, .orange), log(8, 112, .orange, minutes: 22, counts: false)]) == numbers(8, 150))
        // Nor is the first piece at another level: ten minutes of this one's clock were in the changing room.
        #expect(next(after: [climbed, log(9, 90, .orange, asked: numbers(9, 90), minutes: 20)]) == numbers(9, 100))
    }

    @Test func aClockTooShortToBeAPiecesCallsOnlyTheWildestASlip() {
        // Five kilometres in half an hour, with the clock started at the end of it.
        let run = log("outdoor-run", 360, 5000, .orange, minutes: 1.0 / 3)
        #expect(next("outdoor-run", after: [log("outdoor-run", 360, 2000, .orange, minutes: 12), run]) == numbers(350, 1800))
        #expect(next("outdoor-run", after: [run]) == numbers(350, 1800))
        // 500 floors would be an hour.
        #expect(next(after: climbs(then: 500, minutes: 1.0 / 3)) == numbers(8, 130))
        #expect(next(after: climbs(then: 230, minutes: 1.0 / 3)) == numbers(9, 90))
    }

    @Test func minutesNothingMeasuredCallOnlyTheWildestASlip() {
        // Asked for two kilometres and ran five with no clock on, so the log has the plan's twelve minutes.
        var run = log("outdoor-run", 360, 5000, .orange, asked: numbers(360, 2000), minutes: 12)
        run.seconds = nil
        #expect(next("outdoor-run", after: [run]) == numbers(350, 1800))
        run.numbers = numbers(360, 20000)
        #expect(plan("outdoor-run", after: [run]).target?.kind == .baseline)
    }

    @Test func aDamagedLogIsAPieceWithoutNumbers() {
        let real = log(8, 120, .orange)
        for damaged in [numbers(25, 100), numbers(8, 0), numbers(8, -100), numbers(1e21, 100), numbers(.nan, 100), numbers(8, .infinity)] {
            var log = real
            log.numbers = damaged
            #expect(next(after: [real, log]) == numbers(8, 130))
            #expect(next(after: [real, log], easy: true) == numbers(8, 80))
            #expect(plan(after: [log], easy: true).target?.kind == .baseline)
        }
        var asked = real
        asked.asked = numbers(8, .infinity)
        #expect(next(after: [asked]) == numbers(8, 130))
        // A clock no session has doesn't stop the minutes being worked out.
        var forever = real
        forever.seconds = .max
        #expect(plan(after: [forever, forever, forever]).minutes >= 1)
    }

    @Test func aLogThatDoesntSayWhetherItCountsDoes() {
        var log = log(8, 120, .orange)
        log.counts = nil
        #expect(next(after: [log]) == numbers(8, 130))
    }

    // MARK: Wrong clocks

    @Test func aFirstPieceIsNoLongerThanTheWindow() throws {
        // 80 floors in ten minutes, and the clock left running to thirty: taken as twenty, four floors a minute.
        let target = try #require(plan(after: [log(8, 80, .orange, minutes: 30)]).target)
        #expect(target.numbers == numbers(9, 40))
        #expect(try #require(target.amount) / 4 >= 10)
    }

    @Test(arguments: [(80.0, 30.0), (80, 60), (176, 22)]) func anEasyWeekAfterAFirstPieceChangesNothing(floors: Double, minutes: Double) throws {
        var logs = [log(8, floors, .orange, minutes: minutes)]
        let before = try #require(next(after: logs))
        for _ in 0..<4 {
            let easy = try #require(next(after: logs, easy: true))
            logs.append(log(easy.intensity, easy.amount, .green, asked: easy, counts: false))
        }
        #expect(next(after: logs) == before)
    }

    @Test func aClockStartedLateTeachesNothing() {
        let logs = [log(8, 140, .orange), log(8, 150, .orange, asked: numbers(8, 150), minutes: 1.0 / 3)]
        #expect(next(after: logs) == numbers(8, 160))
        #expect(plan(after: logs).minutes == 20)
        // Twice running, which makes two of the last three.
        #expect(plan(after: logs + [log(8, 150, .red, asked: numbers(8, 160), minutes: 1)]).minutes == 20)
    }

    @Test func ofTwoClocksTheOneThatFitsTheWindowThenTheFaster() {
        // Both lengths could be a piece's: one clock ran on for ten minutes.
        #expect(plan(after: [log(8, 100, .orange, minutes: 22), log(8, 110, .orange)]).minutes == 15)
        #expect(plan(after: [log(8, 100, .orange), log(8, 110, .orange, minutes: 24)]).minutes == 15)
        // With another level done, that tells them apart: this clock was started six minutes late.
        let late = [log(8, 160, .orange), log(9, 150, .orange), log(9, 160, .orange, minutes: 11)]
        #expect(next(after: late) == numbers(9, 170))
        #expect(plan(after: late).minutes == 19)
    }

    @Test func aLongPieceAfterShortOnesStillTeaches() {
        // Ten floors a minute at level 9, quicker than level 8 would have it.
        let short = [80, 90, 100, 104].map { log(8, $0, .orange) }
        let long = log(9, 190, .orange, asked: numbers(9, 90), minutes: 19)
        #expect(next(after: short + [long]) == numbers(9, 200))
        #expect(plan(after: short + [long]).minutes == 20)
    }

    @Test(arguments: [0.95, 0.9]) func anEasyWeeksPaceDoesntMoveTheTarget(share: Double) {
        let id = "bike-zone-2"
        let met = [8500, 9000, 9500].map { log(id, 10, $0, .orange, minutes: $0 / 500) }
        let missed = met + [log(id, 10, 9000, .red, asked: numbers(10, 10000), minutes: 18)]
        let easy = Array(repeating: log(id, 10, 5000, .green, asked: numbers(10, 5000), minutes: 10 / share, counts: false), count: 4)
        for before in [met, missed] {
            #expect(next(id, after: before) == numbers(10, 10000))
            #expect(next(id, after: before + easy) == numbers(10, 10000))
        }
    }

    // MARK: Paces

    @Test func aPaceIsReadToTheNearestStep() {
        let id = "outdoor-run"
        func run(_ pace: Double, _ metres: Double, asked: CardioNumbers?) -> ConditioningLog {
            log(id, pace, metres, .orange, asked: asked, minutes: metres / 1000 * pace / 60)
        }
        // 5:53 is 5:50: faster than the 6:00 asked, and the 5:50 asked.
        #expect(next(id, after: [run(353, 2000, asked: numbers(360, 2000))]) == numbers(350, 2200))
        #expect(next(id, after: [run(353, 2000, asked: numbers(350, 2000))]) == numbers(350, 2200))
        #expect(next("rower-zone-2", after: [log("rower-zone-2", 148, 3000, .orange, minutes: 15)]) == numbers(150, 3250))
        // In miles too: 9:38 is on the way to 9:45.
        let target = plan(id, after: [run(359, 2000, asked: nil)], distance: .mile).target
        #expect(target.map { CardioScale($0.spec.intensity, distance: .mile).number($0.intensity ?? 0) } == "9:45")
    }

    // MARK: Miles

    /// A quarter of a mile at a time.
    func quarters(_ target: CardioNumbers?) -> Double? { target.map { $0.amount / DistanceUnit.metresPerMile * 4 } }

    @Test func milesMoveInRoundNumbers() throws {
        let id = "bike-zone-2"
        let spec = try #require(ExerciseLibrary.byID[id]?.conditioning?.progression)
        var logs = [log(id, 8, 4830, .orange, minutes: 12)]
        for rating in [SetRating.orange, .red, .green, .orange, .red, .red, .orange, .green, .green, .orange] {
            let miles = try #require(next(id, after: logs, distance: .mile))
            let quarters = try #require(quarters(miles))
            #expect(abs(quarters - quarters.rounded()) < 1e-6, "\(quarters) quarters")
            let km = try #require(next(id, after: logs, distance: .km))
            #expect(km.intensity == miles.intensity)
            #expect(abs(km.amount - miles.amount) <= spec.amount.step * 1000)
            let done = rating == .red ? miles.amount * 0.8 : miles.amount
            logs.append(log(id, miles.intensity, done, rating, asked: miles, minutes: done / 402.5))
        }
        #expect(logs.contains { $0.numbers?.intensity == 9 })
    }

    @Test func changingUnitsKeepsTheStreak() throws {
        // Asked in kilometres and missed, then asked the same in miles and missed again.
        let id = "bike-zone-2"
        var logs = [log(id, 8, 4000, .red, asked: numbers(8, 5500), minutes: 10)]
        let held = try #require(next(id, after: logs, distance: .mile))
        #expect(abs(try #require(quarters(held)) - 14) < 1e-6)
        logs.append(log(id, 8, 4000, .red, asked: held, minutes: 10))
        #expect(abs(try #require(quarters(next(id, after: logs, distance: .mile))) - 13) < 1e-6)
    }

    @Test func aSpeedKeptInNewUnitsIsOneTheTreadmillHas() throws {
        // 5.5 km/h is 3.42 mph; the treadmill goes by tenths.
        let walk = log("treadmill-incline-walk", 5.5, 1000, .orange, minutes: 11, setting: 10)
        let target = try #require(plan("treadmill-incline-walk", after: [walk], distance: .mile).target)
        let speed = CardioScale(target.spec.intensity, distance: .mile)
        #expect(speed.number(try #require(target.intensity)) == (3.4).formatted())
        #expect(target.setting == 10)
    }

    /// 9 km/h is 5.6 mph to the tenth, and 5.6 mph is 9.01 km/h; 2 km/h is 1.2, and 1.2 mph is 1.93.
    @Test(arguments: [(9.0, 5.6), (2.0, 1.2)]) func theEndsOfATreadmillsSpeedsHoldInMiles(end: Double, shown: Double) throws {
        let id = "treadmill-incline-walk"
        let set = shown * DistanceUnit.metresPerMile / 1000
        let metres = end * 1000 / 60 * 12
        for speed in [end, set] {
            let asked = try #require(next(id, after: [log(id, speed, metres, .orange, minutes: 12)], distance: .mile))
            #expect(asked.intensity == end && asked.amount > metres)
            // And done at that, either way it's read, it was met.
            for done in [asked.intensity, set] {
                let more = try #require(next(id, after: [log(id, done, asked.amount, .orange, asked: asked, minutes: 13)], distance: .mile))
                #expect(more.intensity == end && more.amount > asked.amount)
            }
        }
        #expect(plan(id, after: [log(id, end == 9 ? 9.5 : 1.5, metres, .orange, minutes: 12)], distance: .mile).target?.kind == .baseline)
    }

    // MARK: Minutes

    @Test func howLongAnAmountTakes() {
        func minutes(_ id: String, _ intensity: Double, _ amount: Double, after logs: [ConditioningLog] = []) -> Double {
            let exact = CardioProgression.minutes(numbers(intensity, amount), of: ExerciseLibrary.byID[id]!, logs: logs)
            return (exact * 100).rounded() / 100
        }
        // A speed and a pace say it, and a round is its work and the easy part.
        #expect(minutes("treadmill-incline-walk", 6, 1500) == 15)
        #expect(minutes("rower-zone-2", 150, 4000) == 20)
        #expect(minutes("outdoor-run", 360, 2000) == 12)
        #expect(minutes("treadmill-intervals", 12, 4) == 10)

        // A level is worth what they did at it: the middle of the last three, the newer of two.
        let slower = log(8, 70, .orange, minutes: 10)
        let usual = log(8, 80, .orange, minutes: 10)
        let faster = log(8, 100, .orange, minutes: 10)
        #expect(minutes(Self.stairs, 8, 80, after: [slower, faster, usual]) == 10)
        #expect(minutes(Self.stairs, 8, 80, after: [usual, faster, slower, faster]) == 8)
        #expect(minutes(Self.stairs, 8, 70, after: [faster, slower]) == 10)
        // A held or an easy piece teaches it where nothing else does.
        let easy = log(8, 80, .green, minutes: 10, counts: false)
        #expect(minutes(Self.stairs, 8, 80, after: [easy]) == 10)
        #expect(minutes(Self.stairs, 8, 100, after: [faster, easy, easy, easy]) == 10)

        // A level not done yet goes by the nearest that was, the lower of two as near.
        #expect(minutes(Self.stairs, 9, 88, after: [usual]) == 10)
        #expect(minutes(Self.stairs, 9, 88, after: [usual, log(10, 200, .orange, minutes: 10)]) == 10)
        let ride = log("bike-zone-2", 8, 5000, .orange, minutes: 10)
        #expect(minutes("bike-zone-2", 12, 5000, after: [ride]) == 10)
        // And with nothing timed at all there's still an answer.
        #expect(minutes(Self.stairs, 6, 50) == 10)
    }

    // MARK: The window

    @Test func theWindowIsTheBlocks() {
        func block(_ minutes: [Int], session: Int) -> Mesocycle {
            var block = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: minutes.count, minutes: session)))
            block.days = minutes.map {
                PlannedDay(name: "Day", focus: .full, blocks: [SessionBlockPlan(kind: .conditioning, minutes: $0, slots: [])])
            }
            return block
        }
        #expect(CardioProgression.window(of: block([9, 8, 9], session: 45), goals: []) == 8...9)
        #expect(CardioProgression.window(of: block([20, 14, 20], session: 60), goals: []) == 10...20)
        // Fitter, or a lagging engine, which shows in the days.
        #expect(CardioProgression.window(of: block([25, 14, 25], session: 60), goals: []) == 10...25)
        // No cardio in the block, and a session too short to have any.
        var none = block([20, 20], session: 60)
        none.days = none.days.map { PlannedDay(name: $0.name, focus: $0.focus, blocks: []) }
        #expect(CardioProgression.window(of: none, goals: []) == 10...20)
        #expect(CardioProgression.window(of: none, goals: [.fitter]) == 10...25)
        none.minutesPerSession = 30
        #expect(CardioProgression.window(of: none, goals: []) == 8...12)
    }
}
