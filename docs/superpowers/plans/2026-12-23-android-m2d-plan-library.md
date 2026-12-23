# Stadig on Android, M2d: the plan and the exercise page — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task.

**Goal:** Stadig Lift on an Android phone gets its second tab. Plan shows the block, its weeks and days and why it looks as it does; plans the next block or rebuilds this one; and swaps a lift for the rest of the block. Every exercise opens its own page, with the drawn steps, the person's record, substitutes, Set aside and an injury's say, from Plan and from a session.

**Architecture:** As M2b and M2c (`docs/android.md`): rules in LiftEngine and ExerciseLibrary with tests, moved out of `Apps/LiftTrack` with their bodies unchanged and called by iOS; `LiftApp` in `Android/bridge/Sources/LiftCore` answering whole screens as strict JSON; Kotlin mirrors, view models and words in `:lift:shared`; Compose in `:lift:app` and `:design`. New here: Material's navigation suite with a back stack for each tab, a block preview that LiftCore keeps until it's accepted, and the drill drawings read from the SVGs iOS ships.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. Notes: `.superpowers/sdd/2026-12-11-android-apps/m2-planning-notes.md`. Parity rows 2 and 12 of `.superpowers/sdd/2026-12-13-android-m2c-today/parity-gaps.md`.

**Builds on:** M2b2 (the Sources sheet, held steppers, the looked-at exercise, the mobility test) and M2c as its plan and `preflight.md` define it (preflight wins). Line numbers below are at `42feb54c`; M2b2 and M2c move some of them, so find code by symbol.

**How claims are marked:** what cites a file and line was read in the code. "(Assumed)" was not checked, and the task that relies on it says what to do if it's wrong.

## Global Constraints

- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere, commit messages included. (The drawings' credit names the artists, as iOS's does: their licence asks for it.)
- No third-party dependencies. What ships on Android is Google's libraries, Kotlin's and the Swift project's. M2d adds one: `androidx.compose.material3:material3-adaptive-navigation-suite`, from the Compose BOM.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. When an iOS app model or view holds logic that Android needs, it moves into the package first with its body unchanged, and iOS then calls it. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Kotlin never decodes a record payload and never calculates anything.
- Contract DTOs have no default values; an optional is nullable and a missing key decodes as null. Every DTO has a golden file in `Android/bridge/Contract/`, read by Swift's `ContractTests` and Kotlin's `ContractTest`. Every Swift DTO change lands with its Kotlin mirror in the same task. Goldens are written with `UPDATE_CONTRACT=1 STRICT=1 Scripts/build.sh android-bridge-test`, and the diff is read.
- Every user-visible Android string goes in `strings.xml`; package labels and engine sentences cross from Swift as strings. Words match iOS's exactly. The two exceptions are in Rulings (P161, P167).
- Interactive elements get `Modifier.testTag` with the iOS accessibility identifier.
- Nothing in LiftCore reads the clock: `today`, `now` and the zone come with the call.
- Typed numbers are read by LiftCore's `TypedNumber`. A write a person can repeat (a double tap, a retry) never doubles a row.
- No icon library: marks are vector drawables in the repo; the drill drawings are iOS's SVGs (P166). No dead control. Readable at 200% font. Back is Navigation 3's own; no `BackHandler`.
- Zero warnings: `Scripts/build.sh lint`, `android-build` and `android-lint` clean. A task that changes a Swift package also passes `STRICT=1 Scripts/build.sh test <Package>` and `Scripts/build.sh unit lift`, and builds `ios`, `mac lift` and `vision lift`.
- Commit with explicit paths only (`git add -- <paths>`, `git commit -- <paths>`), never `git add -A`. End every commit message with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`, or the trailer of the model that wrote it (the M2b2 ledger's ruling).
- Drive the emulator by this checkout's serial, never the first device. `Scripts/build.sh android-shot` takes screenshots.
- If M5a's `BridgeSupport` split has merged, new LiftCore files that use `BridgeJSON` or `TypedNumber` import it.

## Check these before starting

1. **An iPhone has no Library list and no program desk.** `App/RootView.swift:86-110` gives a compact window four tabs (Today, Plan, Progress, Body); Program, Library and History exist only where there is a sidebar (`AppModel.swift:14-50`; `docs/lift.md:356`). The notes and this part's brief list "the program" and "the Library" for the phone. This plan follows the iPhone: the program is Plan's days, and an exercise is reached from a day, a substitute or a session (P160).
2. **Plan as iOS has it doesn't get anyone out of "No block yet".** `agent-docs/decisions.md:185` (P46) says M2d's Plan tab resolves it. iOS's card only says "Finish setup to start your assessment." and has no button (`PlanView.swift:80`). This plan adds one on Android (P161).
3. **M2c's preflight P154** gives Today's live hero the rest's countdown because there is no bar yet. M2d builds the bar, and both parts land on `main` together (P139). If M2c Task 4 hasn't started, leave P154 out of it. If it has, Task 4 here takes the two fields back out (P162).

## What iOS shows, and where each thing goes

Compact iPhone only. "T3" is Task 3.

### The shell

| iOS | Where | M2d |
|---|---|---|
| Tab bar: Today, Plan, Progress, Body (`RootView.swift:106-109`) | Today and Plan: T7 | Progress and Body come with their screens in M2e. A tab with nothing behind it would be a dead control. |
| Pushed pages hide the tab bar (`LibraryView.swift:686`) | T7 | |
| Bar that shrinks on scroll (`RootView.swift:114`) | Left out | iOS's own chrome; Material's bar stays put. |
| Minimized session over the bar, `session.accessory` (`RootView.swift:115-168`) | T4, T7 | |
| Sheets over any tab: `nextBlock`, `replan`, with "Nothing to replan" (`RootView.swift:46-73`) | T4, T8 | |
| Program, Library, History (sidebar only) | M3 | Wide layouts are M3's. `refitted` (`AppModel.swift:862`) goes with them: its one caller is `Program/DeskInspector.swift:292`. |

### Plan (`Plan/PlanView.swift`)

| iOS | M2d |
|---|---|
| Header "Current block · ends 20 Dec", "Plan" (87-104) | T3, T7 |
| Menu `plan.options` (124-154): Plan the next block; replan `plan.replanMenu` | T3, T8 |
| Menu, Life: `plan.addVacation`, `plan.addCrunch`, `plan.addInjury`, `plan.addIllness` | T8, over M2c's editor |
| Menu: "Prioritise automatically" (145) | T4, T7 |
| Menu: "Focus: …" `plan.focus` → `FocusScreen` (`SettingsView.swift:472-515`) | M2f, where the notes put the Focus page. The item is absent until then; onboarding's Focus step has set it. |
| Menu: Settings `plan.settings` | M2f; absent until then |
| Block card: split, focus and week, "Why this plan?" `plan.why`, deload reason, week bars (158-185, 418-492) | T1, T3, T7 |
| Next block's prompt: `plan.upcoming`, `plan.nextBlock` (378-407) | T1, T3, T7, T8 |
| Out of step, `plan.replan` (344-375) | T1, T3, T7, T8 |
| Priorities (188-223) | T1, T3, T7 |
| This week: `plan.day`, `plan.allDays` (227-253, 786-844) | T3, T7 |
| This week: a done session opens its detail, `plan.session` (232-236) | The row shows, as plain text with no button role. Session detail is M2e's. |
| Life rows `plan.lifeMode` (256-278) | T3, T8 |
| Life rows' long-press: Edit, End It Now, Delete | Not repeated. A tap opens the editor, which has all three (M2c). |
| "No block yet" (80) | T4, T7, with a button (P161) |
| Why this plan? page, with `plan.why.sources` (847-891) | T3, T7 |
| The block's days `plan.blockDay` (494-563, 894-919) | T1, T3, T7 |
| A day in full: `day.slot`, `day.heat`, overflow (568-741) | T1, T3, T7 |
| Swap for the rest of the block: `day.swap`, `programSwap.option`, `programSwap.cancel` (744-783) | T1, T3, T4, T8 |
| Slot's long-press "Swap for the Rest of the Block…" (735) | Not repeated: the round button beside it does the same. |
| "Open Program", "Show in Library", hover, ⇧⌘P | Wide or keyboard only: M3 |

### The next block (`Plan/NextBlockView.swift`)

| iOS | M2d |
|---|---|
| "Right now, are you…" `nextBlock.phase<Name>` (74-88) | T4, T8 |
| The plan, "Why?" `nextBlock.why`, "Each week" (90-139) | T4, T8 |
| What a replan does (141-151) | T1, T4, T8 |
| `nextBlock.start`, `nextBlock.cancel` | T4, T8 |

### An exercise's page (`Library/LibraryView.swift:314-805`, `ExerciseFacts.swift`, `ExerciseGuideSteps.swift`)

| iOS | M2d |
|---|---|
| Eyebrow, name, cue, muscle chips (406-437) | T2, T5, T9 |
| Steps with drawings `library.steps` | T5, T9 |
| `library.setAside`, `library.allowBack` (440-450) | T2, T5, T9 |
| Status and `library.injuryOverride` (464-495) | T2, T5, T9 |
| Estimate, line, score, `library.sources` (501-567) | T2, T5, T9 |
| Best sets (587-619), substitutes `library.substitute` (624-663), facts | T2, T5, T9 |
| The drawings' credit, in Settings ▸ Credits (`SettingsView.swift:334-343`) | Under the steps card until M2f brings Settings (P167): T9 |

### Elsewhere

| iOS | M2d |
|---|---|
| Today: out of step `today.replan` (`TodayView.swift:294-304`) | T4, T8 |
| Today: "Plan your next block from the Plan tab." (217); the assessment page's two Plan lines (947, 949) | T8 |
| Session: "About this exercise" in both menus (`SessionScreen.swift:305`, `SessionFocus.swift:335`), `session.howTo` (`ExerciseGuideSteps.swift:164-198`), parity row 2 | T5, T9 |
| Session: "Use the rest" opens the drill `rest.filler` (`SessionScreen.swift:972-992`), parity row 12 | T5, T9 |
| Session: "Weight steps", parity row 11 | M2f (the gym's settings) |
| Injury editor: `lifeMode.injuryExercises`, its list `injury.search`, `injury.exercise`, `injury.done` (`LifeModeViews.swift:281-374`) | T2, T5, T8 |

## What moves out of the iOS app

Bodies stay as they are. Each iOS function keeps its name and becomes a call. The public interface is in the task.

| From | To | Task |
|---|---|---|
| `AppModel.swift:821` `nextBlockStart` | `LiftAnalysis.nextBlockStart(sessions:today:)` | 1 |
| `AppModel.swift:836` `swapCandidates(for:limit:)` | `LiftSnapshot.swapCandidates(for:limit:)` | 1 |
| `AppModel.swift:845-858` `swap(slot:day:of:to:)`, with its reason | `Mesocycle.swapping(slot:day:to:catalog:)` | 1 |
| `AppModel.swift:920-938` the stamping in `replan(_:with:)` and `accept(nextBlock:)` | `Replan.stamped(_:now:)` | 1 |
| `AppModel.swift:1292-1297` `inSessionOrder(_:minutes:)` | `LiftSnapshot.shown(_:minutes:)` | 1 |
| `AppModel.swift:1308-1333` `slotStyles`, `styleLines`, `setLines` | the same names on `LiftSnapshot` | 1 |
| `PlanView.swift:130, 159-160, 189, 209-219, 257, 334-339, 378-392, 551-553, 714-722, 727` | `PlanFacts` and extensions | 1 |
| `PlanView.swift:453-491` week bar height, label, state | `PlanFacts.weekBars` | 1 |
| `NextBlockView.swift:141-151` which sentence a replan gets | `ReplanTarget.effect` | 1 |
| `AppModel.swift:565-571` when `selfReportedPhaseSince` moves | `LiftSettings.saved(over:today:now:)` | 1 |
| `AppModel.swift:875-880` `setAside` | `LiftSettings.settingAside(_:_:)` | 2 |
| `AppModel.swift:883-888` `activeInjuries` | `LiftReading.activeInjuries(_:today:)` | 2 |
| `AppModel.swift:892-897` `toggleInjuryOverride` | `LifeModePeriod.togglingOverride(for:)` | 2 |
| `AppModel.swift:914` `record(for:)` | `LiftSnapshot.record(for:)` | 2 |
| `LibraryView.swift:430-437, 455-483` role, injuries, status | `ExerciseStanding` | 2 |
| `LibraryView.swift:745-805` `ExerciseDetailContent` | `ExercisePage` | 2 |
| `ProgressTab.swift:975` `LevelRuler.next` | `LevelStep` | 2 |
| `ExerciseFacts.swift:6-24` labels; `:93-100` `level(_:)` | ExerciseLibrary | 2 |
| `ExerciseGuideSteps.swift:172-174` `HowToButton.drawing(for:)` | `ExerciseGuide.still(of:)` | 2 |
| `LifeModeViews.swift:336-350` the injury's list | `Injury.exercises(in:matching:)` | 2 |

`nextBlockOffered`, `replanTarget`'s rule, `heatOffer(minutes:)` and `canEnd` move in M2c (P126). `refitted` stays until M3.

## Order

1 and 2 first (one Apple pass can cover both). Then 3, 4, 5 in order: they share the contract files. Then 6, 7, 8, 9, 10. 7, 8 and 9 all edit `MainScreen.kt`.

---

### Task 1: LiftEngine — Plan's rules; iOS uses them

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/PlanFacts.swift`, `Packages/LiftEngine/Tests/LiftEngineTests/PlanFactsTests.swift`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/{LiftSnapshot,Replan,Records}.swift`; `LiftSnapshotTests.swift` and `ReplanTests.swift` (or the suites that hold those types' tests)
- Modify (iOS, each calling the package): `Apps/LiftTrack/iOS/App/AppModel.swift`, `Plan/PlanView.swift`, `Plan/NextBlockView.swift`

**Interfaces, produced (public):**
```swift
extension LiftAnalysis {
    public func nextBlockStart(sessions: [SessionRecord], today: Day) -> Day
    /// The card about the next block: one waiting, or one offered and why. Nil when there's neither.
    public func nextBlockPrompt(today: Day) -> NextBlockPrompt?
}
public enum NextBlockPrompt: Hashable, Sendable { case waiting(Mesocycle), assessmentDone, assessmentEarly, wrappingUp }

