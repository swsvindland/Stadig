import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The numbers for the set in front of you: the dock's draft and a correction's.
@Suite("The dock's draft")
struct SessionDraftTests {
    let live = DockSupport.session([DockSupport.curl(), DockSupport.pulldown()])
    let curl = DockSupport.increments("seated-leg-curl")

    func drops(_ top: Double) -> [Double] { SetStyles.dropLoads(from: top, increments: curl) }

    /// A cardio piece's clock and numbers last as long as its set is the one in front, whatever else the screen does.
    @Test func aCardioPiecesEntryIsItsSets() {
        let plan = CardioDraftTests.climb
        let first = LiveSet(prescription: DockSupport.set(.working, nil, 1))
        let swapped = LiveSet(prescription: DockSupport.set(.working, nil, 1))
        func entry(_ set: LiveSet) -> CardioDraft {
            CardioDraft(setID: set.id, plan: plan, exercise: CardioDraftTests.exercise(CardioDraftTests.stairs), distance: .km)
        }
        var draft = SessionDraft()
        #expect(draft.cardio == nil)
        draft.prepare(first, startingLoad: 0, increments: curl, cardio: entry(first))
        draft.cardio?.start(now: DockSupport.start)
        draft.prepare(first, startingLoad: 0, increments: curl, cardio: entry(first))
        #expect(draft.cardio?.setID == first.id && draft.cardio?.stage == .running)
        draft.prepare(swapped, startingLoad: 0, increments: curl, cardio: entry(swapped))
        #expect(draft.cardio?.setID == swapped.id && draft.cardio?.stage == .ready)
        draft.prepare(live.items[0].sets[1], startingLoad: 45, increments: curl)
        #expect(draft.cardio == nil)
        draft.prepare(first, startingLoad: 0, increments: curl, cardio: entry(first))
        draft.undone(
            set: live.items[0].sets[1], logged: LoggedSet(exerciseID: "seated-leg-curl", loadKg: 45, reps: 12),
            prescription: live.items[0].sets[1].prescription, increments: curl)
        #expect(draft.cardio == nil)
    }

    @Test func conditioningTakesTheClockOrThePlan() {
        let plan = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        var draft = SessionDraft()
        // No clock: the plan's minutes.
        #expect(draft.conditioningMinutes(plan, now: DockSupport.at(600)) == 20)
        draft.timerStart = DockSupport.at(0)
        // Whole minutes the clock ran, at least one: 59 s is one, 60 s is one, 119 s is one and 120 s is two.
        #expect(draft.conditioningMinutes(plan, now: DockSupport.at(5)) == 1)
        #expect(draft.conditioningMinutes(plan, now: DockSupport.at(59)) == 1)
        #expect(draft.conditioningMinutes(plan, now: DockSupport.at(119)) == 1)
        #expect(draft.conditioningMinutes(plan, now: DockSupport.at(120)) == 2)
        #expect(draft.conditioningMinutes(plan, now: DockSupport.at(25 * 60)) == 25)
    }

    @Test func prepareTakesThePrescription() {
        var draft = SessionDraft()
        let set = live.items[0].sets[2]
        draft.prepare(set, startingLoad: 45, increments: curl)
        #expect(draft.setID == set.id)
        #expect(draft.loadKg == 45)
        #expect(draft.reps == 12)
        #expect(draft.parts?.style == .dropSet)
        #expect(draft.parts?.parts == set.prescription.parts)
        // Every drop's reps are a guess until changed.
        #expect(draft.parts?.guesses == [0, 1])
        var straight = SessionDraft()
        straight.prepare(live.items[0].sets[1], startingLoad: 45, increments: curl)
        #expect(straight.parts == nil)
    }

    @Test func theSameSetAgainKeepsWhatWasChanged() {
        var draft = SessionDraft()
        let set = live.items[0].sets[1]
        draft.prepare(set, startingLoad: 45, increments: curl)
        draft.setLoad(50)
        draft.reps = 9
        draft.timerStart = DockSupport.start
        draft.prepare(set, startingLoad: 45, increments: curl)
        #expect(draft.loadKg == 50 && draft.reps == 9 && draft.timerStart == DockSupport.start)
        // Another set starts again.
        draft.prepare(live.items[0].sets[2], startingLoad: 45, increments: curl)
        #expect(draft.loadKg == 45 && draft.reps == 12 && draft.timerStart == nil)
    }

