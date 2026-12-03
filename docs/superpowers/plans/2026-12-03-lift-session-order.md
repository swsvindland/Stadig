# Stadig Lift: Session Order and Time Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Stadig Lift session runs lifts first (ramp-up sets as the warm-up), then cardio in a fixed slice of the hour, then an optional mobility block after the hour. The live session asks before mobility would run past the hour.

**Architecture:**
- **The mobility block reuses `SessionBlockKind.cooldown`,** relabelled "Mobility". That case already sorts after conditioning and before recovery, and every build (released ones included) already decodes it. So there is no new enum case, nothing reorders, and no slot id changes. `stableIDs` salts slot ids with the `allCases` index, which therefore stays put.
- **`fitTime` drops the warm-up and limiter blocks and gives cardio a window ahead of accessories.** It builds the mobility block outside the hour, or inside it for More mobile.
- **`SessionPlanner` translates days stored the old way as it plans them.**
- **`LiveSession` decides when to ask** about mobility. Each screen only presents the question.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI, Swift Testing, the local packages `LiftEngine` and `ExerciseLibrary`. No third-party code.

**Spec:** `docs/superpowers/specs/2026-12-03-lift-session-order-cardio-mobility-design.md` (Part 1). Parts 2 and 3 get plans of their own.

**Where it runs:**
- **Package tests** (`Scripts/build.sh test LiftEngine`) need macOS. On Linux, `WatchContext.swift` doesn't compile (it uses `NSData.compressed`).
- **From a Linux cloud session:** push, and CI's `test` job runs every package's tests on `xcode-27`.
- **Builds, app unit tests and checks in the running app** need a Mac: the owner's Mac via Remote Control, or CI started by hand with **apps** ticked (`docs/ci-cd.md`).
- **Branch:** commit on the session's branch (`claude/beautiful-carson-x4mrh1`, [swsvindland/Stadig#27](https://github.com/swsvindland/Stadig/pull/27)), using the `commit` skill's private index in a shared checkout, signed (`git commit-tree -S`).

## Global Constraints

- Swift 6 language mode, strict concurrency. App targets default to `@MainActor`; packages are nonisolated.
- Apple frameworks only.
- Never edit `*.xcodeproj`, schemes or `*.xctestplan`. New files in app folders need nothing, because targets use synchronized folders.
- `Scripts/build.sh lint` must be clean, with zero warnings (`STRICT=1 Scripts/build.sh test LiftEngine`).
- Exercise ids never change. `SessionBlockKind` raw values `warmup`, `limiter` and `cooldown` stay decodable: saved sessions, programs, the Watch's context and `Fixtures/live-session.2026-10.json` hold them.
- **Synced records gain only optional fields** (`LiftSettings`, `PlannedDay`, `SessionPlan`), so older builds on the person's other devices still read them.
- **Copy, verbatim:**
  - Block label: "Mobility".
  - Setting: "Mobility after training".
  - Prompt: "You're at 0:55. Mobility is about 10 more minutes." with buttons "Do it" and "Skip".
  - Extra line: "+10 min mobility".