extension LiftSnapshot {
    /// A stored day as its session will run it, unpaired while supersets are off.
    public func shown(_ day: PlannedDay, minutes: Int) -> PlannedDay
    public func slotStyles(for day: PlannedDay, of mesocycle: Mesocycle) -> [UUID: [Int: SetStyle]]
    public func styleLines(for day: PlannedDay, of mesocycle: Mesocycle) -> [UUID: String]
    public func setLines(for day: PlannedDay, of mesocycle: Mesocycle) -> [UUID: String]
    public func swapCandidates(for exerciseID: String, limit: Int = 20) -> [Exercise]
}
extension Mesocycle {
    /// Nil when the day or slot isn't there, or it's the exercise already.
    public func swapping(slot slotID: UUID, day dayID: UUID, to exerciseID: String, catalog: ExerciseCatalog) -> Mesocycle?
}
extension Replan { public static func stamped(_ records: [Mesocycle], now: Date) -> [Mesocycle] }
extension ReplanTarget {
    /// Which sentence the sheet says, in this order: after a deload, waiting, in place, cut short.
    public enum Effect: String, Sendable { case afterDeload, waiting, inPlace, cutShort }
    public var effect: Effect { get }
}
extension LiftSettings {
    /// As saved over `stored`: stamped, and the phase answer's day moved to today when the answer changed.
    public func saved(over stored: LiftSettings, today: Day, now: Date) -> LiftSettings
}

