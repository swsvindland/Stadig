# Stadig Macro's managed fat-loss plan: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A person whose goals include Leaner starts one plan and Stadig Macro runs it to their finish line: cuts paced by the waist, a slow-gain block between them, mini-cuts where they fit, decisions on Stadig Lift's deload weeks, three questions on the weekly check-in, and Replan.

**Architecture:** Approach A from the design. The rules live in NutritionEngine: a resting-burn floor in `Targets`, new optional fields on `CheckIn`, `PhasePlan` and `MacroSettings`, and a new `ManagedPlan` that starts, forecasts, decides and replans a plan whose `managed` flag is set. `MacroAnalyst.analyse` hands the app a rewritten plan when the rules change it, and the app saves it under the same id, as it saves a due check-in. SystemCore's `BlockScheduler` changes to 4-to-8-week blocks and ignores phases under 4 weeks. Nothing either app publishes changes.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI, Swift Testing, local packages NutritionEngine and SystemCore; Apple frameworks only.

**Spec:** `docs/superpowers/specs/2026-12-05-macro-managed-fat-loss-design.md`. Read it first: it has the why, and the exact copy for the questions and answers.

**Where to work:** a worktree of your own: `git worktree add .claude/worktrees/managed-fat-loss -b claude/managed-fat-loss`, run everything from it, and commit there with plain `git add <paths>` (no shared index). Push the branch and open a pull request at the end; don't push `main`.

## Global Constraints

- No other fitness brand's name, or its programs', apps', coaches' or methods' names, anywhere: code, comments, tests, docs, commit messages, the pull request.
- People read "Stadig Lift" and "Stadig Macro"; code keeps `LiftEngine`, `NutritionEngine`, `SystemCore`, `Apps/MacroTrack`.
- New stored fields are optional and decode as nil from older records (synthesized `Codable`, as `CheckIn.plan` and `planCheck` do). No new cases on an existing stored enum (`CheckIn.Status`): older builds would fail to decode them.
- Nothing published changes: `NutritionSummary`, `AppSummary` and `SystemCalendar` keep their shape and schema versions.
- Dates come in as `today: Day` (and a calendar where one's needed); nothing in the rules reads `Date()` except a record's `updatedAt`.
- Decisions are deterministic: the same records and the same `today` give the same plan, phase ids included, and applying a change twice changes nothing.
- Screens use `Components/Stadig.swift` (`Ink`, `.inkCard`, `Pill`, `.numeral`); every interactive view gets an `accessibilityIdentifier("screen.element")` and a readable label.
- Logic in packages with tests; the app holds views and wiring. No `*.xcodeproj` edits (synchronized folders pick up new files).
- Lint clean (`Scripts/build.sh lint`), zero warnings (`STRICT=1`), before every commit.
- Commit messages: short imperative summary of what changed for the person, a body with why and what wasn't verified, ending `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

- **No tape, no body fat, no height.** A fresh install without Stadig Lift and with no height in the profile: the managed cut runs at 0.5%, Plan asks for a tape, the finish line falls back to the default height (177 cm men, 165 cm women), and nothing divides by zero. Test in Task 5.
- **Two devices, one decision.** Both devices analyse the same deload before syncing: they must write the same plan (same id, same phase ids, same decision), and the second application must change nothing. Tests in Task 8 (engine) and Task 11 (two models over one store).
- **A deload that moves after Macro decided.** Stadig Lift deloads early, or a vacation stretches the deload: the stored decision is for the old week. Macro decides again for the week the calendar now shows, and the cut ends at its end. Test in Task 8.
- **Late and replaced check-ins.** A check-in made on a Tuesday because Monday's app wasn't opened, and today's check-in replaced by a plan started or replanned today: "two weeks running" counts weekly check-ins, not calendar Mondays, and answers and the waist survive the replacement. Tests in Task 8 and Task 11.
- **The person's own targets during a managed cut.** With `.manual` check-ins in force, weeks still count as cutting from the plan's numbers carried under them (`CheckIn.planned`), and decisions still land. Test in Task 4.

---

### Task 1: Stadig Lift's blocks run 4 to 8 weeks

**Files:**
- Modify: `Packages/SystemCore/Sources/SystemCore/Schedule/Blocks.swift` (`BlockScheduler`, `PhaseFit` doc)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Replan.swift:107-109` (comment only, if its wording no longer holds)
- Test: `Packages/SystemCore/Tests/SystemCoreTests/CoreLogicTests.swift` (`ScheduleTests`)
- Docs: `docs/lift.md` (the Scheduler's block lengths and short phases)

**Interfaces:**
- Produces: `BlockScheduler.loadingRange == 3...7`; `BlockScheduler.shortestRemainder == 28` (days: fewer left in a phase can't shape a block); `BlockScheduler.shortestPhase == 28` (days: a span shorter than this never counts as a phase change). `fit(start:phases:experience:)` and `phaseChange(in:phases:)` keep their signatures.

Rules:
- `fit`: while the days from `start` to the end of the phase found are fewer than `shortestRemainder` and another phase follows, move on to the next phase (a loop, so a short remainder followed by a one-week break joins the phase after both). With no phase following, return nil (Stadig Lift chooses). `weeks` = days to that phase's end / 7, rounded, no longer floored at 2. `blocks = min(max(1, round(weeks / usual), ceil(weeks / 8)), max(1, weeks / 4))`, so no block is under 4 weeks; `total = ceil(weeks / blocks)`, `loading = total - 1`. The lead sentence for a joined phase keeps its wording ("Stadig Macro's lean bulk ends 14 days after this block starts, so it's planned for the cut after it.").
- `phaseChange`: skip a span boundary when the span ending there, or the span starting the day after, is shorter than `shortestPhase` days. The window stays `start + shortestRemainder - 1` to `effectiveDeloadStart - lateChangeDays - 1`; a phase ending in the block's first four weeks isn't reported, because `fit` plans such a block for the phase after it, and `Replan.drift`'s phase check (day `shortestRemainder - 1` of the block) covers a block planned for the wrong phase.

- [ ] **Step 1: Write the failing tests** in `ScheduleTests`

```swift
@Test("Blocks are 4 to 8 weeks from every path")
func blocksAreFourToEightWeeks() {
    for kind in PhaseKind.allCases { for experience in TrainingExperience.allCases {
        let weeks = BlockScheduler.loadingWeeks(phase: NutritionPhase(kind: kind, source: .macroTrack).effects, experience: experience)
        #expect((3...7).contains(weeks), "\(kind) \(experience)")
    } }
    for length in 4...20 { for kind in [PhaseKind.cut, .miniCut, .leanBulk, .maintenance] {
        let fit = BlockScheduler.fit(start: start, phases: [macro(kind, weeks: length, from: start)], experience: .intermediate)
        #expect(fit.map { (3...7).contains($0.loadingWeeks) } == true, "\(kind) \(length) weeks")
    } }
}

@Test("A phase with under four weeks left is planned with the phase after it, or left to Stadig Lift")
func underFourWeeksJoinsTheNext() throws {
    let bulk = macro(.leanBulk, weeks: 6, from: start.adding(weeks: -4))
    let cut = macro(.cut, weeks: 8, from: start.adding(weeks: 2))
    let fit = try #require(BlockScheduler.fit(start: start, phases: [bulk, cut], experience: .intermediate))
    #expect(fit.phase == cut && fit.blocks == 2 && fit.loadingWeeks == 4)
    #expect(fit.reason.hasPrefix("Stadig Macro's lean bulk ends 14 days after this block starts, so it's planned for the cut after it."))
    #expect(BlockScheduler.fit(start: start, phases: [bulk], experience: .intermediate) == nil)
}

@Test("A short mini-cut inside a block isn't a phase change; a long phase starting there is")
func shortPhasesAreNoChange() throws {
    let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 7)
    let bulk = macro(.leanBulk, weeks: 16, from: start.adding(weeks: -2))   // ended by the mini-cut
    let miniCut = macro(.miniCut, weeks: 3, from: start.adding(days: 28))
    let after = macro(.maintenance, weeks: 8, from: start.adding(days: 49))
    #expect(BlockScheduler.phaseChange(in: block, phases: [bulk, miniCut, after]) == nil)
    let cut = macro(.cut, weeks: 8, from: start.adding(days: 28))
    #expect(BlockScheduler.phaseChange(in: block, phases: [bulk, cut])?.end == start.adding(days: 27))
}

