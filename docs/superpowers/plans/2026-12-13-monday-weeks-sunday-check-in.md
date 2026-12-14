# Monday weeks and a Sunday check-in: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every Stadig Lift block and Stadig Macro phase runs Monday to Sunday, the weekly check-in is made on Sunday for the week ahead, and Replan's sheet shows the plan that's saved.

**Architecture:** SystemCore gets the week helpers (`Day.endOfWeek`, `nearestSunday`, `nearestMonday`, `mondayOnOrAfter`) and `BlockScheduler.aligned`, which every way a block is made goes through. LiftEngine snaps generated blocks and adjusts running ones once. NutritionEngine snaps a plan's first phase, lands every managed decision on one Monday (`ManagedPlan.landing(after:)`), dates the check-in made on Sunday the Monday it starts, stamps it with the phase it was made for, and makes it again when Monday's phase changes. The apps save what the engines work out and show next week's numbers from Sunday.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI, Swift Testing; local packages SystemCore, LiftEngine, NutritionEngine; the Android bridge (`Android/bridge`). Apple frameworks only.

**Spec:** `docs/superpowers/specs/2026-12-13-monday-weeks-sunday-check-in-design.md`. Read it first: it has the why, the owner's decisions and the calls made without them.

**Where to work:** branch `claude/serene-cori-ictw6p`. Commit each task with the `commit` skill (a private index, only the task's paths). Push the branch at the end; no pull request unless the owner asks.

## Global Constraints

- Weeks are Monday-first everywhere (`Weekday.monday.rawValue == 1`, `Day.startOfWeek` is Monday). No locale-dependent week start.
- No stored shape changes beyond one optional field, `CheckIn.madeFor`, which decodes as nil from older records and is skipped by older builds (as `answers` and `waist` were). `CheckIn` and `PhasePlan` keep schema version 1; `TrainingBlock`, `Mesocycle` and `SystemCalendar` keep theirs.
- Deterministic: the same records and the same `today` give the same blocks, plans (phase ids included) and check-ins on every device. A record a rule rewrites is stamped from the copy it rewrote (`updatedAt + 0.001s`), never from the clock, so two devices write the same record.
- Dates come in as `today: Day`; nothing in a rule reads `Date()` except a record's `updatedAt` where the app already does.
- People read "Stadig Lift" and "Stadig Macro"; code keeps `LiftEngine`, `NutritionEngine`, `Apps/MacroTrack`, `Apps/LiftTrack`. No other fitness brand's name anywhere.
- Logic in packages with tests; apps hold views and wiring. No `*.xcodeproj` edits. No third-party dependencies.
- An existing test that breaks is updated only to the date the new rule gives, with the reason in its own words; never loosened or deleted.
- Before each commit: `Scripts/build.sh lint` clean and the touched package's tests pass with `STRICT=1`.
- On Linux, NutritionEngine's tests don't compile because of `Tests/NutritionEngineTests/QualityTests.swift:50,54` (`FoodEntry` has no member `adding`, a Linux-only type-check failure that predates this work). Run them on a Mac, or on Linux in a scratch copy of `Packages/SystemCore` and `Packages/NutritionEngine` with that one file removed. Never change or delete it in the repo for this.
- App steps (`Scripts/build.sh unit lift|macro`, the `mac` and `vision` builds, the `run-app` check) need a Mac. In a session without one, say which were not run; don't mark them done.
- Commit messages: a short summary in the person's terms, a body with why and what wasn't verified, ending with the session's `Co-Authored-By:` and `Claude-Session:` lines.

## Review Focus

- **A plan started Thursday to Sunday without Stadig Lift.** The first phase snaps to the Sunday after (up to 10 days), and the 35-day decision grid must agree with that Sunday, or the decision ends the phase a week early. The grid counts from the Monday nearest the phase's start (a refinement of the spec's "the Monday of its first week", which disagrees for Friday to Sunday starts). Test in Task 5.
- **Monday's phase changes after Sunday's check-in is made.** Replan, Keep cutting, a plan check used, a plan synced from another device or Lift moving its deload: next week's check-in is made again for the new phase, its answers and waist kept, and stamped so it wins over the copy it replaces on every device. Tests in Task 8.
- **The app isn't opened on Sunday.** Opened Monday, the check-in is made and dated Monday; opened first on Wednesday, it's dated Wednesday and the next is due the Sunday after (four days on). Tests in Tasks 7 and 8.
- **A deload that isn't on the weeks yet.** The owner's own case: a Wednesday-to-Tuesday deload running when this ships, a managed reverse diet ending Sunday. Replan offers the cut from Monday, the next analysis keeps it there, and Monday and Tuesday are eaten at maintenance as deload days. Tests in Task 5 and Task 8.
- **Vacations and early deloads in Stadig Lift.** A trip in a block's first days, early in it, near or during the deload; a Fatigue Budget deload on any weekday. Each ends on a Sunday and never before the trip's last day; an early deload runs 4 to 10 days. Tests in Task 2.

---

### Task 1: The week helpers

**Files:**
- Modify: `Packages/SystemCore/Sources/SystemCore/Foundation/Day.swift` (beside `startOfWeek`, line 127)
- Test: `Packages/SystemCore/Tests/SystemCoreTests/CoreLogicTests.swift` (suite "Days", `DayTests`)

**Interfaces:**
- Produces, on `Day`, all `public var … : Day`:
  - `endOfWeek`: the Sunday that ends this day's week (a Sunday is its own).
  - `nearestSunday`: Monday to Wednesday the Sunday before, Thursday to Saturday the Sunday after, a Sunday itself.
  - `nearestMonday`: `adding(days: -1).nearestSunday.adding(days: 1)` (Monday itself; Tuesday to Thursday the Monday before; Friday to Sunday the Monday after).
  - `mondayOnOrAfter`: a Monday itself, else `endOfWeek.adding(days: 1)`.

- [ ] **Step 1: Write the failing test**

```swift
@Test("a week runs Monday to Sunday, and a day's nearest Sunday is at most three days off")
func weeks() {
    func d(_ month: Int, _ day: Int, _ year: Int = 2026) -> Day { Day(year: year, month: month, day: day) }
    // December 2026: Monday the 7th to Sunday the 13th.
    #expect(d(12, 9).endOfWeek == d(12, 13) && d(12, 13).endOfWeek == d(12, 13) && d(12, 14).endOfWeek == d(12, 20))
    #expect([7, 8, 9].map { d(12, $0).nearestSunday } == Array(repeating: d(12, 6), count: 3))
    #expect([10, 11, 12, 13].map { d(12, $0).nearestSunday } == Array(repeating: d(12, 13), count: 4))
    #expect(d(12, 15).nearestSunday == d(12, 13))
    #expect([7, 8, 9, 10].map { d(12, $0).nearestMonday } == Array(repeating: d(12, 7), count: 4))
    #expect([11, 12, 13, 14].map { d(12, $0).nearestMonday } == Array(repeating: d(12, 14), count: 4))
    #expect(d(12, 7).mondayOnOrAfter == d(12, 7) && d(12, 8).mondayOnOrAfter == d(12, 14) && d(12, 13).mondayOnOrAfter == d(12, 14))
    for day in DayRange(d(12, 1), d(1, 31, 2027)).days {
        #expect(day.nearestSunday.weekday == .sunday && abs(day.days(until: day.nearestSunday)) <= 3)
        #expect(day.nearestMonday.weekday == .monday && day.endOfWeek.weekday == .sunday)
    }
}
```