public enum PlanFacts {
    public static func week(of block: TrainingBlock, today: Day) -> Int
    /// The phase a standard block is for; nil for any other kind, which says its own name.
    public static func focus(of block: TrainingBlock, phase: NutritionPhase) -> PhaseKind?
    public struct WeekBar: Hashable, Sendable {
        public enum State: String, Sendable { case away, now, done, heaviest }
        public var number: Int; public var deload: Bool; public var height: Double
        public var state: State?; public var current: Bool; public var done: Bool; public var away: Bool
    }
    public static func weekBars(_ block: TrainingBlock, today: Day, vacations: [DayRange]) -> [WeekBar]
    public static func vacations(_ lifeModes: [LifeModePeriod], today: Day) -> [DayRange]
    public static func lifeRows(_ lifeModes: [LifeModePeriod], today: Day) -> [LifeModePeriod]
    public static func showsPriorities(_ mesocycle: Mesocycle) -> Bool
    public struct Priority: Hashable, Sendable {
        public var label: String
        /// As it's said: its first letter lowercased when `less`, to follow "Less of it: ".
        public var reason: String
        public var less: Bool; public var score: Int?
    }
    public static func priorities(_ mesocycle: Mesocycle, analysis: LiftAnalysis) -> [Priority]
    public static func offersReplan(_ target: ReplanTarget?, nextBlockOffered: Bool) -> Bool
    /// What a day's card names under its lifts: not main, accessory or mobility.
    public static func extras(_ day: PlannedDay) -> [SessionBlockPlan]
}
extension SlotPlan {
    public var isLift: Bool { get }
    public enum Amount: Hashable, Sendable { case conditioning(String), sets(low: Int, high: Int, reps: String), seconds(Int) }
    public var amount: Amount? { get }
    /// The sets in each week, when they change.
    public var setsWhenTheyChange: [Int]? { get }
}
```
- iOS's `inSessionOrder` keeps its fallback for a missing snapshot; the other four answer empty without one, as now.
- iOS's `accept(nextBlock:)` saves the cut block and then the new one, each stamped by its own clock read (`AppModel.swift:933-939`). It may save `Replan.stamped(Replan.records(next:current:), now:)` as one batch: the same rows. `PlanningTests` cover it.
- iOS's `WeekStrip` draws `weekBars`; its words stay in the view. `ProgramView` and `DeskInspector` keep calling the model's functions.

**Tests first:** today 2026-12-16, a Wednesday.
- `PlanFactsTests`:
  - `theWeekStaysWithinTheBlock`: a five-week block from 2026-12-07 → 2; from 2026-12-21 → 1; from 2026-10-05 → 5.
  - `onlyAStandardBlockNamesItsPhase`.
  - `barsRiseThroughTheLoadingWeeks`: four loading weeks and a deload → heights 0.6625, 0.775, 0.8875, 1.0, 0.46 (within 0.0001).
  - `aWeekSaysOneThing`: from 2026-12-07 → done, now, none, heaviest, none; one loading week → never heaviest.
  - `aVacationWinsAndThisWeekStillCounts`: a vacation over this week → `away` with `current` true.
  - `anOpenVacationReachesToday`.
  - `lifeRowsAreUnderWayOrToCome`: ended yesterday → out; ends today, open, and next month → in.
  - `lessOfItIsLowercased`: emphasis −1, "Chest leads" → less, "chest leads"; emphasis 0 → left out.
  - `aPriorityCarriesTheScoreItMoves`: a category, conditioning, physique → a score; any other target → nil.
  - `prioritiesShowForAStandardBlockEvenEmpty`: standard and empty → true; assessment and empty → false.
  - `aDeloadsReplanGivesWayToTheNextBlock`: `plansNext` with the next block offered → false; not offered → true; no target → false.
  - `aSlotsAmount`: sets 3/3/4 at 5–8 → low 3, high 4; 3/3/3 → 3 and 3; conditioning → its summary; a 45 s drill → seconds 45.
  - `setsAreListedOnlyWhenTheyChange`.
  - `thePromptFollowsTheAnalysis`: waiting, done, early, wrapping up, and none mid-block.
- `LiftSnapshotTests`:
  - `aShownDayDropsPairsWithSupersetsOff`.
  - `aSwapListLeavesOutWhatsSetAside`.
- `ReplanTests`:
  - `theEffectIsSaidOnce`: one target for each of the four.
  - `stampedKeepsTheRecordsAndSetsTheirTime`.
- In `PlanFactsTests` too, for the moves on records:
  - `swappingSaysWhy`: the reason is "You swapped this in for <name>."; every other slot equal; the superset group kept; the same exercise, an unknown slot and an unknown day → nil.
  - `aNewPhaseAnswerIsDatedToday`: changed → `selfReportedPhaseSince` today; unchanged → left alone.

**Look:** none on Android. On iOS, with the `run-app` skill: Plan with `-seedSampleData`, `-outOfStep`, `-strengthBlock`, `-planPage day` and `-sheet replan` read as on `main`.

**Run:** `STRICT=1 Scripts/build.sh test LiftEngine`; `Scripts/build.sh unit lift` (`DesktopTests`, `PlanningTests`); `ios`, `mac lift`, `vision lift`; `lint`.

**Commit:** "Move Plan's rules into LiftEngine"

---

### Task 2: ExerciseLibrary and LiftEngine — the exercise page's rules; iOS uses them

**Files:**
- Create: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/ExerciseLabels.swift` and its tests; `Packages/LiftEngine/Sources/LiftEngine/ExercisePage.swift` and `ExercisePageTests.swift`
- Modify: `ExerciseGuide.swift`; LiftEngine's `LiftReading.swift`, `Records.swift`, and M2c's `LifeModeEditing.swift`
- Modify (iOS): `Library/{LibraryView,ExerciseFacts,ExerciseGuideSteps}.swift`, `Progress/ProgressTab.swift` (`LevelRuler.next`), `LifeModes/LifeModeViews.swift` (`InjuryOverrides`), `App/AppModel.swift`. `Program/DeskInspector.swift` and `Platform/WatchLink.swift:66` call `ExerciseDetailContent` and `LevelRuler.next`: keep both names.

**Interfaces, produced (public):**
```swift
// ExerciseLibrary
extension ExerciseKind { public var label: String { get } }
extension Exercise {
    /// "Barbell · Squat", or "Mobility drills · Band".
    public var kindLine: String { get }
    public struct Worked: Hashable, Sendable { public var label: String; public var primary: Bool }
    /// Heaviest share first; primary from a share of 1.
    public var worked: [Worked] { get }
}
public enum CostLevel: String, Sendable {   // under 0.25, under 0.5, under 0.75, the rest
    case low, moderate, high, veryHigh
    public init(_ value: Double)
    public var label: String { get }        // "Low", "Moderate", "High", "Very high"
}
extension ExerciseGuide { public static func still(of exerciseID: String) -> String? }   // its last step's drawing

// LiftEngine
/// The points to the next level: "7 to Intermediate". Nil from 100.
public struct LevelStep: Hashable, Sendable { public var points: Int; public var level: String; public init?(after score: Double) }

public struct ExercisePage: Sendable {
    public enum Tone: String, Sendable { case good, caution, quiet }
    public struct Point: Hashable, Sendable { public var day: Day; public var value: Double }   // in the gym's unit
    public var record: ExerciseRecord
    public var sentence: String?
    public var tone: Tone
    public var score: Double?
    public var bodyweightRatio: Double?
    public var points: [Point]
    public var domain: ClosedRange<Double>
    /// The first, middle and last day under the line; empty for a single day.
    public var scale: [Day]
    public var substitutes: [Exercise]
    public init(_ exercise: Exercise, snapshot: LiftSnapshot)
}
extension LiftSnapshot { public func record(for exercise: Exercise) -> ExerciseRecord }

/// Where an exercise stands: its part in the block, set aside, and any injury's say.
public struct ExerciseStanding: Sendable {
    public struct Say: Hashable, Sendable { public var periodID: UUID; public var summary: String; public var out: Bool }
    public enum Action: String, Sendable { case setAside, allowBack }
    public var role: SlotRole?          // main before accessory
    public var days: [String]
    public var aside: Bool
    public var injuries: [Say]
    /// Set aside or an injury's say comes before the numbers; where it is in the block, after them.
    public var comesFirst: Bool { get }
    /// Allow back when it's set aside; set aside for strength alone.
    public var action: Action?
    public init(_ exercise: Exercise, block: Mesocycle?, settings: LiftSettings, lifeModes: [LifeModePeriod], today: Day)
}
extension LiftReading { public static func activeInjuries(_ lifeModes: [LifeModePeriod], today: Day) -> [LifeModePeriod] }
extension LiftSettings { public func settingAside(_ exerciseID: String, _ aside: Bool) -> LiftSettings? }   // nil: no change
extension LifeModePeriod { public func togglingOverride(for exercise: Exercise) -> LifeModePeriod? }         // nil: no injury
extension Injury {
    public struct Listed: Sendable { public var exercise: Exercise; public var loads: [JointLoad]; public var out: Bool }
    /// The strength exercises it touches or that were taken out by hand, by name search, in library order.
    public func exercises(in catalog: ExerciseCatalog, matching query: String) -> [Listed]
}
```
- `Tone` is `movementColor` (`LibraryView.swift:801-804`): quiet with no movement or a sentence that starts "Level", else good up and caution down.
- `ExercisePage` keeps the domain's rule: 15% of the range, at least 1 kg or 2 lb, on both sides.

**Tests first:**
- `ExerciseLabelsTests`: `everyKindHasItsLabel`; `aLiftSaysEquipmentFirst`; `costLevelsTurnAtTheirEdges` (0.24, 0.25, 0.5, 0.75); `theStillIsTheLastStep` (`wall-slides` → `wall-slides-2`, the bench press → nil); `musclesComeHeaviestFirst`.
- `ExercisePageTests`:
  - `pointsToTheNextLevel`: 53 → 7 to Intermediate; 40 → 20 to Intermediate; 99.5 → 1 to Elite; 100 → nil.
  - `theLinesRangeLeavesRoom`: 100 to 110 kg → 98.5...111.5; one value of 100 kg → 99...101; in pounds at least 2 each side.
  - `theScaleIsFirstMiddleLast`: 2026-11-26 and 2026-12-16 → with 2026-12-06 between; one day → empty.
  - `aRatioNeedsABarOrTheBody`: 120 kg at 80 kg → 1.5; a dumbbell or machine lift → nil; no bodyweight → nil.
  - `levelReadsQuiet`; `downReadsAsCaution`.
  - `aMainLiftOutranksAnAccessory`.
  - `setAsideComesFirst`; `inTheBlockComesAfter`.
  - `anInjuryThatIsOverHasNoSay`.
  - `aDrillCantBeSetAsideButCanBeAllowedBack`.
  - `settingAsideTwiceChangesNothing`; `anOverrideGoesBothWays`.
  - `theInjurysListHasWhatWasTakenOutByHand`: a bench press in `removed` for a knee → listed, `loads` empty, `out` true.
  - `theSearchIgnoresCase`.