    @Test func aNewWeightWorksTheDropsOutAgain() throws {
        let increments = curl
        var draft = SessionDraft()
        draft.prepare(live.items[0].sets[2], startingLoad: 45, increments: increments)
        // Pinned up the stack, so a lighter weight still has drops under it.
        let top = increments.round(40, down: false)
        draft.setLoad(top)
        #expect(draft.parts?.parts.map(\.loadKg) == drops(top))
        #expect(draft.parts?.parts.count == 2)

        // Lighter than the first drop: the drops come off the new weight, never the same or heavier.
        draft.setLoad(increments.step(try #require(draft.parts?.parts[0].loadKg), direction: -1))
        #expect(draft.parts?.parts.allSatisfy { $0.loadKg < draft.loadKg } == true)
        #expect(draft.parts?.parts.map(\.loadKg) == drops(draft.loadKg))
        #expect(draft.parts?.edited == false)

        // A drop's reps changed by hand stay through a new weight, while the weights follow it.
        draft.setLoad(top)
        let more = try #require(draft.parts?.parts[0].reps) + 1
        draft.parts?.set(reps: more, of: 0)
        #expect(draft.parts?.edited == true)
        #expect(draft.parts?.isGuess(0) == false)
        draft.setLoad(increments.step(top, direction: 1))
        #expect(draft.parts?.parts.map(\.loadKg) == drops(draft.loadKg))
        #expect(draft.parts?.parts[0].reps == more)
        #expect(draft.parts?.isGuess(1) == true)

        // A drop's weight changed by hand stays while it's under the weight before it.
        draft.setLoad(top)
        let hand = increments.step(try #require(draft.parts?.parts[1].loadKg), direction: -1)
        draft.parts?.set(loadKg: hand, of: 1)
        draft.setLoad(increments.step(top, direction: 1))
        #expect(draft.parts?.parts[0].loadKg == drops(draft.loadKg)[0])
        #expect(draft.parts?.parts[1].loadKg == hand)
        draft.setLoad(hand)
        #expect(draft.parts?.parts.map(\.loadKg) == drops(hand))

        // Logged as it stands.
        let edited = draft.parts?.parts
        let arguments = draft.logArguments(for: live.items[0].sets[2], basis: .external)
        #expect(arguments.parts == edited)
        #expect(arguments.loadKg == hand)
    }

    @Test func aDropSetAtTheLightestWeightHasNoDrops() {
        var draft = SessionDraft()
        draft.prepare(live.items[0].sets[2], startingLoad: 45, increments: curl)
        draft.setLoad(curl.step(0, direction: 1))
        #expect(SetStyles.dropLoads(from: draft.loadKg, increments: curl).isEmpty)
        #expect(draft.parts?.style == .dropSet)
        #expect(draft.parts?.parts.isEmpty == true)
        #expect(draft.parts?.emptyFact(firstLoad: draft.loadKg, increments: curl) == .nothingLighter)
        #expect(draft.parts?.canRemoveBurst == false)
        // Logs none, not drops as heavy as the set.
        #expect(draft.logArguments(for: live.items[0].sets[2], basis: .external).parts == [])
    }

    @Test func nothingToLoadLogsZero() {
        var draft = SessionDraft()
        draft.prepare(live.items[0].sets[1], startingLoad: 17.5, increments: curl)
        #expect(draft.logArguments(for: live.items[0].sets[1], basis: .none).loadKg == 0)
        #expect(draft.logArguments(for: live.items[0].sets[1], basis: .external).loadKg == 17.5)
    }

    @Test func aCorrectionOfNothingLoadedSavesZero() {
        var draft = SessionDraft()
        draft.prepare(live.items[0].sets[1], startingLoad: 17.5, increments: curl)
        draft.reps = 9
        let none = draft.correctionArguments(basis: .none)
        #expect(none.reps == 9 && none.loadKg == 0 && none.parts == nil)
        let loaded = draft.correctionArguments(basis: .external)
        #expect(loaded.reps == 9 && loaded.loadKg == 17.5 && loaded.parts == nil)
    }

    @Test func aCorrectionsPartsAreAtTheCorrectedWeight() throws {
        var draft = SessionDraft()
        let set = live.items[0].sets[2]
        draft.prepare(set, startingLoad: 45, increments: curl)
        let saved = draft.correctionArguments(basis: .external)
        #expect(saved.loadKg == 45 && saved.parts == draft.correctionParts())
        #expect(saved.parts?.count == 2)
    }

    @Test func anotherSetsPartsAreLoggedAsPlanned() {
        var draft = SessionDraft()
        draft.prepare(live.items[0].sets[2], startingLoad: 45, increments: curl)
        draft.parts?.set(reps: 3, of: 0)
        let other = live.items[1].sets[1]
        let arguments = draft.logArguments(for: other, basis: .external)
        #expect(arguments.parts == other.prescription.parts)
        // A straight set has none.
        #expect(draft.logArguments(for: live.items[0].sets[1], basis: .external).parts == nil)
    }

    @Test func aTimedSetLogsItsClock() {
        var draft = SessionDraft()
        let timed = SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 2, seconds: 60)
        draft.timerStart = DockSupport.start
        #expect(draft.timedSeconds(timed, now: DockSupport.at(90)) == 90)
    }

    @Test func aTimedSetWithNoClockLogsItsPrescription() {
        let draft = SessionDraft()
        let timed = SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 2, seconds: 60)
        #expect(draft.timedSeconds(timed, now: DockSupport.at(90)) == 60)
        let untimed = SetPrescription(kind: .working, loadKg: nil, targetReps: 8, targetRIR: 2)
        #expect(draft.timedSeconds(untimed, now: DockSupport.at(90)) == nil)
    }

    @Test func undoBringsBackTheLoggedNumbers() {
        var draft = SessionDraft()
        let set = live.items[0].sets[2]
        let logged = LoggedSet(
            exerciseID: "seated-leg-curl", loadKg: 50, reps: 10, targetReps: 12, rating: .orange, style: .dropSet,
            parts: [SetPart(loadKg: 40, reps: 8), SetPart(loadKg: 30, reps: 7)])
        draft.undone(set: set, logged: logged, prescription: set.prescription, increments: curl)
        #expect(draft.setID == set.id && draft.loadKg == 50 && draft.reps == 10)
        #expect(draft.parts?.parts == logged.parts)
        // The reps match the plan's, so the drops are still guesses; the loads differ, so they were changed by hand.
        #expect(draft.parts?.guesses == [0, 1])
        #expect(draft.parts?.edited == true)
        #expect(draft.timerStart == nil)
    }

    @Test func aCorrectionOfADropSetWithoutDropsGuessesThem() throws {
        let set = live.items[0].sets[2]
        let bare = LoggedSet(exerciseID: "seated-leg-curl", loadKg: 40, reps: 12, targetReps: 12, rating: .orange, style: .dropSet)
        let draft = SessionDraft.correcting(set, logged: bare, increments: curl)
        let parts = try #require(draft.parts)
        #expect(parts.parts.map(\.loadKg) == drops(40))
        #expect(!parts.parts.isEmpty)
        #expect(parts.guesses == Set(parts.parts.indices))
        #expect(draft.loadKg == 40 && draft.reps == 12)
    }

    @Test func aCorrectionFollowsTheWeightWithTheCurrentReps() throws {
        let set = live.items[0].sets[2]
        let done = LoggedSet(
            exerciseID: "seated-leg-curl", loadKg: 45, reps: 12, targetReps: 12, rating: .orange, style: .dropSet,
            parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 6)])
        var draft = SessionDraft.correcting(set, logged: done, increments: curl)
        draft.reps = 10
        // Heavier: the drops done by hand still hold under it.
        draft.correctedLoad(50)
        #expect(draft.parts?.parts.map(\.loadKg) == [35, 25])
        // Lighter than the first drop: worked out again from the weight, never as heavy as it.
        draft.correctedLoad(30)
        #expect(draft.loadKg == 30)
        let worked = PartsDraft.worked(style: .dropSet, loadKg: 30, targetReps: 10, increments: curl)
        #expect(draft.parts?.parts.map(\.loadKg) == worked.map(\.loadKg))
        #expect(draft.parts?.parts.allSatisfy { $0.loadKg < 30 } == true)
        // A set with no styled parts leaves nothing to follow.
        var straight = SessionDraft.correcting(
            live.items[0].sets[1], logged: LoggedSet(exerciseID: "seated-leg-curl", loadKg: 45, reps: 12), increments: curl)
        straight.correctedLoad(50)
        #expect(straight.loadKg == 50 && straight.parts == nil && straight.correctionParts() == nil)
    }

    @Test func aCorrectionSavesBurstsAtTheCorrectedWeight() throws {
        let set = live.items[1].sets[1]
        let done = LoggedSet(
            exerciseID: "lat-pulldown", loadKg: 60, reps: 12, targetReps: 12, rating: .orange, style: .restPause,
            parts: [SetPart(loadKg: 60, reps: 4), SetPart(loadKg: 60, reps: 0), SetPart(loadKg: 60, reps: 3)])
        var draft = SessionDraft.correcting(set, logged: done, increments: DockSupport.increments("lat-pulldown"))
        draft.correctedLoad(65)
        #expect(draft.correctionParts() == [SetPart(loadKg: 65, reps: 4), SetPart(loadKg: 65, reps: 3)])
        // None done clears them.
        draft.parts?.set(reps: 0, of: 0)
        draft.parts?.set(reps: 0, of: 2)
        #expect(draft.correctionParts() == [])
    }

    @Test func missedAsksOnlyAtOrOverTheTarget() {
        var draft = SessionDraft()
        draft.reps = 8
        #expect(draft.missedOpensSheet(target: 8))
        #expect(draft.missedOpensSheet(target: 7))
        #expect(!draft.missedOpensSheet(target: 9))
    }

    @Test func burstsCanBeTakenOffWhileThereAreSome() throws {
        var draft = SessionDraft()
        draft.prepare(live.items[1].sets[1], startingLoad: 60, increments: DockSupport.increments("lat-pulldown"))
        #expect(draft.parts?.canRemoveBurst == true)
        for _ in 0..<3 { draft.parts?.removeLastBurst() }
        #expect(draft.parts?.canRemoveBurst == false)
        #expect(draft.parts?.emptyFact(firstLoad: 60, increments: DockSupport.increments("lat-pulldown")) == .noBursts)
        // A drop set's drops can't be taken off.
        var drop = SessionDraft()
        drop.prepare(live.items[0].sets[2], startingLoad: 45, increments: curl)
        #expect(drop.parts?.canRemoveBurst == false)
        #expect(drop.parts?.emptyFact(firstLoad: 45, increments: curl) == nil)
    }

    @Test func aPickWeightSetNeverLogsANilLoad() {
        let finding = SetPrescription(kind: .findingWeight, loadKg: nil, targetReps: 6, targetRIR: 3)
        let set = LiveSet(prescription: finding)
        var draft = SessionDraft()
        draft.prepare(set, startingLoad: 42.5, increments: DockSupport.increments("barbell-bench-press"))
        let arguments = draft.logArguments(for: set, basis: .external)
        #expect(arguments.loadKg == 42.5)
        #expect(arguments.reps == 6)
    }
}