- [ ] **Step 2: Run it and see it fail**

Run: `cd Packages/SystemCore && swift test --filter DayTests`
Expected: FAIL to compile, "value of type 'Day' has no member 'endOfWeek'".

- [ ] **Step 3: Add the four properties to `Day`** with one-line doc comments in the file's voice.

- [ ] **Step 4: Run it and see it pass**

Run: `cd Packages/SystemCore && swift test --filter DayTests`
Expected: PASS.

- [ ] **Step 5: Commit** `Day.swift` and `CoreLogicTests.swift`: "Add the week's Sunday, nearest Sunday and nearest Monday".

---

### Task 2: Stadig Lift's blocks end on a Sunday (SystemCore)

**Files:**
- Modify: `Packages/SystemCore/Sources/SystemCore/Schedule/Blocks.swift` (`TrainingBlock.week(of:)`, `BlockScheduler.reflow`, `deloadEarly`, new `aligned`)
- Test: `Packages/SystemCore/Tests/SystemCoreTests/CoreLogicTests.swift` (suite "Blocks and life modes", `ScheduleTests`)

**Interfaces:**
- Consumes: Task 1's `endOfWeek`, `nearestSunday`.
- Produces: `public static func aligned(_ block: TrainingBlock) -> TrainingBlock` on `BlockScheduler`. A block ending on a Sunday comes back unchanged. Otherwise `endOverride = block.end.nearestSunday`; a block with a deload (`deloadWeeks > 0 || deloadStart != nil`) gets `deloadStart = newEnd.adding(days: -(max(1, deloadWeeks) * 7 - 1))`; an assessment (no deload) gets only the end. When `deloadReason` is nil it's set to the Why? note: "This block ends on Sunday, <Month day>, <a day | two days | three days> <early | late>, so the next starts on a Monday." (the date formatted from the `Day` itself, not shifted by a time zone).
- Produces: `TrainingBlock.week(of:)` returns `.deload` only for a block with a deload (`deloadRange != nil`), so an assessment snapped past its weeks reads as its last week, not a deload.

- [ ] **Step 1: Write the failing tests**

```swift
@Test("a block from midweek ends on the nearest Sunday, its deload the last Monday-to-Sunday week")
func alignedBlock() {
    let wednesday = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 12, day: 9), loadingWeeks: 4))
    #expect(wednesday.end == Day(year: 2027, month: 1, day: 10))  // Tuesday the 12th, two days early
    #expect(wednesday.deloadRange == DayRange(Day(year: 2027, month: 1, day: 4), Day(year: 2027, month: 1, day: 10)))
    #expect(wednesday.week(of: Day(year: 2027, month: 1, day: 3)) == .loading(3))
    #expect(wednesday.deloadReason?.contains("starts on a Monday") == true)
    let friday = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 12, day: 11), loadingWeeks: 4))
    #expect(friday.end == Day(year: 2027, month: 1, day: 17))  // Thursday the 14th, three days late
    #expect(friday.week(of: Day(year: 2027, month: 1, day: 10)) == .loading(3))
    let monday = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 12, day: 14), loadingWeeks: 4)
    #expect(BlockScheduler.aligned(monday) == monday)
}

@Test("an assessment ends on the nearest Sunday, and its extra days aren't a deload")
func alignedAssessment() {
    let block = BlockScheduler.aligned(
        TrainingBlock(kind: .assessment, start: Day(year: 2026, month: 12, day: 11), loadingWeeks: 3, deloadWeeks: 0))
    #expect(block.end == Day(year: 2027, month: 1, day: 3) && block.deloadRange == nil)
    #expect(block.week(of: Day(year: 2027, month: 1, day: 2)) == .loading(2) && block.week(of: block.end) == .loading(2))
}

@Test("an early deload runs from today to the Sunday nearest a week on: four to ten days")
func earlyDeloadOnTheWeeks() throws {
    let block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 2), loadingWeeks: 5)
    // fatigue: a FatigueAssessment with action .deloadEarly, built as the existing early-deload test does.
    for (today, end) in [(25, Day(year: 2026, month: 11, day: 29)), (26, Day(year: 2026, month: 11, day: 29)), (27, Day(year: 2026, month: 12, day: 6))] {
        let moved = try #require(BlockScheduler.deloadEarly(block, today: Day(year: 2026, month: 11, day: today), fatigue: fatigue))
        #expect(moved.deloadRange == DayRange(Day(year: 2026, month: 11, day: today), end))
    }
}

@Test("a vacation runs the block or its deload on to the first Sunday on or after the trip")
func vacationsOnTheWeeks() {
    let block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 2), loadingWeeks: 5)  // deload Dec 7–13
    func trip(_ m1: Int, _ d1: Int, _ m2: Int, _ d2: Int) -> [DayRange] {
        [DayRange(Day(year: 2026, month: m1, day: d1), Day(year: 2026, month: m2, day: d2))]
    }
    let early = BlockScheduler.reflow(block, vacations: trip(11, 18, 11, 24))
    #expect(early.deloadRange == DayRange(Day(year: 2026, month: 11, day: 18), Day(year: 2026, month: 11, day: 29)))
    let near = BlockScheduler.reflow(block, vacations: trip(12, 3, 12, 9))
    #expect(near.deloadRange == DayRange(Day(year: 2026, month: 12, day: 3), Day(year: 2026, month: 12, day: 13)))
    let during = BlockScheduler.reflow(block, vacations: trip(12, 10, 12, 17))
    #expect(during.end == Day(year: 2026, month: 12, day: 20))
    let firstDays = BlockScheduler.reflow(block, vacations: trip(11, 2, 11, 5))
    #expect(firstDays.start == Day(year: 2026, month: 11, day: 6) && firstDays.end == Day(year: 2026, month: 12, day: 20))
    #expect(firstDays.deloadRange == DayRange(Day(year: 2026, month: 12, day: 14), Day(year: 2026, month: 12, day: 20)))
}
```

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/SystemCore && swift test --filter ScheduleTests`
Expected: FAIL: `aligned` isn't defined; once stubbed, the early deload ends a week on (Dec 1) and the trips end on their last day.

- [ ] **Step 3: Implement**
  - `aligned` as in Interfaces; `week(of:)`'s `.deload` behind `deloadRange != nil`.
  - `reflow`: after the first-days shift, `block = aligned(block)`. A trip starting in the deload sets `endOverride = vacation.end.endOfWeek` when that's later than `block.end`. Otherwise `deloadStart = vacation.start`, `endOverride = vacation.end.endOfWeek`. Keep the three reasons; add to each that it runs to the Sunday so the next block starts on a Monday, where it now does.
  - `deloadEarly`: `endOverride = today.adding(days: 6).nearestSunday`.

- [ ] **Step 4: Run SystemCore's tests**

Run: `Scripts/build.sh test SystemCore` (with `STRICT=1`)
Expected: PASS. Any other test that pinned a block's end off a Sunday (`SimulatedUserTests`, the early-deload test) is updated to the date the rule gives, per the Global Constraints.

- [ ] **Step 5: Commit** `Blocks.swift`, `CoreLogicTests.swift` and any test updated: "End Stadig Lift's blocks, deloads and trips on a Sunday".

---

### Task 3: Stadig Lift makes and keeps its blocks on the weeks

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/ProgramGenerator.swift` (~493, the one `TrainingBlock(...)`)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Assessment.swift` (line 63; drop `loadingEnd` at line 98 if nothing else uses it)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/LiftReading.swift` (new `weekAligned`)
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift` (`reload()`, after mesocycles are read)
- Modify: `Android/bridge/Sources/LiftCore/LiftApp.swift` (`reload(_:)`, after mesocycles are read)
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/GeneratorTests.swift`, `LiftReadingTests.swift`, `AnalysisTests.swift`