**Look:** iOS only: `-exercise barbell-back-squat` and `-exercise wall-slides` with `-seedSampleData` read as on `main`.

**Run:** `STRICT=1 Scripts/build.sh test ExerciseLibrary`, then `LiftEngine`; `unit lift` (`ExerciseDrawingTests`, `DesktopTests`, `FormatTests`); `ios`, `watch`, `mac lift`, `vision lift`; `lint`.

**Commit:** "Move the exercise page's rules into ExerciseLibrary and LiftEngine"

---

### Task 3: LiftCore — Plan, its days and the swap list

**Files:**
- Create: `Android/bridge/Sources/LiftCore/{PlanContract,PlanScreen}.swift`, `Android/bridge/Tests/LiftCoreTests/PlanScreenTests.swift`, `Android/lift/shared/.../PlanContract.kt`
- Modify: `LiftApp.swift` (`ReadState` keeps the replan target and heat offer that `recompute` finds, as `AppModel.swift:406-428`; nutrition stays nil), `ContractTests.swift`, `LiftAppBridge.kt`, `LiftAppModel.kt`, `FakeLiftAppBridge.kt`, `ContractTest.kt`
- Goldens: `plan-screen`, `plan-screen-empty`, `plan-day-screen`, `program-swap-request`, `program-swap-screen` (`.json`)

**Interfaces, produced:**
```swift
extension LiftApp {   // public
    func planJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String                                   // PlanScreen
    func planDayJSON(mesocycleID: String, dayID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String  // PlanDayScreen
    func programSwapJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String       // ProgramSwapScreen
}
struct PlanScreen {
    var block: PlanBlockView?
    /// Set up, with no block at all: the empty card offers to start the assessment.
    var canStartAssessment: Bool
    var prompt: NextBlockPromptView?
    var replan: ReplanPromptView?          // only with something out of step
    var options: PlanOptionsView
    var priorities: [PriorityView]?        // nil: no card; empty: "Balanced…"
    var week: PlanWeekView?
    var life: [PlanLifeRow]
}
struct PlanBlockView {
    var id: String; var start: String; var end: String; var split: String
    var phase: String?; var kind: String   // labels: "<phase> focus", else the kind
    var week: Int; var weeks: Int; var deloadReason: String?
    var bars: [WeekBarView]; var days: [PlanDayCard]; var nextDayID: String?
    var minutes: Int; var headline: String; var reasons: [String]; var confidence: String?
}
struct WeekBarView { var number: Int; var deload: Bool; var height: Double; var state: String?; var current: Bool; var done: Bool; var away: Bool }
struct PlanDayCard {
    var dayID: String; var name: String; var minutes: Int; var mobilityMinutes: Int?; var next: Bool
    var lifts: [PlanLiftView]; var extras: [PlanExtraView]; var heat: PlanHeatView?
}
struct PlanLiftView { var name: String; var sets: Int; var reps: String; var line: String? }
struct PlanExtraView { var label: String; var minutes: Int }
struct PlanHeatView { var exerciseID: String; var name: String; var minutes: Int }
struct NextBlockPromptView { var kind: String; var start: String?; var headline: String? }   // waiting, assessmentDone, assessmentEarly, wrappingUp
struct ReplanPromptView { var waiting: Bool; var fromToday: Bool; var reasons: [String] }
struct PlanOptionsView { var planNextBlock: Bool; var replan: String?; var autoPrioritise: Bool }   // waiting, startNext, thisBlock
struct PriorityView { var label: String; var reason: String; var less: Bool; var score: Int? }
struct PlanWeekView { var done: Int; var planned: Int?; var rows: [PlanSessionRow] }
struct PlanSessionRow { var day: String; var title: String; var minutes: Int; var state: String; var dayID: String?; var sessionID: String? }
struct PlanLifeRow { var periodID: String; var kind: String; var start: String; var end: String? }

struct PlanDayScreen { var day: PlanDayView? }     // nil when the block or day has gone: the page closes
struct PlanDayView {
    var mesocycleID: String; var dayID: String; var name: String; var minutes: Int; var mobilityMinutes: Int?; var liftCount: Int
    var blocks: [PlanDayBlock]; var heat: PlanHeatView?; var recoveryLabel: String; var overflow: [String]
}
struct PlanDayBlock { var label: String; var minutes: Int; var optional: Bool; var slots: [PlanSlotView] }
struct PlanSlotView {
    var slotID: String; var exerciseID: String; var name: String; var swaps: Bool
    var weekSets: [Int]?; var restSeconds: Int?; var safety: String?      // lifts only
    var line: String?; var reason: String?; var filler: String?; var amount: SlotAmountView?
}
struct SlotAmountView { var text: String?; var low: Int?; var high: Int?; var reps: String?; var seconds: Int? }
struct ProgramSwapRequest { var mesocycleID: String; var dayID: String; var slotID: String }
struct ProgramSwapScreen { var current: String?; var options: [SwapOption] }   // current nil: the slot has gone
```
```kotlin
// LiftAppBridge, and LiftAppModel without the moment
suspend fun plan(nowMillis: Long, zoneID: String): BridgeResult<PlanScreen>
suspend fun planDay(mesocycleID: String, dayID: String, nowMillis: Long, zoneID: String): BridgeResult<PlanDayScreen>
suspend fun programSwap(request: ProgramSwapRequest, nowMillis: Long, zoneID: String): BridgeResult<ProgramSwapScreen>
```
- Labels cross as strings; days as ISO; `state` and `kind` as raw names. Sentences stay Kotlin's.
- The swap list uses the person's usual gym (`AppModel.swift:836-840` reads `gym`, not `gymForToday`), unlike the session's.
- Both swap lists use `SwapReason.line`.

**Tests first:** `PlanScreenTests`, seeded through `debugSession`, at 2026-12-16 12:00 Europe/Oslo.
- `theSeededPlanIsAnAssessment`: `phase` nil, week 3, one bar `current`, `priorities` nil or not as `showsPriorities` says, `options.replan` nil.
- `theDayMarkedNextIsTodaysAnswer`: the card with `next` is the analysis's next day.
- `aDayShowsWhatItsSessionRuns`: no warm-up block, and the same slot ids as the snapshot's plan.
- `mobilityIsOptionalAndHiddenAtZero`.
- `theSaunaShowsWhereTheGymHasOne`: with `gymSauna` and an hour → `heat` on the card and the day; a 45-minute block → nil.
- `aLiftSwapsAndADrillDoesnt`.
- `aGoneDayAnswersNil`; `anUnknownIdIsNilNotAnError`; `aMalformedIdIsAnInvalidRequest`.
- `doneSessionsCarryTheirRecord`.
- `lifeRowsHoldAnOpenInjury`: `end` nil.
- `beforeOnboardingThereIsNothingToStart`: `block` nil, `canStartAssessment` false.
- `settingsWithNoBlockCanStart`: → true.
- `theSwapListIsTheUsualGyms`: in a hotel-gym crunch, still the usual gym's lifts.
- `aDayInAnotherZone`: Kiritimati's today moves `current` and the week's rows.
- `ContractTests` and `ContractTest` for the five files.
- `LiftAppModelTest.planAsksWithTheDevicesZone`.

**Look:** nothing to see yet.

**Run:** `STRICT=1 Scripts/build.sh android-bridge-test`; `android-gradle :lift:shared:testDebugUnitTest`; `android-build`; `android-lint`; `lint`.

**Commit:** "Answer Plan, its days and a block's swaps over the bridge"

---

### Task 4: LiftCore — what Plan changes: the next block, a replan, swaps, and the bar's session

**Files:**
- Create: `Android/bridge/Sources/LiftCore/{NextBlockScreen,PlanAnswers}.swift`, `Android/bridge/Tests/LiftCoreTests/{NextBlockTests,PlanAnswersTests}.swift`
- Modify: `PlanContract.swift`, `TodayScreen.swift`, `LiftApp.swift`, `LiftApp+Debug.swift`, `SessionContract.swift` (`DebugSession`), `ContractTests.swift`, the Kotlin mirrors, bridge, model and fake, and every `DebugSession(...)` construction
- Goldens: `next-block-request`, `next-block-question`, `next-block-plan`, `next-block-nothing`, `plan-answer`, `live-bar`; changed: `today-screen`, `debug-session`