@Test("The owner's run fits as planned: a 10-week cut, a 5-week gain and an 8-week cut")
func theOwnersRun() {
    // Blocks back to back from `fit`: 5, 5, 5, 4, 4 weeks, each phase ending with a block.
}
```

Also update the tests this changes: `aBlockEndsWithMacrosPhase` (two weeks left of a lone phase is now nil; with a cut after it, the block is planned for the cut), `aPhaseEndedEarlyEndsAtTheNext` (two weeks of cut and a two-week diet break: `fit.phase` is the diet break, `loadingWeeks == 3`), `blocksFollowAYearOfPhases` (every block `(4...8).contains(weeksTotal)`, a block that's the last of its phase ends on a phase end except where that phase is under four weeks, `phaseChange` nil for each, `blocks == 10`, `block == day`).

- [ ] **Step 2: Run them and see them fail**

Run: `cd Packages/SystemCore && swift test --filter ScheduleTests`
Expected: FAIL in the four new tests and the three updated ones.

- [ ] **Step 3: Change `loadingRange`, `shortestRemainder`, add `shortestPhase`, and the `fit`/`phaseChange` rules above**

- [ ] **Step 4: Run SystemCore and LiftEngine and see them pass**

Run: `Scripts/build.sh test SystemCore && Scripts/build.sh test LiftEngine`
Expected: PASS. Where a LiftEngine test (`GeneratorTests`, `ReplanTests`) pinned a 2- or 3-week block or 8 loading weeks, update it to the new length and say so in the commit body.

- [ ] **Step 5: Stadig Lift plans its next block from a managed forecast**

Beside the Stadig Lift app test that plans a block from Stadig Macro's published plan (find it with `grep -rn "nutrition" Apps/LiftTrack/Tests`), add one: with Stadig Macro's 15-week cut and a 5-week lean bulk after it in the shared container, the block Stadig Lift plans from the cut's start is 4 loading weeks and the deload, and the one from the bulk's start is too.

Run: `Scripts/build.sh unit lift && Scripts/build.sh ios`
Expected: PASS, no warnings.

- [ ] **Step 6: Update `docs/lift.md`'s Scheduler paragraph** (4-to-8-week blocks; a phase with under four weeks left joins the next; a phase shorter than four weeks isn't a phase change) **and commit**

```bash
git add Packages/SystemCore Packages/LiftEngine docs/lift.md
git commit -m "Keep Stadig Lift's blocks between 4 and 8 weeks"
```

---

### Task 2: Calories stop at resting burn, and the water hold follows the plan

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Energy.swift` (resting burn for a profile; `CheckIns.start`, `review`, `reviewPlan`; the water hold)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Targets.swift` (`calories`, `today`, new `floor`, `deliveredRate`)
- Modify every caller: `Analysis.swift`, `History.swift`, `Apps/MacroTrack/iOS/App/AppModel.swift` (`start`), `Apps/MacroTrack/iOS/App/SampleData.swift`, the Watch's `WristSample`, and the tests (`DeloadTests`, `OwnTargetsTests`, `SimulatedEaterTests`, `StepCheckInTests`, `WeekCheckInAppTests`)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/RestingFloorTests.swift` (new)

**Interfaces:**
- Produces:
  - `Energy.restingEnergy(profile: SharedProfile, kg: Double, on day: Day) -> Double`: Mifflin–St Jeor with the formula's fallbacks (height 177 cm, or 165 for women; age 35).
  - `Targets.floor(_ kind: PhaseKind?, restingKcal: Double) -> Double?`: `restingKcal` for `.cut`, `0.8 * restingKcal` for `.miniCut`, nil otherwise.
  - `Targets.calories(maintenance: Double, phase: PlannedPhase?, weightKg: Double, restingKcal: Double) -> Double`: the 25% cap goes; the +500 surplus cap stays; a deficit stops at the floor, and a floored number rounds up to the next 10 so it never lands under it.
  - `Targets.deliveredRate(kcal: Double, maintenance: Double, weightKg: Double) -> Double`: `(kcal - maintenance) * 7 / Energy.kcalPerKg / weightKg`.
  - `restingKcal: Double` added (required, no default) to `CheckIns.start(_:today:maintenance:weightKg:referenceKg:restingKcal:)`, `CheckIns.review(previous:trend:usable:today:phase:weightKg:referenceKg:fallbackExpenditure:restingKcal:steps:longFast:)` and `Targets.today(...restingKcal:...)` (after `weightKg`).
  - `MacroAnalysis.restingKcal: Double`, computed once in `analyse` from the profile and the trend weight.

Copy:
- A check-in whose deficit stopped at the floor appends: "Cutting at 0.8% a week, as fast as your resting burn allows." (the delivered rate, to 0.05%, `Format`-style with no trailing zeros).
- The water hold in a deficit: "Weight is falling more than half a percent a week faster than planned, which is mostly water. Holding until it settles." The old sentence stays for everything else.

Water hold rule (replacing `abs(observation.weeklyKg) > weightKg * 0.01`): hold when `observation.weeklyKg > weightKg * 0.01`, or `observation.weeklyKg < min(-weightKg * 0.01, plannedKg - weightKg * 0.005)` where `plannedKg = (phase?.ratePerWeek ?? 0) * weightKg`.

- [ ] **Step 1: Write the failing tests** (the test profile is `profile(goals: [.leaner])`: male, born 1991, 180 cm; resting burn at 100 kg on Monday 7 December 2026 is 1,955 kcal)

```swift
@Test("Resting burn comes from the profile, with the formula's fallbacks")
func restingBurn() {
    #expect(Energy.restingEnergy(profile: profile(goals: [.leaner]), kg: 100, on: Day(year: 2026, month: 12, day: 7)) == 1_955)
}
@Test("A cut stops at resting burn, and says the pace it delivers")
func cutFloor() {
    let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday)
    #expect(Targets.calories(maintenance: 2_800, phase: cut, weightKg: 100, restingKcal: 1_955) == 1_960)
    #expect(abs(Targets.deliveredRate(kcal: 1_960, maintenance: 2_800, weightKg: 100) - -0.007636) < 0.00001)
}
@Test("A mini-cut stops at 80% of resting burn")
func miniCutFloor() { /* miniCut −0.015 at 2,800 and 100 kg → 1,570 */ }
@Test("A 1% cut the old 25% cap held at 2,400 gets its 2,100")
func noQuarterCap() { /* cut −0.01 at 3,200 and 100 kg → 2,100 */ }
@Test("A gentle cut and a lean bulk are as before")
func untouched() { /* cut −0.005 at 2,800 → 2,250; leanBulk 0.0025 → 3,080 */ }
@Test("A planned 1% cut losing 1.2% a week isn't held as water; 1.6% is, and maintenance at 1.2% still is")
func waterHoldFollowsThePlan() {
    // 21 days of weigh-ins falling 1.2 kg (then 1.6 kg) a week from 100 kg and 1,700 kcal logged
    // each day, through Energy.trend; review with phase cut −0.01 → status .updated, then .holding
    // with the deficit sentence; with a maintenance phase at 1.2 kg a week → .holding, old sentence.
}
```