- **Cardio's slice** (the window's top), from the spec: 12 for 36–55 min sessions, **20 for 56–75 (owner's call)**, 25 for 76–95, 30 for 96+. The window's bottom: 8, 10, 15, 20. Sessions of 35 minutes or less have no cardio: it's a quest. Fitter, or a lagging aerobic base, adds 5 to the slice.
- Interactive views get `accessibilityIdentifier("screen.element")`.
- **Comments say why,** in the code's plain voice.
- **Dates and times are passed in.** Tests use fixed dates.

## Review Focus

1. **A session already running when the update lands,** saved with the old order (warm-up and limiter first): it restores and runs as saved. Translation happens only at planning time. The existing `SavedSessionTests` stay green (Task 4 runs them).
2. **"Mobility after training" turned off in the middle of a block:** the next planned session has no mobility items, and the prompt can never show (Task 4 test `mobilityOffDropsTheBlockAtPlanTime`).
3. **A session with no budget** (one saved before `minutesBudget` existed, or a free session with no program): it never asks (Task 5 test `noBudgetNeverAsks`).
4. **Mobility reached well past the hour with a sauna after it:** Skip skips only the mobility items, and the session moves on to the sauna (Task 5 test `skipGoesToTheSauna`).
5. **Skip tapped on the Watch:** each mobility item's `.skip` change lands on the phone's copy, leaving nothing open (Task 5 test `watchSkipsReachThePhone`).

---

### Task 1: Records: the mobility block, its time and its setting

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Records.swift` (`SessionBlockKind` :70-101, `LiftSettings` :10-66, `PlannedDay` :207-225)
- Create: `Packages/LiftEngine/Tests/LiftEngineTests/SessionOrderTests.swift`

**Interfaces:**
- Produces:
  - `SessionBlockKind.cooldown.label == "Mobility"`, with symbol `"figure.flexibility"`.
  - `SessionBlockKind.limiter.label == "Mobility drills"`, legacy, for old saved items.
  - `SessionBlockKind.isOptionalExtra: Bool`, true for `.cooldown` and `.recovery`.
  - `PlannedDay.minutes` (now leaves out `.cooldown`).
  - `PlannedDay.mobilityMinutes: Int`.
  - `PlannedDay.inSessionOrder(offeringMobility: Bool) -> PlannedDay`.
  - `LiftSettings.mobilityAfterTraining: Bool?` (stored).
  - `LiftSettings.offersMobility: Bool { get set }` (nil reads as true).

- [ ] **Step 1: Write the failing tests** in a new `@Suite("Lifts, then cardio, then mobility") struct SessionOrderTests`. Build its `PlannedDay`s by hand, with blocks `[.warmup(5), .limiter(4), .main(30), .accessory(10), .conditioning(11), .cooldown(5)]` and one placeholder slot each.

```swift
@Test func mobilityIsOutsideTheDaysMinutes() {
    #expect(legacyDay.minutes == 5 + 4 + 30 + 10 + 11)   // the cool-down (mobility) block isn't counted
    #expect(legacyDay.mobilityMinutes == 5)
}
@Test func oldDaysPlanInTheNewOrder() {
    let day = legacyDay.inSessionOrder(offeringMobility: true)
    #expect(day.blocks.map(\.kind) == [.main, .accessory, .conditioning, .cooldown])
    // The limiter's drills come first in the mobility block, then the old cool-down's stretches; ids kept.
    #expect(day.blocks.last?.slots.map(\.id) == limiterSlotIDs + cooldownSlotIDs)
    #expect(day.mobilityMinutes == 4 + 5)
    #expect(legacyDay.inSessionOrder(offeringMobility: false).blocks.map(\.kind) == [.main, .accessory, .conditioning])
}
@Test func mobilityAfterTrainingIsOnUnlessTurnedOff() throws {
    let old = try JSONDecoder().decode(LiftSettings.self, from: JSONEncoder().encode(LiftSettings()))
    #expect(old.mobilityAfterTraining == nil && old.offersMobility)
    var off = LiftSettings(); off.offersMobility = false
    #expect(off.mobilityAfterTraining == false && !off.offersMobility)
}
@Test func blockLabels() {
    #expect(SessionBlockKind.cooldown.label == "Mobility")
    #expect(SessionBlockKind.cooldown.isOptionalExtra && SessionBlockKind.recovery.isOptionalExtra && !SessionBlockKind.conditioning.isOptionalExtra)
}
```

- [ ] **Step 2: Run the tests and confirm they fail.** Run `cd Packages/LiftEngine && swift test --filter SessionOrderTests` (macOS, or push and read CI). Expected: FAIL to compile, because `mobilityMinutes`, `inSessionOrder` and `offersMobility` are undefined.

- [ ] **Step 3: Implement it in `Records.swift`.**
  - Relabel the cases, and add a doc comment on `.cooldown`. It's the mobility block after training, the old cool-down's case kept so saved programs and older builds read it, and it's optional and outside the session's time.
  - Add `isOptionalExtra`.
  - `PlannedDay.minutes` sums the blocks other than `.cooldown`.
  - `inSessionOrder` drops `.warmup` and merges `.limiter` and `.cooldown` into one `.cooldown` block, placed last, whose minutes are their sum. Without `offeringMobility`, the merged block is dropped too.
  - `mobilityAfterTraining` is an optional stored property: synthesized `Codable` uses `decodeIfPresent`, and older builds ignore the key. Add it to `init` with a `nil` default.
  - Keep `includeCooldown`, with a comment saying it's unused and kept for older builds.

- [ ] **Step 4: Run the tests and confirm they pass.** Run `swift test --filter SessionOrderTests`. Expected: PASS.

- [ ] **Step 5: Commit:** "Make the cool-down the optional mobility block, outside the session's time".

### Task 2: What goes in the mobility block

**Files:**
- Modify: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/Drills.swift`
- Create: `Packages/LiftEngine/Sources/LiftEngine/MobilityBlock.swift`
- Test: `Packages/ExerciseLibrary/Tests/ExerciseLibraryTests/LibraryLogicTests.swift`, `Packages/LiftEngine/Tests/LiftEngineTests/SessionOrderTests.swift`

**Interfaces:**
- Produces:
  - `Drills.bandWork(in: [Exercise], availability: Availability?) -> [Exercise]`: library order, `kind == .warmup`, `mobilityTargets.contains(.shoulders)`, equipment `.band` or `.cable`.
  - `MobilityBlock.slots(limiter: MobilityTarget, drills: Int, trainedMuscles: [Muscle], upperBody: Bool, catalog: [Exercise], availability: Availability?) -> [SlotPlan]`.
  - `MobilityBlock.seconds(of: [SlotPlan]) -> Int`.

- [ ] **Step 1: Write the failing tests.**

```swift
// LibraryLogicTests
@Test func bandWorkIsTheShoulderBandAndCableMoves() {
    #expect(Drills.bandWork(in: ExerciseCatalog().all, availability: nil).map(\.id)
        == ["band-pull-apart-warmup", "face-pull-warmup", "band-external-rotation"])
}
// SessionOrderTests
@Test func anUpperDaysMobilityIsDrillsStretchesAndBandWork() {
    let slots = MobilityBlock.slots(limiter: .shoulders, drills: 2, trainedMuscles: [.chest, .frontDelts, .triceps],
                                    upperBody: true, catalog: catalog.all, availability: nil)
    #expect(slots.filter { $0.role == .mobility }.count == 2 + 2)   // two drills, two band moves
    #expect(slots.filter { $0.role == .stretch }.count == 3)
    #expect((8 * 60...12 * 60).contains(MobilityBlock.seconds(of: slots)))
}
@Test func aLowerDayHasNoBandWork() { /* upperBody: false → no slot from Drills.bandWork */ }
@Test func moreMobileGetsThreeDrills() { /* drills: 3 → three slots from Drills.mobility(for: limiter …) */ }
```

Use the `Muscle` cases the library tags (check `Vocabulary.swift`). The assertions don't depend on which muscles.

- [ ] **Step 2: Run the tests and confirm they fail.** Run `swift test --filter "bandWork|SessionOrderTests"` in each package. Expected: FAIL, undefined symbols.

- [ ] **Step 3: Implement it.** The slots are, in order:
  1. The first `drills` items of `Drills.mobility(for: limiter …)`: role `.mobility`, sets `[2]`, `RepRange(8, 8)`, rest 15, `seconds` when `timed` (as `fitTime` does now).
  2. The first 3 of `Drills.stretches(for: trainedMuscles …)`: role `.stretch`, sets `[1]`, rest 10, `seconds ?? 45` (the old cool-down's).
  3. When `upperBody`, the first 2 of `bandWork`: role `.mobility`, sets `[2]`, `RepRange(15, 15)`, rest 15.

  `seconds(of:)` sums, per slot, `sets × ((seconds ?? reps × 3) + restSeconds)`, plus 15 s between slots.

- [ ] **Step 4: Run the tests and confirm they pass.** Expected: PASS.

- [ ] **Step 5: Commit:** "Build the mobility block from the limiter's drills, stretches and band work".

### Task 3: Fitting the hour

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/ProgramGenerator.swift` (`priorities` :267-281, `fitTime` :704-946)
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/GeneratorTests.swift`, `GymFloorTests.swift`, `SessionOrderTests.swift`

**Interfaces:**
- Consumes: `MobilityBlock.slots/seconds` (Task 2), `PlannedDay.minutes/mobilityMinutes` and `LiftSettings.offersMobility` (Task 1).
- Produces: `static func cardioWindow(minutes: Int, raised: Bool) -> ClosedRange<Int>?` on `ProgramGenerator`, and `fitTime`'s new blocks.

- [ ] **Step 1: Write the failing tests** in `SessionOrderTests`, using `Fixture` from `GeneratorTests.swift`.

```swift
func conditioning(_ d: PlannedDay) -> Int { d.blocks.first { $0.kind == .conditioning }?.minutes ?? 0 }
func borrowed(_ d: PlannedDay) -> Bool { d.strengthSlots.contains { ($0.reason ?? "").contains("every scored lift") } }

@Test func cardioWindows() {
    #expect(ProgramGenerator.cardioWindow(minutes: 30, raised: false) == nil)
    #expect(ProgramGenerator.cardioWindow(minutes: 45, raised: false) == 8...12)
    #expect(ProgramGenerator.cardioWindow(minutes: 60, raised: false) == 10...20)
    #expect(ProgramGenerator.cardioWindow(minutes: 60, raised: true) == 10...25)
    #expect(ProgramGenerator.cardioWindow(minutes: 90, raised: false) == 15...25)
    #expect(ProgramGenerator.cardioWindow(minutes: 120, raised: false) == 20...30)
}
@Test func anHourIsLiftsThenTwentyMinutesOfCardioThenMobility() {
    let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 60)))
    for day in m.days {
        #expect(!day.blocks.contains { $0.kind == .warmup || $0.kind == .limiter })
        #expect(day.blocks.map(\.kind) == day.blocks.map(\.kind).sorted())
        #expect(day.blocks.last?.kind == .cooldown && (5...14).contains(day.mobilityMinutes))
        #expect(day.minutes <= 60)
        #expect((10...20).contains(conditioning(day)))
    }
    #expect(m.days.contains { !borrowed($0) })
    for day in m.days where !borrowed(day) { #expect(conditioning(day) == 20) }
}
@Test func fitterAndALaggingBaseGetFiveMoreMinutes() {
    let fitter = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.fitter])))
    for day in fitter.days where !borrowed(day) { #expect(conditioning(day) == 25) }
    // Under an hour of cardio a week: the engine is lagging, the benchmark isn't.
    let lagging = Endurance.analyse(vo2Max: nil, restingHeartRate: nil, benchmarks: [], hrrTrend: nil,
                                    weeklyConditioningMinutes: 20, sex: .male, age: 34)
    let base = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.stronger]), endurance: lagging))
    for day in base.days where !borrowed(day) { #expect(conditioning(day) == 25) }
    #expect(base.priorities.contains { $0.reason == "Your aerobic base is light, so cardio gets five more minutes." })
}
@Test func moreMobilePutsMobilityInsideTheHour() {
    let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.moreMobile])))
    for day in m.days {
        #expect(day.minutes + day.mobilityMinutes <= 60)
        let drills = day.blocks.last?.slots.filter { Fixture.catalog.resolve($0.exerciseID).kind == .mobility }
        #expect(drills?.count == 3)
    }
}
@Test func mobilityOffPlansNone() {
    var settings = LiftSettings(); settings.offersMobility = false
    let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(), settings: settings))
    #expect(m.days.allSatisfy { !$0.blocks.contains { $0.kind == .cooldown } })
}
```

In the existing `everyScoredLiftEachWeek` loop (GeneratorTests ~:385-400), add `#expect(conditioning(day) <= (ProgramGenerator.cardioWindow(minutes: minutes, raised: goals.contains(.fitter))?.upperBound ?? 0))`. That's "leftover time never goes to cardio".

- [ ] **Step 2: Run the tests and confirm they fail.** Run `swift test --filter "SessionOrderTests|GeneratorTests"`. Expected: the new tests fail.

- [ ] **Step 3: Implement it in `fitTime`.**
  - **The specs:**
    - `.main` as now.
    - `.conditioning` when `includeConditioning`, not the minimum dose, and `cardioWindow` isn't nil: `minimum` is the window's bottom, `desired` its top, priority 9.
    - `.accessory` as now.
    - With `.moreMobile` in the goals and `offersMobility`, a `.cooldown` spec with `minimum = desired =` the block's whole minutes (`MobilityBlock.seconds`, rounded up) at priority 8.5.
    - `raised` is `profile.goals.contains(.fitter) || priorities.contains { $0.target == .conditioning }`.
  - **Delete:**
    - the `.warmup` spec and block;
    - the `.limiter` spec, block and quest (`limiterDrills` stays for the short session's `restFiller`);
    - the old `.cooldown` spec;
    - the trailing "What's left after that goes to conditioning";
    - the `short` branch that removed the warm-up and limiter.
  - **The "every scored lift" ladder is unchanged.** Its `conditioningFloor` is now the window's bottom.
  - **When `offersMobility`, append the `.cooldown` block last** with `MobilityBlock.slots`:
    - `limiter: input.agility?.limiter ?? (lowerBody ? .hips : .shoulders)`;
    - `drills: moreMobile ? 3 : 2`;
    - `trainedMuscles`: the main and accessory primaries, deduplicated in order (as the old cool-down did);
    - `upperBody: !day.focus.lowerBody`;
    - minutes from `MobilityBlock.seconds`, ids via `stableIDs(…, block: .cooldown)`.
  - **Reason text in `priorities`:**
    - limiter: "\(limiter.label) is your weakest mobility test, so every session ends with a few minutes there.";
    - lagging base: "Your aerobic base is light, so cardio gets five more minutes.";
    - the intervals line unchanged.

- [ ] **Step 4: Update the tests that describe the old order.** Keep each test's claim and fix its numbers:
  - **`thirtyMinutesFoldsWarmupAndMobilityIn`:** add `#expect(day.blocks.last?.kind == .cooldown)`.
  - **`ninetyMinutesGetsTheFullWarmupAndAFinisher`:** rename to `ninetyMinutesGivesCardioTwentyFiveAndNoWarmup`. Expect no warm-up, `conditioning(day) == 25` on unborrowed days, and `day.minutes <= 90`.
  - **`enduranceGoalsRankConditioningHigher`:** run at 60 minutes, not 30 (30 has no cardio now).
  - **`theDroppedLiftsLadder`:** run with `PRINT_PROGRAMS=1`. Keep its three claims:
    - a plan that trains every scored lift doesn't change;
    - the press is never left out of the week (at its sets, then two, then cardio as a quest);
    - a "Short on time?" refit doesn't make cardio a quest to keep a lift.

    Update the sets and minutes it asserts to the new fit, and name each changed number in the commit body.
  - **`GymFloorTests` "the easy bike gets its five minutes…":** replace it with "a session starts with its first main lift's ramp-up sets". The first planned item is `.main`, and its first set's `kind == .warmup`.
  - **`GymFloorTests` "spare time never buys sets…" and `fillsTheHour`:** keep "spare time goes to more sets", and change "before more cardio" to "cardio never grows past its slice".
  - **The rest:** `GeneratorTests` "a 30-minute day given an hour today gets its rests back…" (:490) loses its limiter and cool-down expectations. Instead, expect the mobility block outside the hour.

- [ ] **Step 5: Run every LiftEngine test and confirm they pass.** Run `STRICT=1 Scripts/build.sh test LiftEngine`. Expected: PASS, no warnings.

- [ ] **Step 6: Commit:** "Fit lifts, then cardio's slice, then mobility outside the hour".

### Task 4: Planning a session from a stored day

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/SessionPlanner.swift` (`SessionPlan` :80-140 and its decoder, `plan` :198-380)
- Test: `SessionOrderTests.swift`

**Interfaces:**
- Consumes: `PlannedDay.inSessionOrder` and `LiftSettings.offersMobility` (Task 1).
- Produces:
  - `SessionPlan.minutesBudget: Int?`, stored and decoded with `decodeIfPresent`.
  - `SessionPlan.estimatedMinutes`, now leaving out `isOptionalExtra` blocks.
  - `SessionPlan.mobilityMinutes: Int`, the `.cooldown` items' estimate.
  - `SessionPlanner.plan(_:of:on:context:budgetMinutes: Int? = nil) -> SessionPlan`, with `minutesBudget = budgetMinutes ?? mesocycle.minutesPerSession`.

- [ ] **Step 1: Write the failing tests.**

```swift
@Test func aStoredDayPlansLiftsFirstAndMobilityLast() { // legacyDay from Task 1, in a Mesocycle from Fixture
    let plan = SessionPlanner.plan(legacyDay, of: mesocycle, on: Fixture.start, context: context)
    #expect(plan.items.first?.block == .main)
    #expect(!plan.items.contains { $0.block == .warmup || $0.block == .limiter })
    #expect(plan.items.filter { $0.block != .recovery }.last?.block == .cooldown)
    #expect(plan.minutesBudget == mesocycle.minutesPerSession)
}
@Test func mobilityOffDropsTheBlockAtPlanTime() { /* context.settings.offersMobility = false → no .cooldown items */ }
@Test func aShorterDayCarriesItsOwnBudget() { /* budgetMinutes: 45 → plan.minutesBudget == 45 */ }
@Test func theUnderYourHourNoteCountsMobility() {
    // A day whose lifts and cardio come to ~48 of 60 with ~10 of mobility gets no "About 48 minutes today" note;
    // the same day with mobility off does.
}
@Test func aPlanSavedBeforeTheBudgetReadsWithout() { /* decode a SessionPlan JSON without "minutesBudget" → nil */ }
```

- [ ] **Step 2: Run the tests and confirm they fail.** Run `swift test --filter SessionOrderTests`. Expected: FAIL.

- [ ] **Step 3: Implement it.**
  - `plan` starts from `day.inSessionOrder(offeringMobility: context.settings.offersMobility)`.
  - `estimatedMinutes` leaves out `isOptionalExtra` blocks.
  - The note's comparison is `planned + mobilityMinutes <= budget - 10`, against the budget it was given.
  - The minimum dose still keeps only `.main` (`resolveSlots` :405), so it plans no mobility.

- [ ] **Step 4: Run every LiftEngine test and confirm they pass,** including `SavedSessionTests` (Review Focus 1) and `SessionTests` "conditioning and the sauna are one bout each". Run `STRICT=1 Scripts/build.sh test LiftEngine`. Expected: PASS.

- [ ] **Step 5: Commit:** "Plan stored days lifts first, and give each session its time budget".

### Task 5: The live session asks before mobility runs past the hour

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/LiveSession.swift` (`progress` :308-312; new methods beside `skip` :522)
- Test: `SessionOrderTests.swift`

**Interfaces:**
- Consumes: `SessionPlan.minutesBudget`, `mobilityMinutes` and `SessionBlockKind.isOptionalExtra`.
- Produces:
  - `LiveSession.mobilityAsks(now: Date) -> Bool`.
  - `LiveSession.mobilityPromptText(now: Date) -> String`, which gives "You're at 0:55. Mobility is about 10 more minutes."
  - `@discardableResult mutating func skipMobility(now: Date = Date()) -> [UUID]`, returning the ids it skipped.
  - `progress`, now leaving out `isOptionalExtra` items.

- [ ] **Step 1: Write the failing tests.** Use a live session from a planned session with `minutesBudget = 60`, about 10 minutes of mobility and a sauna, started at `t0 = Date(timeIntervalSince1970: 1_800_000_000)`. Do every non-mobility item by skipping it.

```swift
@Test func asksOnlyWhenMobilityWouldRunPastTheHour() {
    #expect(!live.mobilityAsks(now: t0 + 49 * 60))   // 49 + 10 ≤ 60
    #expect(live.mobilityAsks(now: t0 + 55 * 60))
    #expect(live.mobilityPromptText(now: t0 + 55 * 60) == "You're at 0:55. Mobility is about 10 more minutes.")
}
@Test func onceStartedItIsntInterrupted() { /* log the first drill's first set → mobilityAsks(now: t0 + 70 * 60) == false */ }
@Test func noBudgetNeverAsks() { /* minutesBudget = nil → false at any time */ }
@Test func skipGoesToTheSauna() {
    let skipped = live.skipMobility(now: t0 + 55 * 60)
    #expect(!skipped.isEmpty && live.current.map { live.items[$0.item].plan.block } == .recovery)
}
@Test func watchSkipsReachThePhone() {
    var watch = live, phone = live
    for id in watch.skipMobility() { #expect(phone.apply(.skip(item: id), environment: environment)) }
    #expect(phone.items.filter { $0.plan.block == .cooldown }.allSatisfy(\.isDone))
}
@Test func optionalExtrasDontCountTowardProgress() { /* every lift and cardio set done, mobility and sauna open → progress == 1 */ }
```

- [ ] **Step 2: Run the tests and confirm they fail.** Run `swift test --filter SessionOrderTests`. Expected: FAIL.

- [ ] **Step 3: Implement it.** `mobilityAsks` is true when all of these hold:
  - `plan.minutesBudget` isn't nil;
  - `current` is a `.cooldown` item;
  - no `.cooldown` item has a logged set or is skipped;
  - elapsed seconds since `startedAt`, plus the open `.cooldown` items' estimated seconds (`PlannedItem.estimatedSeconds(of:)`), is more than `budget × 60`.

  The prompt text writes the elapsed time as `h:mm` and the mobility minutes rounded to a whole number.

- [ ] **Step 4: Run every LiftEngine test and confirm they pass.** Run `STRICT=1 Scripts/build.sh test LiftEngine`. Expected: PASS.

- [ ] **Step 5: Commit:** "Ask before mobility runs past the hour, and let Skip go to the sauna".

### Task 6: The app model, the setting and the summary

**Files:**
- Modify:
  - `Apps/LiftTrack/iOS/App/AppModel.swift` (`plan(_:of:minutes:sessionIndexInWeek:)` :929-950; a `skipMobility()` beside the other live-session actions)
  - `Apps/LiftTrack/iOS/Settings/SettingsView.swift:137`
  - `Apps/LiftTrack/iOS/Session/SessionSummaryView.swift:388`
  - `Apps/LiftTrack/iOS/App/LiftTrackApp.swift:60-85`
- Test: `Apps/LiftTrack/Tests/AppModelTests.swift`, `PlanningTests.swift`

**Interfaces:**
- Consumes: `SessionPlanner.plan(…, budgetMinutes:)`, `LiveSession.skipMobility`, `SessionPlan.mobilityMinutes` and `LiftSettings.offersMobility`.
- Produces:
  - `AppModel.skipMobility()`, which skips the open mobility items, saves, and sends the session to the Watch the way `skip(item:)` does.
  - `AppModel.mobilityAccepted: Set<UUID>`, the live-session ids whose prompt was answered "Do it" on this device. It isn't persisted, so a relaunch may ask once more.
  - The DEBUG launch argument `-sessionAt mobility`: does every item before the `.cooldown` block (via `SampleData.perform`), with `startedAt` moved 55 minutes back, so the prompt shows.

- [ ] **Step 1: Write the failing tests** in `PlanningTests`:
  - "today's plan carries the time it was planned for": a "Short on time?" plan at 45 has `minutesBudget == 45`;
  - "mobility after training off plans no mobility";
  - "skipping mobility leaves the session complete but for the sauna".

  The existing `AppModelTests` "Sample data gives…" (:133) stays as the check on the summary's minutes.

- [ ] **Step 2: Run the tests and confirm they fail.** Run `ONLY=PlanningTests Scripts/build.sh unit lift`. Expected: FAIL.

- [ ] **Step 3: Implement it.**
  - `plan` passes `budgetMinutes: minutesAvailable ?? next.mesocycle.minutesPerSession`.
  - The settings row reads `toggle("Mobility after training", \.offersMobility)`.
  - The summary's `plannedMinutes` is `estimatedMinutes + (any .cooldown item done ? mobilityMinutes : 0)`.
  - `-sessionAt mobility` lives in `LiftTrackApp`. Also remove the comment at :69: once main comes first, `lift|set|rest`'s skip up to `.main` does nothing.

- [ ] **Step 4: Run the app's tests and confirm they pass.** Run `Scripts/build.sh unit lift`. Expected: PASS, including "Sample data gives…".

- [ ] **Step 5: Commit:** "Offer mobility after training, plan with the day's time, and skip mobility in one go".

### Task 7: The prompt on the phone, iPad, Mac, floor mode and scoreboard

**Files:**
- Create: `Apps/LiftTrack/iOS/Session/MobilityPrompt.swift`
- Modify:
  - `Apps/LiftTrack/iOS/Session/SessionScreen.swift` (`current(_:)` :701)
  - `Apps/LiftTrack/iOS/Session/FloorScreen.swift`
  - `Apps/LiftTrack/iOS/Session/Scoreboard.swift`

**Interfaces:**
- Consumes: `LiveSession.mobilityAsks/mobilityPromptText`, and `AppModel.skipMobility/mobilityAccepted`.
- Produces: `struct MobilityPrompt: View`, which takes the live session and a `large: Bool`. It's built from `Components/Stadig.swift` (`.inkCard`, `Ink`), with "Do it" (`session.mobilityDoIt`) as the primary action and "Skip" (`session.mobilitySkip`).

- [ ] **Step 1: Show the prompt in each session screen.**
  - **SessionScreen's dock:** shows `MobilityPrompt` in place of the `SetLogger` while `mobilityAsks(now:)` holds and the session isn't in `mobilityAccepted`. Wrap it in a `TimelineView(.periodic(from: .now, by: 30))` so the time stays current.
  - **FloorScreen and Scoreboard:** show it with `large: true` in place of their set face. Floor mode's whole-screen tap stays off while it shows, so a chalky hand can't answer it by accident.
  - **The Mac:** gets it through SessionScreen's wide panes.

- [ ] **Step 2: Build it for every platform.** Run `Scripts/build.sh ios && Scripts/build.sh mac lift && Scripts/build.sh vision lift`, plus iPad via the `ipad` simulator. Expected: zero warnings.

- [ ] **Step 3: Look at it in the running app** (the `run-app` skill), launched with `-seedSampleData -startSession -sessionAt mobility`:
  - the prompt on the iPhone, floor mode, the iPad scoreboard and the Mac;
  - "Do it" goes to the first drill;
  - "Skip" goes to the sauna (with `-gymSauna`), or to "Every set is done".

  Save the screenshots in the scratchpad, and note what was checked in `agent-docs/verification.md`.

- [ ] **Step 4: Commit:** "Ask before mobility on every session screen".

### Task 8: The Watch

**Files:**
- Modify:
  - `Apps/LiftTrack/Watch/Model/WatchModel.swift` (`SessionStep` :15-25, `step` :270-282, a `skipMobility()` beside `skip(item:)` :390)
  - `Apps/LiftTrack/Watch/Views/SessionView.swift`
  - `Apps/LiftTrack/Watch/Model/SampleSession.swift` (:33-119)
- Create: `Apps/LiftTrack/Watch/Views/MobilityAskView.swift`

**Interfaces:**
- Produces:
  - `SessionStep.mobilityAsk`.
  - `WatchModel.skipMobility()`, which calls `perform(.skip(item:))` for each id `LiveSession.skipMobility` returns.
  - `WatchModel.mobilityAccepted: Set<UUID>`.
  - The Watch sample screen `-sampleScreen mobility`.

- [ ] **Step 1: Implement it.**
  - `step` returns `.mobilityAsk` before `.timed` when the position's item is in `.cooldown`, `mobilityAsks(now: Date())` holds, and the session isn't accepted.
  - The view shows the prompt text and two buttons (Do it, Skip).
  - Reorder `SampleSession` to the new order: bench, two accessories, conditioning, then the limiter drill moved into a `.cooldown` block with the stretch. Re-point its screen routing (:33-71, by item index) so every existing `-sampleScreen` still shows the same screen.

- [ ] **Step 2: Build the Watch app.** Run `Scripts/build.sh watch`. Expected: zero warnings.

- [ ] **Step 3: Check every Watch sample screen.**
  - Each existing `-sampleScreen` value still lands on its screen. `Scripts/store-screenshots.sh:307-311` relies on them.
  - `-sampleScreen mobility` shows the prompt.

  Note what was checked in `agent-docs/verification.md`.

- [ ] **Step 4: Commit:** "Ask before mobility on the Watch, in the new session order".

### Task 9: Today, the plan, the program desk and the widgets

**Files:**
- Modify:
  - `Apps/LiftTrack/iOS/Today/TodayView.swift` (`SessionContents` :816-857)
  - `Apps/LiftTrack/iOS/Plan/PlanView.swift` (:501-556)
  - `Apps/LiftTrack/iOS/Program/ProgramDesk.swift` (:247-266, :350-353)
  - `Apps/LiftTrack/iOS/Program/ProgramRows.swift` (:77-88)
  - `Apps/LiftTrack/iOS/Platform/Bridges.swift:47`

**Interfaces:**
- Consumes: `PlannedDay.minutes/mobilityMinutes`, and `SessionPlan.estimatedMinutes/mobilityMinutes`.

- [ ] **Step 1: Show mobility as an optional extra, like the sauna.**
  - **Today's SessionContents:** lists mobility beside the heat row, as "Mobility", "Optional, after", "\(mobilityMinutes) min" (`today.mobility`). Leave it out of the grouped `rest` line.
  - **PlanView and the program desk:** write "+\(mobilityMinutes) min mobility" after the day's "~N min", and draw the mobility card or ExtrasLine as optional, the way `HeatLine` is.
  - **`ProgramRows.defaultReason`:**
    - `.mobility`: "Your weak area: a few minutes after the lifting.";
    - `.stretch`: "Stretches for what you trained, after your hour.";
    - `.warmup`: kept for old blocks.
  - **The widget snapshot** keeps `estimatedMinutes`, which now leaves out mobility. Nothing else changes there.

- [ ] **Step 2: Build and look at it.** Run `Scripts/build.sh ios && Scripts/build.sh mac lift`, then `run-app` with `-seedSampleData`:
  - Today, the Plan tab and the program desk on the iPhone and iPad;
  - the medium Next Session widget.

  Update `docs/images/` if a README image shows one of these.

- [ ] **Step 3: Commit:** "Show mobility as an optional extra after the hour".

### Task 10: Docs and the whole check

**Files:**
- Modify:
  - `docs/lift.md` (:143-147 the session lengths, :160 deloads, :183 the Watch, the DEBUG launch arguments)
  - `agent-docs/decisions.md`
  - `docs/package-tests.md` (:34, :36, :54)
  - `agent-docs/verification.md`

- [ ] **Step 1: Rewrite the sections of `docs/lift.md` the change touches.**
  - Session lengths: 30 minutes keeps its rest-filled drill and a cardio quest; 60 is lifts, 20 minutes of cardio, then mobility; 90 gets 25.
  - The mobility block and its prompt.
  - "Mobility after training".
  - `-sessionAt mobility` and `-sampleScreen mobility`.

- [ ] **Step 2: Add the decisions to `agent-docs/decisions.md`.**
  - **One entry for the owner's calls (2026-12-03), as theirs:**
    - lifts first, with ramp-up sets as the warm-up;
    - cardio's 20 minutes ahead of accessories;
    - mobility optional after the hour.
  - **One for the agent's calls:**
    - the other session lengths' windows;
    - the slice reserved per block;
    - Fitter or a lagging base +5;
    - More mobile inside the hour;
    - running blocks translated at plan time;
    - the prompt's rule;
    - "Mobility after training" on for everyone;
    - reusing `.cooldown` so older builds read synced programs.

- [ ] **Step 3: Update `docs/package-tests.md`** for `SessionOrderTests` and the renamed tests.

- [ ] **Step 4: Run the whole check.**
  - `Scripts/build.sh lint`
  - `STRICT=1 Scripts/build.sh test`
  - `Scripts/build.sh unit lift`, then `unit lift ipad` and `unit lift mac`
  - builds for `ios`, `watch`, `mac lift` and `vision lift`

  Expected: all clean. Say which of these ran and where (Mac or CI), and which didn't.

- [ ] **Step 5: Commit and push:** "Document lifts first, cardio's slice and mobility after the hour".