**Interfaces, produced:**
```swift
extension LiftApp {   // public
    func nextBlockJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String   // NextBlockScreen
    func planAnswerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String  // AppStatus
    func liveBarJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String                          // LiveBarScreen
}
struct NextBlockRequest {
    var action: String          // show, phase or start
    var replan: Bool
    var phase: String?          // a SelfReportedPhase raw value, with phase
    var previewID: String?      // the plan on screen, with show (after a recreate) and start
}
struct NextBlockScreen {
    var kind: String            // question, plan or nothing (a replan with nothing to rebuild)
    var phases: [ChoiceOption]  // for the question
    var reason: String?         // NextBlockDecision.reason, for a next block
    var replan: ReplanEffectView?
    var plan: NextBlockPlanView?
    var done: AppStatus?
}
struct ReplanEffectView { var title: String; var effect: String; var start: String; var startsToday: Bool }   // nextBlock, waiting, thisBlock
struct NextBlockPlanView {
    var previewID: String; var split: String; var loadingWeeks: Int; var minutes: Int
    var headline: String; var reasons: [String]; var confidence: String?; var days: [NextBlockDayView]
}
struct NextBlockDayView { var name: String; var minutes: Int; var mobilityMinutes: Int?; var lifts: [String] }
struct PlanAnswer {
    var action: String          // swap, prioritise, startAssessment, setAside, allowBack, ruleOut or allow
    var mesocycleID: String?; var dayID: String?; var slotID: String?
    var exerciseID: String?; var periodID: String?; var on: Bool?
}
struct LiveBarScreen { var live: LiveBarView? }
struct LiveBarView { var restEndsAtMillis: Int64?; var next: String? }   // next nil: "Finish session"
struct TodayReplanView { var waiting: Bool; var reason: String }          // TodayScreen.replan: TodayReplanView?
// DebugSession gains: var outOfStep: Bool; var strengthBlock: Bool
```
```kotlin
suspend fun nextBlock(request: NextBlockRequest, nowMillis: Long, zoneID: String): BridgeResult<NextBlockScreen>
suspend fun planAnswer(answer: PlanAnswer, nowMillis: Long, zoneID: String): BridgeResult<AppStatus>
suspend fun liveBar(nowMillis: Long, zoneID: String): BridgeResult<LiveBarScreen>
```
**The preview.** `LiftApp` keeps one: the generated block, the target it was built for, and whether it has been saved. iOS holds both in the sheet's state (`NextBlockView.swift:14-20`).
- `show` with no `previewID` generates a new one: `Assessment.nextBlock(nutrition: nil, selfReported:)`, then `generate(kind:start:phase:replanning:)` from the target's start or `nextBlockStart`. Its `createdAt` and `updatedAt` are the call's now.
- `show` with the held id answers the same plan, whatever has changed since, as iOS does.
- `start` with the held id saves `Replan.stamped` of `records(replacing:with:)` or `records(next:current:)` in one batch and answers `done`. The same id again writes nothing and answers `done`.
- `start` with an id that isn't held (the process died) saves nothing and answers a new plan with `done` nil: nobody starts a block they haven't seen.
- `phase` saves the answer at once with `LiftSettings.saved(over:today:now:)`, then answers the plan.

**Answers.** Each says what should be true, so a repeat changes nothing: `setAside`/`allowBack` set it; `ruleOut`/`allow` toggle the override only when `excludes` disagrees; `swap` to the exercise already there does nothing. An id that has gone is not an error: the current status comes back.

**`startAssessment`** (P161) generates and saves the assessment as `completeOnboarding`'s last step does, only when set up with no block. `completeOnboarding` also resets `savedSettings` once its block is saved (the M2a ledger's carry).

**The bar** answers nil with no session. `restEndsAtMillis` is the running rest's; `next` is the current exercise's name whether or not a rest runs, so Kotlin has it when the rest ends. If M2c added P154's fields to `TodayLive`, take them out here.

**Debug.** `outOfStep` and `strengthBlock` do what `LiftTrackApp.swift:36-51` does.

**Tests first:**
- `NextBlockTests`:
  - `itAsksThePhaseOnce`: no answer saved → question with four phases; `phase cutting` → plan, `reason` "Planned for cutting, as you said."; a new `show` → plan at once.
  - `whatIsShownIsWhatIsSaved`: the saved block's days and lifts equal the preview's.
  - `startingTwiceSavesOneBlock`.
  - `aLostPreviewSavesNothing`.
  - `theSameIdShowsTheSamePlan`: a setting changed between → equal.
  - `anAssessmentFinishedEarlyEndsYesterday`.
  - `aReplanInPlaceKeepsTheId`; `aReplanFromTodayCutsTheOldBlock`.
  - `replanningAnAssessmentIsNothing`.
  - `theEffectNamesItsStart`: one for each effect.
- `PlanAnswersTests`:
  - `aSwapLastsAndSaysWhy`: read by a new handle on the same file.
  - `aRepeatedSwapWritesNothing`: the revision doesn't move.
  - `setAsideLeavesTheSwapList`; `ruleOutTwiceStaysOut`; `aPeriodThatIsOverCantBeOverridden`.
  - `prioritiseIsSaved`.
  - `aDeadFinishCanStartItsAssessment`: a store with settings and no block → `canStartAssessment`; the answer → one assessment from today; twice → still one.
  - `finishingClearsTheHalfDoneFlag`: after onboarding, a store emptied of blocks still says onboarded.
  - `outOfStepSaysSoOnTodayAndPlan`: with the debug state, `TodayScreen.replan.reason` is `PlanScreen.replan.reasons[0]`.
  - `noReplanWhileASessionRuns`.
  - `theBarSaysTheRestThenTheExercise`; `theBarSaysFinish` (every set done → `next` nil); `noSessionNoBar`.

**Run:** as Task 3.

**Commit:** "Plan, rebuild and swap within a block over the bridge"

---

### Task 5: LiftCore — an exercise's page, the injury's list and the session's links

**Files:**
- Create: `Android/bridge/Sources/LiftCore/{ExerciseContract,ExerciseScreen}.swift`, `Android/bridge/Tests/LiftCoreTests/ExerciseScreenTests.swift`, `Android/lift/shared/.../ExerciseContract.kt`
- Modify: M2c's life-mode contract and `lifeModeJSON`; `SessionContract.swift`, `LiveSessionScreen.swift` (`:197` the filler, `:137` and `:161` the rows); mirrors, bridge, model, fake, contract tests
- Goldens: `exercise-screen` (a lift with history), `exercise-screen-drill` (steps, no history), `exercise-screen-injured`; changed: `life-mode-*`, `live-session-*`

**Interfaces, produced:**
```swift
extension LiftApp { public func exerciseJSON(exerciseID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String }
struct ExerciseScreen {
    var exerciseID: String; var name: String
    var role: String?                       // main or accessory
    var what: String; var equipment: String // the pattern's or kind's label, and the equipment's
    var cue: String?                        // nil with steps, or none
    var muscles: [WorkedView]
    var steps: [GuideStepView]
    var action: String?                     // setAside or allowBack
    var standing: StandingView?; var standingFirst: Bool
    var done: Bool                          // false: "Not done yet…"
    var estimate: EstimateView?
    var best: BestSetsView?
    var substitutes: [SubstituteView]
    var facts: ExerciseFactsView
}
struct WorkedView { var label: String; var primary: Bool }
struct GuideStepView { var drawing: String; var text: String }
struct StandingView { var days: [String]; var aside: Bool; var injuries: [InjurySayView] }
struct InjurySayView { var periodID: String; var summary: String; var out: Bool }
struct EstimateView {
    var amount: Double; var unit: String; var sentence: String?; var tone: String; var beside: Bool; var ratio: Double?
    var line: [EstimatePointView]           // empty under two points
    var scale: [String]; var endsToday: Bool
    var score: EstimateScoreView?
}
struct EstimatePointView { var x: Double; var y: Double }   // 0...1: along the days, and up the range
struct EstimateScoreView { var score: Int; var fraction: Double; var level: String; var points: Int?; var nextLevel: String? }
struct BestSetsView { var sessions: Int; var last: String?; var sets: [BestSetView] }
struct BestSetView { var line: SetLineView; var day: String }
struct SubstituteView { var exerciseID: String; var name: String; var kindLine: String }
struct ExerciseFactsView {
    var joints: [JointLoadView]
    var failure: String?; var wholeBody: String?; var local: String?; var stimulus: String?
    var repsForSize: String?; var repsForStrength: String?; var restSeconds: Int?; var heavyRestSeconds: Int?   // heavy nil when the same
    var eachSetSeconds: Int?; var oneSide: Bool; var aliases: [String]; var helps: [String]
}
struct JointLoadView { var joint: String; var stress: String; var stressLabel: String }   // low, moderate, high

// M2c's life modes
struct InjuryDraftView   { /* gains */ var allowed: [String]; var removed: [String] }
struct LifeModeRequest   { /* gains */ var toggle: String?; var query: String? }   // query non-nil: the list is open
struct LifeModeScreen    { /* gains */ var exercises: [InjuryExerciseView]? }
struct InjuryExerciseView { var exerciseID: String; var name: String; var loads: [JointLoadView]; var out: Bool }

// The session
struct FocusView { /* gains */ var exerciseID: String; var howTo: String? }   // the still's drawing; nil while a rest runs
struct OtherRow  { /* gains */ var exerciseID: String }
struct RestView  { /* gains */ var fillerID: String? }
```
```kotlin
suspend fun exercise(exerciseID: String, nowMillis: Long, zoneID: String): BridgeResult<ExerciseScreen>
```
- `amount` is the unrounded estimate in the gym's unit. The hero shows it whole; TalkBack says it as `Format.weight` does (`LibraryView.swift:515`).
- `beside` is `record.movement != nil`: the sentence sits beside the number, else under it.
- Best sets go through `SetLineFacts`, as the session's do. Their day is read in the call's zone.
- The injury's list edits the draft, saved with the form. M2c's save kept the stored `allowed` and `removed`; it now writes the draft's, which start as the stored ones. A `toggle` is a named edit, so it is never dropped while waiting (P149).
- An id the library doesn't have answers its stand-in (`ExerciseCatalog.resolve`), as iOS does.