**Interfaces:**
- Consumes: `BlockScheduler.aligned` (Task 2).
- Produces: `public static func weekAligned(_ mesocycles: [Mesocycle], today: Day) -> [Mesocycle]` on `LiftReading`: the mesocycles to save, each with only `block` changed (`aligned`) and `updatedAt = old.updatedAt.addingTimeInterval(0.001)`. It looks at the current one (picked as `LiftAnalyst` picks it: the latest started by today, else the first) and every later one. A block is changed when all of these hold: it has neither `deloadStart` nor `endOverride`; it doesn't end on a Sunday; today is before both its own and its aligned `effectiveDeloadStart`; and today is on or before its aligned end. Empty when nothing qualifies, so it's a no-op once saved.

- [ ] **Step 1: Write the failing tests**
  - `GeneratorTests`: `@Test("a block generated from a Wednesday ends on a Sunday, its deload Monday to Sunday")`: generate through `LiftSnapshot.generate(kind:start:phase:replanning:)` (or `ProgramGenerator.generate` as the file's other tests do) from Wednesday 2026-12-09. `#expect(block.end.weekday == .sunday && block.deloadRange?.start.weekday == .monday)`. From Monday 2026-12-14: `#expect(block.endOverride == nil)`.
  - `LiftReadingTests`: `@Test("blocks running when weeks moved to Mondays end on a Sunday, once, unless their deload has begun")`, today = Wednesday 2026-12-02. A Wednesday-started block (Nov 11, 4 loading weeks, so it ends Tuesday Dec 15 and deloads Dec 9–15) comes back ending Dec 13 with deload Dec 7–13. `weekAligned` on that result is empty. The same block comes back empty with today = Dec 10 (in its deload), and with today = Tuesday Dec 8, when its old deload hasn't begun but its new one (from Dec 7) has. So does a block with an `endOverride`, and a Monday-started one.
  - `AnalysisTests`: `@Test("an assessment snapped past its weeks finishes on its last day")`: an assessment from Friday 2026-12-11, 3 weeks (end Jan 3). On Jan 1 `analysis.assessment?.complete == false`; on Jan 4, `true`.

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/LiftEngine && swift test --filter "GeneratorTests|LiftReadingTests|AnalysisTests"`
Expected: FAIL: `weekAligned` isn't defined; the generated block ends on a Tuesday; the assessment completes on Jan 1.

- [ ] **Step 3: Implement** `ProgramGenerator`'s block as `BlockScheduler.aligned(TrainingBlock(...))`, `Assessment` completion on `today > block.end`, and `LiftReading.weekAligned`.

- [ ] **Step 4: Save the adjustment once, in both apps**
  - iOS `AppModel.reload()`: when mesocycles were read, save each of `LiftReading.weekAligned(mesocycles, today: today)` with `store.save` and read the mesocycles again.
  - Android `LiftApp.reload(_:)`: the same with `try save(...)`, before `recompute`.
  - Check how `deloadReason` reads where it's shown (`Plan/PlanView.swift:178`, `Program/ProgramView.swift:231`, `Program/DeskInspector.swift:332`, under an arrow-down icon). If "This block ends on Sunday…" reads wrong there, adjust the wording, not the place.

- [ ] **Step 5: Run the tests**

Run: `Scripts/build.sh test LiftEngine` (with `STRICT=1`)
Expected: PASS. Update tests that pinned off-Sunday ends (`OnboardingTests`, `WeekQuestionsTests`, `ReplanTests`, `AnalysisTests`) per the Global Constraints.
Run: `Scripts/build.sh android-bridge-test`. Expected: PASS, or "toolchain missing": say which. `LiftAppTests` start on Saturday 2026-12-12, so its block now ends on a Sunday.
Mac only: `Scripts/build.sh unit lift` (`AppModelTests`, `PlanningTests`, `ReplanTests` will need the same date updates).

- [ ] **Step 6: Commit** the engine, both apps' reload changes and the tests: "Start Stadig Lift's blocks on Mondays and adjust running ones once".

---

### Task 4: Stadig Macro's phases end on a Sunday

**Files:**
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/PlanWeeks.swift`
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Phases.swift` (`PhasePlanner.recommend`'s `add`, lines 193–196)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/ManagedForecast.swift` (`Forecast.append(_:rate:weeks:)`)
- Modify: `Apps/MacroTrack/iOS/Plan/PlanModel.swift` (`choose`, `MiniCutChoice.all`, `PhasePlan.chosen`'s reasons)
- Test: create `Packages/NutritionEngine/Tests/NutritionEngineTests/PlanWeeksTests.swift` (suite "Phases on the weeks")

**Interfaces:**
- Consumes: Task 1's helpers.
- Produces, in `PlanWeeks.swift`:
  - `extension PlannedPhase { public static func snapped(_ kind: PhaseKind, ratePerWeek: Double? = nil, weeks: Int, start: Day, id: UUID = UUID()) -> PlannedPhase }`: from `start` through `start.adding(days: weeks * 7 - 1).nearestSunday`, weeks rounded up and `endedEarly` set when the days aren't whole weeks (as `ManagedPlan.phase(_:rate:from:through:)` does). From a Monday, exactly `PlannedPhase(kind:ratePerWeek:weeks:start:)`.
  - `extension PlannedPhase { public var weeksNote: String? }`: for a phase that starts on any day but Monday and ends on a Sunday a few days off whole weeks, "This <kind, lowercased> runs to Sunday, <Month day>, so the next phase starts on a Monday."; else nil.
  - `extension PhasePlan { public func onWeeks(today: Day) -> PhasePlan? }`: the one-off realignment. Nil when no phase contains today, or when the phase in force and every one after it already end on Sundays. Otherwise:
    - the phase in force keeps its id and start and ends on `end.nearestSunday`, or on `today.endOfWeek` when that would be before today;
    - each later phase starts the day after the one before (a Monday) and keeps its kind, rate and length in days, its end snapped to the nearest Sunday;
    - in a managed plan, each moved phase gets `PlannedPhase.stableID(start:)`; in a person's own plan, it keeps its id;
    - `decision`, `breakWeek`, `headline` and `reasons` are kept;
    - `updatedAt` is the old one + 0.001s.

- [ ] **Step 1: Write the failing tests** (`PlanWeeksTests`)

```swift
@Test("a phase from midweek ends on the nearest Sunday; from a Monday, whole weeks")
func snapped() {
    let thursday = PlannedPhase.snapped(.cut, weeks: 8, start: Day(year: 2026, month: 12, day: 10))
    #expect(thursday.end == Day(year: 2027, month: 1, day: 31) && thursday.endedEarly == thursday.end)  // Wednesday Feb 3, three days early
    let sunday = PlannedPhase.snapped(.reverseDiet, weeks: 5, start: Day(year: 2026, month: 12, day: 13))
    #expect(sunday.end == Day(year: 2027, month: 1, day: 17))  // a day over its five weeks
    let monday = PlannedPhase.snapped(.cut, weeks: 4, start: Day(year: 2026, month: 12, day: 14))
    #expect(monday.end == Day(year: 2027, month: 1, day: 10) && monday.endedEarly == nil && monday.weeks == 4)
    #expect(thursday.weeksNote?.contains("starts on a Monday") == true && monday.weeksNote == nil)
}

@Test("the owner's plan: a reverse diet saved to end on a Tuesday ends Sunday, and the cut starts Monday")
func ownersPlanOnTheWeeks() throws {
    // Managed: reverse diet Nov 3–Dec 15 (Replan then the decision ended it on Lift's Wednesday-to-Tuesday deload),
    // a cut Dec 16–Jan 26 (6 weeks), a lean bulk Jan 27 for 5 weeks; the decision for Dec 9–15 made.
    let plan = /* built with ManagedPlan.phase(_:rate:from:through:) for each, isManaged, decision set */
    let moved = try #require(plan.onWeeks(today: Day(year: 2026, month: 12, day: 13)))
    #expect(moved.phases[0].end == Day(year: 2026, month: 12, day: 13))
    #expect(moved.phases[1].start == Day(year: 2026, month: 12, day: 14) && moved.phases[1].end == Day(year: 2027, month: 1, day: 24))
    #expect(moved.phases[2].start == Day(year: 2027, month: 1, day: 25))
    #expect(moved.phases.dropFirst().allSatisfy { $0.id == PlannedPhase.stableID(start: $0.start) })
    #expect(moved.decision == plan.decision && moved.onWeeks(today: Day(year: 2026, month: 12, day: 13)) == nil)
}

@Test("a plan the person runs: the phase in force ends on its nearest Sunday, never before today, and the rest follow on Mondays")
func ownPlanOnTheWeeks() throws {
    // A cut from Wednesday Nov 4 for 8 weeks (ends Tuesday Dec 29), then 4 weeks of maintenance.
    let moved = try #require(plan.onWeeks(today: Day(year: 2026, month: 12, day: 13)))
    #expect(moved.phases[0].end == Day(year: 2026, month: 12, day: 27) && moved.phases[1].start == Day(year: 2026, month: 12, day: 28))
    #expect(moved.phases[1].id == plan.phases[1].id && moved.phases[1].end == Day(year: 2027, month: 1, day: 24))
    // Ending Tuesday Dec 15 with today Monday Dec 14: its nearest Sunday is past, so it runs to Sunday Dec 20.
}
```

  Also in `PlanWeeksTests`: `@Test("a recommendation started midweek snaps its first phase, and every later one starts on a Monday")`. Use `PhasePlanner.recommend` with `today` = Thursday 2026-12-10, and `ManagedPlan.recommend` the same, built as `ManagedPlanTests` builds its input. `#expect(plan.phases.dropFirst().allSatisfy { $0.start.weekday == .monday && $0.end.weekday == .sunday })` and `#expect(plan.phases[0].end.weekday == .sunday)`.

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter PlanWeeksTests` (see the Linux note in Global Constraints)
Expected: FAIL to compile: `snapped`, `onWeeks` aren't defined.

- [ ] **Step 3: Implement**
  - `PlanWeeks.swift` as in Interfaces.
  - `recommend`'s `add` appends `.snapped(kind, ratePerWeek: rate, weeks: thin ? min(weeks, 4) : weeks, start: begin)`.
  - `Forecast.append(_:rate:weeks:)` goes `through: next.adding(days: weeks * 7 - 1).nearestSunday`.
  - `PhasePlanner.recommend` and `ManagedPlan.described` add the first phase's `weeksNote` to `reasons` when it has one.
  - In the app: `choose` uses `.snapped(kind, weeks: weeks, start: today)`; `MiniCutChoice.all`'s lengths run `DayRange(today, today.adding(days: weeks * 7 - 1).nearestSunday)` ("Until your trip" unchanged); `PhasePlan.chosen` adds the phase's `weeksNote` to its reasons.

- [ ] **Step 4: Run NutritionEngine's tests**

Run: `Scripts/build.sh test NutritionEngine` (`STRICT=1`)
Expected: PASS once tests that pinned a midweek-started forecast's later dates (`ManagedPlanTests`, `MiniCutTests`, `SimulatedEaterTests`) are updated per the Global Constraints.

- [ ] **Step 5: Commit** the new file, `Phases.swift`, `ManagedForecast.swift`, `PlanModel.swift` and the tests: "End Stadig Macro's phases on a Sunday".

---

### Task 5: One landing rule for managed decisions and Replan

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/PlanWeeks.swift` (`landing`)
- Modify: `ManagedDecision.swift` (`ended`, `carryingOn`, `keepCutting`, `keep`, `decide`), `ManagedForecast.swift` (`Forecast.cut`), `ManagedPlan.swift` (`replan`, `decisionWeek(after:from:deloads:)`)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/ManagedPlanTests.swift`, `ManagedDecisionTests.swift`

**Interfaces:**
- Consumes: Task 4's `snapped` (through `Forecast.append`).
- Produces: `extension ManagedPlan { static func landing(after week: DayRange) -> Day }` = `week.end.nearestSunday.adding(days: 1)`: the Monday a decision for `week` lands, Lift's deload on the weeks or not.
- Changes, each to that one rule:
  - `ended(_:week:input:_:)` ends the phase on `landing − 1` and lays the forecast from `landing`.
  - `carryingOn`'s fallback end is `landing − 1`.
  - `keepCutting` finds the cut with `end == landing(after: made.deload) − 1`.
  - `keep` ends the cut on `landing(after: week) − 1 + blockWeeks * 7`.
  - `Forecast.cut()` ends on `landing(after: week) − 1 + more * blockWeeks * 7`, and counts the kilos lost by the week through `landing − 1`.
  - `replan`: `end = inForce.end < week.start ? inForce.end : landing(after: week) − 1`. The reason's first case (runs to its planned end) is `end == inForce.end && inForce.end < week.start`.
  - `decisionWeek(after:from:deloads:)` without a deload counts its 35-day spans from `start.nearestMonday`: `span = max(0, anchor.days(until: day)) / decisionEvery`, `end = anchor + (span + 1) * decisionEvery − 1`. The nearest Monday, not the Monday of the first week, so the grid's Sunday is the snapped phase's own.
  - `decide`: a made decision counts for `week` when `made.deload == week`, or when `made.deload.overlaps(week)` and `week` isn't one of `input.deloads` (a moved grid doesn't decide a week twice).

- [ ] **Step 1: Write the failing tests**
  - `ManagedPlanTests`: `@Test("the owner's Sunday: Replan offers the cut from Monday, and the next analysis keeps it there")`. today = Sunday 2026-12-13; a managed reverse diet Nov 3–Dec 13, then a cut; built as the file's helpers build a plan. Run it once with `deloads: [DayRange(Dec 9, Dec 15)]` (Wednesday to Tuesday, off the weeks) and once with `[DayRange(Dec 7, Dec 13)]`:

```swift
let replanned = ManagedPlan.replan(plan, input: input)
#expect(replanned.phases[0].end == Day(year: 2026, month: 12, day: 13))
#expect(replanned.phases[1].kind == .cut && replanned.phases[1].start == Day(year: 2026, month: 12, day: 14))
let kept = ManagedPlan.update(replanned, input: input) ?? replanned
#expect(kept.phases.map(\.range) == replanned.phases.map(\.range) && kept.phases.map(\.id) == replanned.phases.map(\.id))
```

  - `ManagedPlanTests`: `@Test("without Stadig Lift, a phase started Thursday, Friday or Sunday is decided in its own last week")`. For starts Thu Dec 10, Fri Dec 11 and Sun Dec 13: `let phase = PlannedPhase.snapped(.reverseDiet, weeks: 5, start: start)`, then `#expect(ManagedPlan.decisionWeek(after: phase.start, from: phase.start, deloads: []) == ManagedPlan.lastWeek(phase))`. The weeks are Jan 4–10, Jan 11–17 and Jan 11–17.
  - `ManagedDecisionTests`: `@Test("a decision for a deload off the weeks lands on the Monday nearest its end")`. A cut decided `.slowGain` on its deload's first day. Deload Wed Dec 9–Tue Dec 15: the cut ends Dec 13 and the slow gain starts Dec 14. Deload Thu Dec 10–Wed Dec 16: also Dec 13 / Dec 14. Deload Fri Dec 11–Thu Dec 17: Dec 20 / Dec 21.
  - `ManagedDecisionTests`: `@Test("Keep cutting after a decision on a deload off the weeks finds the cut and runs it a block past the landing")`. Same Wednesday-to-Tuesday deload; `keepCutting` is non-nil; the cut ends `Dec 13 + blockWeeks * 7`.
  - `ManagedDecisionTests`: `@Test("a grid week moved by up to three days isn't decided twice")`. No Lift; a cut from Tuesday Nov 10 with a carry-on decided for its old grid week, Tue Dec 8–Mon Dec 14. Realigned with `onWeeks(today: Dec 10)`, its new grid week is Mon Dec 7–Sun Dec 13, and `update` on Dec 10 leaves `decision` as it was.

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter "ManagedPlanTests|ManagedDecisionTests"`
Expected: FAIL. With the Wednesday-to-Tuesday deload, Replan ends the reverse diet on Dec 13 and the next update on Dec 15. A phase from Friday Dec 11 is decided Jan 8–14, not Jan 11–17. The decisions land on the day after the deload.

- [ ] **Step 3: Implement** `landing` and the changes listed in Interfaces.

- [ ] **Step 4: Run NutritionEngine's tests**

Run: `Scripts/build.sh test NutritionEngine` (`STRICT=1`)
Expected: PASS. `ManagedRunTests` and `SimulatedEaterTests` run plans for weeks: their dates move to Mondays. Update them per the Global Constraints, and check that the simulated person's outcomes (weeks cutting, kilos lost, decisions made) stay within a week of what they were. A larger change is a bug, not a new expectation.

- [ ] **Step 5: Commit**: "Land every managed change on a Monday, and Replan where it's saved".

---

### Task 6: A plan check's change starts on a Monday

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Phases.swift` (`check`, `endEarly`, `review`)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Analysis.swift` (the two `PhasePlanner.check` calls, lines 358 and 428)
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift` (`start(_:)`)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/WeeklyCheckInTests.swift`

**Interfaces:**
- Produces:
  - `public static func check(_ plan: PhasePlan, input: PlannerInput, from start: Day) -> PhasePlan?`: looks at `plan.phase(on: start)` (`start <= current.end`). A change ends that phase on `start − 1` and starts the new one on `start`, as `.snapped(...)`.
  - `static func changeDay(checkIn: Day, today: Day) -> Day` = `checkIn >= today ? checkIn : today.mondayOnOrAfter`.
  - `review` passes `input.today.mondayOnOrAfter`.
  - `endEarly(_:at:from:then:)` (renamed from `today:`) ends the phase on `from − 1`.
- Analysis passes `today` at line 358 (the due check-in's day; Task 8 makes it Monday's), and `changeDay(checkIn: (dueCheckIn ?? checkIn).day, today: today)` at line 428 (Task 8 reads `newest` there).
- App: `start(_ plan:)` makes the start check-in only when the plan's phase on today isn't the one in force now (`plan.phase(on: today)?.id != self.plan?.phase(on: today)?.id`). Otherwise the check-in in force stays, and Monday's is made, or made again, for the new phase (Task 8).

- [ ] **Step 1: Write the failing tests** in `WeeklyCheckInTests`:
  - `@Test("a plan check used on Sunday starts its change on Monday")`: a cut the person runs with strength regressing; `check(plan, input:, from: Monday Dec 14)` with today Sunday Dec 13. `#expect(changed.phase(on: Dec 13)?.kind == .cut && changed.phase(on: Dec 14)?.kind == .dietBreak)`. The cut ends Dec 13. `check(changed, input:, from: Dec 14) == nil`.
  - `@Test("used midweek, it waits for the next Monday")`: `changeDay(checkIn: Mon Dec 7, today: Wed Dec 9) == Dec 14`; `changeDay(checkIn: Dec 14, today: Dec 13) == Dec 14`; a late check-in, `changeDay(checkIn: Wed Dec 9, today: Dec 9) == Dec 9`.
  - Update `midweekWaits` and `offeredThroughTheWeek` to the new days.

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter WeeklyCheckInTests`
Expected: FAIL to compile (`from:` and `changeDay` aren't defined).

- [ ] **Step 3: Implement** the engine side, then `start(_:)` in the app.

- [ ] **Step 4: Run the tests**

Run: `Scripts/build.sh test NutritionEngine` (`STRICT=1`): PASS.
Mac only: `Scripts/build.sh unit macro`. `WeekCheckInAppTests` (lines 43–79) changes: on a Monday the change still replaces the day's check-in; used midweek, the plan saves and today's targets stay.

- [ ] **Step 5: Commit**: "Start a plan check's change on the check-in's Monday".

---

### Task 7: What a check-in records of its phase, and the pieces a Sunday check-in needs

Pure additions: the analysis calls them as it does today (`on: today`), so nothing a person sees changes until Task 8.

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Energy.swift` (`CheckIn`, new `PhaseStamp`, `CheckIns.dueDay`, `newest`, `review`, `start`)
- Modify: `Targets.swift` (`belongs`), `OwnTargets.swift` (`kept`), `ManagedDecision.swift` (`pace`, `checkInPhase`, `holdBreakWeek`), `Analysis.swift` (the `review` and `checkInPhase` calls get `on: today`)
- Test: `WeeklyCheckInTests.swift`, `ManagedDecisionTests.swift`, `OwnTargetsTests.swift`

**Interfaces:**
- Produces:
  - `public struct PhaseStamp: Hashable, Codable, Sendable { public var kind: PhaseKind; public var start: Day; public init(_ phase: PlannedPhase) }`, beside `CheckIn`.
  - `CheckIn.madeFor: PhaseStamp?`: the phase the check-in set targets for. A new init parameter `madeFor: PhaseStamp? = nil`, last before `updatedAt`. Its doc comment follows `answers`'s: optional, nil in older records, skipped by older builds.
  - `public static func dueDay(last: CheckIn?, today: Day) -> Day` on `CheckIns` = `last.map { max(today, next(after: $0.day)) } ?? today`.
  - `public static func newest(_ checkIns: [CheckIn], today: Day) -> CheckIn?` on `CheckIns`: the last (oldest-first input) dated on or before `today + 1`. "The week's check-in": next week's from Sunday, once made.
  - `review(previous:trend:usable:today:on day:phase:...)`: a new `on day: Day` after `today`. The window is still `today − 21 … today − 1`. The check-in gets id `CheckIn.id(for: day)`, `day: day` and `madeFor: phase.map(PhaseStamp.init)`. `CheckIns.start(...)` stamps `madeFor` too.
  - `OwnTargets.kept(_:planned:)` carries `planned.madeFor`.
  - `Targets.belongs(_:to:)` also requires `checkIn.madeFor.map { $0 == PhaseStamp(phase) } ?? true`, so a check-in made for another phase only lends its maintenance.
  - `ManagedPlan.checkInPhase(_ plan: PhasePlan?, on day: Day, input: ManagedInput) -> PlannedPhase?`: the phase on `day`, a managed cut that contains it paced.
  - `pace`: on a check-in dated today or tomorrow, it paces the cut that contains that check-in's day.
  - `holdBreakWeek`: reads `byDay(input.checkIns, through: today + 1)`. The break, and the lead to the next decision, count from `from = max(today, latest.day)`; the break is `DayRange(from, from + 6)`.

- [ ] **Step 1: Write the failing tests**
  - `WeeklyCheckInTests`: `@Test("the day a check-in is dated: the Monday it's due, or the day it's made when that's later")`. With `last` dated Mon Dec 7: `dueDay(last:, today: Sun Dec 13) == Mon Dec 14`, `dueDay(..., today: Mon Dec 14) == Dec 14`, `dueDay(..., today: Wed Dec 16) == Dec 16`, `dueDay(last: nil, today: Dec 13) == Dec 13`. `newest([Dec 7, Dec 14], today: Dec 13)?.day == Dec 14`; `newest([Dec 7, Dec 21], today: Dec 13)?.day == Dec 7`.
  - `WeeklyCheckInTests`: `@Test("a check-in made for another phase only lends its maintenance")`. `belongs` is false for a check-in stamped for a reverse diet from Nov 3 against a cut from Dec 14, and true against the phase it's stamped for. A check-in with `madeFor == nil` (an older record) dated on or after the phase's start belongs. Extend `olderCheckInsDecode`: a record without `madeFor` decodes with nil. `review(..., on: Dec 14, phase: cut)` gives `id == CheckIn.id(for: Dec 14)`, `day == Dec 14` and `madeFor == PhaseStamp(cut)`.
  - `OwnTargetsTests`: `kept(own, planned:)` keeps `planned.madeFor`.
  - `ManagedDecisionTests`: `@Test("a No on Sunday makes next Monday to Sunday the week at maintenance")`. The "No" is on a check-in dated Mon Dec 14, with today Sun Dec 13 and the next decision more than two weeks off: `breakWeek == DayRange(Dec 14, Dec 20)`. The same "No" with today Wed Dec 16: `DayRange(Dec 16, Dec 22)`, as now.
  - `ManagedDecisionTests`: `@Test("a No given on Sunday counts toward the next decision, not the one whose week ends that day")`. A carry-on decided for the deload Dec 7–13; a "No" on the check-in dated Dec 14, given on Dec 13. `update` on Dec 13 leaves the decision a carry-on. On Dec 14 the next decision week hasn't come, so nothing is decided yet either.
  - `ManagedDecisionTests`: `@Test("Sunday's check-in paces the cut that starts on Monday")`. `update` on Sunday, with a check-in dated tomorrow, sets the rate of the cut that starts tomorrow to `paced`.

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter "WeeklyCheckInTests|ManagedDecisionTests|OwnTargetsTests"`
Expected: FAIL to compile (`dueDay`, `newest`, `madeFor`, `PhaseStamp` and `on:` aren't defined).

- [ ] **Step 3: Implement** the Interfaces, and pass `on: today` at the analysis's two call sites. Each doc comment keeps its voice ("A check-in made on Sunday is dated the Monday its targets start, so the check-in in force on a day needs no change anywhere.").

- [ ] **Step 4: Run NutritionEngine's tests**

Run: `Scripts/build.sh test NutritionEngine` (`STRICT=1`)
Expected: PASS, with no existing test changed: no check-in is dated tomorrow yet.

- [ ] **Step 5: Commit**: "Record which phase a check-in was made for".

---

### Task 8: The check-in is made on Sunday for the week ahead

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Energy.swift` (`CheckIns.isDue`), `WeekCheckIn.swift` (`shown`), `Pace.swift` (`PhasePace.nextCheckIn`)
- Modify: `Analysis.swift` (lines 294–437, and `MacroAnalysis`'s fields around line 122), `ManagedAnalysis.swift` (line 84), `OwnTargets.swift` (lines 149 and 183)
- Test: `WeeklyCheckInTests.swift`, `PhasePaceTests.swift`, `ManagedAnalysisTests.swift`, `ManagedRunTests.swift`

**Interfaces:**
- Consumes: Task 7's pieces; `ManagedPlan.update`; Task 6's `PhasePlanner.check(_:input:from:)` and `changeDay`.
- Produces:
  - `CheckIns.isDue(last:today:)` is `today >= next(after: last.day).adding(days: -1)`. Every caller passes `CheckIns.newest(...)`, never the one in force.
  - `WeekCheckIn.shown` reads `CheckIns.newest(checkIns, today:)`. Its `days(until:) <= shownDays` is unchanged, so a check-in made Sunday and dated Monday is shown Sunday through Wednesday.
  - `PhasePace.nextCheckIn(last:today:)` returns `next(after: last.day).adding(days: -1)`: the Sunday it's made, or `today` when one's due.
  - On `MacroAnalysis`:
    - `public var checkInToday: CheckIn?`: the check-in in force today, which is the due one only when it's dated today.
    - `public struct NextWeek: Hashable, Sendable { public var day: Day; public var targets: DailyTargets; public var phase: PlannedPhase? }` and `public var nextWeek: NextWeek?`. Set while the newest check-in is dated after today: its day; that day's targets as `targetsThen` gives them (its life modes and a deload included); and the phase on that day when it isn't today's (by id), else nil.
- The analysis, in order:
  1. `checkIn` = the one in force today (unchanged); `newest = CheckIns.newest(state.checkIns, today: today)`.
  2. `decided = state.plan.flatMap { ManagedPlan.update($0, input: managed) } ?? state.plan`, before any due check-in is appended.
  3. When `CheckIns.isDue(last: newest, today: today)`:
     - `day = CheckIns.dueDay(last: newest, today: today)`;
     - `dueCheckIn = review(previous: checkIn, ..., today: today, on: day, phase: ManagedPlan.checkInPhase(decided, on: day, input: managed), ...)`;
     - `planCheck` from `PhasePlanner.check(decided, input: input, from: day)`;
     - waist and `updatedAt` as now.
  4. Otherwise, when `newest` is dated after today, its `madeFor` is non-nil, and that stamp isn't `PhaseStamp` of `decided`'s phase on its day, make it again:
     - the same review, `on: newest.day`, `previous: checkIn`;
     - `answers` and `waist` kept, `planCheck` recomputed;
     - `updatedAt = newest.updatedAt.addingTimeInterval(0.001)`;
     - set as `dueCheckIn`, so the app's `saveMade` saves it over the old copy.
  5. Today's targets, `planToday`, the deload week's targets, `OwnTargets.inForce(due:)`, `ManagedAnalysis`'s line 84 and `OwnTargets`' lines 149 and 183 read `checkInToday`, never a check-in dated tomorrow.
  6. `analysis.planCheck` comes from `PhasePlanner.check(plan, input: input, from: PhasePlanner.changeDay(checkIn: (dueCheckIn ?? newest).day, today: today))`.
  7. `weekCheckIn` from `CheckIns.shown(state.checkIns + [dueCheckIn], ...)`.

- [ ] **Step 1: Write the failing tests**
  - `WeeklyCheckInTests`: `@Test("due on the Sunday before the Monday nearest a week on, and dated that Monday")`:

```swift
let last = checkIn(on: Day(year: 2026, month: 12, day: 7))
#expect(!CheckIns.isDue(last: last, today: Day(year: 2026, month: 12, day: 12)))
#expect(CheckIns.isDue(last: last, today: Day(year: 2026, month: 12, day: 13)))
// Not opened until Wednesday: dated Wednesday, and the next is due the Sunday after.
#expect(CheckIns.isDue(last: checkIn(on: Day(year: 2026, month: 12, day: 16)), today: Day(year: 2026, month: 12, day: 20)))
#expect(!CheckIns.isDue(last: checkIn(on: Day(year: 2026, month: 12, day: 16)), today: Day(year: 2026, month: 12, day: 19)))
```

  - `WeeklyCheckInTests`: rework `simulatedPerson` into a person who checks in on Sundays. Each check-in is dated the Monday after. A Sunday missed is made Monday and dated Monday. `shown` shows the Monday-dated check-in from Sunday through Wednesday.
  - `WeeklyCheckInTests`: `@Test("on Sunday, next week's check-in is made, dated Monday, and today keeps this week's numbers")`. Analyse a person's own cut on Sun Dec 13, with the last check-in on Mon Dec 7:
    - `dueCheckIn?.day == Dec 14`;
    - `analysis.targets.kcal` is Dec 7's;
    - `nextWeek?.day == Dec 14` and `nextWeek?.targets.kcal == dueCheckIn?.kcal`;
    - analysed again the same day with the due check-in saved: `dueCheckIn == nil`, the same `nextWeek`.
  - `PhasePaceTests`: `nextCheckIn(last: <dated Mon Dec 14>, today: Tue Dec 15) == Sun Dec 20`.
  - `ManagedRunTests`: `@Test("the owner's Sunday: the check-in is for Monday's cut, made after the deload's decision")`. A managed reverse diet Nov 3–Dec 13; Lift's deload Dec 7–13; today Dec 13; the last check-in Dec 7.
    - `dueCheckIn?.madeFor == PhaseStamp(<the cut from Dec 14>)`, with the cut's calories, under maintenance.
    - `managedUpdate` has the cut from Dec 14.
    - With the deload Dec 9–15 instead: the check-in is still for the cut from Dec 14, and `nextWeek?.targets` for Monday is the deload's maintenance.
  - `ManagedAnalysisTests`: `@Test("next week's check-in is made again when Monday's phase changes, its answers kept")`. A saved check-in dated Dec 14, stamped for a reverse diet, with answers; the plan now has a cut from Dec 14. Analysed on Dec 13:
    - `dueCheckIn?.id == CheckIn.id(for: Dec 14)` and `madeFor` is the cut's stamp;
    - its `answers` are the saved ones and `updatedAt == saved.updatedAt + 0.001s`;
    - analysed again with it saved: `dueCheckIn == nil`;
    - a saved one with `madeFor == nil` is left alone.
  - `ManagedAnalysisTests`: `@Test("two devices make the same Sunday check-in")`. Two analyses of the same state on Dec 13 give equal `dueCheckIn`s: id, day, numbers, `madeFor` and `updatedAt`.

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter "WeeklyCheckInTests|PhasePaceTests|ManagedAnalysisTests|ManagedRunTests"`
Expected: FAIL: the check-in is due and dated Monday, `nextWeek` and `checkInToday` don't exist, and the owner's check-in is made for the reverse diet.

- [ ] **Step 3: Implement** `isDue`, `shown`, `nextCheckIn`, then the analysis order above.

- [ ] **Step 4: Run NutritionEngine's tests, and time the analysis**

Run: `Scripts/build.sh test NutritionEngine` (`STRICT=1`)
Expected: PASS once tests that pinned a check-in made on Monday are updated per the Global Constraints (`FastingTests`, `DeloadTests`, `CutHistoryTests`, `SimulatedEaterTests`, `OwnTargetsTests`, `UpNextTests`, `WeekAnswersTests`). `AnalysisBenchmarkTests` stays within its budget: step 2 runs `update` once more, and it forecasts only in a decision week.

- [ ] **Step 5: Commit**: "Make the weekly check-in on Sunday for the week ahead".

---

### Task 9: Own targets set or given up on Sunday carry over

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/OwnTargets.swift`
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift` (`saveOwn`, line 1703)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/OwnTargetsTests.swift`

**Interfaces:**
- Produces: `public static func carried(_ next: CheckIn, after today: CheckIn) -> CheckIn?` on `OwnTargets`.
  - With `today` the person's own: `kept(today, planned: next.planned ?? next)`.
  - With `today` the plan's and `next` own: `next`'s plan side as the plan's check-in (status `.updated`).
  - Otherwise nil.
  - The result keeps `next`'s id, day, answers, waist and `madeFor`.
- App: `saveOwn`, after saving, carries over to a stored check-in dated `today + 1`, when there is one, through `saveForItsDay`.

- [ ] **Step 1: Write the failing test** `@Test("own targets set on Sunday carry over to next week's check-in, and going back does too")`:
  - Monday's plan check-in, with Sunday's own record: `carried` is `.manual`, has the own numbers, and has `plan == Monday's plan numbers`, `answers` and `madeFor` kept.
  - Monday's carried check-in, after a plan record on Sunday: back to Monday's plan numbers.
  - Two plan check-ins: nil.

- [ ] **Step 2: Run it and see it fail**

Run: `cd Packages/NutritionEngine && swift test --filter OwnTargetsTests`. Expected: FAIL to compile.

- [ ] **Step 3: Implement** `carried`, then `saveOwn`.

- [ ] **Step 4: Run the tests**

`Scripts/build.sh test NutritionEngine` (`STRICT=1`): PASS. Mac only: `Scripts/build.sh unit macro` (`OwnTargetsAppTests`).

- [ ] **Step 5: Commit**: "Carry own targets set on Sunday into next week".

---

### Task 10: Stadig Macro shows next week from Sunday

**Files:**
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift`: realign once on load; `keepPlan` (1778), `putAwayCheckIn` (1788), `weekAnswers` (1860), `answer` (1865) read `CheckIns.newest`.
- Modify: `Apps/MacroTrack/iOS/Today/TodayModel.swift` (`answerableCheckIn`, 80–84), `Apps/MacroTrack/iOS/Today/UpNextSection.swift` (`CheckIn.eyebrow`, 248–250)
- Modify: `Apps/MacroTrack/iOS/Plan/PlanView.swift` (`TargetsCard` 252–300, the phase card, `NextCheckInRow` 476–505)
- Modify: `Apps/MacroTrack/iOS/MealPrep/MealPrepModel.swift` (`planTargets`, lines 21–28 and its two callers)
- Test: `Apps/MacroTrack/Tests/WeekCheckInAppTests.swift`, `ManagedPlanAppTests.swift`

**Interfaces:**
- Consumes: `PhasePlan.onWeeks(today:)` (Task 4), `CheckIns.newest` (Task 7), `PhasePace.nextCheckIn` (Task 8), `MacroAnalysis.nextWeek` (Task 8).
- On load: when `plan?.onWeeks(today: today)` is non-nil, save it under the plan's id, before the analysis, as the managed update is saved. Two devices realigning the same copy write the same record.
- `CheckIn.eyebrow(today:)`: "Next week" when `day > today`; otherwise as now.
- Plan's targets card, while `analysis.nextWeek` is set: a line under today's numbers, "From Monday · 2,300 kcal · 180 P · 230 C · 60 F" in the card's numeral style (the weekday from `nextWeek.day`, so a late check-in reads right). The phase card adds "<Kind> from Monday" when `nextWeek.phase` is set. Both get `accessibilityIdentifier("plan.nextWeek")` and `("plan.nextPhase")`.
- `NextCheckInRow` reads "Check-in Sunday" (the weekday of `nextCheckIn`).
- `MealPrepModel.planTargets(from start: Day) -> PlanTargets` reads `model.targets(on: start)` (falling back as now), and the callers pass the plan's first day.

- [ ] **Step 1: Write the failing app tests** (Mac):
  - `WeekCheckInAppTests`: `@Test func sundayCheckIn()`, on a model dated Sunday with a check-in last Monday. After load, a check-in dated Monday is saved; `model.targets(on: today)` is this week's; `model.analysis?.nextWeek?.day == today + 1`. Answering the questions saves them on the Monday-dated check-in.
  - `ManagedPlanAppTests`: `@Test func ownersSunday()`. The owner's case through the model: a stored plan with the reverse diet to Tue Dec 15 and the cut from Wed Dec 16, deload Dec 9–15, today Sun Dec 13. After load, the saved plan's cut starts Mon Dec 14. Replan's offer and the plan after "Use this plan" have the same phase ranges.
  - A meal plan made on Sunday for Monday is sized to `nextWeek.targets`.

- [ ] **Step 2: Run them and see them fail**: `ONLY=WeekCheckInAppTests Scripts/build.sh unit macro` (Mac).

- [ ] **Step 3: Implement** the Interfaces. Use `Components/Stadig.swift` (`Ink`, `.numeral`), no new colours.

- [ ] **Step 4: Verify**
  - Mac: `Scripts/build.sh unit macro`, `Scripts/build.sh macro`, `Scripts/build.sh mac macro`, `Scripts/build.sh vision macro`: all PASS with zero warnings.
  - The `run-app` skill: seed a Sunday and look at Today's Up next row, Plan's targets and phase cards, and meal prep; then the same on Monday. Write what was checked in `agent-docs/verification.md`.
  - Without a Mac, list each of these as not run.

- [ ] **Step 5: Commit**: "Show next week's targets on Sunday, and put running plans on the weeks".

---

### Task 11: Docs, changelog and decisions

**Files:**
- Modify: `docs/macro.md` (line 6 "The week's check-in", lines 37–54 "The plan Stadig Macro runs", DEBUG launch arguments if any were added), `docs/lift.md` (lines 54–64 Scheduler, 160–176), `CHANGELOG.md` (Unreleased), `agent-docs/decisions.md`, `docs/package-tests.md`

- [ ] **Step 1: Write the docs**
  - `docs/macro.md`: the check-in is made on Sunday, dated Monday, and made again when Monday's phase changes; phases end on Sundays; the landing rule; Replan; the one-off realignment.
  - `docs/lift.md`: blocks end on Sundays; trips and early deloads; the one-off adjustment.
  - `CHANGELOG.md`, in the person's words: "Stadig Macro: the weekly check-in comes on Sunday, with next week's targets, so you can shop and prep for them. Plans change on Mondays, and Replan shows the plan you'll get." and "Stadig Lift: blocks start on Mondays and deloads run Monday to Sunday; a block running now may end a few days early or late so the next starts on a Monday."
  - `agent-docs/decisions.md`: the spec's "My calls" list.
  - `docs/package-tests.md`: the new suites and tests (Phases on the weeks; the owner's Sunday; two devices' Sunday check-in; vacations on the weeks).

- [ ] **Step 2: Check**: `Scripts/build.sh lint` clean; `grep -rn "Lift Track\|Macro Track\|The System" docs CHANGELOG.md` finds nothing new.

- [ ] **Step 3: Commit** the docs: "Document Monday weeks and the Sunday check-in", then push `claude/serene-cori-ictw6p` (`git push -u origin claude/serene-cori-ictw6p`, retrying network errors up to 4 times).
