# Stadig on Android, M2e: Progress, Body, history and a session's detail — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task.

**Goal:** Stadig Lift on an Android phone gets its last two tabs. Progress shows Strength, the other scores, Your shape, the ratings and the history; every finished session opens its detail, from history, Plan, Today's summary. Body shows Physique, the waist, the tape, proportions and progress photos, and takes a check-in with the tape. Android starts keeping the scores day by day, in records iOS would have written the same way.

**Architecture:** As M2b to M2d (`docs/android.md`): rules in packages with tests, moved out of `Apps/LiftTrack` with their bodies unchanged and called by iOS; `LiftApp` in `Android/bridge/Sources/LiftCore` answering whole screens as strict JSON; Kotlin mirrors, view models and words in `:lift:shared`; Compose in `:lift:app` and `:design`. New here: `ScoreDayRecord` and a SHA-256 in plain Swift move to SystemRecords; a delete that can be undone; JPEG bytes crossing the bridge as `[UInt8]`; and the drawn figures (Your shape, the level ruler, the waist's line) in Compose.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. Notes: `.superpowers/sdd/2026-12-11-android-apps/m2-planning-notes.md` (lines 20 and 75). Parity row 10 of `.superpowers/sdd/2026-12-13-android-m2c-today/parity-gaps.md`.

**Builds on:** M2b2 (the Sources sheet), M2c as its plan and `preflight.md` define it (preflight wins), and M2d (`docs/superpowers/plans/2026-12-23-android-m2d-plan-library.md`). iOS line numbers are at `aa159f38` (`claude/android-engine`), Android ones at `3da6745c` (`claude/android-apps`). Earlier parts move some of them, so find code by symbol.

**How claims are marked:** what cites a file and line was read in the code. "(Assumed)" was not checked, and the task that relies on it says what to do if it's wrong. Nothing was built or run for this plan.

## Global Constraints

- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere, commit messages included.
- No third-party dependencies. What ships on Android is Google's libraries, Kotlin's and the Swift project's. M2e adds none: the photo picker is `ActivityResultContracts.PickVisualMedia` in `androidx.activity` 1.13.0, already a dependency, and images go through the platform's `ImageDecoder` and `Bitmap.compress`.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. When an iOS app model or view holds logic that Android needs, it moves into the package first with its body unchanged, and iOS then calls it. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Kotlin never decodes a record payload and never calculates anything. Mapping a fraction to pixels is drawing, not calculating.
- Contract DTOs have no default values; an optional is nullable and a missing key decodes as null. Every DTO has a golden file in `Android/bridge/Contract/`, read by Swift's `ContractTests` and Kotlin's `ContractTest`. Every Swift DTO change lands with its Kotlin mirror in the same task. Goldens are written with `UPDATE_CONTRACT=1 STRICT=1 Scripts/build.sh android-bridge-test`, and the diff is read.
- Every user-visible Android string goes in `strings.xml`; package labels and engine sentences cross from Swift as strings. Words match iOS's exactly. The exceptions are in Rulings (P180, P183, P186, P192).
- Interactive elements get `Modifier.testTag` with the iOS accessibility identifier.
- Nothing in LiftCore reads the clock: `today`, `now` and the zone come with the call.
- Typed numbers are read by LiftCore's `TypedNumber`. A write a person can repeat (a double tap, a retry) never doubles a row.
- No icon library: marks are vector drawables in the repo. No dead control. Readable at 200% font. Back is Navigation 3's own; no `BackHandler`.
- Progress photos never leave the app: no upload, no analytics, no copy in the gallery or a temporary file, and nothing about them in a log but an id.
- Zero warnings: `Scripts/build.sh lint`, `android-build` and `android-lint` clean. A task that changes a Swift package also passes `STRICT=1 Scripts/build.sh test <Package>` and `Scripts/build.sh unit lift`, and builds `ios`, `mac lift` and `vision lift`. One that changes SystemCore, SystemRecords or SystemStore also passes `unit macro` and builds `watch`, `macro`, `macro-watch`, `mac macro` and `vision macro`.
- Commit with explicit paths only (`git add -- <paths>`, `git commit -- <paths>`), never `git add -A`. End every commit message with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`, or the trailer of the model that wrote it.
- Drive the emulator by this checkout's serial, never the first device. `Scripts/build.sh android-shot` takes screenshots; they go in `.superpowers/sdd/2026-12-11-android-apps/m2e-shots/`.
- New LiftCore files that use `BridgeJSON` or `TypedNumber` import `BridgeSupport`.

## Check these before starting

1. **The joints' order must land before M2d's Task 5.** It is the first commit of Task 1 here, on its own, so it can be merged ahead of the rest (P173).
2. **The Sources sheet's names aren't known yet.** It is M2b2's Task 4 and wasn't built when this was read. This plan says "the Sources sheet" with a topic list and a screen name, as `SourcesLink` takes them. Use what Task 4 built.
3. **Byte arrays haven't crossed this repo's bridge.** swift-java 0.7.0's own documentation says `[UInt8]` maps to `byte[]` by copying in JNI mode (`Android/bridge/.build/checkouts/swift-java/Sources/SwiftJavaDocumentation/Documentation.docc/FeaturesJextract.md:268-275, 350-369`). Read, not run. Task 10 proves it first and has a way out.
4. **An iPhone's History is a page of Progress**, not a tab, and has no search and no table; those are the sidebar's (`docs/lift.md:356, 360`). This plan follows the iPhone.
5. **M2d's Task 9 draws a line for an exercise's estimate.** Task 7 here puts the shared line in `:design`. If M2d's is already there, use it.
6. **M2c's Today shows trend words** because no score days exist (P131). Task 4 gives them changes.

## What iOS shows, and where each thing goes

Compact iPhone only. "T4" is Task 4. Paths are under `Apps/LiftTrack/iOS/`.

### The shell

| iOS | M2e |
|---|---|
| Tab bar: Progress and Body (`App/RootView.swift:106-109`) | T7 (Progress), T9 (Body) |
| The minimized session over the bar | Already M2d's; it shows on these tabs' roots too |
| Pushed pages hide the tab bar | T7 to T10, with M2d's page scaffold |
| Sheet `measurements` over any tab (`App/AppModel.swift:60`) | T9 |
| Program, Library, History as sidebar destinations | M3, wide layouts (P140) |

### Progress (`Progress/ProgressTab.swift`)

| iOS | M2e |
|---|---|
| Nothing drawn without an analysis (46-79) | T7: a loading state, then the page; before onboarding there are no tabs |
| Header: "Upper / lower · week 2 of 4", "Progress"; Month and Year, `progress.range` (126-148) | T1, T4, T7 |
| Strength card: score, level, change or trend, level ruler, "3 points to Intermediate." and what gets there fastest; empty text (213-247) | T1, T4, T7 |
| Sources "progress.strength" (244) | T7 |
| "By lift": five rows, weakest flagged, "Not scored yet"; a row opens the exercise, `progress.lift` (248-321) | T1, T4, T7; opens M2d's `ExerciseKey` |
| The other three scores, `progress.otherScores` (86-92, 982-1031) | T4, T7 |
| Rows "Your shape" `progress.shape`, "Your ratings" `progress.ratings`, "History" `progress.history` (93-116) | T7; History opens in T8, and T7 leaves that row out until then |
| Your shape page `progress.shapePage`: intro, figure, legend, "Waiting on Stadig Macro", six rows, Sources (345-526, 1036-1068) | T1, T4, T7 |
| "Get it", `progress.getMacro` (426-432) | T7, in the browser (P181) |
| A score's page: Endurance, Agility, Discipline with Sources (528-646, 1071-1100) | T1, T4, T7 |
| Endurance: "VO₂ max", "Resting HR" (562-569) | **Not shown.** Both need Health Connect, M3. iOS's stand-in "From your Watch" would be untrue on Android. The score itself works from cardio minutes and benchmarks (P180). |
| Endurance: "Between-set recovery" (574-579) | iOS shows it only with a trend, which needs heart rate from the Watch. The field crosses and stays nil until M4. |
| Endurance: "Cardio a week", the latest benchmark and its change, the advice (570-600) | T1, T4, T7 |
| Your ratings page (649-664, 1103-1121) | T4, T7 |
| Wide layout (150-195), the hover highlights | M3 |

### History and a session's detail (`Progress/ProgressTab.swift`)

| iOS | M2e |
|---|---|
| Heading with both counts, months with their counts, newest first (690-733) | T3, T5, T8 |
| A session's row, `history.session`, opening its detail (705-717) | T5, T8 |
| An activity's row, `history.activity`, not tappable (718-726) | T5, T8 |
| Delete by swipe or long press, at once (715-724) | T5, T8, with Undo in a snackbar (P178) |
| Deleting the Health workout with it (`AppModel.swift:739-743`) | M3, with Health Connect; nothing is written to Health before that |
| "Nothing yet" (737-739) | T8 |
| Session detail: minutes, work sets, device; how it felt; every exercise's sets; cardio; the mobility test; the sauna (774-923) | T3, T5, T8 |
| The mobility drills done | Not shown on iOS either |
| Plan's done sessions open it, `plan.session` (`Plan/PlanView.swift:43, 232-236`) | T8; M2d left them as text |
| "Every set" on the summary, `summary.sets` (`Session/SessionSummaryView.swift:239-260`) | T8; parity row 10 |
| Search, the table, the inspector, deleting several (`HistoryRow`) | M3 |

### Body (`Body/BodyView.swift`)

| iOS | M2e |
|---|---|
| Header "Last check-in Saturday", "Body", the camera button `body.openPhotos` (180-191) | T3, T6, T9; the button opens the photos page and arrives with it in T10 |
| Physique with its change or trend; waist to height on its ruler; Sources "body" (330-379) | T3, T6, T9 |
| The waist over the weeks (514-582) | T3, T6, T9 |
| The latest tape, `body.latest` (210-257) | T3, T6, T9 |
| Rows `body.proportions` and `body.photos` (259-270) | T6, T9; the photos row in T10 |
| Proportions page: ratios, body fat, FFMI, waist; left and right; what the program does; Sources (273-287, 382-510) | T3, T6, T9 |
| "from Health" beside body fat (408) | Can't occur before M3: nothing reads Health |
| Check-ins list, `body.measurement`, Edit and Delete (644-667) | T6, T9 |
| "Add check-in", `body.addMeasurements` (194-208) | T9 |
| The editor, `measurements.waist`, `.save`, `.cancel`, `.delete` (840-976), and "Where the tape goes" (979-1025) | T6, T9 |
| Footer "Weight usually comes from Apple Health or Stadig Macro." (904) | Other words on Android (P183) |
| Writing waist and body fat to Health | M3 |
| Photos page: poses, first and latest, the strip, delete, `body.addPhoto`, the failure alert (289-326, 586-694) | T3, T10 |
| Comparison by date, dropping files, Continuity Camera | Wide windows and the Mac; M3 for the wide comparison, the rest has no Android phone equivalent |

### What other screens gain

| iOS | M2e |
|---|---|
| Today's scores card opens Progress, "All progress", with changes (`Today/TodayView.swift:579-628`) | T4 (changes), T7 (the tap) |
| Today's "measure" step opens Body (`Today/TodayView.swift:378`) | T6 (`actionable`), T9 |
| The check-in's Tape section (`CheckIn/CheckInView.swift:20-35, 95`) | T3, T6, T9 (P127) |

### Launch arguments

`-tab progress|body` (`history` shows Progress, as on a narrow window), `-progressRange month|year`, `-yourShape`: T7. `-history`, `-sessionDetail`: T8. `-proportions`, `-sheet measurements`: T9. `-photos`: T10. `-seedSampleData` gains score days: T4.

## What moves out of the iOS app

Bodies unchanged; iOS calls the moved code. `label`s and sentences iOS builds in a view stay there unless named.

| From (at `aa159f38`) | To | Task |
|---|---|---|
| `Library/ExerciseFacts.swift:27`, joints by stress | `Exercise.jointsByStress` in ExerciseLibrary's `ExerciseLabels.swift`, beside `worked` | 1 |
| `ProgressTab.swift:331-338` `nextLevel` | `ProgressFacts.nextLevel`, over `LevelStep(after:)` | 1 |
| `ProgressTab.swift:144-148` `blockLine` | `ProgressFacts.blockWeek`, over `PlanFacts.week(of:today:)` | 1 |
| `ProgressTab.swift:252`, the lifts' order | `ProgressFacts.liftOrder` | 1 |
| `ProgressTab.swift:355, 362` `macroSetUp`, `waiting` | `ProgressFacts.macroSetUp`, `.waitsForMacro` | 1 |
| `ProgressTab.swift:507-525` `caption` | `ProgressFacts.caption` | 1 |
| `ProgressTab.swift:590-596`, which advice | `ProgressFacts.enduranceAdvice` | 1 |
| `ProgressTab.swift:9-13` `ProgressRange` | LiftEngine; its `label` stays in iOS | 1 |
| `Program/DeskInspector.swift:298-361`, `Program/ProgramRows.swift:53-64` | `PlanFacts.vacations`, `Mesocycle.weighedPriorities`, `SlotPlan.isLift`, `SlotPlan.amount` | 1 |
| `SystemStore/ScoreDays.swift:1-49` | SystemRecords `ScoreDays.swift`, over `StableID` | 2 |
| `SystemStore/ScoreDays.swift:50-67`, the rule inside `recordScores` | `ScoreHistory.recorded(…)` in SystemRecords; `RecordStore.recordScores` calls it | 2 |
| `AppModel.swift:456-460, 484-493` | `ScoreStandings` in LiftEngine | 2 |
| `BodyView.swift:187-191` `when` | `BodyFacts.lastCheckIn` | 3 |
| `BodyView.swift:213-221`, the tape | `BodyFacts.latestTape` | 3 |
| `BodyView.swift:353, 363`, waist to height | `BodyFacts.waistToHeight` | 3 |
| `BodyView.swift:442, 454`, sides | `BodyFacts.sides` | 3 |
| `BodyView.swift:478-484` `caption` | `BodyFacts.caption` | 3 |
| `BodyView.swift:517-520, 570-576`, the waist's trend | `BodyFacts.waistTrend` | 3 |
| `BodyView.swift:795-810`, 1,400 px and 0.7 | `PhotoRule` | 3 |
| `CheckInView.swift:25`, measured this week | `BodyFacts.measuredThisWeek` | 3 |
| `ProgressTab.swift:691-694`, history's order and months | `HistoryFacts.months` | 3 |
| `ProgressTab.swift:798-799, 832-833, 916-922`, energy, soreness, badge | `SessionDetailFacts` | 3 |
| `App/SampleData.swift:12-111` | `SampleLifter.life`, `SampleLifter.scores` | 3 |

## What Android writes for the first time

| Record | Kind, schema | Id | Same thing on two devices |
|---|---|---|---|
| A day's scores | `score-day`, 1 | From the day, below | One row. Newest `updatedAt` wins the whole record |
| A tape check-in from Body | `MeasurementRecord`, 2 (Android has written it from onboarding since M2a) | Random, made when the editor opens | Two rows, as on iOS |
| A progress photo | `photo`, 1 | Random, made when the photo is picked | Two rows |
| Tombstones for sessions, activities, measurements, photos | The record's own | The record's own | `RecordRules.deletionStamp`; a later save wins |

**A score day's id** must be byte-identical with iOS's, or two phones' records for one day never meet. iOS's rule (`ScoreDays.swift:27-41`): SHA-256 of the UTF-8 of `"score-day:"` and the day's ISO date, the first 16 bytes, byte 6 set to `(b & 0x0F) | 0x50`, byte 8 to `(b & 0x3F) | 0x80`. These were worked out from that rule outside Swift; Task 2 checks them against iOS's CryptoKit code **before** moving anything:

| Day | Id |
|---|---|
| 1999-12-31 | `BAA7C4B0-385A-55E8-9DB5-D4C8F75F27F7` |
| 2026-01-01 | `B9336D3F-7E15-5CC8-9878-6949BBD3732B` |
| 2026-11-02 | `6E424256-51D8-5A65-AB00-2E2C267777CB` |
| 2026-12-16 | `43E3D154-A1B4-5AE0-A6E9-B042B86AA820` |
| 2028-02-29 | `488F70FC-A31A-5060-9BE8-042D1F1458F4` |

**The same day on two devices.** Both write the same id. `RecordRules.save` ignores a save older by a millisecond or more, and otherwise the newer one replaces the whole record. The day's other scores survive only if the newer device already had the older record, since `ScoreHistory.recording` starts from the day as stored. That is iOS's behaviour today, and it stays (P177). Different days add up.

**`apps/liftTrack/scores.json`** isn't written on Android until the shared container, M2g.

## Order

Tasks 1 to 3 touch nothing under `Android/` and run in the engine lane, in order. Tasks 4 to 6 (LiftCore with the Kotlin mirrors) follow once 1 to 3 are merged and M2d has landed on `claude/android-apps`. Tasks 7 to 10 are one tab or page each, with view models, words and Compose. Task 7 can start after 4, 8 after 5 and 7, 9 after 6 and 7, 10 after 9. They share files (`MainTabs.kt`, `LiftAppBridge.kt`, `strings.xml`), so one at a time in one checkout. Task 11 is the gate.

---

### Task 1: M2d's leftovers, and Progress's rules into LiftEngine

**Files:**
- Modify: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/ExerciseLabels.swift`, `Apps/LiftTrack/iOS/Library/ExerciseFacts.swift` (first commit, alone)
- Create: `Packages/LiftEngine/Sources/LiftEngine/ProgressFacts.swift`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/PlanFacts.swift`; `Apps/LiftTrack/iOS/Progress/ProgressTab.swift`, `Program/DeskInspector.swift`, `Program/ProgramRows.swift`, `App/AppModel.swift`
- Test: `Packages/ExerciseLibrary/Tests/ExerciseLibraryTests/` (beside `worked`'s test), `Packages/LiftEngine/Tests/LiftEngineTests/ProgressFactsTests.swift`, `PlanFactsTests.swift`; `Apps/LiftTrack/Tests/DesktopTests.swift`, `PlanningTests.swift`, `AppModelTests.swift`

**Interfaces produced:**

```swift
// ExerciseLibrary
extension Exercise { public var jointsByStress: [JointLoad] }        // the element type `joints` has

// LiftEngine
extension Mesocycle { public var weighedPriorities: [Priority] }     // emphasis != 0, in stored order; the element type `priorities` has

public enum ProgressRange: String, CaseIterable, Sendable { case month, year }

public enum ProgressFacts {
    public struct BlockWeek: Hashable, Sendable { public var split: String; public var week: Int; public var weeks: Int }
    public static func blockWeek(_ analysis: LiftAnalysis, today: Day) -> BlockWeek?

    public enum Fastest: Hashable, Sendable { case reason(String), weakest(String) }
    public struct NextLevel: Hashable, Sendable { public var step: LevelStep; public var fastest: Fastest? }
    public static func nextLevel(_ analysis: LiftAnalysis) -> NextLevel?
    public static func liftOrder(_ analysis: LiftAnalysis) -> [StrengthCategory]

    public static func macroSetUp(_ lines: [StatLine]) -> Bool
    public static func waitsForMacro(_ lines: [StatLine]) -> Bool

    public enum ShapeCaption: Hashable, Sendable {
        case limiter(String), lagging(String), cardioMinutes(Int), measuredByMacro
        case nutritionJoins(String), tapeWaist, notMeasured, label(String)
    }
    public static func caption(_ stat: StatKind, line: StatLine?, analysis: LiftAnalysis, macroSetUp: Bool) -> ShapeCaption

    public enum EnduranceAdvice: Hashable, Sendable { case longerCardio(String), sessionsTooShort(String) }
    public static func enduranceAdvice(_ analysis: LiftAnalysis, minutesPerSession: Int?) -> EnduranceAdvice?
}
```

- **The five Minors from M2d's ledger:**
  1. `nextLevel` uses `LevelStep(after:)`.
  2. `DeskInspector.BlockOverview` uses `PlanFacts.vacations(_:today:)` (353-356) and `weighedPriorities` (323). Not `PlanFacts.priorities`: that lowercases a "less" reason, and the desk shows `priority.reason` as it is beside an arrow. `PlanFacts.priorities` itself uses `weighedPriorities` (PlanFacts.swift:105), so the filter is written once.
  3. `ProgramRows.row` uses `SlotPlan.isLift` and `SlotPlan.amount`; `blockLine` uses `PlanFacts.week(of:today:)`.
  4. Two `AppModel` functions only tests call: `activeInjuries` (AppModel.swift:852; DesktopTests.swift:108, 117) and `styleLines(for:of:)` (1258; PlanningTests.swift:387, 395). Remove both. The tests call `LiftReading.activeInjuries(model.lifeModes, today: model.today)` and `model.knownNow.styleLines(for:of:)`.
  5. A test for `knownNow` with no profile (AppModel.swift:134).
- `liftOrder` keeps the sort at ProgressTab.swift:252 as it is, unscored last. Swift's sort is stable in practice, and `StrengthCategory.allCases` gives the order of ties.
- iOS keeps every sentence: it switches over the new enums and writes the words it writes today.

**Tests first:**
- `ExerciseLibrary`: `jointsComeMostStressedFirst`, for the back squat: the same joints as `joints`, stress never rising.
- `ProgressFactsTests`:
  - `theWeekStaysInsideTheBlock`: before the start is week 1, after the end is the last week.
  - `theNextLevelIsTheNextFifth`: 57 gives 3 points to "Intermediate"; 60 gives 20 to the one after; 100 gives nil.
  - `aPriorityGetsThereFastestElseTheWeakestLift`.
  - `scoredLiftsComeFirstStrongestFirst`.
  - `sixScoresWaitOnlyWithoutMacro`.
  - `eachScoreSaysWhatMovesIt`: every case of `ShapeCaption`, once.
  - `shortSessionsGetTheOtherAdvice`: 30 and 45 minutes; no reason gives nil.
- `PlanFactsTests`: `onlyWeighedPrioritiesAreListed`.
- `AppModelTests`: `knownNowWithoutAProfileReadsTheLibraryAlone`: a new `TestApp`'s `knownNow.analysis` is nil, and an exercise's swaps answer without a crash.

**Look:** iOS only, with the `run-app` skill: Progress with `-seedSampleData -tab progress`, `-progressRange year` and `-yourShape`; the program desk on an iPad or the Mac. The same as on `main`.

**Run:** `lint`; `STRICT=1 Scripts/build.sh test ExerciseLibrary`, `test LiftEngine`; `unit lift`; `ios`, `mac lift`, `vision lift`.

**Commits:** "Order an exercise's joints by stress in ExerciseLibrary", then "Move Progress's rules into LiftEngine, and use the plan's moved rules everywhere on iOS".

---

### Task 2: Score days any platform can write

**Files:**
- Create: `Packages/SystemRecords/Sources/SystemRecords/StableID.swift`, `ScoreDays.swift`
- Modify: `Packages/SystemStore/Sources/SystemStore/ScoreDays.swift` (keeps the `RecordStore` extension only), `SharedContainer.swift` (the comment at 351 names a `SharedContainer.recordScores` that doesn't exist; it is `RecordStore`'s)
- Modify: `Packages/SystemRecords/Sources/SQLiteStore/RecordDatabase.swift` (`ids`)
- Create: `Packages/LiftEngine/Sources/LiftEngine/ScoreStandings.swift`
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift`
- Modify: `docs/shared-container.md:48-56`, the comment in SystemCore's `ScoreHistory.swift` that says SystemStore has the record, `docs/architecture.md` rows for SystemRecords (44) and SystemStore (45)
- Test: `Packages/SystemRecords/Tests/SystemRecordsTests/StableIDTests.swift`, `ScoreDaysTests.swift`, `RecordDatabaseTests.swift`; `Packages/SystemStore/Tests/SystemStoreTests/SharedStatsTests.swift`; `Packages/LiftEngine/Tests/LiftEngineTests/ScoreStandingsTests.swift`

**Interfaces produced:**

```swift
// SystemRecords
/// A version-5-style UUID from text: the same text gives the same id on every platform.
public enum StableID { public static func uuid(_ text: String) -> UUID }

public struct ScoreDayRecord: StoredRecord, Equatable   // moved whole: kind "score-day", schemaVersion 1, init(day:scores:updatedAt:), id(for:)

extension ScoreHistory {
    public init(app: AppID, days: [ScoreDayRecord], today: Day)   // moved whole
    /// The history with today's readings in it, and the day's record to save: nil when there's nothing new.
    public static func recorded(_ readings: [StatReading], days: [ScoreDayRecord], app: AppID, on day: Day, now: Date)
        -> (history: ScoreHistory, record: ScoreDayRecord?)
}

// SQLiteStore
extension RecordDatabase {
    /// The ids of the records that aren't deleted, without reading their payloads.
    public func ids<T: StoredRecord>(_ type: T.Type) throws(SystemStoreError) -> [UUID]
}

// LiftEngine
public struct ScoreStandings: Hashable, Sendable {
    public var lines: [StatLine]
    public var earlier: EarlierShape?
    public var physiqueChange: ScoreChange?
    public init(lines: [StatLine], today: Day)
    public func changes(over range: ProgressRange) -> [StatKind: ScoreChange]
}
```

- **Order of work.** Write the pin test against today's CryptoKit code first and see it pass. Then move. If a pinned id doesn't match, stop: the table above is wrong, and the code is right.
- The SHA-256 is plain Swift over `[UInt8]`, internal to SystemRecords. No `#if`: Apple builds use it too, so there is one implementation (P174).
- `RecordStore.recordScores(_:app:on:now:)` keeps its signature and calls `recorded`. SystemStore re-exports SystemRecords, so callers compile unchanged.
- `FamilySync.swift:137` and Stadig Macro's `StoredRecords.swift:75` keep their own CryptoKit hashes (P175).
- `AppModel` holds a `ScoreStandings` and keeps `stats`, `earlierShape`, `physiqueChange` and `changes(over:)` as what they are to its callers. It still replaces them only when the lines changed (AppModel.swift:455).
- `ids` lists live rows only, in a stable order.

**Tests first:**
- `SharedStatsTests` (Apple only, before the move): `aDaysIdIsPinned`, the five ids above as literals. It stays after the move.
- `StableIDTests`:
  - `theDigestMatchesThePublishedVectors`: `""` → `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`; `"abc"` → `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`; `"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"` → `248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1`.
  - `lengthsAroundABlockDigestRight`: 55, 56, 63, 64, 65 and 1,000 bytes, against literals the implementer takes from `shasum -a 256`.
  - `aDaysIdIsPinned`, the same five, so they run on Android's emulator too.
- `SharedStatsTests`: `theDigestIsCryptoKits`: 200 seeded strings, `StableID.uuid` against the old CryptoKit code kept in the test.
- `ScoreDaysTests`:
  - `anUnchangedDayHasNothingToSave`.
  - `noScoresMakeNoRecord`.
  - `aSecondReadingKeepsTheOtherScoresOfTheDay`.
  - `theStoredShapeIsPinned`: `{"day":"2026-11-02","id":"6E424256-51D8-5A65-AB00-2E2C267777CB","scores":{"discipline":84,"strength":62.4},"updatedAt":1793613600000}`, as `aDayRecordsStoredShape` has it.
  - `twoDevicesOnOneDayKeepTheNewest`: two in-memory databases, one day, different scores; each one's record saved into the other. Both end with one row, the later one whole.
- `RecordDatabaseTests`: `idsLeaveOutTheDeleted`.
- `ScoreStandingsTests`: `theYearIsMeasuredFromAYearAgo` and `aNewLifterHasNoChanges`, as `TodayAndShapeTests` 76-147 say it. Those tests stay green as they are.

**Look:** none. iOS's Progress with `-seedSampleData` shows the changes it showed.

**Run:** `lint`; `STRICT=1 Scripts/build.sh test` for SystemRecords, SystemStore, SystemCore, LiftEngine; `android-test SystemRecords`; `unit lift`, `unit macro`; `ios`, `watch`, `macro`, `macro-watch`, and `mac` and `vision` for both apps.

**Commit:** "Keep score days in SystemRecords, with ids every platform makes the same".

---

### Task 3: Body's, history's and the sample lifter's rules into LiftEngine

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/BodyFacts.swift`, `HistoryFacts.swift`, `SessionDetailFacts.swift`, `PhotoRule.swift`, `SampleLife.swift`
- Modify: `Apps/LiftTrack/iOS/Body/BodyView.swift`, `Progress/ProgressTab.swift`, `CheckIn/CheckInView.swift`, `App/SampleData.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/BodyFactsTests.swift`, `HistoryFactsTests.swift`, `SessionDetailFactsTests.swift`, `SampleLifeTests.swift`; `Apps/LiftTrack/Tests/AppModelTests.swift`

**Interfaces produced:**

```swift
public enum BodyFacts {
    public enum LastCheckIn: Hashable, Sendable { case today, thisWeek(Day), earlier(Day) }
    public static func lastCheckIn(_ measurements: [BodyMeasurements], today: Day) -> LastCheckIn?
    /// The last one's day when it's within 7 days: the check-in's "Measured".
    public static func measuredThisWeek(_ measurements: [BodyMeasurements], today: Day) -> Day?

    public enum TapeField: String, CaseIterable, Sendable { case chest, waist, hips, arm, thigh }
    public struct TapeReading: Hashable, Sendable { public var field: TapeField; public var cm: Double; public var changeCm: Double? }
    public static func latestTape(_ measurements: [BodyMeasurements]) -> [TapeReading]

    public struct WaistToHeight: Hashable, Sendable { public var ratio: Double; public var healthy: Bool; public var fraction: Double }
    public static func waistToHeight(_ physique: PhysiqueAnalysis) -> WaistToHeight?

    public struct WaistPoint: Hashable, Sendable { public var day: Day; public var value: Double }
    public struct WaistTrend: Hashable, Sendable {
        public var points: [WaistPoint]        // in the unit asked for
        public var weeks: Int
        public var change: Double
        public var perWeek: Double             // abs(change) / weeks
        public var domain: ClosedRange<Double> // for Android's chart (P187)
        public var marks: [Double]
    }
    public static func waistTrend(_ measurements: [BodyMeasurements], unit: LengthUnit) -> WaistTrend?

    public enum RatioCaption: Hashable, Sendable { case fatLoss, target(String), onTarget }
    public static func caption(_ reading: ProportionReading, sex: BiologicalSex) -> RatioCaption

    public struct Sides: Hashable, Sendable { public var limb: Limb; public var leftCm: Double; public var rightCm: Double; public var laggingLeft: Bool; public var laggingRight: Bool }
    public static func sides(_ physique: PhysiqueAnalysis) -> [Sides]
}

public enum PhotoRule {
    public static let longestSide = 1400
    public static let quality = 0.7
    /// Never larger than it was, never under 1.
    public static func storedSize(width: Int, height: Int) -> (width: Int, height: Int)
}

public enum HistoryFacts {
    public enum Entry: Hashable, Sendable { case session(SessionRecord), activity(ActivityLog) }
    public struct Month: Hashable, Sendable { public var start: Date; public var entries: [Entry] }
    public static func months(sessions: [SessionRecord], activities: [ActivityLog], calendar: Calendar) -> [Month]
}

public enum SessionDetailFacts {
    public enum Badge: Hashable, Sendable { case warmup, fast, number(Int) }
    public static func badge(_ index: Int, in sets: [LoggedSet]) -> Badge
    public static func energyIndex(_ energy: Int) -> Int           // 0...4
    public static func sorenessIndex(_ soreness: Int) -> Int       // 0...3
}

extension SampleLifter {
    public struct Life: Sendable {
        public var profile: SharedProfile; public var settings: LiftSettings; public var gym: Gym
        public var measurements: [BodyMeasurements]; public var block: Mesocycle
        public var sessions: [SessionRecord]; public var activities: [ActivityLog]
        public var mobility: [MobilityResult]; public var benchmark: BenchmarkResult; public var start: Day
    }
    public static func life(today: Day, timeZone: TimeZone, device: String, catalog: ExerciseCatalog, nutrition: NutritionSummary?, zones: HeartRateZones?) -> Life
    public static func scores(arrivingAt lines: [StatLine], since start: Day, today: Day, timeZone: TimeZone) -> [ScoreDayRecord]
}
```

- Where a type's name above differs from the code's (`LengthUnit`, `HeartRateZones`, `NutritionSummary`), the code's wins (Assumed).
- `waistToHeight`: `healthy` is `< 0.5` and `fraction` is `(ratio − 0.4) / 0.2` held to 0…1, as BodyView.swift:353 and 363. The low end is an iOS question, listed below; don't change it.
- `domain` and `marks` are new and Android's alone: about three round marks, the line inside them, never from zero. iOS keeps Swift Charts' automatic scale.
- iOS keeps handing `PhotoRule.longestSide` to ImageIO (`Platform/Adaptive.swift:448-474`) and `PhotoRule.quality` to its encoder.
- `life` is the loop at SampleData.swift:44-79 over records in memory, analysing after each day with `Analyst.analyse`, as `model.analysis` was. `day.date()` becomes the day in `timeZone`. iOS passes `.current`, its nutrition and its zones, saves the result in one go, sets its steps and adds the scores. P73, P135 and P151 end here.
- `HistoryRow` (the wide table's) stays.

**Tests first:**
- `AppModelTests`, **before the move**: `theSampleLifterIsPinned`: seeded on a fixed day if the seed can take one, else relations only (sessions counted against training days, the last bench set's load, two measurements, 20 score days). It must read the same after.
- `BodyFactsTests`:
  - `theLastCheckInIsNamedByHowLongAgo`: 0, 6 and 7 days.
  - `aTapeSixDaysOldCountsThisWeek`, `oneEightDaysOldDoesNot`. iOS's rule is `>= today − 7`, so 7 days counts.
  - `theTapeShowsChangeSinceTheFirst`, with one reading → no change.
  - `anArmReadsFromItsSides`.
  - `twoPointsMakeATrendOneDoesNot`; `weeksRoundAndAreAtLeastOne`.
  - `theScaleHoldsTheLine`: domain contains every point, 2 to 4 marks, for a flat waist too.
  - `aRatioIsOnTargetOnlyWithNothingLeft`.
  - `theLaggingSideIsMarked`.
- `photoSizes`: 4000×3000 → 1400×1050; 3000×4000 → 1050×1400; 800×600 → unchanged; 5000×1 → 1400×1.
- `HistoryFactsTests`: `sessionsAndActivitiesMixNewestFirst`; `aNewYearsNightSessionFallsInThePhonesMonth` (Oslo and New York calendars, one record).
- `SessionDetailFactsTests`: `warmUpsAndFastSetsAreNotNumbered`; `feelingsOutsideTheScaleAreHeldToIt`.
- `SampleLifeTests`: `theSampleIsTheSameTwice`; `itTrainsEveryTrainingDay`, at 2026-12-16 Europe/Oslo; `itsScoresArriveAtTodays`.

**Look:** iOS with `-seedSampleData`: Body, `-photos`, `-proportions`, `-history`, `-sessionDetail`, `-sheet checkIn`. The same as on `main`.

**Run:** as Task 1, with `android-test LiftEngine`.

**Commit:** "Move Body's, history's and the sample lifter's rules into LiftEngine".

---

### Task 4: LiftCore — score days, Today's changes and Progress's screens

**Files:**
- Create: `Android/bridge/Sources/LiftCore/ProgressScreen.swift`, `LiftApp+Progress.swift`
- Modify: `LiftApp.swift` (`ReadState.scoreDays`, `.standings`; `recompute`; `todayJSON`'s doc), `TodayScreen.swift` (`ScoreView.change`), `LiftApp+Debug.swift` (the seed)
- Goldens: `progress-screen.json`, `progress-screen-new.json`, `shape-screen.json`, `score-screen-endurance.json`, `score-screen-agility.json`, `score-screen-discipline.json`; `today-screen.json` changes
- Kotlin: `shared/ProgressContract.kt`, `TodayContract.kt`, `LiftAppBridge.kt`, `LiftAppModel.kt`; tests `ContractTest.kt`, `FakeLiftAppBridge.kt`
- Test: `Android/bridge/Tests/LiftCoreTests/ScoreDaysTests.swift`, `ProgressScreenTests.swift`, `TodayScreenTests.swift`, `ContractTests.swift`

**Interfaces produced:**

```swift
extension LiftApp {
    public func progressJSON(range: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
    public func shapeJSON(range: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
    /// endurance | agility | discipline; any other is `.invalidRequest`.
    public func scoreJSON(stat: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
}

struct ScoreChangeView { var points: Int /* ScoreChange.whole; 0 is steady */; var period: String /* thisMonth|thisYear|since|sinceCheckIn */
                         var since: String? /* the month's first day */; var withYear: Bool }
struct StatLineView { var stat: String; var label: String; var score: Int?; var fraction: Double?; var trend: String
                      var change: ScoreChangeView?; var apps: [String] }

struct ProgressScreen { var range: String; var block: BlockWeekView?; var strength: StrengthView; var others: [StatLineView]
                        var ratings: RatingsView; var sessions: Int; var activities: Int }
struct BlockWeekView { var split: String; var week: Int; var weeks: Int }
struct StrengthView { var line: StatLineView; var level: String?; var next: NextLevelView?; var lifts: [LiftScoreView] }
struct NextLevelView { var points: Int; var level: String; var reason: String?; var weakest: String? }
struct LiftScoreView { var category: String; var label: String; var exerciseID: String?; var score: Int?; var fraction: Double?
                       var level: String?; var estimate: LoadView?; var weakest: Bool }
struct RatingsView { var label: String; var tendency: String?; var checks: Int }

struct ShapeScreen { var range: String; var waiting: Bool; var rows: [ShapeRowView] /* the figure's order */; var earlier: EarlierView? }
struct ShapeRowView { var line: StatLineView; var caption: ShapeCaptionView; var opens: String? /* strength|score|body; nil: a plain row */
                      var getMacro: Bool }
struct ShapeCaptionView { var kind: String; var text: String?; var minutes: Int? }
struct EarlierView { var scores: [EarlierScoreView]; var period: String; var since: String?; var withYear: Bool }
struct EarlierScoreView { var stat: String; var score: Int }

struct ScoreScreen { var stat: String; var endurance: EnduranceView?; var agility: AgilityView?; var discipline: DisciplineView? }
struct EnduranceView { var score: Int?; var fraction: Double?; var cardioMinutes: Int; var recoveryImproving: Bool?
                       var benchmark: BenchmarkView?; var advice: AdviceView? }
struct BenchmarkView { var label: String; var measure: String /* time|metres|floors */; var value: Double; var changePercent: Int? }
struct AdviceView { var kind: String /* longerCardio|sessionsTooShort */; var reason: String }
struct AgilityView { var limiter: String?; var tests: [AgilityTestView]; var withinDays: Int; var seePhysio: [String] }
struct AgilityTestView { var label: String; var words: String; var score: Int; var fraction: Double; var limiter: Bool }
struct DisciplineView { var percent: Int?; var fraction: Double?; var below: Bool; var band: String?; var completed: Int; var planned: Int
                        var exemptDays: Int; var note: String }
```

- **Recording scores.** `recompute` makes `Analyst.summary`, sets `summary.updated = moment.now`, calls `ScoreHistory.recorded(summary.stats, days: scoreDays, app: .liftTrack, on: moment.today, now: moment.now)`, saves the record when there is one, then builds `StatsBoard.lines(lift:macro:histories:today:timeZone:)` with that history and the call's zone, and `ScoreStandings`.
  - The save goes to the database directly, not through `save(_:)`: it doesn't move `revision` and doesn't set `stale` (P176). Otherwise every screen would pull again because it had been pulled.
  - A failed save is logged with `Self.log` and the screen is answered. The record isn't added to `scoreDays` then, so the next `recompute` tries again.
  - `reload` reads `ScoreDayRecord` with the other kinds.
  - `todayJSON`'s doc says it: reading a screen may keep the day's scores.
- `rows` come in the figure's order, clockwise from the top: Strength, Endurance, Agility, Vitality, Discipline, Physique (`Components/Stadig.swift`, `ScoreShape.order`).
- `opens`: strength → `strength`, physique → `body`, endurance, agility and discipline → `score`, vitality → nil. `getMacro` is true for vitality without Stadig Macro.
- `TodayScreen.scores`' `ScoreView` gains `change: ScoreChangeView?`, the month's.
- The seed: `LiftApp+Debug.swift` uses `SampleLifter.life` and `.scores`; LiftCore's own copy from M2c goes. Steps stay out (P135).
- No list here grows with history, so nothing is paged.

**Tests first:** at 2026-12-16 12:00 Europe/Oslo.
- `ScoreDaysTests`:
  - `readingTodayKeepsTheDaysScores`: one row, id `43E3D154-A1B4-5AE0-A6E9-B042B86AA820`, scores to a tenth.
  - `readingAgainWritesNothing`: the row's `updatedAt` unchanged an hour later, and `revision` as it was.
  - `midnightStartsANewDay`: 23:59:30 and 00:00:30 → two rows, in the zone passed, not UTC.
  - `aFailedScoreSaveStillAnswers`, and the next read saves it.
  - `anotherDevicesDayJoinsTheHistory`: a record nine days back, 3 points under, → `change.points` 3.
- `ProgressScreenTests`:
  - `aNewLifterHasNoChangesAndNoStrength`; `theSampleLifterClimbs`, `change.points` above 0 for strength.
  - `theYearAndTheMonthDiffer`, with a day 370 days back.
  - `theWeakestLiftIsMarkedOnce`; `everyLiftIsListed`, five, unscored last with nothing to open.
  - `vitalityWaitsForMacro`: `waiting` true, `getMacro` true, `opens` nil.
  - `shortSessionsSaySo`; `agilityWithNoTestsHasNone`; `disciplineBeforeAnyPlanIsUnknown`.
  - `anUnknownRangeIsRefused`.
- `TodayScreenTests`: `theScoresSayHowFarTheyMoved`.
- `ContractTests` and Kotlin's `ContractTest`: every golden.

**Look:** none.

**Run:** `android-bridge-test`, `android-gradle :lift:shared:testDebugUnitTest`, `android-build`, `android-lint`, `lint`.

**Commit:** "Keep the scores day by day on Android, and answer Progress, Your shape and each score's page".

---

### Task 5: LiftCore — history, a session's detail, and a delete that can be undone

**Files:**
- Create: `Android/bridge/Sources/LiftCore/HistoryScreen.swift`, `LiftApp+History.swift`
- Modify: `LiftApp.swift` (`lastDeleted`)
- Goldens: `history-screen.json`, `history-screen-empty.json`, `session-detail.json`, `record-request.json`, `record-answer.json`
- Kotlin: `shared/HistoryContract.kt`, `LiftAppBridge.kt`, `LiftAppModel.kt`, tests
- Test: `Android/bridge/Tests/LiftCoreTests/HistoryScreenTests.swift`, `RecordAnswerTests.swift`, `ContractTests.swift`

**Interfaces produced:**

```swift
extension LiftApp {
    /// The newest `limit` rows (1...5000), by month.
    public func historyJSON(limit: Int32, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
    public func sessionDetailJSON(sessionID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
    public func recordAnswerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
}

struct HistoryScreen { var sessions: Int; var activities: Int; var months: [HistoryMonthView]; var more: Bool }
struct HistoryMonthView { var month: String /* its first day */; var count: Int /* all of the month's, not only those sent */; var rows: [HistoryRowView] }
struct HistoryRowView { var id: String; var kind: String /* session|activity */; var day: String; var startMillis: Int64; var title: String
                        var minutes: Int; var sets: Int?; var device: String?; var effort: Int?; var source: String?; var activity: String? }

struct SessionDetailScreen { var found: Bool; var id: String; var title: String; var day: String; var minutes: Int; var workSets: Int
                             var device: String?; var feeling: FeelingView?; var exercises: [DetailExerciseView]
                             var cardio: [DetailCardioView]; var tests: [DetailTestView]; var heat: [DetailHeatView] }
struct FeelingView { var energy: Int /* 0...4 */; var soreness: Int /* 0...3 */; var jointPain: [String] }
struct DetailExerciseView { var name: String; var sets: [DetailSetView] }
struct DetailSetView { var badge: String /* warmup|fast|number */; var number: Int?; var line: SetLineView; var quiet: Bool
                       var rating: String?; var kindLabel: String? }
struct DetailCardioView { var name: String; var summary: String; var averageBpm: Int?; var rating: String? }
struct DetailTestView { var name: String; var words: String }
struct DetailHeatView { var name: String; var minutes: Double; var temperature: Int?; var fahrenheit: Bool; var rating: String }

struct RecordRequest { var action: String /* delete|undo */; var kind: String /* session|activity|measurement|photo */; var id: String }
struct RecordAnswer { var status: AppStatus; var done: Bool }
```

- **How much crosses.** A row is about 200 bytes. Four sessions and three classes a week is about 360 rows a year, so three years at once is over 200 KB. The list asks for the newest 60, and for 60 more as its end nears (P179). The whole list to that point comes again each time, so a delete, an undo or a new session can't leave a gap or a double. Swift sorts and groups; it holds every record already.
- A session's detail is one session. It is found by id; `found` false when it was deleted on another device or by an undo-less delete, with empty lists.
- `day` and the months are in the call's zone, as iOS's are the phone's (P191). `device` is nil when it's `"Android"`, the name LiftCore gives its own sessions (`LiftApp+Session.swift:134`).
- `workSets` and `sets` are `SessionRecord.workSetCount` (P23). `source` is the Health source's name, which only a restored backup can bring before M3.
- **Delete** writes the tombstone and keeps the record in memory, the last one only. **Undo** saves it back with `updatedAt = max(now, the tombstone's stamp)`, which `RecordRules.save` lets win here and, later, on the person's other devices. A second delete of the same id does nothing and keeps the held record. Undo of any other id answers `done` false.
- The delete of a session doesn't touch its day's scores beyond what the next analysis records, as on iOS.

**Tests first:**
- `HistoryScreenTests`: `rowsComeNewestFirstByMonth`; `aMonthSaysAllItHoldsWhenSomeAreSent`; `sixtyThenMore`: 130 rows, limit 60 → `more` true; 130 → false; `anEmptyHistoryIsEmpty`; `anotherDevicesSessionSaysWhich`; `aLateSessionIsOnThePhonesDay`.
- `aSessionsSetsAreBadgedAsIOSBadgesThem`; `aDropSetKeepsItsParts`; `aWarmUpHasNoRatingOrLabel`; `cardioATestAndTheSaunaAreThere`; `aSessionThatIsGoneIsNotFound`.
- `RecordAnswerTests`: for each of the four kinds, `deleteThenUndoBringsItBack` (equal but for `updatedAt`); `deletingTwiceKeepsTheUndo`; `undoAfterTheClockWentBackStillWins`; `undoOfAnotherIdDoesNothing`; `onlyTheLastDeleteCanBeUndone`; `aDeleteMovesTheRevision`; `aFailedDeleteHoldsNothing`.
- `ContractTests`, both sides.

**Look:** none. **Run:** as Task 4.

**Commit:** "Answer the history and a session's detail on Android, and let a delete be undone".

---

### Task 6: LiftCore — Body, the tape and the check-in's Tape section

**Files:**
- Create: `Android/bridge/Sources/LiftCore/BodyScreen.swift`, `LiftApp+Body.swift`, `MeasurementEntry.swift`
- Modify: the check-in's file from M2c (`CheckInScreen.measured`), `TodayScreen.swift` (`measure` is actionable)
- Goldens: `body-screen.json`, `body-screen-empty.json`, `measurement-request.json`, `measurement-screen.json`; `check-in-screen.json` changes
- Kotlin: `shared/BodyContract.kt`, `LiftAppBridge.kt`, `LiftAppModel.kt`, tests
- Test: `Android/bridge/Tests/LiftCoreTests/BodyScreenTests.swift`, `MeasurementTests.swift`, `TodaySheetsTests.swift`, `ContractTests.swift`

**Interfaces produced:**

```swift
extension LiftApp {
    public func bodyJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
    public func measurementJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
}

struct BodyScreen { var lastCheckIn: LastCheckInView?; var lengthUnit: String; var weightUnit: String; var physique: StatLineView?
                    var waistToHeight: WaistToHeightView?; var waist: WaistTrendView?; var tape: [TapeReadingView]
                    var proportions: ProportionsView; var photos: Int; var checkIns: [CheckInRowView] }
struct LastCheckInView { var kind: String /* today|thisWeek|earlier */; var day: String }
struct WaistToHeightView { var ratio: Double; var healthy: Bool; var fraction: Double }
struct WaistTrendView { var points: [WaistPointView]; var weeks: Int; var change: Double; var perWeek: Double
                        var low: Double; var high: Double; var marks: [Double]; var endsToday: Bool }
struct WaistPointView { var day: String; var value: Double }
struct TapeReadingView { var field: String; var value: Double; var change: Double?; var good: Bool }
struct ProportionsView { var measured: Bool; var targets: String? /* label; nil when off */; var ratios: [RatioView]; var bodyFat: BodyFatView?
                         var ffmi: FFMIView?; var waist: Double?; var waistChange: Double?; var sides: [SidesView]
                         var lagging: [AdviceLineView]; var gaps: [AdviceLineView]; var autoPrioritiseOff: Bool }
struct RatioView { var label: String; var value: Double; var caption: String /* fatLoss|target|onTarget */; var target: String? }
struct BodyFatView { var percent: Double; var source: String /* health|entered|tape */ }
struct FFMIView { var value: Double; var band: String; var estimated: Bool }
struct SidesView { var limb: String; var left: Double; var right: Double; var laggingLeft: Bool; var laggingRight: Bool }
struct AdviceLineView { var title: String?; var finding: String; var action: String? }
struct CheckInRowView { var id: String; var day: String; var waist: Double?; var shoulders: Double?; var weight: Double? }

struct MeasurementRequest { var save: Bool; var id: String?; var draft: MeasurementDraftView? }
struct MeasurementDraftView { var id: String; var day: String; var entries: [MeasurementEntryView] }
struct MeasurementEntryView { var field: String; var value: Double? /* in the person's unit */; var text: String? /* typed since */ }
struct MeasurementScreen { var draft: MeasurementDraftView; var isNew: Bool; var unsided: [String]; var refused: [String]
                           var lengthUnit: String; var weightUnit: String; var latestDay: String; var canSave: Bool; var done: AppStatus? }
```

- Lengths and weights cross in the person's units, as numbers. Kotlin writes them as `Format.length` and `Format.weight` do: at most one decimal, no trailing zero, two for ratios.
- `physique.change` is `ScoreStandings.physiqueChange`, over the three-month look-back ("up 3 since August"), not the month's change Progress shows for the same score (AppModel.swift:458).
- `photos` is `database.ids(ProgressPhoto.self).count`: no photo is read to count them.
- The fields are `BodyMeasurements`' own names (`Packages/SystemCore/Sources/SystemCore/Physique/Physique.swift:28-150`), in the editor's order. `unsided` lists `armCm`, `thighCm`, `calfCm` only when they hold a value ("Before sides were measured").
- **An entry not typed in keeps the stored centimetres exactly.** `text` nil keeps the value; `""` clears it; anything else goes through `TypedNumber` with the reader onboarding's waist uses (`Onboarding+Answers.swift:81-117`: above 0, at most 1,000). A refused text is listed in `refused`, keeps the last value, and holds Save.
- The id is made on the first `show` and carried in the draft, so a second save writes the same row. An edit keeps `note` and any field the editor doesn't show. A day after `latestDay` is held to it.
- `canSave` is iOS's rule: not `isEmpty` (BodyView.swift:840-940), and nothing refused.
- `checkIns` crosses whole: a row a check-in, under 100 bytes; weekly for three years is 16 KB.
- `CheckInScreen` gains `measured: String?` from `BodyFacts.measuredThisWeek`. `ActionView.actionable` is true for `measure` (ends P127).

**Tests first:**
- `BodyScreenTests`: `aNewLifterHasNothingButTheInvitation`; `physiquesChangeIsSinceTheLookBack`; `theSampleHasItsTwoCheckIns`: waist change −1, `good` true, the left arm lagging; `inchesCrossAsInches`; `anOnTargetRatioSaysSo`; `targetsOffHaveNoLabel`; `aWaistDrivenGapIsListedAfterTheOthers`; `photosAreCountedWithoutReadingThem`.
- `MeasurementTests`: `aNewOneOpensOnToday`; `anUntouchedFieldKeepsItsCentimetres`: 85.55 cm shown as 85.6, saved after typing only the chest → 85.55; `aCommaAndArabicDigitsRead`; `clearingAFieldRemovesIt`; `aRefusedFieldHoldsSave`; `savingTwiceKeepsOneRow`; `anEmptyOneCantSave`; `aDayAheadIsToday`; `anOldUnsidedArmStays`.
- `TodaySheetsTests`: `theCheckInSaysWhenTheTapeWasUsed`, at 7 and 8 days.
- M2c's `TodayScreenTests` for `measure` changes with it.

**Look:** none. **Run:** as Task 4.

**Commit:** "Answer Body and the tape on Android, and tell the check-in when it was last used".

---

### Task 7: Progress on the phone

**Files:**
- Create in `Android/design/…/design/`: `ScoreFigure.kt`, `LevelRuler.kt`, `ChangeChip.kt`, `TrendLine.kt` (if M2d hasn't)
- Create in `Android/lift/shared/…/shared/`: `ProgressViewModel.kt`, `ProgressText.kt`, `ScoreText.kt`
- Create in `Android/lift/app/…/lift/progress/`: `ProgressPage.kt`, `StrengthCard.kt`, `ShapePage.kt`, `ScorePage.kt`, `RatingsPage.kt`
- Modify: `MainTabs.kt`, `MainScreen.kt` (keys), `LaunchArguments.kt`, `MainActivity.kt`, `today/TodayPage.kt`, `res/values/strings.xml`
- Test: `ScoreTextTest.kt`, `ProgressTextTest.kt`, `ProgressViewModelTest.kt` (JVM); `ProgressPageTest.kt`, `ShapePageTest.kt` (device); `:design`'s test for the figure

**Interfaces produced:**

```kotlin
enum class MainTab { TODAY, PLAN, PROGRESS }                 // BODY joins in Task 9
@Serializable data object ProgressKey : NavKey
@Serializable data object ShapeKey : NavKey
@Serializable data class ScoreKey(val stat: String) : NavKey
@Serializable data object RatingsKey : NavKey

class ProgressViewModel { val range: StateFlow<ProgressRange>; fun show(range: ProgressRange) /* kept in SavedStateHandle */ }

@Composable fun ScoreFigure(axes: List<FigureAxis>, modifier: Modifier)
class FigureAxis(val label: String, val score: Int?, val earlier: Int?, val color: Color)
@Composable fun LevelRuler(fraction: Float, labels: List<LevelLabel>, reached: Int, modifier: Modifier)
```

- **The page**, in iOS's order: the header with the block's line and Month | Year (132 dp beside the title, under it at `STACKED_FONT_SCALE`); the Strength card; "By lift"; the other three; the rows. The History row arrives with Task 8.
- **Your shape's figure**, from docs/design.md and `Components/Stadig.swift:1310-1462`: Strength at the top, then clockwise; hairline rings every 20; a solid spoke with ticks every 10 for a measured score and a dashed one for a score not measured; the earlier shape dashed in `text2`; now filled with the accent at 16% and outlined, the outline jumping a gap with a thin dash; a dot on each score; each corner its number over its name. 320 dp wide at most. Drawn with `Canvas` and `TextMeasurer`. The legend and "Waiting on Stadig Macro" under it.
- **The level ruler:** 28 dp, five parts. Each level's name is centred under the mark where it starts (Beginner 20, Novice 40, Intermediate 60, Advanced 80) with Elite at the end, and the one reached is in the text colour; "Intermed." where "Intermediate" doesn't fit.
- **TalkBack.** The figure is one element: "Your shape", "Strength 62, Endurance 48, …, Vitality not measured yet". The legend: "The solid shape is now, the dashed one as it was when August began". The level ruler is silent, since the score and level are read above it. A lift: "Bench press: score 53, Novice, 100 kg estimated, weakest". An other score: "57, up 12 this year". The chip: "up 2 this month".
- **At 200% font:** the figure's own words stop growing at 1.12 times (iOS stops them at its xLarge size, for the same reason: they would run into the figure). Every number in it is in the rows below at full size. The ruler's names stop at 16 sp. A lift's name goes over its ruler, and a shape row stacks, at `STACKED_FONT_SCALE`.
- **Change words** are Kotlin's from `ScoreChangeView`, and must read as `ScoreChange` writes them (SystemCore's `ScoreHistory.swift:166-290`): "+2", "−1" with U+2212, "steady"; "this month", "this year", "since August", "since the last check-in"; spoken "up 2 this month", "down 1 since August", "steady this month". The month's name is in the app's locale, with the year when `withYear`.
- A row whose `opens` is nil is plain text with no button role (P182). "Get it" opens `https://stadig.dev/macro` with `ACTION_VIEW`, as the Sources links do.
- Physique's row does nothing until Body's tab is there: Task 7 draws it as a plain row and Task 9 makes it a button.
- Today's scores card becomes one button, `today.scores`, "All progress", to the Progress tab, with changes in place of trend words where there are any. M2c's `theScoresCardIsNotATap` becomes `theScoresCardOpensProgress`.
- Sources: `progress.strength`, `progress.shape`, `progress.endurance` (Endurance and zones), `progress.agility`, `progress.ratingsPage`.

**Tests first:**
- `ScoreTextTest`: `aChangeReadsAsIOSWritesIt`, each period and sign; `aSteadyScoreSaysSteady`.
- `ProgressTextTest`: `onePointIsSingular`; `eachCaptionHasItsWords`; `theAdviceSaysWhichSessions`.
- `ProgressViewModelTest`: `theRangeIsKept`; `aWriteElsewherePullsAgain`; `readingItselfDoesNot` (the revision stays when only scores were recorded); `aFailureKeepsWhatWasShown`.
- `ProgressPageTest`, seeded, over the real bridge: `monthAndYearChangeTheNumbers`; `aLiftOpensItsExercise`; `theOtherScoresOpenYourShape`; `ratingsOpen`; `todaysScoresOpenProgress`; `backFromAPageKeepsTheTab`; `atTwiceTheFontNothingIsCut`.
- `ShapePageTest`: `theFigureSaysAllSix`; `vitalityOffersStadigMacro`; `enduranceOpensAndNamesNoWatch`: no "VO₂ max" and no "From your Watch".

**Look:** `-seedSampleData -tab progress` (with `SCROLL=1`), `-progressRange year`, `-yourShape`, each score's page, the ratings; `-skipOnboarding -tab progress` for someone new. Each light, `NIGHT=yes` and `FONT_SCALE=2.0`. Beside iOS's with the same arguments.

**Run:** `android-build`, `android-lint`, `lint`, `android-connected :lift:app` and `:design`.

**Commit:** "Show Progress and Your shape on Android".

---

### Task 8: History, a session's detail, and the ways to it

**Files:**
- Create: `shared/HistoryViewModel.kt`, `SessionDetailViewModel.kt`, `HistoryText.kt`, `UndoMessages.kt`; `lift/history/HistoryPage.kt`, `SessionDetailPage.kt`
- Modify: `RootScreen.kt` (the snackbar with Undo), `MainScreen.kt`, `progress/ProgressPage.kt` (the History row), `plan/` page from M2d, `session/SummaryPage.kt`, `LaunchArguments.kt`, `strings.xml`; drawables for a session and each activity type iOS shows
- Test: `HistoryViewModelTest.kt`, `HistoryTextTest.kt` (JVM); `HistoryPageTest.kt`, `SessionDetailTest.kt`, and M2d's `PlanPageTest.kt` (device)

**Interfaces produced:**

```kotlin
@Serializable data object HistoryKey : NavKey
@Serializable data class SessionDetailKey(val sessionID: String, val from: DetailFrom) : NavKey
enum class DetailFrom { HISTORY, SUMMARY }                   // the eyebrow: "History · Thu 12 Nov", or the session's title over "Every set"

class HistoryViewModel { fun more(); fun delete(kind: String, id: String) }
class UndoMessage(val kind: String, val id: String)          // LiftAppModel's flow; RootScreen shows "Deleted" and "Undo"
```

- `HistoryPage` is a `LazyColumn` with month headers; it calls `more()` when the last 10 rows come into view, once for each length.
- **Delete:** swipe towards the start (Material's `SwipeToDismissBox`; (Assumed) it needs no opt-in in the BOM in use, and if it does, take it in that file only), a long-press menu, and a TalkBack custom action "Delete". It goes at once, as on iOS, and the root's snackbar says "Deleted" with "Undo" for Material's long duration. A second delete replaces the first's snackbar, and that first one can't be undone any more (P178). With no action, the row stays deleted.
- A row's text at `STACKED_FONT_SCALE`: the date over the title. TalkBack reads a row whole: "Thursday 12, Upper A, 17:30, 62 min, 14 sets". Times follow the phone's 12- or 24-hour setting, as M2c's do.
- The detail draws its sets with the words `LoadText` and `LiveText` already have. Energy: Drained, Low, OK, Good, Great. Coming in: "Not sore" at 0, else A little, Sore, Very. Joint pain: "None" or the labels. Cardio: "Done" with " · avg N bpm" when there is one, and "How it went".
- A detail whose session is gone (deleted, then opened from an old screen) says "This session was deleted." and nothing else. iOS can't reach that state, so the words are Android's.
- **Plan:** a done row opens `SessionDetailKey` with the `sessionID` it already carries. M2d's `aDoneSessionIsNotAButton` becomes `aDoneSessionOpensItsDetail`.
- **The summary:** the row "Every set", "N work sets across N exercises", `summary.sets`, when there are exercises, a sauna or a test. The comment at `SummaryPage.kt:74` goes. This closes parity row 10.

**Tests first:**
- `HistoryViewModelTest`: `sixtyMoreAsTheEndNears`; `askingTwiceAsksOnce`; `aDeleteOffersUndo`; `undoPullsAgain`; `aFailedDeleteOffersNothing`.
- `HistoryTextTest`: `aRowReadsAsIOSWritesIt`, with and without a device; `oneSessionIsSingular`.
- `HistoryPageTest`: `aSwipeDeletesAndUndoBringsItBack`; `talkBackCanDelete`; `anActivityIsNotAButton`; `nothingYet`; `scrollingReachesTheOldest`, 130 rows; `aDeleteSurvivesARotation`.
- `SessionDetailTest`: `everySetIsThere`; `aDropSetReadsOnOneLine`; `theSummarysEverySetOpensIt`; `aDeletedSessionSaysSo`.

**Look:** `-seedSampleData -tab progress -history`, `-sessionDetail` (with `SCROLL=1`), `-startSession -sessionAt summary` and its Every set, Plan's done row by hand, the snackbar. Light, dark, 200%.

**Run:** as Task 7.

**Commit:** "Show the history and every session's detail on Android, with Undo for a delete".

---

### Task 9: Body and the tape on the phone

**Files:**
- Create: `shared/BodyViewModel.kt`, `MeasurementViewModel.kt`, `BodyText.kt`; `lift/body/BodyPage.kt`, `WaistCard.kt`, `ProportionsPage.kt`, `MeasurementSheet.kt`, `MeasuringGuide.kt`
- Modify: `MainTabs.kt` (`BODY`), `MainScreen.kt`, `today/` (the measure step; the check-in sheet), `progress/ShapePage.kt` (Physique's row), `LaunchArguments.kt`, `strings.xml`
- Test: `BodyTextTest.kt`, `MeasurementViewModelTest.kt` (JVM); `BodyPageTest.kt`, `MeasurementSheetTest.kt`, and M2c's `CheckInSheetTest.kt` (device)

**Interfaces produced:** `BodyKey`, `ProportionsKey`; `TodaySheet.Measurements(val id: String?)`, open over any tab.

- **The page**, in iOS's order: header; the Physique and waist-to-height card when either exists; the waist; the tape; the rows; the check-ins; "Add check-in" over the bar. The photos row and the camera button arrive with Task 10.
- **The waist's line** (`TrendLine` in `:design`): 96 dp high, 2.5 dp round, a hollow dot at the first point and a filled one at the last; `marks` as hairlines with their numbers at the end; the first day and the last ("Today") under it. TalkBack: "Waist over 12 weeks", "From 86 to 82.5 cm". Android says "1 week" (P186). At 200% font its numbers stop at 16 sp; the sentence under it says the same at full size.
- **The sentence:** "Down 3.5 cm in 12 weeks, about 0.3 a week." or "Level over 12 weeks.", the first part semibold.
- **Waist to height's ruler:** 0.40, 0.50, 0.60 under it, the mark at the middle; "Waist to height 0.47. 0.40 to 0.49 is the healthy range."
- The five tape readings sit across, or a line each at `STACKED_FONT_SCALE`. Only a smaller waist is green (`good`).
- **The editor** is M2c's `PageSheet`: every title, field name and footer as BodyView.swift:840-940, but the weight's footer (P183). A text field sends its text as it's typed, and a refused one is marked and says "Type a number, such as 85.5". The day is Material's date picker, not after `latestDay`. "Where the tape goes" opens a page in the sheet with the texts at BodyView.swift:985-1009. Delete closes the sheet and offers Undo.
- The check-in's Tape section: "Measured 12 Nov" with a check, or "Add tape measurements"; it opens the editor over the check-in, and the check-in's draft is still there after.
- Today's measure step opens Body's tab, as iOS does.

**Tests first:**
- `BodyTextTest`: `theWaistsSentenceReadsAsIOSWritesIt`, down, up, level, one week; `lastCheckInByHowLongAgo`; `aChangeOfNothingIsZero`; `proportionsLineJoinsWhatThereIs`.
- `MeasurementViewModelTest`: `typingKeepsTheTextShown`; `aSlowAnswerDoesntOverwriteNewerText`; `savingTwiceSendsOneId`.
- `BodyPageTest`: `aCheckInAppearsAtTheTop`; `aDeletedOneComesBackWithUndo`; `proportionsOpen`; `physiqueOnYourShapeOpensBody`; `todaysMeasureStepOpensBody`; `atTwiceTheFontNothingIsCut`.
- `MeasurementSheetTest`: `aRefusedNumberHoldsSave`; `theGuideOpensAndGoesBack`; `aRotationKeepsWhatWasTyped`.
- `CheckInSheetTest`: `theTapeOpensOverTheCheckIn`.

**Look:** `-seedSampleData -tab body` (`SCROLL=1`, `2`), `-proportions`, `-sheet measurements`, `-sheet checkIn`; `-skipOnboarding -tab body`. Light, dark, 200%, and once with `LOCALE=nb-NO`.

**Run:** as Task 7.

**Commit:** "Show Body on Android, and take the tape's measurements".

---

### Task 10: Progress photos, end to end

**Files:**
- Create: `Android/bridge/Sources/LiftCore/LiftApp+Photos.swift`, `PhotosScreen.swift`; goldens `photos-screen.json`, `photo-request.json`, `photo-size.json`
- Create: `shared/PhotosContract.kt`, `PhotosViewModel.kt`; `lift/body/PhotosPage.kt`, `PhotoReader.kt`
- Modify: `LiftAppBridge.kt`, `LiftAppModel.kt`, `body/BodyPage.kt`, `LaunchArguments.kt`, `strings.xml`
- Test: `Android/bridge/Tests/LiftCoreTests/PhotosTests.swift`, `ContractTests.swift`; `PhotosViewModelTest.kt` (JVM); `PhotoReaderTest.kt`, `PhotosPageTest.kt` (device)

**Interfaces produced:**

```swift
extension LiftApp {
    public func photosJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
    /// The size and JPEG quality a photo is stored at (`PhotoRule`), as a `PhotoSize`. Reads nothing.
    public func photoSizeJSON(width: Int32, height: Int32) throws(LiftCoreError) -> String
    public func addPhotoJSON(requestJSON: String, jpeg: [UInt8], nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String   // AppStatus
    public func photoJPEG(photoID: String) throws(LiftCoreError) -> [UInt8]                                                         // empty when it's gone
}
struct PhotosScreen { var photos: [PhotoView] /* oldest first, every pose */ }
struct PhotoView { var id: String; var day: String; var pose: String /* front|side|back */ }
struct PhotoRequest { var id: String; var pose: String }
struct PhotoSize { var width: Int; var height: Int; var quality: Int /* 70 */ }
```

- **First, prove the bytes.** A device test sends 500 KB each way and compares them. If `[UInt8]` doesn't cross as the documentation says, pass a file path in the app's own cache folder instead, delete it in a `finally`, and record the change as a ruling.
- **Picking:** `PickVisualMedia` with `ImageOnly`. No permission is asked for and none is in the manifest. The system's picker shows the photos, and the app sees only the one chosen. No lasting access to it is taken.
- **Reading** (`PhotoReader`, off the main thread): read the bounds, ask Swift for the size, decode with `ImageDecoder` at that size into a software bitmap (it turns the picture upright by its orientation tag), then compress to JPEG at the quality Swift gave. The width and height go in the order `ImageInfo.size` has them. Only pixels are written, so the place, the camera and the time in the original aren't kept.
- **Storing:** a `ProgressPhoto` record (LiftEngine's `Records.swift:660-677`) in `lift.sqlite`, in the app's own no-backup folder, as iOS has it: the JPEG as base64 in the payload. Its day is today, as on iOS, whatever day the photo was taken. The id is made when the picker returns and the pose is the one showing when it was opened, so a retry or a change of pose does neither harm.
- **Reading back:** photos aren't in `reload`. LiftCore keeps an index of ids, days and poses, made on the first `photosJSON` by reading one photo at a time, and kept up by adds, deletes and undos. A photo is about half a megabyte in the store; three poses a block for three years is about 60 MB there, and never more than one is in Swift's memory.
- Kotlin fetches a photo by id, decodes it at the size shown and keeps the few on screen in a small `LruCache`. Nothing is written to disk.
- **What is private about them:** they're in the app's private storage and nowhere else; the app has no internet permission; Android's own backup is off and, when M2f turns it on, leaves photos out (the spec, 192-196); a log line names an id at most. The exported backup will carry them (M2f). Screenshots aren't blocked (P185).
- **The page:** Front | Side | Back; "First" and "Latest" from two photos; "Every front photo" with the count, newest first, long-press Delete with a TalkBack action, and Undo; the empty text and the notes as BodyView.swift:586-641; "Add a front photo", `body.addPhoto`, over the bar. While one is read the button waits. A failure is a dialog: "Couldn't add that photo", "It couldn't be read. Try it again, or another photo."
- TalkBack: "Progress photo, Nov 12, 2026". At 200% font First and Latest stack.
- Body gains the row, "For your own comparison, never analysed" or "3 photos", and the camera button `body.openPhotos`.

**Tests first:**
- `PhotosTests`: `aPhotoComesBackByteForByte`; `addingTwiceKeepsOne`; `theIndexFollowsAddsDeletesAndUndo`; `anUnknownPoseIsRefused`; `noBytesAreRefused`; `reloadReadsNoPhoto`; `iOSReadsWhatAndroidWrote`: the payload decodes as `ProgressPhoto` at schema 1; `theSizeIsPhotoRules`.
- `PhotosViewModelTest`: `thePoseIsTheOneItWasPickedFor`; `aCancelledPickDoesNothing`; `aRetryKeepsItsId`.
- `PhotoReaderTest`, on the emulator, with images it draws: `aLargePhotoIs1400OnItsLongSide`; `aSidewaysPhotoComesUpright`, an orientation-6 JPEG; `aSmallPhotoIsntEnlarged`; `theStoredPhotoHasNoPlaceOrCamera`: the platform's `android.media.ExifInterface` finds no position, make or date; `aTextFileIsRefused`.
- `PhotosPageTest`: `noPhotosSaysHow`; `twoShowFirstAndLatest`; `deleteAndUndo`; `noFileIsLeftBehind`: the cache folder is empty after an add.

**Look:** `-seedSampleData -tab body -photos` empty; then with three added by hand from the emulator's own pictures, first and latest, the strip, the dialog for a broken file. Light, dark, 200%.

**Run:** as Task 7, with `android-bridge-test`; then `android-size`, to see the download hasn't moved.

**Commit:** "Keep progress photos on Android".

---

### Task 11: Docs, checks and the shots

**Files:** `docs/android.md` (Progress, Body, history, photos, the launch arguments; `LiftApp` reads every kind but photos), `docs/lift.md` (the Android arguments at 386), `docs/architecture.md:94`, `docs/shared-container.md` (Android writes the records, not yet the file), `docs/package-tests.md`, `agent-docs/decisions.md` (P173 on), `agent-docs/verification.md`; `CHANGELOG.md` only if Android's lines are kept there by then.

- Run everything once from clean: `lint`; `STRICT=1 Scripts/build.sh test`; `unit lift`, `unit macro`; every Apple build; `android-packages`, `android-test`, `android-bridge-test`, `android-build`, `android-lint`, `android-connected`, `android-size`.
- Retake the shots of Tasks 7 to 10 on the phone, and Progress, Your shape and Body once at `SIZE=foldable` and `SIZE=tablet` (the column centred, no wide layout).
- By hand: TalkBack through Progress, Your shape, a history row's Delete and Undo, the tape editor. A photo from a phone camera with a place in it, then its stored copy read for one. Midnight passed with Progress open. The app killed after a delete: the row stays gone.
- With the shell on the debug build, copy `lift.sqlite` out and compare a day's `score-day` id with the table above.

**Commit:** "Write down Progress, Body and the history on Android".

---

## Rulings

- **P173.** The three move tasks come first, in the engine lane, and the joints' order is its own commit, merged ahead. M2d's Task 5 waits for it. If it's wrong: M2d copies a sort, and one line changes later.
- **P174.** `ScoreDayRecord` goes to SystemRecords with SHA-256 in plain Swift, used on Apple platforms too. swift-crypto would be a dependency, and two implementations could drift. If the hash were wrong, every day recorded on both kinds of phone would be two rows for good, which is why the ids are pinned before the move, checked against CryptoKit, and run on the emulator.
- **P175.** `StableID` is public so Stadig Macro's favourites and corrections can use it (M5d, M5g). `FamilySync` and Macro's `StoredRecords.swift` keep CryptoKit for now. Cost: three copies of the rule until M5.
- **P176.** Recording the day's scores doesn't count as a write (`revision`) and can't fail a screen; it's logged and tried again. If it's wrong: a day's reading is missing from the history, or a screen pulls once too often.
- **P177.** Two devices on one day: the newest record wins whole, as on iOS. Merging score by score would be better and is iOS's change to make. Cost: at worst one day's older score.
- **P178.** Android's deletes in history, Body and photos offer Undo in a snackbar, as the notes and the spec (236) ask. iOS deletes at once with no way back, and stays as it is. Only the last delete can be undone, from memory. Cost if it's wrong: one snackbar to remove.
- **P179.** History crosses 60 rows more each time, from the top, not page by page. Cost: scrolling through three years sends about 2 MB in all, off the main thread. If it's slow, a cursor replaces the limit in one call.
- **P180.** "VO₂ max" and "Resting HR" aren't on Endurance until Health Connect (M3). Cost: two rows fewer than iOS.
- **P181.** "Get it" keeps iOS's link to `https://stadig.dev/macro`. Stadig Macro isn't on Android yet. See the owner's items.
- **P182.** A shape row with nothing to open is plain text. On iOS Vitality's is a button that does nothing once Stadig Macro is set up; Android can't reach that state before M2g.
- **P183.** The weight's footer in the tape editor says "Stadig Lift works from the last weight you enter here." iOS's names Apple Health and Stadig Macro, and neither gives a weight on Android yet. It changes in M2g and M3.
- **P184.** Photos stay in the record store as base64, as on iOS, so a backup and a later sync read the same. They're read one at a time and never in `reload`. Cost: a third more space than files.
- **P185.** No `FLAG_SECURE` on the photos page. iOS has nothing like it, and it would block the person's own screenshots. The Recents picture can show a photo, as the app switcher can on iOS.
- **P186.** Android writes "1 session", "1 activity", "1 check", "1 day exempt" and "1 week" where iOS writes the plural. The rest is word for word.
- **P187.** The waist's scale (its range and marks) is worked out in LiftEngine for Android. iOS keeps Swift Charts' automatic one, so the two charts can differ by a mark.
- **P188.** The figure's own words stop growing at 1.12 times the normal size, about iOS's xLarge.
- **P189.** Score changes cross as facts and Kotlin words them, so the month is in the app's locale. `ScoreTextTest` holds them to iOS's words.
- **P190.** Tabs come one at a time with their page, so no task leaves a dead tab. M2d's P163 and P164 hold for all four.
- **P191.** History's days and months are in the phone's zone, as iOS says on purpose (ProgressTab.swift:763), though a session's own `day` is in the zone it was done in.
- **P192.** Words iOS has no place for, so Android's own: "Deleted" and "Undo"; "This session was deleted."; "Type a number, such as 85.5".

**Found against the notes, the spec and the docs:**
- The notes and the spec want Undo; iOS has none (P178).
- `docs/shared-container.md:50` and SystemCore's `ScoreHistory.swift` place `ScoreDayRecord` in SystemStore; Task 2 changes both.
- `SharedContainer.swift:351` names `SharedContainer.recordScores`, which doesn't exist.
- `docs/android.md:134` says `LiftApp` reads every record kind. It reads neither photos nor score days today.
- The notes count about 11 tasks for this scope without Sources, the summary's sets and Plan's rows; this has 11 with them.
- CLAUDE.md puts DEBUG seeding in the apps. P73 puts the sample lifter's records in LiftEngine, where `SampleLifter` already is; the launch arguments stay in the apps.

## Owner's items

1. **Plausible ranges for each measurement**, for both apps (`agent-docs/verification.md:280`). Any value above 0 and up to 1,000 is kept today, so "1,80" typed as metres is 1.8 cm. M2e keeps that.
2. **`stadig.dev/macro` for someone on Android.** The page has to say it isn't on Android yet, or "Get it" should wait. Needed before a public release, not before M2e.
3. **Photos have no backup until M2f.** Android's backup leaves them out by the spec, and the exported backup isn't built. Nobody outside testing should add photos before that, and M2f's Settings has to say it beside them.
4. **Undo on iOS**, if Android's is liked.
5. **iOS bugs found while reading.** Not planned here:
   - Your shape: with Stadig Macro set up, Vitality's row is a button that does nothing (ProgressTab.swift:436, 179, 1054).
   - Counts of one read as plurals: "1 sessions · 1 activities" (112, 699), "1 checks so far" (105, 658), "1 sets" (712), "1 days exempt" (536).
   - "Waist over 1 weeks" to VoiceOver (BodyView.swift:552).
   - Waist to height under 0.40 is green beside "0.40 to 0.49 is the healthy range", and 0.496 reads "0.5" in green (353-376).
   - A change under 0.05 can read "Down 0 cm … about 0 a week" or "+0" (233, 570-576).

## Carried on

| What | To |
|---|---|
| Vitality, both apps' Discipline, `apps/liftTrack/scores.json`, the weight's footer | M2g |
| Settings' words about photos; the exported backup with photos; the CSV | M2f |
| VO₂ max, resting heart rate, body fat and weight from Health; deleting the Health workout; Health activities in history | M3 |
| Wide Progress and Body, the history table and its search, comparing photos by date | M3 |
| Between-set recovery | M4 |
| Stadig Macro's own ids on `StableID` | M5d, M5g |
| Undo after the app has restarted | Not planned |

## Not settled from the code

- Whether `[UInt8]` crosses JNI as documented (Task 10 proves it first).
- What M2b2's Sources sheet and M2d's estimate line are called, and M2d's page scaffold: none was built.
- The exact numbers on the seeded screens. Tests there check relations until the first run.
- How long the first `photosJSON` takes with many photos. If it's over half a second with 100, the index needs a column of its own in SQLiteStore.
- Whether iOS's sample can be pinned to a fixed day: `SampleData.seedIfEmpty` reads `Day.today`. Task 3 says what to do either way.