**Tests first:** `ExerciseScreenTests`, seeded.
- `aLiftWithHistoryHasItsNumbers`: `done`, `estimate` set, a `scale` of three days, `best.sets` not empty.
- `theLineRunsZeroToOne`: first x 0, last x 1, every y within 0...1, and none at either edge.
- `aDrillHasStepsAndNoCue`: `wall-slides` → two steps, `cue` nil, `action` nil.
- `aNewLiftIsNotDoneYet`: `done` false, `estimate` and `best` nil.
- `timedWorkHasBestSetsAndNoEstimate`.
- `setAsideShowsFirstAndCanBeAllowedBack`.
- `anInjurySaysRuledOutThenAllowed`: through `planAnswer`.
- `substitutesAreEightAtMost`.
- `heavyRestIsSaidOnlyWhenItDiffers`.
- `anUnknownExerciseStillHasAPage`.
- `TodaySheetsTests`: `theListOpensWithAQuery`; `aToggleGoesIntoTheDraftOnly` (nothing saved until Save); `savingKeepsTheOverrides`; `anEditWithoutTheListKeepsThemToo`.
- `LiveSessionTests`: `aDrillWithStepsShowsItsStill`; `noStillWhileResting`; `theFillerCarriesItsId`; `everyRowNamesItsExercise`.

**Run:** as Task 3.

**Commit:** "Answer an exercise's page, an injury's exercises and the session's links to them"

---

### Task 6: Kotlin — view models, words and launch arguments

**Files:**
- Create: `Android/lift/shared/.../{PlanViewModel,PlanDayViewModel,NextBlockViewModel,ExerciseViewModel,LiveBarViewModel,PlanText,ExerciseText}.kt` and a test for each
- Modify: `DayText.kt`, `TodayText.kt`, `LifeModeText.kt`, `TodaySheetsViewModel.kt`, `strings.xml`; `LaunchArguments.kt`, `MainActivity.kt`, `LaunchArgumentsTest.kt`

**Interfaces, produced:**
```kotlin
class PlanViewModel(model: LiftAppModel) : ViewModel() {
    val screen: StateFlow<PlanScreen?>
    fun prioritise(on: Boolean); fun startAssessment()
}
class PlanDayViewModel(model: LiftAppModel, mesocycleID: String, dayID: String, saved: SavedStateHandle) : ViewModel() {
    val screen: StateFlow<PlanDayScreen?>
    val swap: StateFlow<SheetState<ProgramSwapScreen>?>
    fun openSwap(slotID: String); fun closeSwap(); fun swapTo(exerciseID: String)
}
class NextBlockViewModel(model: LiftAppModel, replan: Boolean, saved: SavedStateHandle) : ViewModel() {
    val state: StateFlow<SheetState<NextBlockScreen>>
    fun answer(phase: String); fun start()
}
class ExerciseViewModel(model: LiftAppModel, exerciseID: String) : ViewModel() {
    val screen: StateFlow<ExerciseScreen?>
    fun setAside(aside: Boolean); fun ruleOut(periodID: String, out: Boolean)
}
class LiveBarViewModel(model: LiftAppModel) : ViewModel() { val bar: StateFlow<LiveBarView?>; fun refresh() }
// TodaySheetsViewModel gains: fun openInjuryList(); fun searchInjuryList(query: String); fun toggleInjury(exerciseID: String); fun closeInjuryList()
```
- Each pulls again when the revision or day moves (M2.1). The preview's id and the open swap are in `SavedStateHandle`.
- A `start` answered with a new plan and no `done` keeps the sheet open on it.

**Launch arguments,** iOS's names (`docs/lift.md:387-397`): `-tab today|plan` (any other name opens the tab that reaches it: `program` and `library` → Plan, `history`, `progress` and `body` → Today until M2e), `-planPage why|days|day|swap`, `-exercise <id>` (on Plan), `-sheet nextBlock|replan`, `-sessionSheet about`, `-outOfStep`, `-strengthBlock`. `-lifeMode <kind>` now opens over Plan (P135), as on iOS (`PlanView.swift:57`).

**Words,** each pinned to iOS's English in a JVM test, dates in `en-GB` and `en-US`. `DayText` gains iOS's default form ("Wed 16 Dec", "Wed, Dec 16") and the full weekday.
- `PlanText`:
  - "Current block · ends 20 Dec"; "Cut focus · week 2 of 5"; "Deload", "Week 3"; "Away", "Now", "Done", "Heaviest"; spoken "Week 3, Away, this week".
  - "Balanced: nothing lagging enough to favour."; "Less of it: chest leads".
  - "1 of 3 done"; "52 min" done, "~60 min" to come; "Every day of the block".
  - "7 Dec – 13 Dec"; "Since Wed 16 Dec".
  - The prompts: "Next block starts Mon 21 Dec"; "Assessment done"; "Ready to finish the assessment early"; "This block is wrapping up"; "Your next block is built from everything learned: scores, imbalances, recovery and your schedule."; "Plan the next block".
  - "The next block is out of step", "This block is out of step"; "Replan the next block", "Replan from today", "Replan from tomorrow"; in the menu "Replan the next block", "Start the next block", "Replan this block".
  - A day: "Plan · 60 min · +10 min mobility · 5 lifts"; "Optional · 10 min"; "3–4 × 5–8"; "Sets 3/3/4 · rest 2:30 · fail with setup"; without the sets "Rest 2:30 · fail with setup"; "In the rests: Wall Slides"; "Sauna after, 15 min"; the sauna's sentence, the overflow's title and the footer (`PlanView.swift:639, 602, 608`).
  - Why: "3 a week · 60 min".
  - The next block: the question's three lines; "4 weeks + deload · 3 days a week · 60 min", "1 week + deload"; "Why?", "Hide why"; "Start this block", "Use this plan"; the three replan titles and the five forms of `replanDetail` (`NextBlockView.swift:141-151`), word for word, Stadig Macro included.
  - "Nothing to replan" and its sentence.
- `ExerciseText`: "Main lift · Barbell"; "In this block on Upper A, Lower B."; the set-aside sentence; "Ruled out for now by your injury (Left knee, moderate)." and "Allowed despite your injury (…)."; "Estimated one-rep max 102.5 kg"; "1.50 × bodyweight"; "Score 53", "· Novice", "7 to Intermediate"; "12 sessions · last 4 Nov", "1 session"; "Step 1 of 3"; "How to do Wall Slides"; "Knee · high"; "6–12 for size · 3–5 for strength"; "2 min · 3 min heavy"; the two empty sentences.
- `TodayText`: the replan row's two titles; "Plan your next block from the Plan tab."; the assessment page's two lines. `LifeModeText`: the injury footer in full (`LifeModeViews.swift:293`), and "Add any back, or take more out".

**Tests first:** the text tests above, and:
- `PlanViewModelTest`: `itAsksAgainWhenTheRevisionMoves`; `aFailureKeepsTheLastScreen`.
- `PlanDayViewModelTest`: `aSwapClosesTheSheetAndShowsTheNewLift`; `aDoubleTapSendsOneSwap`; `aRecreateReopensTheSwap`.
- `NextBlockViewModelTest`: `startSendsTheIdOnScreen`; `aNewPlanInsteadOfDoneStaysOpen`; `aRecreateAsksForTheSamePlan`.
- `ExerciseViewModelTest`: `setAsideShowsAllowBack`.
- `LiveBarViewModelTest`: `itAsksWhenTheSessionPageCloses`.
- `LaunchArgumentsTest`: each new argument; a release build reads none.

**Run:** `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest :lift:app:testDebugUnitTest`; `android-build`; `android-lint`.