Update `PhaseChangeTests.cutDietBreakCut`'s 2,100 (the old cap at 2,800) to what the floor gives at its rate (`max(2,800 + rate × 1,100, 1,955)`, rounded), and any other test that leaned on the 25% cap.

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter RestingFloorTests`
Expected: FAIL to compile (`restingKcal:` and the new functions don't exist).

- [ ] **Step 3: Implement the functions and thread `restingKcal` through every caller** (the app passes `analysis.restingKcal`; `SampleData` and `WristSample` compute it with `Energy.restingEnergy(profile:kg:on:)`).

- [ ] **Step 4: Run the package and see it pass**

Run: `STRICT=1 Scripts/build.sh test NutritionEngine`
Expected: PASS, no warnings.

- [ ] **Step 5: Build Stadig Macro and its Watch app**

Run: `Scripts/build.sh macro && Scripts/build.sh macro-watch`
Expected: builds, no warnings.

- [ ] **Step 6: Commit**

```bash
git add Packages/NutritionEngine Apps/MacroTrack
git commit -m "Floor cut calories at resting burn instead of a 25% cap"
```

---

### Task 3: The check-in keeps the week's answers and tape, and a flat scale in a bulk can wait

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Energy.swift` (`CheckIn` fields, `review`'s grace)
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/WeekAnswers.swift`
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/WeekAnswersTests.swift` (new), `FlatScaleTests.swift` (new)

**Interfaces:**
- Produces:
  - `public enum Hunger: String, Codable, Sendable, CaseIterable { case notReally, some, aLot, allTheTime }` with `label` "Not really", "Some", "A lot", "All the time".
  - `public enum Tiredness: String, … { case fresh, fine, tired, wipedOut }`, labels "Fresh", "Fine", "Tired", "Wiped out".
  - `public enum KeepGoing: String, … { case yes, notSure, no }`, labels "Yes", "Not sure", "No".
  - `public struct WeekAnswers: Hashable, Codable, Sendable { var hunger: Hunger?; var tiredness: Tiredness?; var keepGoing: KeepGoing?; var complete: Bool }` (all three answered), with the questions' text as statics: `"How hungry were you?"`, `"How tired?"`, `"Can you keep going?"`.
  - `public struct TapeReading: Hashable, Codable, Sendable { var cm: Double; var day: Day }`.
  - On `CheckIn`, optional and defaulted nil in `init`: `answers: WeekAnswers?`, `waist: TapeReading?` (the latest tape Macro saw that week), `graceWeeks: Int?` (weeks in a row the flat-scale grace has held).
  - `CheckIns.review(..., strengthTrend: Trajectory? = nil, ...)`.

Grace rule, in `reviewPlan` after the water and numbers guards, before expenditure moves: in a `.leanBulk`, with `strengthTrend` `.ahead` or `.onPace`, `abs(observation.weeklyKg) <= weightKg * 0.001`, the observed maintenance above `prior`, and `(previous?.graceWeeks ?? 0) < 2`: `make(prior, .holding, "Weight held, strength is climbing: calories hold.")` with `graceWeeks = (previous?.graceWeeks ?? 0) + 1`. Every other check-in has `graceWeeks` nil. Strength is the only signal read ("the work done" is left out; Task 14 records the call).

- [ ] **Step 1: Write the failing tests**

```swift
@Test("A check-in from before the answers decodes with none, and one with them round-trips")
func olderCheckInsDecode() throws { /* JSON of WeeklyCheckInTests.olderCheckInsDecode's shape → answers, waist, graceWeeks nil; encode/decode a full one → equal */ }

@Test("A flat scale in a lean bulk holds calories twice while strength climbs, then moves")
func flatScaleGrace() {
    // 80 kg flat for 21 days, 3,000 kcal logged, prior expenditure 2,700, leanBulk 0.0025, strength .ahead:
    // previous graceWeeks nil → .holding, reason "Weight held, strength is climbing: calories hold.", expenditure 2,700, graceWeeks 1
    // previous graceWeeks 1 → graceWeeks 2, still holding; previous graceWeeks 2 → .updated, graceWeeks nil, expenditure up
}
@Test("No grace with strength stalled, or with the scale falling")
func noGrace() { /* .stalled → .updated; −0.3 kg a week → .updated */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter "WeekAnswersTests|FlatScaleTests"`
Expected: FAIL to compile.

- [ ] **Step 3: Add the types, the fields and the grace**; `Analysis.swift` passes `strengthTrend: input.strengthTrend` to `review`.

- [ ] **Step 4: Run the package**

Run: `STRICT=1 Scripts/build.sh test NutritionEngine`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/NutritionEngine
git commit -m "Keep the week's answers on the check-in, and hold a bulk's flat scale while strength climbs"
```

---

### Task 4: Plan records, the finish line setting, and counting from the check-ins

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Phases.swift` (`PhasePlan` fields)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Records.swift` (`MacroSettings.finishWaistCm`)
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/CutHistory.swift`
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/CutHistoryTests.swift` (new)

**Interfaces:**
- Produces:
  - `public struct PlanDecision: Hashable, Codable, Sendable` with `deload: DayRange` (the week it was made for), `outcome: Outcome`, `cause: Cause`, `reason: String`, `keptCutting: Bool`, `offerDeclined: Bool?`, and `var offersKeepCutting: Bool` (cause is `.strength`, `.calories` or `.logging`, and not `keptCutting`). `enum Outcome: String { case carryOn, slowGain, cutAgain, finish }`; `enum Cause: String { case none, keepGoing, hunger, tiredness, strength, calories, logging, length, finishLine }`.
  - On `PhasePlan`, optional, defaulted nil in `init`: `managed: Bool?`, `goals: [OutcomeGoal]?` (the goals it was made for), `decision: PlanDecision?`, `breakWeek: DayRange?` (a week at maintenance after a "No" far from a deload); `var isManaged: Bool { managed == true }`.
  - `MacroSettings.finishWaistCm: Double?` (nil is the default line).
  - `extension CheckIn { var isDeficit: Bool }`: the plan's calories (`planned ?? self`) at least 5% under `expenditure`.
  - `public struct CutRun: Hashable, Sendable { var start: Day; static func current(_ checkIns: [CheckIn], through day: Day) -> CutRun?; func blocks(through end: Day, blockWeeks: Int) -> Int }`: the run of deficit check-ins back from the latest on or before `day`, however far apart (a non-deficit check-in ends it); `blocks` is `start…end` in weeks over `blockWeeks`, rounded, which can be 0.
  - `extension DietHistory { static func learned(from checkIns: [CheckIn], today: Day, setup: DietHistory) -> DietHistory }`: with a check-in 56 or more days before `today`, each of the last 16 seven-day spans ending today is a deficit week when the check-in in force at its end `isDeficit`; 12 or more of 16 is `.longCut`, else 4 or more of the last 8 is `.recentCut`, else `.none`. Fewer than 8 weeks of check-ins: `setup`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test("A plan saved before managed plans decodes as manual")
func olderPlansAreManual() throws { /* JSON without the keys → isManaged false, goals/decision/breakWeek nil */ }

@Test("Diet history is learned after 8 weeks of check-ins")
func dietHistoryLearned() {
    // 16 weekly deficit check-ins → .longCut; 5 of the last 8 → .recentCut;
    // 7 weeks of check-ins (all deficit) with setup .none → .none; 8 weeks, none in deficit, setup .longCut → .none
}

@Test("Two hand-chosen mini-cuts and a replan count as one run, in its second block at the deload")
func theStopgapCountsAsOneRun() {
    // weekly deficit check-ins from two 5-week mini-cut plans and a managed cut started in week 7:
    // CutRun.current(checkIns, through: week 9's Sunday).blocks(through: start + 69, blockWeeks: 5) == 2
}

@Test("A maintenance check-in ends the run")
func maintenanceEndsTheRun() { /* deficit, deficit, maintenance, deficit → run starts at the last */ }

@Test("Weeks on the person's own targets count from the plan's numbers under them")
func ownTargetsCount() { /* .manual check-in with plan MacroTargets 2,050 under expenditure 2,800, own kcal 2,600 → isDeficit */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter CutHistoryTests`
Expected: FAIL to compile.

- [ ] **Step 3: Implement the fields and `CutHistory.swift`**

- [ ] **Step 4: Run the package**

Run: `STRICT=1 Scripts/build.sh test NutritionEngine`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/NutritionEngine
git commit -m "Learn how long someone has been cutting from their check-ins"
```

---

### Task 5: The finish line and the cut's pace

**Files:**
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/ManagedPlan.swift` (`ManagedInput`, `FinishLine`, `ManagedPlan` with its constants and `cutRate`)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/FinishLineTests.swift` (new)

**Interfaces:**
- Consumes: `TapeReading`, `CheckIn.waist` (Task 3); `MacroSettings.finishWaistCm` (Task 4); `Targets.calories`, `deliveredRate` (Task 2).
- Produces:
  - `public struct ManagedInput: Sendable { var planner: PlannerInput; var checkIns: [CheckIn]; var deloads: [DayRange]; var finishWaistCm: Double?; var waistDay: Day?; var restingKcal: Double; var completeDays: Set<Day>; var lifeModes: [LifeModePeriod] }` (`checkIns` oldest first with the due one among them; `deloads` from `SystemCalendar`, empty without Stadig Lift; `waistDay` the day of Stadig Lift's latest measurements).
  - `public struct FinishLine: Hashable, Sendable { enum Measure { case waist(cm: Double), bodyFat(percent: Double) }; var measure: Measure; var isDefault: Bool; var toGo: Double?; var stale: Bool; static func make(_ input: ManagedInput) -> FinishLine; static func defaultWaist(heightCm: Double) -> Double; static func reached(_ input: ManagedInput) -> Bool }`.
    - Waist when Stadig Lift has one: the finish is `finishWaistCm ?? defaultWaist(height)`; `defaultWaist` is 0.46 × height to the nearest half centimetre; height falls back to 177 cm (165 for women). `stale` when `waistDay` is more than 56 days before today.
    - Else body fat when there's an estimate: the finish is 14% for men, 22% for women, 18% unspecified.
    - Else `toGo` nil.
    - `reached`: two different tape days at or under the finish line, from the check-ins' `waist` and today's tape.
  - `public enum ManagedPlan` constants: `cutBlocks = 3`, `slowGainWeeks = 5`, `slowGainRate = 0.0025`, `reverseRate = 0.001`, `miniCutRate = -0.015`, `miniCutWeeks = 2...6`, `finishMaintenanceWeeks = 10`, `decisionEvery = 35` (days, without a deload ahead), `kgPerWaistCm = 1.0`, `staleTapeDays = 56`.
  - `ManagedPlan.cutRate(_ line: FinishLine, heightCm: Double?, sex: BiologicalSex, previous: Double?) -> Double`: negative; waist: `−(0.005 + 0.005 × clamp(toGo / (0.1 × height), 0, 1))`; body fat: the fraction is `clamp(toGo / 10, 0, 1)`; nothing to go on: −0.005; `stale`: `previous` when there is one. Rounded to 0.0005.
  - `ManagedPlan.blockWeeks(_ experience: TrainingExperience) -> Int`: `BlockScheduler.loadingWeeks(phase: NutritionPhase(kind: .cut, source: .macroTrack).effects, experience:) + 1`.
  - `ManagedPlan.toGoKg(_ line: FinishLine, weightKg: Double) -> Double?`: waist cm × `kgPerWaistCm`, or body-fat points × weight / 100.

- [ ] **Step 1: Write the failing tests**

```swift
@Test("The default finish line is 0.46 of height, to half a centimetre")
func defaultFinish() { #expect(FinishLine.defaultWaist(heightCm: 180) == 83); #expect(FinishLine.defaultWaist(heightCm: 177) == 81.5) }

@Test("The pace runs from 1% far from the line to 0.5% at it")
func paceCurve() {
    // height 180, finish 83: waist 101 → −0.01; 110 → −0.01; 92 → −0.0075; 92.5 → −0.0075; 83 → −0.005; 80 → −0.005
}
@Test("Body fat stands in for a missing tape, and with neither the cut runs at 0.5%")
func paceFallbacks() { /* male bf 24 → −0.01, 19 → −0.0075, 14 → −0.005; nothing → −0.005 and toGo nil */ }
@Test("A tape over eight weeks old keeps the last rate")
func staleTape() { /* waistDay today − 57, previous −0.0085 → −0.0085 and stale; today − 56 → curve */ }
@Test("No height, no tape, no body fat: 0.5% and the default height's line")
func nothingKnown() { /* profile without heightCm: defaultWaist(177) for the line, cutRate −0.005, no crash */ }
@Test("The finish line is reached on two tapes on different days")
func reachedOnTwoTapes() { /* check-in waists 82.5 (day a) and 82.8 (day b) → true; 82.5 seen by two check-ins on one day → false */ }
@Test("The person's own finish line wins over the default")
func ownLine() { /* finishWaistCm 86 → isDefault false, toGo from 86 */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter FinishLineTests`
Expected: FAIL to compile.

- [ ] **Step 3: Implement**

- [ ] **Step 4: Run the package**

Run: `STRICT=1 Scripts/build.sh test NutritionEngine`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/NutritionEngine
git commit -m "Give Leaner a finish line and pace a cut by the distance to it"
```

---

### Task 6: Mini-cuts at 1.5%, for 2 to 6 weeks, until a trip

**Files:**
- Modify: `Packages/SystemCore/Sources/SystemCore/Phase/NutritionPhase.swift:34` (`PhaseKind.typicalRate` for `.miniCut`)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Phases.swift` (`recommend`'s mini-cuts use the typical rate; `check`'s growing-waist mini-cut)
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/MiniCuts.swift`
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/MiniCutTests.swift` (new); update tests that pinned −0.0075 for a mini-cut (SystemCore and NutritionEngine)

**Interfaces:**
- Produces:
  - `PhaseKind.miniCut.typicalRate == -0.015`.
  - `PhasePlanner.check`: the bulk's growing-waist mini-cut is `PlannedPhase(kind: .miniCut, weeks: 3, start: today)` at the typical rate.
  - `public enum MiniCuts { static let weeks = 2...6; static func trip(_ periods: [LifeModePeriod], today: Day) -> DayRange?; static func phase(_ range: DayRange) -> PlannedPhase; static func weeks(toLoseKg: Double, ratePerWeek: Double, weightKg: Double) -> Int }`
    - `trip`: the first undeleted `.vacation` starting 14 to 42 days after today; the range is today through the day before it.
    - `phase`: a mini-cut over exactly that range (`weeks` rounded up, `endedEarly` on the range's last day when it isn't whole weeks).
    - `weeks(toLoseKg:…)`: `ceil(kg / (|rate| × weight))` clamped to `weeks`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test("Until your trip: a vacation 20 days out gives a mini-cut ending the day before it")
func untilTheTrip() throws {
    let range = try #require(MiniCuts.trip([vacation(from: today.adding(days: 20))], today: today))
    #expect(range == DayRange(today, today.adding(days: 19)))
    let phase = MiniCuts.phase(range)
    #expect(phase.kind == .miniCut && phase.weeks == 3 && phase.end == today.adding(days: 19) && phase.ratePerWeek == -0.015)
}
@Test("A trip under two weeks or over six away isn't offered")
func tripsOutOfReach() { /* 13 days → nil; 43 days → nil; a deleted vacation → nil */ }
@Test("A bulk whose waist grows past its target gets three weeks at mini-cut pace")
func bulkMiniCut() { /* PhasePlanner.check on a leanBulk with leanness .higher → miniCut, weeks 3, rate −0.015 */ }
@Test("Mini-cut length from what's left")
func miniCutWeeks() { /* 3 kg at −0.01118 and 100 kg → 3; 0.5 kg → 2; 20 kg → 6 */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter MiniCutTests`
Expected: FAIL.

- [ ] **Step 3: Implement**

- [ ] **Step 4: Run both packages**

Run: `STRICT=1 Scripts/build.sh test SystemCore && STRICT=1 Scripts/build.sh test NutritionEngine && Scripts/build.sh test LiftEngine`
Expected: PASS (update any test that pinned 0.75% for a mini-cut, and say which in the commit).

- [ ] **Step 5: Commit**

```bash
git add Packages/SystemCore Packages/NutritionEngine
git commit -m "Run mini-cuts at 1.5% a week, for 2 to 6 weeks or until a trip"
```

---

### Task 7: The managed plan, its forecast, and Replan

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/ManagedPlan.swift`
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Phases.swift` (`check` returns nil for a managed plan; `PlannedPhase` gets a deterministic id helper)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/ManagedPlanTests.swift` (new)

**Interfaces:**
- Consumes: Tasks 2 to 6.
- Produces:
  - `PlannedPhase.stableID(start: Day) -> UUID`: `UUID(phaseNamespace, salt: start.ordinal)` with a new namespace constant beside `checkInNamespace`. Every phase `ManagedPlan` makes uses it, so two devices make identical phases.
  - `ManagedPlan.recommend(_ input: ManagedInput) -> PhasePlan`: for goals including `.leaner`, a managed plan (`managed: true`, `goals` the profile's), unless the finish line is already reached, `toGo <= 0` or Stadig Lift's physique is at the lean floor, which give `PhasePlanner.recommend`'s plan. Other goals: `PhasePlanner.recommend` with `goals` set and `managed` nil.
  - `ManagedPlan.replan(_ current: PhasePlan?, input: ManagedInput) -> PhasePlan`: the recommendation from today, with two rules. A cut or mini-cut in force today and a managed recommendation: the cut carries on (a `.cut` starting on the in-force phase's start day, paced and forecast as below, blocks counted by `CutRun`). Any other phase in force whose kind differs from the recommendation's first: that phase runs to the end of the next decision week (`decisionWeek`), and the recommendation's phases follow from the day after. Its `goals` are the profile's.
  - `ManagedPlan.decisionWeek(for phase: PlannedPhase, input: ManagedInput) -> DayRange?`: the deload in `input.deloads` running today or next to start; without one, the last 7 days of each 35-day span counted from `phase.start`, the one running today or next.
  - `ManagedPlan.forecast(from day: Day, input: ManagedInput, blocksDone: Int) -> [PlannedPhase]` (internal, tested through `recommend`).

Forecast rule, from a day with `toGoKg` left (via `toGoKg`) and the current pace:
1. If `toGoKg` ≤ what a mini-cut delivers in 6 weeks (`|deliveredRate(calories at miniCutRate)| × weight × 6`): a mini-cut of `MiniCuts.weeks(toLoseKg:…)` weeks, then maintenance for `finishMaintenanceWeeks`. Done.
2. Else a cut at `cutRate` of `min(cutBlocks - blocksDone, ceil(toGoKg / (|rate| × weight × blockWeeks)))` blocks. Its end: with a decision week ahead, that week's end plus the remaining blocks after it × `blockWeeks` × 7; otherwise blocks × `blockWeeks` weeks from its start.
3. Then, with kilos still to go: a slow-gain block of `slowGainWeeks` (a `.reverseDiet` at `reverseRate` when measured maintenance is 250 kcal or more under the formula, `recommend`'s `lowMaintenance`; else `.leanBulk` at `slowGainRate`), and back to 1 with `blocksDone` 0. Otherwise maintenance for `finishMaintenanceWeeks`.
4. With no distance known: a cut of `cutBlocks` blocks, a slow-gain block, another cut of `cutBlocks` blocks.
5. A reverse diet first when `recommend` would start with one (diet history `.longCut`, or `.recentCut` with low maintenance, and leanness not `.high`): one `slowGainWeeks` block of `.reverseDiet`, then 1–3.

Headline and reasons say what Macro will do and why, in the voice of `recommend` ("A cut paced by your waist: about 0.75% a week now, slowing as you near your finish line."); exact wording is the builder's.

- [ ] **Step 1: Write the failing tests** (male, 180 cm, 35, 100 kg, maintenance 2,800 measured, resting 1,955, intermediate, goals `[.leaner]`, today a Monday, no deloads unless said)

```swift
@Test("A 92 cm waist plans three cut blocks at 0.75%, then two blocks of maintenance")
func ninetyTwo() {
    // kinds [.cut, .maintenance], weeks [15, 10], cut rate −0.0075, isManaged, goals [.leaner]
}
@Test("A 100 cm waist plans three cut blocks, a slow gain, a mini-cut and maintenance")
func hundred() {
    // kinds [.cut, .leanBulk, .miniCut, .maintenance], weeks [15, 5, 3, 10], rates [−0.0095, 0.0025, −0.015, 0]
}
@Test("Close to the line, a mini-cut first")
func closeToTheLine() { /* waist 86 → [.miniCut 3, .maintenance 10] */ }
@Test("At the line, the usual recommendation, not managed")
func atTheLine() { /* waist 82 → == PhasePlanner.recommend(input.planner) apart from goals; isManaged false */ }
@Test("Without a tape, two cuts around a slow gain at 0.5%")
func noTape() { /* [.cut 15 @ −0.005, .leanBulk 5, .cut 15] */ }
@Test("After a long cut, a reverse diet block first")
func reverseFirst() { /* history .longCut → first .reverseDiet 5 @ 0.001 */ }
@Test("With Stadig Lift's deload three weeks out, the cut ends two blocks after it")
func fitsLiftsBlocks() { /* deloads [today+21…today+27] → cut weeks 14 (ends today+97) */ }
@Test("Other goals keep today's recommendation")
func otherGoals() { /* goals [.biggerAndStronger] → isManaged false, goals stamped */ }
@Test("Replan partway through a cut carries it on")
func replanCarriesTheCut() { /* manual mini-cut in force since 5 weeks ago, weekly deficit check-ins → replan's first phase .cut starting that day, isManaged */ }
@Test("A replan that wants something else waits for the deload's end")
func replanWaits() { /* managed cut in force, goals now [.biggerAndStronger], deload today+10…+16 → first phase the cut ending today+16, then the recommendation from today+17 */ }
@Test("The same input makes the same plan, phase ids included")
func deterministic() { /* recommend twice → phases equal */ }
@Test("A managed plan gets no weekly plan check")
func noPlanCheck() { /* PhasePlanner.check on a managed cut with strength .regressing → nil */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter ManagedPlanTests`
Expected: FAIL.

- [ ] **Step 3: Implement**

- [ ] **Step 4: Run the package**

Run: `STRICT=1 Scripts/build.sh test NutritionEngine`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/NutritionEngine
git commit -m "Plan a Leaner goal as cuts and slow gains to the finish line"
```

---

### Task 8: Decisions on Stadig Lift's deload weeks

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/ManagedPlan.swift` (`update`, `keepCutting`)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Targets.swift` (`today` honours `plan.breakWeek`)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/ManagedDecisionTests.swift` (new)

**Interfaces:**
- Consumes: Tasks 4, 5, 7.
- Produces:
  - `ManagedPlan.update(_ plan: PhasePlan, input: ManagedInput) -> PhasePlan?`: the plan as the rules have it today, or nil when nothing changes (compare phases, `decision` and `breakWeek`, not `updatedAt`). Only for `isManaged` plans. In order:
    1. **Pace:** with a check-in dated today and a `.cut` in force, its `ratePerWeek` becomes `cutRate` (previous: its own rate).
    2. **A "No" far from a deload:** the latest check-in on or before today says `.no`, a cut or mini-cut is in force, no `breakWeek` ends on or after that check-in's day, and the next decision week (a mini-cut: its end) starts more than 14 days from today: `breakWeek = today…today+6`.
    3. **Decision:** a cut, or a managed slow-gain block, in force since before the decision week, and today in that week. With no `decision` for this exact week: decide. With one for this week whose outcome is `.carryOn` and not `keptCutting`: look again at the answer rules only.
  - Deciding a cut, first that holds: the finish line reached, or Stadig Lift's physique at the lean floor → `.finish` (`.finishLine`). A "No" on any check-in since the last decision's week (or the run's start) → `.slowGain` (`.keepGoing`). `.allTheTime` hunger on the last two weekly check-ins → (`.hunger`); `.wipedOut` on both → (`.tiredness`). `CutRun.current(checkIns, through: today)?.blocks(through: week.end, blockWeeks: blockWeeks(experience)) ?? 0 >= cutBlocks` → (`.length`). Strength `.regressing` → (`.strength`). The last two check-ins both with `expenditure - restingKcal < 0.005 × weight × kcalPerKg / 7` → (`.calories`). The two 7-day spans before the week with fewer than 4 complete days each, after the two before them had 4 or more → (`.logging`). Otherwise `.carryOn`.
  - Deciding a slow-gain block: `.finish` as above, else `.cutAgain`.
  - Applying: the phase in force ends on the week's last day (`weeks` rounded up, `endedEarly` when not whole weeks); phases after it are `forecast(from: week.end + 1, …)`, whose first is the outcome's (`.carryOn`: the cut itself, ending `blocks left × blockWeeks` weeks later; `.slowGain`: the slow-gain block; `.cutAgain`: cut or mini-cut by distance; `.finish`: maintenance for `finishMaintenanceWeeks` and nothing after). `headline` becomes the decision's `reason`.
  - `ManagedPlan.keepCutting(_ plan: PhasePlan, input: ManagedInput) -> PhasePlan?`: only when `decision.offersKeepCutting`: the cut runs one more `blockWeeks` past the week, the forecast follows it, `outcome = .carryOn`, `keptCutting = true`.
  - `Targets.today`: a day in `plan.breakWeek` during a cut or mini-cut is maintenance, `mode: .dietBreak`, note "A week at maintenance, since you said you couldn't keep going. The cut carries on to the deload, then a slow gain."

Copy for `PlanDecision.reason` (the outcome's sentence, then the cause's):
- `.carryOn`: "After this deload: another block of cutting." With `keptCutting`: "After this deload: one more block of cutting, as you chose."
- `.slowGain`: "After this deload: 5 weeks of slow gain, then back to cutting." (or "5 weeks of reverse diet")
- `.cutAgain`: "After this deload: back to cutting, at about 0.8% a week." (or "a 3-week mini-cut to your finish line")
- `.finish`: "After this deload: 10 weeks of maintenance."
- Causes: `.keepGoing` "You said you couldn't keep going." · `.hunger` "You've been hungry all the time two weeks running." · `.tiredness` "You've been wiped out two weeks running." · `.length` "That's three blocks of cutting, the most in a row." · `.strength` "Your strength in Stadig Lift is falling." · `.calories` "Your calories can't go lower without going under your resting burn." · `.logging` "Logging has slipped the last two weeks." · `.finishLine` "You've reached your finish line."

- [ ] **Step 1: Write the failing tests.** Fixture: Task 7's 92 cm person on a managed cut from Monday `start` (15 weeks, ending `start + 104`), Stadig Lift's deloads `start+28…+34`, `+63…+69`, `+98…+104`, weekly Monday check-ins at expenditure 2,800 and 2,050 kcal, every day complete, today `start + 28` unless said.

```swift
@Test("Nothing said and nothing wrong: the cut carries on, decided once")
func carriesOn() { /* outcome .carryOn, cut still ends start+104; update again today and on start+30 → nil */ }
@Test("A No ends the cut for a slow gain after the deload")
func no() { /* "No" on start+21 → .slowGain .keepGoing; cut ends start+34; .leanBulk 0.0025 from start+35 for 5 weeks; offersKeepCutting false */ }
@Test("One hungry week doesn't end it; two running do")
func hunger() { /* .allTheTime on start+21 only → .carryOn; on start+14 and start+21 → .slowGain .hunger */ }
@Test("Wiped out two weeks running ends it")
func tiredness() {}
@Test("Strength falling ends it at the deload, and Keep cutting buys one block")
func strength() { /* .regressing → .strength, offersKeepCutting; keepCutting → cut ends start+69, keptCutting; at start+63 still falling → .slowGain again with the offer */ }
@Test("Calories too low at two check-ins running ends it; at one doesn't")
func calories() { /* restingKcal 2,500 at expenditure 2,800 on start+14 and start+21 → .calories; start+14 at 3,200 → .carryOn */ }
@Test("Logging slipping two weeks running ends it; one week doesn't")
func logging() {}
@Test("The third block always ends it, with no Keep cutting")
func thirdBlock() { /* today start+98 → .slowGain .length, offersKeepCutting false */ }
@Test("Two tapes under the line finish it: ten weeks of maintenance")
func finishLine() { /* waists 82.5 (start+13) and 82.8 (start+20) → .finish, maintenance start+35…start+104, last phase; one tape → .carryOn */ }
@Test("A No during the deload changes a carry-on")
func noDuringTheDeload() { /* decide .carryOn at start+28, then "No" on the start+28 check-in, update on start+30 → .slowGain .keepGoing */ }
@Test("A No three weeks before the deload is a week at maintenance now, then the slow gain")
func noFarFromTheDeload() { /* "No" on start+7, today start+7 → breakWeek start+7…start+13; Targets.today on start+9 → .dietBreak at 2,800; at start+28 → .slowGain */ }
@Test("Without Stadig Lift, decisions come every five weeks")
func everyFiveWeeks() { /* deloads [] → decision at start+28…start+34; not a deload for Targets.today */ }
@Test("A deload that moves after the decision is decided again for its new week")
func movedDeload() { /* "No" on start+21, decided .slowGain for start+28…+34; the calendar now shows start+28…+38 → decided again for it: cut ends start+38, slow gain from start+39 */ }
@Test("Weekly check-ins made late still count as two weeks running")
func lateCheckIns() { /* check-ins on start+15 (Tuesday) and start+21, both .allTheTime → .hunger */ }
@Test("Two copies decide the same")
func twoDevices() { /* update(copyA) and update(copyB) equal apart from updatedAt; update(result) → nil */ }
@Test("Measured maintenance 250 kcal under the formula makes the slow gain a reverse diet")
func reverse() {}
@Test("A manual plan is left alone")
func manual() { /* managed nil → nil */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter ManagedDecisionTests`
Expected: FAIL.

- [ ] **Step 3: Implement**

- [ ] **Step 4: Run the package**

Run: `STRICT=1 Scripts/build.sh test NutritionEngine`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/NutritionEngine
git commit -m "Decide a managed cut's next step on Stadig Lift's deload weeks"
```

---

### Task 9: The analysis runs the managed plan

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Analysis.swift` (`MacroAnalysis` fields, `analyse`)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/UpNext.swift` (two items)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/ManagedAnalysisTests.swift` (new, with a state builder like `WeeklyCheckInTests.state`), `UpNextTests.swift`

**Interfaces:**
- Consumes: Tasks 2 to 8.
- Produces, on `MacroAnalysis`:
  - `managedInput: ManagedInput?` (whenever there's a profile and weight; the app's Replan, Keep cutting and recommendation use it)
  - `managedUpdate: PhasePlan?`: `ManagedPlan.update(plan, input:)`, for the app to save
  - `finishLine: FinishLine?` (goals include Leaner)
  - `decision: PlanDecision?`: the plan's decision while today is in its week; a `.finish` one until `offerDeclined` or the goals lose Leaner
  - `asksHowItFelt: Bool`: a cut or mini-cut in force today
  - `goalsChange: GoalsChange?`: `public struct GoalsChange: Hashable, Sendable { var planned: [OutcomeGoal]; var now: [OutcomeGoal]; var text: String }`, when the plan has `goals` and they differ as sets from the profile's; text "Planned for Leaner; your goals are now Stronger." (labels joined with ", " and " and ")
  - `deliveredRate: Double?`: in a cut or mini-cut, `Targets.deliveredRate` of the check-in in force
- In `analyse`:
  - `PlannerInput.history` is `DietHistory.learned(from: state.checkIns, today:, setup: state.settings.dietHistory)`.
  - The phase handed to `CheckIns.review` is the managed plan's with today's `cutRate`, so the check-in's calories and `managedUpdate`'s rate agree.
  - `dueCheckIn?.waist` is Stadig Lift's latest tape (`state.lift?.measurements`, its `waistCm` and `day`).
  - `planCheck` stays nil for a managed plan (Task 7's `check`).
  - `Targets.today` sees the stored plan, so a `breakWeek` reaches the day's targets.
- `UpNext.Item` gains `.decision(PlanDecision)` and `.goalsChanged(GoalsChange)`, after `.planCheck`; `UpNext.items(...)` gains `decision: PlanDecision? = nil, goalsChange: GoalsChange? = nil`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test("Monday's check-in in a managed cut keeps the tape and steps toward the waist's pace")
func checkInPace() { /* WeeklyCheckInTests' 84 kg person at 2,600 kcal, last check-in 2,150; stored cut −0.005, Stadig Lift's waist 92 at 180 cm: dueCheckIn.waist == TapeReading(cm: 92, day: the tape's), managedUpdate's cut rate −0.0075, dueCheckIn.kcal == 2,000 (the 150 step) */ }
@Test("Strength falling in a managed cut waits for the deload")
func noPlanCheck() { /* strength .regressing → planCheck nil, weekCheckIn .targets */ }
@Test("The deload shows what comes after it, and not once it's over")
func decisionShown() { /* calendar deload today…+6 → decision non-nil; today after → nil */ }
@Test("The questions are asked in a cut, not in a bulk")
func asks() {}
@Test("A plan made for Leaner, with the goals now Stronger, says so")
func goals() { /* text == "Planned for Leaner; your goals are now Stronger." */ }
@Test("On the person's own targets, a managed cut still decides at the deload")
func ownTargets() { /* .manual check-ins carrying plan numbers in deficit, "No" answered → managedUpdate .slowGain */ }
@Test("Up next puts the decision and the goals row after a plan check")
func upNextOrder() { /* in UpNextTests */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `cd Packages/NutritionEngine && swift test --filter "ManagedAnalysisTests|UpNextTests"`
Expected: FAIL.

- [ ] **Step 3: Implement**

- [ ] **Step 4: Run the package and the benchmark**

Run: `STRICT=1 Scripts/build.sh test NutritionEngine`
Expected: PASS, `AnalysisBenchmarkTests` within its bound.

- [ ] **Step 5: Commit**

```bash
git add Packages/NutritionEngine
git commit -m "Run the managed plan from the weekly analysis"
```

---

### Task 10: A simulated person over 30 weeks

**Files:**
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/ManagedRunTests.swift` (new)
- Docs: `docs/package-tests.md` (this suite and Tasks 2 to 9's)

**Interfaces:**
- Consumes: `MacroAnalyst.analyse`, `BlockScheduler.fit`, `SplitMix` (from `SimulatedEaterTests`).

The run, closed-loop and seeded (seeds 1, 7, 42): male, 180 cm, 35, 90 kg, waist 92 cm, true maintenance 2,700 kcal falling 10 kcal a week while in deficit, goals `[.leaner]`, managed plan started on day 0 (a Monday). Each day: eat the day's target plus normal noise (sd 150), weigh in at true weight plus noise (sd 0.5), a tape every 14 days at `92 - (90 - trueKg) × 1.0`. Stadig Lift's side: at each block's start, `BlockScheduler.fit` on the phases as Macro publishes them (`NutritionPhase(kind:ratePerWeek:plannedWeeks:start:source: .macroTrack)`), Stadig Lift's own 5 loading weeks when it's nil; the current block's deload published as the calendar. Answers: hunger "A lot" from week 6, "No" in week 9. Analyse on Mondays and each day of a deload week, saving `dueCheckIn` and `managedUpdate` as the app does (Task 11). If a run takes over 20 seconds, analyse only Mondays and each deload's first day.

- [ ] **Step 1: Write the test**

```swift
@Test("Thirty weeks of a managed run: cut, slow gain, cut, then maintenance at the finish line")
func thirtyWeeks() {
    // For each seed:
    // the plan's phase kinds in order, merged, == [.cut, .leanBulk, .cut, .maintenance] or [.cut, .leanBulk, .miniCut, .maintenance]
    // every phase change, but a mini-cut's end, is the day after a published deload's last day
    // no cut runs more than 3 × blockWeeks weeks
    // the first cut ends at its second block's deload (the "No" in week 9)
    // the finish line is reached by week 30
}
```

- [ ] **Step 2: Run it**

Run: `cd Packages/NutritionEngine && swift test --filter ManagedRunTests`
Expected: PASS. If it fails, find the rule at fault with superpowers:systematic-debugging; don't loosen the expectations to fit.

- [ ] **Step 3: Add the new suites to `docs/package-tests.md` and commit**

```bash
git add Packages/NutritionEngine docs/package-tests.md
git commit -m "Simulate thirty weeks of a managed fat-loss run"
```

---

### Task 11: Stadig Macro's model applies the plan, the answers and Replan

**Files:**
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift`
- Test: `Apps/MacroTrack/Tests/ManagedPlanAppTests.swift` (new)

**Interfaces:**
- Consumes: `MacroAnalysis.managedUpdate`, `managedInput`, `decision`, `goalsChange`; `ManagedPlan.recommend`, `replan`, `keepCutting`; `MiniCuts`.
- Produces on `AppModel`:
  - In `show(_:)`, beside the due check-in: when `found.managedUpdate` is non-nil, save it under its id (`updatedAt` later than the stored copy's), and recompute as the check-in path does.
  - `recommendation` and `nextPlan` use `ManagedPlan.recommend(analysis.managedInput)`.
  - `func answer(_ answers: WeekAnswers)`: saves them on the latest check-in on or before today (`updatedAt` bumped as `keepPlan` does); when `answers.complete`, puts the check-in away.
  - `func keepCutting()`, `func declineFinishOffer()` (sets `decision.offerDeclined`), `func changeGoalAfterFinish()` (the shared profile's goals with `.leaner` replaced by `.biggerAndStronger`, through `save(profile:)`, then `showReplan = true`).
  - `var replanPlan: PhasePlan?` (`ManagedPlan.replan(plan, input:)`); `var showReplan: Bool`. Nothing is saved until `start(_:)`.
  - `func startMiniCut(_ range: DayRange)` (a manual plan of `MiniCuts.phase(range)`, goals stamped).
  - `func setFinishLine(cm: Double?)` (nil is the default).
  - `start(_:)` keeps the `answers` and `waist` of the check-in it replaces today.

- [ ] **Step 1: Write the failing tests** (over the in-memory store, as `WeekCheckInAppTests` does)

```swift
@Test("Answers are saved on the week's check-in and read back after a relaunch")
func answersSurvive() {}
@Test("Answering all three puts the check-in away; changing one later in the week replaces it")
func answering() {}
@Test("Two models over one store apply the deload's decision once")
func decisionOnce() { /* both reload in the deload: one PhasePlan record, the same phases; a third reload saves nothing */ }
@Test("Replan shows the plan from today and saves nothing until Use this plan")
func replan() {}
@Test("Starting a plan today keeps today's answers and tape")
func startKeepsAnswers() {}
@Test("Keep cutting saves the longer cut")
func keepCutting() {}
@Test("Changing the goal at the finish line writes the shared profile and opens Replan")
func changeGoal() {}
@Test("A mini-cut until the trip ends the day before it")
func miniCutUntilTrip() {}
@Test("A finish line set in inches comes back in inches")
func finishLineUnits() { /* 32.75 in → stored cm → shown 32.75 in, to the quarter inch */ }
```

- [ ] **Step 2: Run and see them fail**

Run: `ONLY=ManagedPlanAppTests Scripts/build.sh unit macro` (or the `-only-testing` filter the `build-and-test` skill gives for unit tests)
Expected: FAIL.

- [ ] **Step 3: Implement**

- [ ] **Step 4: Run Stadig Macro's unit tests**

Run: `Scripts/build.sh unit macro`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Apps/MacroTrack
git commit -m "Apply the managed plan's changes, the week's answers and Replan in Stadig Macro"
```

---

### Task 12: Today: the questions, the decision and the goals row

**Files:**
- Create: `Apps/MacroTrack/iOS/Plan/WeekQuestions.swift` (the three rows of chips; used on Today and on the check-ins page)
- Modify: `Apps/MacroTrack/iOS/Today/UpNextSection.swift` (the `.checkIn` row shows `WeekQuestions` when `asksHowItFelt`; rows for `.decision` and `.goalsChanged`)
- Modify: `Apps/MacroTrack/iOS/Plan/PlanView.swift` (`CheckInsScreen`/`CheckInHistory`: the latest check-in's answers, editable until the next is due)

**Interfaces:**
- Consumes: Task 11's model functions; `WeekAnswers` labels and question text.
- Identifiers: `checkIn.hunger.<rawValue>`, `checkIn.tiredness.<rawValue>`, `checkIn.keepGoing.<rawValue>`; `upNext.decision`, `upNext.keepCutting`, `upNext.changeGoal`, `upNext.notNow`, `upNext.goalsChanged`.
- Rows: `.decision` titled "After this deload" with the reason; its action is Keep cutting when offered, Change goal (with Not now) at the finish, else See plan. `.goalsChanged` titled "Plan check" with the change's text and Replan.

- [ ] **Step 1: Build the views** with `Ink` chips (a selected chip filled, the rest outlined), each chip a button with the label read as "How hungry: A lot".
- [ ] **Step 2: Build for iPhone, the Mac and Vision Pro**

Run: `Scripts/build.sh macro && Scripts/build.sh mac macro && Scripts/build.sh vision macro`
Expected: builds, no warnings.
- [ ] **Step 3: Run Stadig Macro's unit tests**

Run: `Scripts/build.sh unit macro`
Expected: PASS.
- [ ] **Step 4: Commit**

```bash
git add Apps/MacroTrack
git commit -m "Ask how the week felt on the check-in, and say what follows the deload"
```

---

### Task 13: Plan: Replan, the decision, the finish line and a mini-cut's length

**Files:**
- Create: `Apps/MacroTrack/iOS/Plan/ReplanSheet.swift`, `DecisionCard.swift`, `FinishLineSheet.swift`, `MiniCutLength.swift`
- Modify: `Apps/MacroTrack/iOS/Plan/PlanView.swift` (header menu; `PlanChangeCard` shows the goals card and `DecisionCard`; `PhaseCard` shows the delivered pace and "6 cm to your finish line", or asks for a tape in Stadig Lift when there's none or the last is over eight weeks old; `PhaseChooser` pushes `MiniCutLength` for Mini-cut)
- Modify: `Apps/MacroTrack/iOS/App/Commands.swift` (a Plan menu with Replan…)

**Interfaces:**
- Consumes: Task 11's model.
- Identifiers: `plan.menu`, `plan.replan`, `replan.use`, `replan.choose`, `replan.cancel`; `plan.decision`, `plan.keepCutting`; `plan.goalsChanged`, `plan.goalsReplan`; `plan.finishLine`, `finishLine.field`, `finishLine.default`, `finishLine.save`; `phaseChooser.miniCut.weeks.<n>` (2–6), `phaseChooser.miniCut.trip`, `phaseChooser.miniCut.start`.
- Replan sheet: the recommendation as `RecommendationCard` lays one out (eyebrow "Replan", headline, `PhaseChips`, `WhyDisclosure`), Use this plan (`model.start`), Choose a different phase (`PhaseChooser`), Cancel. iPhone: a `Menu` with an ellipsis `CircleIconButton` look beside the gear; the Mac: `CommandMenu("Plan") { Button("Replan…") }`, presented as the other commands present sheets.
- Finish line row (goals include Leaner): "Finish line · 83 cm · Default" in the person's length unit; the sheet takes a number (half centimetres, quarter inches) and has Use the default.
- `PhaseChooser` plans stamp the profile's `goals` and leave `managed` nil: choosing a phase makes the plan manual.
- Mini-cut length: chips for 2 to 6 weeks (4 chosen), and "Until your trip · 3 weeks" first and chosen when `MiniCuts.trip` finds one; Start.

- [ ] **Step 1: Build the views**
- [ ] **Step 2: Build for iPhone, the Mac and Vision Pro**

Run: `Scripts/build.sh macro && Scripts/build.sh mac macro && Scripts/build.sh vision macro`
Expected: builds, no warnings.
- [ ] **Step 3: Run Stadig Macro's unit tests**

Run: `Scripts/build.sh unit macro`
Expected: PASS.
- [ ] **Step 4: Commit**

```bash
git add Apps/MacroTrack
git commit -m "Add Replan, the finish line and a mini-cut's length to Plan"
```

---

### Task 14: Seeds, the running apps, and the docs

**Files:**
- Modify: `Apps/MacroTrack/iOS/App/SampleData.swift`, `MacroTrackApp.swift` (DEBUG launch arguments)
- Docs: `docs/macro.md`, `agent-docs/decisions.md`, `agent-docs/verification.md`; `docs/images/` if a README image of Plan or Today changed

**Interfaces:**
- DEBUG launch arguments, each with `-seedSampleData`: `-seedManagedCut` (a managed cut three weeks in, today's check-in due with the questions), `-seedCutDecision` (today in Stadig Lift's deload, strength falling: a decision with Keep cutting), `-seedFinishLine` (two tapes under the line at the deload: the finish and Change goal), `-seedGoalsChanged` (a plan for Leaner, the shared goals now Stronger).

- [ ] **Step 1: Add the seeds**, following `-seedPlan`.
- [ ] **Step 2: Look at each in the running app** with the `run-app` skill, on the iPhone, the iPad and the Mac (`swift Scripts/window-shot.swift "Stadig Macro" out.png`): the questions on Today and on the check-ins page, the decision with Keep cutting, Replan from the menu and the Mac's Plan menu, the goals card, the finish line sheet in centimetres and inches, the mini-cut length with a trip. Quit the Mac app when done.
- [ ] **Step 3: Run everything**

Run: `Scripts/build.sh lint && STRICT=1 Scripts/build.sh test && Scripts/build.sh unit macro && Scripts/build.sh unit lift && Scripts/build.sh macro-watch && Scripts/build.sh vision lift`
Expected: lint clean, every package and both apps' unit tests pass, no warnings. UI tests aren't needed: onboarding doesn't change (say so in the pull request).
- [ ] **Step 4: Write the docs**: `docs/macro.md` (the managed plan, the pace and the floors, mini-cuts, decisions, the questions, the finish line, Replan, the flat-scale grace, the new launch arguments); `agent-docs/decisions.md` (the spec's "Calls made without the owner's sign-off", plus this plan's: 1 cm of waist per kilo lost, the targets-only week after a "No", strength alone for the flat-scale grace, phase ids from their start day, a deficit week being 5% under maintenance, logging slipping as under 4 of 7 days after 4 or more, the mini-cut's default of 4 weeks, the unspecified body-fat line of 18%, the check-in put away once all three questions are answered rather than on the first); `agent-docs/verification.md` (what Step 2 saw, on which devices).
- [ ] **Step 5: Commit, push, open the pull request**

```bash
git add Apps/MacroTrack docs agent-docs
git commit -m "Seed and document Stadig Macro's managed fat-loss plan"
git push -u origin claude/managed-fat-loss
gh pr create --title "Stadig Macro runs a fat-loss plan itself" --body "<what it does, what was run, what wasn't>"
```