@Suite("The dock's missed picks and reps step")
struct SessionDraftStepTests {
    @Test func missedOffersSixBelowTheTargetHighestFirst() {
        #expect(SessionDraft.missedChoices(target: 8) == [7, 6, 5, 4, 3, 2])
        // Exactly six under the target, then one under that: the sixth pick is the last either way.
        #expect(SessionDraft.missedChoices(target: 6) == [5, 4, 3, 2, 1, 0])
        #expect(SessionDraft.missedChoices(target: 7) == [6, 5, 4, 3, 2, 1])
    }

    @Test func missedStopsAtNone() {
        #expect(SessionDraft.missedChoices(target: 5) == [4, 3, 2, 1, 0])
        #expect(SessionDraft.missedChoices(target: 1) == [0])
        #expect(SessionDraft.missedChoices(target: 0).isEmpty)
        #expect(SessionDraft.missedChoices(target: -3).isEmpty)
    }

    @Test func theRepsStepNeverGoesBelowNone() {
        var draft = SessionDraft()
        draft.reps = 1
        draft.stepReps(by: -1)
        #expect(draft.reps == 0)
        draft.stepReps(by: -1)
        #expect(draft.reps == 0)
        draft.stepReps(by: 1)
        #expect(draft.reps == 1)
        draft.reps = 5
        draft.stepReps(by: -1)
        #expect(draft.reps == 4)
        draft.stepReps(by: 1)
        draft.stepReps(by: 1)
        #expect(draft.reps == 6)
    }
}