**Commit:** "Give Plan and the exercise page their view models and words on Android"

---

### Task 7: Compose — the tab bar, the session's bar and Plan's pages

**Files:**
- Modify: `Android/gradle/libs.versions.toml`, `Android/lift/app/build.gradle.kts`, `Android/gradle/verification-metadata.xml` (the command in `docs/android.md`, "Dependency verification"; keep the hand-written Linux `aapt2` entry), `MainScreen.kt`, `RootScreen.kt`, M2c's life-mode `today/` code only where Plan shares it
- Create: `.../lift/{MainTabs,SessionBar}.kt`, `.../lift/plan/{PlanPage,BlockCard,WeekBars,PlanWeek,BlockWhyPage,BlockDaysPage,PlanDayPage}.kt`; vector drawables for the two tabs, the plane, the swap arrows, the chevron and the figure
- Test: `.../androidTest/.../{MainTabsTest,PlanPageTest}.kt`

**Interfaces, produced:**
```kotlin
@Serializable data object PlanKey : NavKey
@Serializable data object PlanWhyKey : NavKey
@Serializable data object PlanDaysKey : NavKey
@Serializable data class PlanDayKey(val mesocycleID: String, val dayID: String) : NavKey
enum class MainTab { TODAY, PLAN }
```
- **Tabs.** `NavigationSuiteScaffold`, held to a bottom bar at every width until M3 (P163). Colours come from `Ink`; no dynamic colour. Labels "Today" and "Plan"; Android-only tags `tab.today` and `tab.plan`.
- **Stacks.** One saved back stack for each tab, so switching keeps each tab's pages, scroll and view models. The session and the summary go over both. Navigation 3 has `rememberDecoratedNavEntries` for several stacks in one `NavDisplay` (assumed; check 1.2.2's API first, since entries dropped from a single displayed list lose their view models).
- **Back** pops the tab's page, then goes from Plan to Today, then leaves the app (P164). A tap on the tab already shown goes to its root.
- **The bar** shows on a tab's root only; every page over it hides it, as iOS's do.
- **The session's bar** (`session.accessory`) sits over the tab bar on both roots while a session runs: the figure; "Rest" and the countdown, then the exercise's name, or "Finish session"; and "Resume". The clock ticks as the rest panel's does, and only while a rest runs. TalkBack reads it as one button, without a live region.
- **Plan** (`plan.screen`), in iOS's order (`PlanView.swift:70-85`), in the 560 dp column (P80). The menu is M2c's `DropdownMenu` style; its next-block, replan and life items are added in Task 8, so this task's menu holds "Prioritise automatically" alone. Until Task 8 the two prompts show their words without buttons.
- **Week bars:** 44 dp; the current week in the accent, done weeks in `text3`, the rest in the track colour. Words shrink no further than readable: at 200% font the row scrolls sideways if it must.
- **This week's rows** put the title on its own line from `STACKED_FONT_SCALE`. A done row has no click action.
- **A day** that has gone pops its page. `day.slot` and `day.heat` get their click in Task 9, `day.swap` its button in Task 8.

**Tests first:**
- `MainTabsTest`: `switchingTabsKeepsEachPlace`; `backGoesFromPlanToToday`; `aPageHidesTheBar`; `aRecreateKeepsTheTabAndItsPages`; `theSessionBarResumesFromPlan`; `theSummaryOpensOverPlan` (P76 still opens it once).
- `PlanPageTest`, over the real bridge, seeded: `theBlockShowsItsWeeks`; `whyOpensItsPageAndSources`; `everyDayOpensTheDays`; `aPlannedSessionOpensItsDay`; `aDoneSessionIsNotAButton`; `prioritiseStaysOn` after leaving and coming back; `noBlockStartsTheAssessment`; `atTwiceTheFontNothingIsCut`.

**Look:** `SIZE=phone`: `-seedSampleData -tab plan` (with `SCROLL=1`), `-strengthBlock`, `-outOfStep`, `-planPage why|days|day`, `-startSession -sessionAt rest` minimized on Plan. Each again with `NIGHT=yes` and `FONT_SCALE=2.0`. One `SIZE=tablet`. Beside iOS's with the same arguments.

**Run:** `android-connected :lift:app`; `android-build` (with `checkAllowedGroups`); `android-lint`.

**Commit:** "Add the Plan tab, its pages and the running session's bar on Android"

---

### Task 8: Compose — planning a block, swapping a lift, and life from Plan

**Files:**
- Create: `.../lift/plan/{NextBlockSheet,ProgramSwapSheet}.kt`, `.../lift/lifemodes/InjuryExercisesSheet.kt`
- Modify: `plan/{PlanPage,PlanDayPage}.kt`, `today/{TodayPage,NextRows,AssessmentPage}.kt`, `lifemodes/LifeModeSheet.kt`, `MainScreen.kt`, `RootScreen.kt`
- Test: `.../androidTest/.../{NextBlockSheetTest,ProgramSwapTest,InjuryExercisesTest}.kt`; `TodayPageTest.kt`

**What it does:**
- The next-block sheet uses `PageSheet` and M2b's `ChoiceCard`. The start button stays in view while the plan scrolls. One host in `MainScreen` serves Plan's prompts, its menu, Today's row and `-sheet`.
- The swap sheet: "Swap · for the rest of the block", the lift's name, "Best fits in this gym". With no options, iOS shows an empty card; so does this.
- Plan's life items and rows open M2c's editor through a `TodaySheetsViewModel` of Plan's own entry.
- The injury's "12 exercises set aside" becomes a row that opens the list, over the form. Rows say "Set aside" or "Allowed", each a `Role.Checkbox`-like toggle with that state spoken. The footer gets its missing sentence back.
- Today gains the replan row after the next steps, before the sauna question (`TodayView.swift:294-306`), the no-block card's detail, and the assessment page's two lines.

**Tests first:**
- `NextBlockSheetTest`: `answeringThePhaseShowsAPlan`; `startingItPutsItOnPlan`; `cancelSavesNothing`; `aRotationKeepsThePlan`; `replanSaysWhatItDoes` (with `outOfStep`); `anAssessmentHasNothingToReplan`.
- `ProgramSwapTest`: `aSwapShowsOnTheDay`; `cancelKeepsTheLift`; `aDrillHasNoSwap`.
- `InjuryExercisesTest`: `aTapAllowsItBackAndTheCountFalls`; `closingTheFormUnsavedForgetsIt`; `searchNarrowsTheList`.
- `TodayPageTest`: `outOfStepOpensReplan`; `noBlockPointsToPlan`.
- `PlanPageTest`: `aVacationAheadCanBeReopenedAndDeleted` (preflight's F10).

**Look:** the question, a plan with its reasons open, a replan, the swap sheet, the injury's list, Today out of step: light, `NIGHT=yes`, `FONT_SCALE=2.0`.

**Run:** as Task 7.

**Commit:** "Plan the next block, replan and swap a lift on Android"

---

### Task 9: Compose — the exercise page, its drawings, and the ways to it

**Files:**
- Create: `.../lift/exercise/{ExercisePage,ExerciseSteps,EstimateCard,ExerciseFactsCard,GuideDrawing,ExerciseAboutSheet}.kt`; a Gradle task in `Android/lift/app/build.gradle.kts` (or build logic) that copies the drawings; tests
- Modify: `MainScreen.kt`, `plan/PlanDayPage.kt`, `session/{FocusedExercise,SessionTopBar,RestPanel,SessionPage}.kt`, `.github/workflows/android.yml`
- Docs that must land with the drawings: `Scripts/exercise-drawings/ATTRIBUTION.md`, `docs/lift.md:104`

**Interfaces, produced:** `@Serializable data class ExerciseKey(val exerciseID: String) : NavKey`; `@Composable fun GuideDrawing(name: String, modifier: Modifier)`.

**The drawings.** Twelve SVGs in `Apps/LiftTrack/iOS/Resources/Assets.xcassets/Guides`, 10 to 49 KB, each one `viewBox` and one `path` (checked in all twelve).
- Gradle copies them from there into the app's generated assets, so there is one source. The build fails if there are none.
- `GuideDrawing` reads the `viewBox` and `d`, parses the path with Compose's own parser off the main thread, keeps the result, and fills it with the text colour. It isn't an SVG reader: anything but one path fails the test below.
- They can't be vector drawables: `wall-slides-1` is a 48,572-byte path, over aapt2's 32,767-byte string limit and far past Lint's `VectorPath` warning (both assumed).
- `android.yml`'s path filters (lines 15-21) don't cover that folder. Add it.

**The page** (`library.detail`), in iOS's compact order (`LibraryView.swift:353-377`).
- Set aside is a text button in the top bar.
- Steps: the drawing at 132 dp wide and up to 150 dp high beside its number and sentence; above it, up to 200 dp, from `STACKED_FONT_SCALE`. Hidden from TalkBack, which reads "Step 1 of 3" and the sentence.
- The credit under the steps card, in the words of `SettingsView.swift:337` with its links, small and quiet, tagged `settings.drawingCredit` (P167).
- The line: 96 dp, a soft fill, the last point marked, three hairlines (bottom, middle, top; iOS's chart picks its own round values).
- The ruler: `Ruler` with five divisions and iOS's short names, "Intermed." among them.
- Substitutes push another page. Their row scrolls sideways.

**The ways to it.**
- From Plan: `day.slot` and `day.heat` push `ExerciseKey` on Plan's stack.
- From a session: a full-height sheet over it with `library.close`, holding its own small stack for substitutes, so the session's page and its rest stay as they are (`SessionScreen.swift:1106-1128`). "About this exercise" is the first item in the top menu (`session.aboutExercise`) and the last in each row's; the 72 dp still beside the name (`session.howTo`), under it from `STACKED_FONT_SCALE`; and the rest's "Use the rest" row with a chevron (`rest.filler`).
- The row menus now always hold something, so `offersAnything` no longer hides them.
- An exercise set aside or allowed from that sheet leaves the running session as it is, as on iOS (assumed: read `AppModel.save(settings:)` and compare).

**Tests first:**
- JVM `GuideDrawingTest`: `everyStepHasADrawingThatParses` (each name in `exercise-screen-drill.json` and every file: one `viewBox`, one path, no other element); `noDrawingIsLeftOut` (twelve). iOS's `ExerciseDrawingTests` already ties every step to a file.
- `ExercisePageTest`: `aDrillShowsItsStepsAndTheCredit`; `aLiftShowsItsEstimateAndBestSets`; `setAsideThenAllowBack`; `anInjuryCanBeOverruled`; `aSubstituteOpensAndBackReturns`; `aNewLiftSaysNotDoneYet`; `atTwiceTheFontNothingIsCut`.
- `SessionPageTest`: `aboutOpensOverTheSessionAndCloses` (the rest still running); `theStillOpensTheDrill`; `useTheRestOpensTheDrill`; `noStillWhileResting`.
- `PlanPageTest`: `aSlotOpensItsExercise`.

**Look:** `-exercise barbell-back-squat` and `-exercise wall-slides` with `-seedSampleData` (`SCROLL=1`, `2`), an exercise under an injury, `-sessionSheet about`, a drill's still in the session: light, `NIGHT=yes`, `FONT_SCALE=2.0`. Every one of the twelve drawings, once, beside iOS's.

**Run:** as Task 7, and `Scripts/build.sh android-size` (the drawings add about 265 KB before compression).

**Commit:** "Open any exercise's page on Android, with its drawn steps"

---

### Task 10: The M2d gate

After the whole-branch review.

**Files:**
- `docs/android.md`: the tabs and their stacks, the preview's rule, the drawings' path from the iOS catalog, the credit's place until M2f, the new goldens; "Today alone on it" (line 174) goes.
- `docs/lift.md`: Android's launch arguments (386), and what Android still leaves out: Focus, Settings and Weight steps (M2f), session detail, Progress, Body and History (M2e), Program and Library (M3).
- `docs/architecture.md` (LiftEngine's and ExerciseLibrary's new jobs), `docs/package-tests.md` (`PlanFactsTests`, `ExercisePageTests`, `ExerciseLabelsTests`, LiftCore's `PlanScreenTests`, `NextBlockTests`, `PlanAnswersTests` and `ExerciseScreenTests`).
- `agent-docs/decisions.md`: the Rulings below; P46's line (185) corrected; "Android don't show the steps yet" (71) corrected.
- `agent-docs/verification.md`: what ran, what was looked at, what wasn't.
- `CHANGELOG.md`: nothing. Nobody using the Apple apps would notice a change.

**Run:**
- `lint`; `STRICT=1 Scripts/build.sh test`; `STRICT=1 Scripts/build.sh android-bridge-test`.
- `android-build`, `android-lint`, `android-packages`, `android-test`, `android-connected` (record the counts), `android-size`.
- `unit lift`; `ios`, `watch`, `mac lift`, `vision lift`. If SystemCore changed after all: `unit macro`, `macro`, `macro-watch`, `mac macro`, `vision macro`.

**By hand on the emulator,** its serial pinned:
- Finish an assessment early, plan the block, and start its first session from Today.
- Swap a lift, force-stop the app, open it: the swap holds.
- Open the next-block sheet, kill the process from `adb`, return and tap Start: a new plan shows and nothing is saved.
- Minimize a resting session, switch tabs, and watch the bar go from the countdown to the exercise.
- Predictive back on a day, an exercise and Plan's root.
- Vacation next week from Plan; reopen it; delete it.

Shots go in `.superpowers/sdd/2026-12-11-android-apps/m2d-shots/`.

**Commit:** "Record Android's plan and exercise pages, and what was checked"

---

## Rulings

P158 is the highest number in use (searched `.superpowers` and `docs/superpowers`). Each says why, and the cost if it's wrong.

- **P160** No Library list and no program desk on the phone; both, with `refitted`, go to M3's wide layouts. Why: an iPhone has neither. If wrong: one more task here for a browse and search page (`LibraryView.swift:7-310`; `ExerciseFilter` and `ExerciseSearch` are its rules) and a way in that iOS doesn't have.
- **P161** On Android, Plan's "No block yet" gets a button, "Start your assessment" (`plan.startAssessment`), once set up. Why: a process killed between saving the settings and the block leaves a person stuck, and iOS's card has no way on. The words are Android's own. If wrong: one button and one answer to remove.
- **P162** The minimized session shows in a bar over both tabs, from its own small call, and Today's hero goes back to iOS's three facts. Why: it's iOS's place for it, and two countdowns on one page say the same thing. It replaces P154. If wrong: two fields go back into `TodayLive`.
- **P163** Two tabs until M2e, as a bottom bar at every width until M3. Why: no dead tabs, and the rail belongs to M3's layouts. If wrong: one parameter.
- **P164** Back from Plan's root goes to Today, then leaves the app. Why: Android's own habit; iOS has no equivalent. If wrong: one line.
- **P165** LiftCore keeps the previewed block; Kotlin sends its id. Why: what's saved must be what was shown, and Kotlin never holds a record. If wrong: a killed process means looking at a new plan before starting.
- **P166** The drawings ship as iOS's SVGs, copied at build time and drawn by Compose. Why: one source, and the paths are too long for vector drawables. It bends "marks are vector drawables in the repo". If wrong: simplify the paths in `Scripts/exercise-drawings`, which changes iOS's art too.
- **P167** The drawings' credit sits under the steps card until M2f's Settings. Why: CC BY-SA 4.0 asks for it wherever they're shown. If wrong: it moves early.
- **P168** Focus and Settings are left out of Plan's menu until M2f. Why: the notes put both pages there. If wrong: Focus alone is a small page over onboarding's cards.
- **P169** Long-press menus aren't copied. Why: each only repeats a button or a sheet beside it. If wrong: one menu on two rows.
- **P170** Without Stadig Macro's plan until M2g, the phase is asked once, and the two kinds of drift that come from Macro never show. The sentences that name Stadig Macro keep iOS's words. If wrong: words only.
- **P171** Answers state what should be true rather than toggling. Why: a double tap can't undo itself. iOS toggles; the result of one tap is the same. If wrong: nothing visible.
- **P172** `LevelStep` goes in LiftEngine, not beside `StrengthStandards` in SystemCore. Why: Stadig Macro doesn't use it, and the Macro lane is working. If wrong: a move.

## Owner's items

- The owner accepted shipping the drawings under CC BY-SA 4.0 for the App Store (`agent-docs/decisions.md:62`). Google Play wasn't part of that. Play's automatic protection is an option in the Console and should stay off for this app (assumed: check when the app is set up there).
- Carried: the stair machine's name in the catalog; a real phone; Play Console; one TalkBack pass, now over Plan and the exercise page too.

## Carried on

| Item | To |
|---|---|
| Done sessions on Plan open their detail; the Progress and Body tabs | M2e |
| Focus and Settings in Plan's menu; the credit moves to Settings; Weight steps | M2f |
| Macro's phase in the next block, the replan and its drift | M2g |
| Program desk, Library list, `refitted`, the rail, side-by-side steps and page columns | M3 |

## Not settled from the code

- Whether Navigation 3 1.2.2 keeps view models across several stacks as Task 7 needs. If not, keep each tab's `NavDisplay` alive and show one.
- Whether the navigation suite pulls in any group `checkAllowedGroups` refuses. It should be `androidx` alone.
- What a mobility test made in code (`mobility-test-…`) shows under "About this exercise" on iOS. LiftCore calls the same `resolve`, so Android will match whatever it is; look at it once.
- The exact numbers in the seeded screens. Tests there check relations, not values, until the first run.
