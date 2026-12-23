# Cardio that progresses Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every cardio piece in Stadig Lift asks for an intensity and an amount ("Level 8 until 120 floors · about 15 min"), takes back what was done and how it felt, and asks for more next time.

**Architecture:** The library says what each piece is measured in (`CardioSpec`). LiftEngine works today's target out from the piece's own logs each time, storing nothing derived (`CardioProgression`, a pure function), and the planner puts it on the session's item (`ConditioningPlan.target`). One entry state machine (`CardioDraft`) backs the confirm step on the iPhone, iPad, Mac, Vision Pro, Watch and Android.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, Python 3 (the library's generator), Kotlin and Compose over the Swift bridge.

**Spec:** `docs/superpowers/specs/2026-12-03-lift-session-order-cardio-mobility-design.md`, Part 2. Two things decided since win over it: sessions of 35 minutes or less have no cardio at all, and sessions aim for about an hour whatever the longest length, so the only windows are 8–12 and 10–20 minutes (five more at the top for Fitter or a lagging aerobic base).

## Global Constraints

- "Ids never change. Names drop 'Zone 2'."
- "The heart-rate zones in `ConditioningSpec` and `ConditioningPlan` stay decodable but stop being shown as the aim."
- New saved fields are optional and decode leniently; a type with a hand-written decoder gets a line for each. The frozen fixtures (`live-session.2026-10.json`, `session-records.2026-10.json`) are never regenerated.
- The first time on a machine, or with only number-less logs, there is **no target**: the piece asks for a baseline.
- Stored units are metric: levels, km/h, seconds per 500 m, seconds per km, skips a minute, floors, metres, rounds. Kilometres or miles is a display choice.
- Not touched: the Endurance score, lift progression, the monthly benchmark, when intervals are planned, Stadig Macro, the shared container's payloads.
- Other sessions are editing `LiveSession.swift`, `SessionPlanner.swift` and `SetLogger.swift`: new logic goes in new files, and edits there stay small.
- CLAUDE.md binds: no third-party code, never edit `*.xcodeproj` by hand, `Ink` colours and `Components/Stadig.swift` parts, `Scripts/build.sh lint` clean, zero warnings, comments that say why, no other fitness brand's, program's or coach's name anywhere, commits included.
- User-facing words: "Easy", "Just right", "Didn't finish". The app is "Stadig Lift".
- Each task commits only its own files, message ending `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Nothing is pushed until the last task.

## Review Focus

1. **The clock left running** (Done tapped in the changing room): one piece three times too long must not shrink the next targets, and the time is correctable before it's logged. Pinned in Tasks 3 and 5.
2. **"Didn't finish" tapped with the numbers still at the target:** it asks how far before logging, so a miss never records the target as done. Pinned in Task 5.
3. **The session length changed from 60 to 45 minutes mid-progression:** a target longer than the new window comes down to fit and keeps counting, rather than never being asked again. Pinned in Task 3.
4. **A slip in the numbers** (500 floors for 50): the target is back inside the window after the next real piece. Pinned in Task 3.
5. **Miles:** targets land on round mile numbers, and switching units mid-progression neither loses nor invents a step. Pinned in Tasks 2 and 3.

---

### Task 1: What each piece is measured in

**Files:**
- Create: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/CardioSpec.swift`
- Modify: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/Exercise.swift` (`ConditioningSpec`), `Drills.swift`, `ExerciseLibrary.swift` (`version` 2 → 3), `Packages/ExerciseLibrary/Scripts/build_library.py`, the generated `LibraryJSON.swift` (by running the script), `Packages/SystemCore/Sources/SystemCore/Foundation/Units.swift`
- Test: `Packages/ExerciseLibrary/Tests/ExerciseLibraryTests/CardioSpecTests.swift`, `LibraryDataTests.swift`, SystemCore's units tests

**Interfaces — Produces:**

```swift
// SystemCore
public enum DistanceUnit: String, Codable, Sendable { case km, mile }   // symbol "km" / "mi"; metresPerMile = 1609.344
extension UnitPreference { public var distance: DistanceUnit }          // .inch → .mile, .cm → .km

// ExerciseLibrary
public struct CardioMeasure: Hashable, Codable, Sendable {
    public enum Unit: String, Codable, Sendable, CaseIterable { case level, speed, splitPace, pace, skips, floors, metres, distance, rounds }
    public var unit: Unit
    public var step: Double          // as shown in metric: levels, km/h, seconds, skips, floors, metres, km, rounds
    public var mileStep: Double?     // as shown in miles (mph, seconds a mile, miles); nil where the unit is the same everywhere
    public var range: ClosedRange<Double>   // stored units (distance in metres)
    public var start: Double         // stored units: where a blank control begins when it's first stepped
    public var label: String         // "Level", "Speed", "Pace" (both paces), "Skips a minute", "Floors", "Distance" (metres and distance), "Rounds"
    public var lowerIsHarder: Bool   // the two paces
}
public struct CardioSpec: Hashable, Codable, Sendable {
    public enum Setting: String, Codable, Sendable { case incline, easyInterval }   // noted and carried over, never progressed
    public var intensity: CardioMeasure
    public var amount: CardioMeasure
    public var setting: Setting?
}
// ConditioningSpec gains: public var progression: CardioSpec?   (optional, last in the initializer, default nil)
// Drills gains:
public static func steadyTwin(of exercise: Exercise, in catalog: [Exercise], where allowed: (Exercise) -> Bool) -> Exercise?
```

`steadyTwin`: the steady conditioning entry on the same equipment that `allowed` accepts, least systemic fatigue first; nil for an entry that's already steady.

The values, for `build_library.py` (`intensity / amount / setting`; `a|b` is step and mileStep):

| id | name | intensity | amount | setting |
|---|---|---|---|---|
| stairmaster-zone-2 | StairMaster | level 1, 1...20, start 6 | floors 10, 10...500, start 50 | – |
| stairmaster-intervals | unchanged | level 1, 1...20, start 10 | rounds 1, 1...30, start 4 | easyInterval |
| bike-zone-2 | Bike | level 1, 1...40, start 8 | distance 0.5\|0.25, 500...100000, start 5000 | – |
| bike-30-30-intervals | unchanged | level 1, 1...40, start 14 | rounds 1, 1...60, start 8 | easyInterval |
| rower-zone-2 | Rower | splitPace 5, 80...240, start 150 | metres 250, 250...30000, start 2000 | – |
| rower-500m-repeats | unchanged | splitPace 2, 76...220, start 126 | rounds 1, 1...20, start 2 | easyInterval |
| treadmill-incline-walk | unchanged | speed 0.5\|0.3, 2...9, start 5 | distance 0.1\|0.05, 100...20000, start 1000 | incline |
| treadmill-intervals | unchanged | speed 0.5\|0.3, 4...25, start 11 | rounds 1, 1...30, start 3 | easyInterval |
| outdoor-run | unchanged | pace 10\|15, 150...720, start 360 | distance 0.2\|0.1, 200...50000, start 2000 | – |
| brisk-walk | unchanged | pace 15\|20, 420...1200, start 660 | distance 0.1\|0.05, 100...30000, start 1000 | – |
| jump-rope-intervals | unchanged | skips 10, 60...220, start 110 | rounds 1, 1...60, start 8 | – |

The three renamed entries keep their old name as an alias, so a search for it still finds them.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func everyConditioningEntryHasAProgression()   // for each .conditioning entry: progression != nil; step > 0; range contains start;
                                                     // style == .intervals ⇔ amount.unit == .rounds; amount.unit is never an intensity unit
@Test func namesDropTheZoneAndIdsStay()              // catalog["stairmaster-zone-2"].name == "StairMaster", "bike-zone-2" "Bike", "rower-zone-2" "Rower";
                                                     // no conditioning entry's name contains "Zone"; the set of ids equals the eleven above
@Test func theOldNameStillFindsIt()                  // searching "StairMaster Zone 2" returns stairmaster-zone-2 first
@Test func anEntryFromBeforeDecodes()                // {"style":"steady","zones":[2,2]} → progression == nil
@Test func eachIntervalPieceHasItsMachinesSteadyTwin() // stairmaster→stairmaster-zone-2, bike→bike-zone-2, rower→rower-zone-2,
                                                       // treadmill→treadmill-incline-walk, jump rope→brisk-walk; steady→nil;
                                                       // jump rope with brisk-walk refused → outdoor-run
@Test func distanceFollowsTheLengthUnit()            // .cm → .km, .inch → .mile
```

- [ ] **Step 2:** `cd Packages/ExerciseLibrary && swift test --filter CardioSpec` — fails to compile.
- [ ] **Step 3:** Implement, run `python3 Packages/ExerciseLibrary/Scripts/build_library.py`, and fix any test elsewhere that names the three old names (`grep -rn "Zone 2" Packages Apps Android --include='*Tests*'`).
- [ ] **Step 4:** `Scripts/build.sh test ExerciseLibrary`, `Scripts/build.sh test SystemCore` — pass.
- [ ] **Step 5:** Commit: "Say what each cardio piece is measured in, and drop Zone 2 from the names".

---

### Task 2: The numbers: units, words and records

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/CardioScale.swift`, `CardioTarget.swift` (the records below and the sentences)
- Modify: `Records.swift` (`ConditioningPlan`, `ConditioningLog` and its decoder)
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/CardioScaleTests.swift`, `CardioRecordTests.swift`, `SavedSessionTests.swift` (assertions only)

**Interfaces**
- Consumes: Task 1.
- Produces:

```swift
/// A measure in the person's units: its steps, how it reads, how it's typed.
public struct CardioScale: Hashable, Sendable {
    public init(_ measure: CardioMeasure, distance: DistanceUnit)
    public func shown(_ stored: Double) -> Double
    public func stored(_ shown: Double) -> Double
    public func stepped(_ stored: Double, by steps: Int) -> Double      // the number as shown goes up or down, onto the grid, kept in range
    public func harder(_ stored: Double, by steps: Int) -> Double?      // more work or a harder intensity, onto the grid; nil when the range ends first
    public func easier(_ stored: Double) -> Double?                     // one step; nil at the range's end
    public func rounded(_ stored: Double) -> Double                     // nearest step, at least one, in range
    public func roundedDown(_ stored: Double) -> Double
    public func isSame(_ a: Double, _ b: Double) -> Bool                // within a twentieth of a step
    public func isHarder(_ a: Double, than b: Double) -> Bool
    public func number(_ stored: Double) -> String                      // "8", "2:30", "5.5", "1,200"
    public var symbol: String?                                          // nil for level; "km/h", "mph", "/500 m", "/km", "/mi", "skips/min", "floors", "m", "km", "mi", "rounds"
    public func text(_ stored: Double) -> String                        // "level 8", "120 floors", "1 floor", "2:30 /500 m", "1 round"
    public func typed(_ text: String) -> Double?                        // nil when it isn't a number or is out of range; a comma is a point
}

public struct CardioNumbers: Codable, Hashable, Sendable { public var intensity: Double; public var amount: Double }

public struct CardioTarget: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case baseline, progress, held, easy }
    public var kind: Kind
    public var spec: CardioSpec
    public var distance: DistanceUnit
    public var intensity: Double?      // nil for a baseline
    public var amount: Double?         // nil for a steady baseline and a steady held piece
    public var setting: Double?        // the incline or the easy interval's level, from last time
    public var slice: Int              // the minutes the day gives it
    public var window: ClosedRange<Int>
    public var numbers: CardioNumbers? { get }   // both, or nil
    public var counts: Bool { get }              // baseline and progress
}

/// What the person confirmed after a piece.
public struct CardioResult: Codable, Hashable, Sendable {
    public var numbers: CardioNumbers?; public var setting: Double?; public var rating: SetRating?; public var seconds: Int?
}

// ConditioningPlan gains  public var target: CardioTarget?   (default nil)
// ConditioningLog gains, all optional, default nil, each with a decoder line:
//   numbers: CardioNumbers?, setting: Double?, rating: SetRating?, seconds: Int?, asked: CardioNumbers?, counts: Bool?
extension ConditioningLog { public func summary(_ spec: CardioSpec?, distance: DistanceUnit) -> String }
public enum CardioText { public static func rating(_ rating: SetRating) -> String }   // "Easy", "Just right", "Didn't finish"
```

A pace's typed text: "5:30", "5.30" and "530" are all five and a half minutes (a decimal pad has no colon); "5" is refused. Numbers format like `SessionLessons.number`, distance to two digits in miles and kilometres, metres and floors whole.

`ConditioningPlan.summary` (no zone anywhere):

| piece | sentence |
|---|---|
| no target, steady / intervals | `20 min · steady` / `20 min · 60s on / 60s off` |
| baseline, steady | `12 minutes at a level you can hold` ("a pace", "a speed" by unit; skips: "a pace") |
| baseline, intervals | `4 rounds at a level you can hold · 60s on / 60s off · about 8 min` |
| progress and easy, steady | `Level 8 until 120 floors · about 15 min`, `2:30 /500 m until 2,500 m · about 13 min`, `5 km/h until 1.2 km · 10% incline · about 14 min` |
| progress and easy, intervals; held, intervals | `Level 10 for 5 rounds · 60s on / 60s off · about 10 min` |
| held, steady | `Level 8 for 14 min` |

`ConditioningLog.summary`: `Level 8 · 120 floors · 15 min`, or `15 min` without numbers or a spec.

- [ ] **Step 1: Write the failing tests**

```swift
// CardioScaleTests
floors.harder(97, by: 1) == 110; floors.harder(94, by: 1) == 100; floors.harder(120, by: 2) == 140; floors.harder(500, by: 1) == nil
pace500.harder(150, by: 1) == 145; pace500.isHarder(145, than: 150); pace500.stepped(150, by: 1) == 155
levels.harder(20, by: 1) == nil; levels.easier(1) == nil
pace500.number(150) == "2:30"; pace500.text(150) == "2:30 /500 m"; levels.text(8) == "level 8"; floors.text(1) == "1 floor"
pace500.typed("2:30") == 150 && .typed("2.30") == 150 && .typed("230") == 150 && .typed("5") == nil
floors.typed("1200") == nil; floors.typed("abc") == nil; km.typed("5,5") == 5500
// miles: a bike's steps are quarter miles and land on them
bikeMiles.number(bikeMiles.harder(bikeMiles.stored(3.1), by: 1)!) == "3.25"
// 5 km/h in mph, stepped, shows a number on the 0.3 mph grid, and km → miles → km keeps the stored value
runMiles.number(360) == "9:39"; runMiles.symbol == "/mi"
```

```swift
// CardioRecordTests
@Test func theSentences()                 // each row of the table above, exactly
@Test func whatWasDone()                  // "Level 8 · 120 floors · 15 min"; without numbers "15 min"
@Test func aLogFromBeforeDecodes()        // {"exerciseID":"stairmaster-zone-2","minutes":20,"zoneMinutes":{},"zone":2}: every new field nil
@Test func aPlanFromBeforeDecodes()       // {"minutes":20,"zones":[2,2],"style":"steady"}: target nil, summary "20 min · steady"
@Test func aFullLogRoundTrips()
```
In `SavedSessionTests`, assert the frozen sessions' conditioning has `numbers == nil` and `target == nil`.

- [ ] **Step 2:** `cd Packages/LiftEngine && swift test --filter Cardio` — fails to compile.
- [ ] **Step 3:** Implement. Fix the tests that quoted the old summaries (`SessionPageFactsTests` and any `swift test` finds).
- [ ] **Step 4:** `Scripts/build.sh test LiftEngine` — passes.
- [ ] **Step 5:** Commit: "Give cardio pieces numbers: units, sentences and the records they're kept in".

---

### Task 3: How the target moves

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/CardioProgression.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/CardioProgressionTests.swift`, `CardioSimulationTests.swift`

**Interfaces**
- Consumes: Task 2.
- Produces:

```swift
public enum CardioProgression {
    /// Today's target from the piece's own logs, oldest first; nil when the exercise has no progression.
    public static func target(
        for exercise: Exercise, slice: Int, window: ClosedRange<Int>, easy: Bool, logs: [ConditioningLog], distance: DistanceUnit
    ) -> CardioTarget?
    /// The whole plan for a piece: its exercise's style, zones and intervals, the target, and the minutes the target takes.
    public static func plan(
        for exercise: Exercise, slice: Int, window: ClosedRange<Int>, easy: Bool, logs: [ConditioningLog], distance: DistanceUnit
    ) -> ConditioningPlan
    /// The block's window: `ProgramGenerator.cardioWindow`'s bottom, and as its top the longest cardio any of its days has.
    public static func window(of mesocycle: Mesocycle, goals: [OutcomeGoal]) -> ClosedRange<Int>
    static func minutes(_ numbers: CardioNumbers, of exercise: Exercise, logs: [ConditioningLog]) -> Double
}
```

The block's longest slice rather than the window's own top, because a short session's lifts can leave every day less than the top: a target no day has room for would never be asked, and the progression would stop.

**The rules.** "Scored" logs have numbers and `counts != false`. `last` is the newest, `before` the one before it.

1. No scored log → baseline. Steady: the slice's minutes (the window's bottom when `easy`), no numbers. Intervals: the rounds the window's bottom holds, no intensity. A baseline counts even in an easy week: there's nothing yet to disturb.
2. Fell short = rating red, or didn't reach what was asked. Reached = the same intensity and at least the amount; or a harder intensity and either at least the amount or at least the window's bottom in minutes. An easier intensity never reaches.
3. No rating → the target stays what was asked (a baseline's own numbers).
4. Reached, or a baseline not rated red → `up` from **what was done**: green two steps, orange one.
5. Fell short once → what was asked (a red baseline: what was done).
6. Fell short twice running at the same asked numbers → `down`. Except both times at an easier intensity and the last one not red: `up` from what was done (they've chosen their level).
7. `up(n)`: the amount n steps harder. If that takes longer than the window's top at this intensity: intensity one step harder, amount = `worth(bottom)` there. At the range's end: stay, amount = `worth(top)`.
8. `down`: one amount step less. If the asked amount was already under `worth(bottom)`: intensity one step easier, amount = `worth(top)` there (the spec's step down comes first; this is the way out of a level that's too hard).
9. Then fit: if the target takes longer than the window's top (the window shrank, or a rate was corrected), amount = the top's worth rounded down.
10. `easy` → the easier of the target's intensity and the last one done; amount = the smaller of `worth(bottom)` and the target's amount when the intensity is the same; kind `.easy`.
11. Otherwise, if the target takes longer than `slice` → kind `.held`: the same intensity; steady has no amount and takes the slice, intervals get the rounds that fit it.
12. `setting` = the newest log's that has one.

`worth(m)` = the amount m minutes hold at that intensity, rounded to a step (rounds: nearest, at least 1, never past the window's top).

**Minutes.** Speed and pace say it themselves; a round is work plus easy. Levels use the person's rate (amount a minute, from `seconds`, else `minutes`): at a level they've done, the median of the last three logs there (with two, the newer); at another, the nearest level done (the lower of two as near), scaled for floors by `(level + 2) / (known + 2)` (a stair machine's step rate rises by about the same for each level from a level 1 that isn't nothing) and unscaled for distance. Logs that don't count still teach the rate.

`plan.minutes` = the target's minutes rounded, at least 1; the slice for a steady held piece or baseline.

- [ ] **Step 1: Write the failing tests** (StairMaster, window 10...20, slice 20 unless said; `log(level, floors, rating, asked:, minutes:)` helper at 8 floors a minute at level 8)

```swift
@Test func theFirstTimeAsksForABaseline()          // []; also [a log with minutes 20 and no numbers] → .baseline, numbers nil, plan.minutes 20
@Test func justRightAddsAStep()                    // level 8, 120 asked and done, orange → 8, 130
@Test func easyAddsTwo()                           // green → 140
@Test func didntFinishHolds()                      // 90 of 120, red → 8, 120
@Test func twiceAtTheSameTargetDropsAStep()        // two of those → 110; then one miss at 110 → 110
@Test func doingMoreCounts()                       // 150 done of 120, orange → 8, 160
@Test func doingMoreButNotFinishingHolds()         // 150 of 120, red → 120
@Test func pastTheWindowTheLevelGoesUp()           // 160 done (20 min), orange → level 9, floors = 10 min at 8 × 11/10 a minute → 90
@Test func aHarderLevelYourselfCounts()            // asked 8/120, did 9/100, orange → 9, 110
@Test func aPieceWithoutNumbersChangesNothing()    // between a miss and a miss too: still two running
@Test func aRoundAddsUntilTheWindowIsFull()        // stairmaster-intervals, window 8...12: baseline 4 rounds; 4→5→6 at level 10, then level 11 and 4 rounds
@Test func paceGetsFaster()                        // rower at 2:30, 4,000 m (20 min), orange → 2:25, 2,000 m
@Test func anEasyWeekTakesTheBottomAndChangesNothing() // easy: level 8, 80 floors, .easy, counts false; after logging it with counts false the next target is as before
@Test func aShortDayHoldsTheLevelForItsMinutes()   // target 8/130 (16 min), slice 14 → .held, level 8, amount nil, plan.minutes 14; its log changes nothing
@Test func swappingMachinesUsesThatMachinesOwn()   // logs for both; the bike's target comes from the bike's
@Test func tooHardALevelComesDown()                // 9/90 missed twice → 9/80, missed twice → level 8 and 20 minutes' worth
@Test func theTopLevelStays()                      // level 20 at the window's top, orange → level 20, amount 20 minutes' worth
@Test func aShorterSessionBringsTheTargetIntoItsWindow() // Review Focus 3: asked 8/150, missed once, window 8...12, slice 12 → .progress, 8, 90 (≤ 12 min), counts
@Test func aClockLeftRunningDoesntShrinkTheTarget()      // Review Focus 1: three logs at level 8, the last with 60 min for 120 floors → next 130, about 16 min
@Test func aSlipInTheNumbersHeals()                      // Review Focus 4: 500 floors for 50 in 10 min, then 55 red in 10 → next ≤ 20 min at 5.5 a minute
@Test func milesMoveInRoundNumbers()                     // Review Focus 5: bike, miles: each target's shown amount is a multiple of 0.25;
                                                         // the same logs in km give the same level and an amount within one step
@Test func theWindowIsTheBlocks()                  // days of 9, 8 and 9 → 8...9; of 20, 14 and 20 → 10...20; a lagging engine's 25 → 10...25
```

`CardioSimulationTests`, "a lifter on the StairMaster for twelve weeks": four sessions a week, window 10...20, slices 20/14/20/20, weeks 6 and 12 easy. The lifter climbs `0.8 × (level + 2)` floors a minute and can last `25 × endurance × (8 / (level + 2))²` minutes at a level, `endurance` growing 2% a week. They rate green when a piece takes under 60% of what they can last, orange up to all of it, else stop there and rate red. Assert, over the run and for a starting `endurance` of 0.7, 1 and 1.5:
  - the level at the end is at least 2 above the baseline's
  - no target takes longer than the window's top (by the simulated rate, within a step)
  - the first target after an easy week is the one from before it
  - every red is followed by the same target or, after two, a smaller one
  - never more than three reds running
  - the last four weeks' met targets are more work a session (floors) at a level at least as high as the first four weeks' average

- [ ] **Step 2:** `swift test --filter CardioProgression` — fails to compile.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test --filter Cardio` — passes. If the simulation shows a rule misbehaving (stuck, or bouncing between two levels for weeks), tune it, keep the spec's own cases passing, and report the change.
- [ ] **Step 5:** Commit: "Move each cardio piece's target by how the last one went".

---

### Task 4: The planner, the session and the Watch's message

**Files:**
- Modify: `SessionPlanner.swift`, `LiveSession.swift` (`SessionEnvironment.cardio`, `logConditioning`), `SessionChange.swift`, `Analysis.swift`, `LiftSnapshot.swift`, `WatchContext.swift`, `ProgramGenerator.swift` (a quest's title), `Site/src/content/site.ts`
- Create: `Packages/LiftEngine/Sources/LiftEngine/CardioPlanning.swift` (what the planner's conditioning case calls)
- Test: `CardioPlanningTests.swift`, `SessionChangeTests` (or where that type is tested), `WatchContextTests` likewise

**Interfaces**
- Consumes: Task 3.
- Produces:

```swift
// LiftAnalysis, PlanningContext (filled in `adopt`) and SessionEnvironment each gain, default [:]:
public var cardio: [String: [ConditioningLog]]      // each piece's logs, oldest first
// PhoneContext gains  public var cardio: [String: [ConditioningLog]]?   the last eight of each, passed to `environment(catalog:)`
extension SessionPlanner {   // CardioPlanning.swift
    /// The piece a slot gets today and its plan: the block's window and this day's slice, easy in a deload and the first week back.
    static func conditioning(_ slot: SlotPlan, exercise: Exercise, easy: Bool, of mesocycle: Mesocycle, context: PlanningContext)
        -> (exercise: Exercise, plan: ConditioningPlan)
}
public mutating func logConditioning(item:minutes:averageHeartRate:zoneMinutes:result: CardioResult? = nil, now:)
case logConditioning(item: UUID, minutes: Int, averageHeartRate: Double?, zoneMinutes: [Int: Double], result: CardioResult?)
```

- `conditioning`: an interval piece in an easy session becomes `Drills.steadyTwin` (not avoided, not ruled out by an injury, in today's gym), else stays itself as a steady piece with no target. The item keeps its slot's ids. `easy` is `deload || life.reentry`.
- `logConditioning` copies the plan's target onto the log: `asked = target.numbers`, `counts = target.counts` (nil with no target); `zone` as now.
- `PlannedItem.seconds` is the plan's minutes. The "about N minutes today" note judges cardio by its slice, not by a target still climbing to it.
- Words: the deload's "Zone 2 stays" becomes "Mobility and easy cardio stay." / "Easy cardio stays."; the quest "20 min Zone 2" → "20 min easy cardio"; Analysis's "Add 20 minutes of Zone 2 on a free evening this week." → "Add 20 minutes of easy cardio on a free evening this week." and the site's line to match. Run `grep -rn "Zone 2" Packages Apps Site/src` and change each place that shows it as an aim (Settings' and Health's lists of zones stay).

- [ ] **Step 1: Write the failing tests**

```swift
@Test func aBlockAlreadyRunningAsksForABaseline()     // Fixture program at 60 min, history with a number-less 20 min log → the item's target .baseline, summary "20 minutes at a level you can hold"
@Test func theNextSessionAsksForMore()                // plan, log level 8 / 94 floors orange in 20 min through LiveSession and its record, analyse, plan again → .progress with counts
@Test func aDeloadsIntervalsBecomeTheMachinesSteadyPiece() // stairmaster-intervals slot, deload → exerciseID stairmaster-zone-2, kind .easy or .baseline, style .steady
@Test func theFirstWeekBackIsEasy()                   // life.reentry → .easy
@Test func aStandInUsesItsOwnPlan()                   // StairMaster avoided → the stand-in's own spec, style and logs
@Test func whatWasAskedIsKeptWithWhatWasDone()        // log.asked == target.numbers, log.counts == true; a .held piece's counts == false
@Test func aWatchFromBeforeStillLogs()                // the old JSON of .logConditioning (no "result") decodes and applies: numbers nil
@Test func theWatchGetsEachPiecesLogs()               // PhoneContext round-trips; environment.cardio has them; one without the key decodes
@Test func nothingShowsTheZoneAsTheAim()              // no plan note, quest, item reason or summary of a 60-minute week, a deload and an assessment contains "Zone"
```

- [ ] **Step 2:** `swift test --filter CardioPlanning` — fails. **Step 3:** Implement. **Step 4:** `Scripts/build.sh test LiftEngine` passes; `Scripts/build.sh ios` and `Scripts/build.sh watch` build with no warnings.
- [ ] **Step 5:** Commit: "Plan each session's cardio from what was done last time".

---

### Task 5: Entering it, swapping it, and what else reads it

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/CardioDraft.swift`, `LiveSession+Cardio.swift` (the swap)
- Modify: `SessionDraft.swift` (`cardio`), `LiveSession.swift` (`swap` hands a conditioning item on), `SwapOptions.swift`, `SwapReason.swift`, `SessionPageFacts.swift` (`ItemOptions.swap`), `SessionLessons.swift`, `Export.swift`, `SampleLifter.swift`
- Test: `CardioDraftTests.swift`, `CardioSwapTests.swift`, `SessionLessonsTests.swift`, `ExportTests.swift`, `SampleLifter`'s tests

**Interfaces — Produces:**

```swift
public struct CardioDraft: Hashable, Sendable {
    public enum Field: String, Codable, CaseIterable, Sendable { case intensity, amount, setting, minutes }
    public enum Stage: String, Codable, Sendable { case ready, running, confirming, howFar }
    /// A plan with no target (a session from before this version, or an older iPhone's) is asked as a baseline.
    public init(setID: UUID, plan: ConditioningPlan, exercise: Exercise, distance: DistanceUnit)
    public let setID: UUID
    public let target: CardioTarget?
    public private(set) var started: Date?
    public private(set) var finished: Date?
    public var stage: Stage { get }
    public var fields: [Field] { get }                      // intensity, amount, the setting when the piece has one, minutes; only minutes without a spec
    public var needsNumbers: Bool { get }                   // intensity or amount still blank
    public mutating func start(now: Date)                   // once
    public mutating func finish(now: Date)                  // from ready too: the plan's minutes stand in for the clock
    public func value(_ field: Field) -> Double?
    public func label(_ field: Field) -> String             // the measure's label, "Incline", "Easy level" / "Easy pace" / "Easy speed", "Time"
    public func number(_ field: Field) -> String            // "–" when blank
    public func symbol(_ field: Field) -> String?
    public mutating func step(_ field: Field, by steps: Int) // the number shown goes up or down; a blank one begins at the measure's start
    public mutating func type(_ text: String, _ field: Field) -> Bool
    /// What a rating does: logs, or (didn't finish, with the amount still at the target or over it) asks how far and returns nil.
    public mutating func rate(_ rating: SetRating) -> Logged?
    /// After `howFar`: logs as didn't finish with the amount as it stands.
    public func logHowFar() -> Logged
    public struct Logged: Hashable, Sendable { public var minutes: Int; public var result: CardioResult; public var from: Date; public var to: Date }
}
// SessionDraft gains  public var cardio: CardioDraft?   cleared by `prepare` when the set changes
// LiveSession.swap on a conditioning item: the new piece's `CardioProgression.plan` in the same slice and window, one new LiveSet
```

- Prefill: the target's numbers and setting. A blank baseline's rounds come from the target; everything else blank shows "–". Incline steps by 1%, 0...30, from 5; an easy interval uses the intensity's scale.
- `howFar` prefills the amount with the clock's share of the target's minutes, rounded, between one step and one step under the target.
- `from`/`to` are the clock's start and Done, so heart rate and the minutes stop when the piece did, not when the numbers were confirmed. Corrected minutes move neither.
- `ItemOptions.swap` is true for a conditioning item that isn't done. `SwapOptions` searches conditioning entries for one; `SwapReason` says "Steady · Bike" or "Intervals · Rower" in place of "Same movement".
- `NextTime.items` looks for the session's cardio too. One lesson per finished piece with numbers that counts and whose next item has a `.progress` target, existing kinds: `up` "StairMaster: level 8 until 130 floors next time", detail "120 floors today, just right" ("felt easy" for green; a baseline: "Today's level 8 and 94 floors set your start"); `held` "StairMaster: level 8 until 120 floors again next time", detail "90 floors today"; `down` the `up` title, detail "Short of it twice, so a little less". It ranks after the main lifts' loads and a working weight found, and always keeps one of the four places.
- Export: a `cardio` table after `sets`: `session_id, session_start, exercise_id, exercise, minutes, intensity, intensity_unit, amount, amount_unit, incline_pct, easy_interval, rating, target_intensity, target_amount, counted, avg_hr`. Units are the stored ones, spelled `level, km/h, s/500m, s/km, skips/min, floors, m, rounds`. `counted` is empty without numbers. Every piece has a row, with or without numbers.
- `SampleLifter` logs its cardio with numbers: the baseline at the measure's `start` intensity and a plausible amount for the minutes, then the target met and rated just right.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func theNumbersStartAtTheTarget()               // 8 and 120; rate(.orange) → numbers 8/120, seconds from the clock, rating orange
@Test func aBaselineStartsBlank()                     // "–" twice, needsNumbers; first step of level → 6, next → 7; rating without numbers logs numbers nil
@Test func aMissAsksHowFar()                          // Review Focus 2: 120 asked (15 min), clock 9 min, rate(.red) → nil, stage .howFar, amount 70; logHowFar → red, 70
@Test func aMissAlreadyCorrectedLogsStraightAway()    // amount stepped to 90, rate(.red) → logged with 90
@Test func theTimeCanBePutRight()                     // Review Focus 1: clock 47 min, minutes typed 15 → minutes 15, seconds 900, `to` still the clock's
@Test func doneWithoutTheClock()                      // finish from ready → the plan's minutes
@Test func aPieceFromBeforeThisVersionCanBeLoggedWithNumbers() // plan.target nil → a baseline draft
@Test func swappingAsksTheOtherMachinesTarget()       // StairMaster → Bike with bike logs → the bike's .progress target in the same slice; a never-used rower → .baseline; kept after encode/decode
@Test func aLoggedPieceOffersNoSwap()
@Test func theSummarySaysWhatsNext()                  // each of the four lessons' words, and one is kept when four lift lessons rank above it
@Test func theExportHasTheNumbers()                   // header and one full row, one number-less row
@Test func theSampleLiftersCardioProgresses()         // over the sample's weeks the last StairMaster piece has numbers and is past the first
```

- [ ] **Step 2–4:** Fail, implement, `Scripts/build.sh test LiftEngine` passes, `Scripts/build.sh ios` builds clean.
- [ ] **Step 5:** Commit: "Enter a cardio piece's numbers, swap its machine, and say what's next".

---

### Task 6: The iPhone, iPad, Mac and Vision Pro

**Files:**
- Create: `Apps/LiftTrack/iOS/Session/CardioControls.swift`
- Modify: `Session/SetLogger.swift` (hand `.conditioning` to the new view, delete `conditioningControls`), `SessionScreen.swift`, `SessionFocus.swift`, `SessionTape.swift`, `Progress/ProgressTab.swift` (a finished session), `Program/*` and `Plan/PlanView.swift` where a row split off a zone, `App/LiftTrackApp.swift` (or where `-sessionAt` is read) and `SampleLifter`'s stages for `cardio`
- Test: `Apps/LiftTrack/Tests/CardioTests.swift`, `Tests/Support/TestApp.swift`

**Interfaces — Consumes:** `CardioDraft` through `SessionDraft.cardio`, `ConditioningPlan.summary`, `ConditioningLog.summary`, `CardioText`.

Follow `HeatControls` and use the `swiftui-pro` skill. What it shows, by stage:
- **ready:** the target's sentence, heart rate with no aim, Start (primary), Done (secondary; goes to confirming).
- **running:** the sentence, the clock, heart rate with no aim, Done (primary).
- **confirming:** "How did it go?"; the intensity and the amount as two large `Stepperish` controls side by side, tappable to type; the setting and the time as one quieter row each with − and +; the three ratings. With a number blank, one line: "Read both off the machine: next time builds on them."
- **howFar:** "How far did you get?", the amount alone, and Log.

Identifiers: `cardio.target`, `logger.startTimer`, `logger.done` (kept), `cardio.intensity`, `cardio.amount`, `cardio.setting`, `cardio.time`, `cardio.ratingEasy`, `cardio.ratingJustRight`, `cardio.ratingMissed`, `cardio.logHowFar`. Keys as in `HeatControls` (Return, 1, 2, 3). Labels read the number with its unit ("Level, 8"). The draft lives in the session's `SessionDraft`, not the view's `@State`, so opening another exercise's sheet doesn't lose the clock.

A done piece reads "Done: level 8 · 120 floors · 15 min · avg 142 bpm" on the session's pages; the finished session in Progress adds the rating. `-sessionAt cardio` puts the session in front of its cardio piece.

- [ ] **Step 1: Write the failing test** (`CardioTests`): through `AppModel` over the in-memory store: a seeded 60-minute program whose cardio was logged once without numbers; start → the item's target is `.baseline`; log level 7 and 80 floors, just right; finish; `model.plan()` for the next session with cardio asks `.progress`, above 80 floors or a level up; the export's `cardio` table has the row. A second test logs `rate(.red)` through `logHowFar`.
- [ ] **Step 2:** `Scripts/build.sh unit lift` — the new tests fail. **Step 3:** Implement.
- [ ] **Step 4:** `Scripts/build.sh unit lift`, then `ios`, `mac lift`, `vision lift` — pass, no warnings; `Scripts/build.sh lint` clean. Look at each stage on the iPhone with the `run-app` skill (`-seedSampleData -startSession -sessionAt cardio`), at the largest text size too, and fix what's clipped.
- [ ] **Step 5:** Commit: "Log a cardio piece's level, amount and how it went".

---

### Task 7: The Watch

**Files:**
- Modify: `Apps/LiftTrack/Watch/Views/ConditioningView.swift`, `Model/WatchModel.swift` (`finishConditioning`, `swaps`, `nextAlarm`), `Model/SampleSession.swift`, `Views/ExerciseListView.swift`, `Views/FinishView.swift` if it words cardio
- Create: `Apps/LiftTrack/Watch/Views/CardioConfirmView.swift`
- Test: the Watch model's tests where they exist (`grep -rln WatchModel Apps/LiftTrack/Tests Apps/LiftTrack/WatchTests`)

**Interfaces — Consumes:** `CardioDraft`, `SessionChange.logConditioning(…, result:)`.

- Running: the target's sentence, the elapsed time, an interval's work or easy phase (kept), heart rate and its zone as information. "Pick it up", "Ease off", "In the zone" and "Target 128–152 bpm" go. "of 15 min" and its bar stay only where the piece is timed (a steady baseline or held piece, and intervals); a target in floors or distance says neither, since the machine does.
- The haptic at the planned minutes stays for timed pieces and intervals; a piece that runs until an amount has none.
- Done → `CardioConfirmView`: intensity and amount with − and +, the crown turning whichever is selected; the setting and the time below; the three ratings; `howFar` as on the phone. Done stops the clock and the heart rate's window.
- The draft lives in `WatchModel`, dropped when the item is logged from the phone.
- `-sampleScreen conditioning` shows a StairMaster target; add `-sampleScreen cardioConfirm`.
- Cardio items can be swapped, as strength ones are.

- [ ] **Step 1:** Where the Watch model has tests, write one: finishing with the draft's numbers sends `.logConditioning` with `result`. Otherwise the decisions stay in `CardioDraft` (Task 5) and this step only records that.
- [ ] **Step 2:** Implement. **Step 3:** `Scripts/build.sh watch` — no warnings; look at both sample screens on the smallest and largest Watch; nothing clipped.
- [ ] **Step 4:** Commit: "Confirm a cardio piece on the Watch".

---

### Task 8: Android

**Files:**
- Modify: `Android/bridge/Sources/LiftCore/SessionContract.swift`, `LiftApp+Session.swift`, `LiveSessionScreen.swift`, `SampleData.swift`; `Android/bridge/Tests/LiftCoreTests/{ContractTests,LiveSessionToolsTests}.swift`; `Android/bridge/Contract/live-session-*.json` (by `UPDATE_CONTRACT=1 Scripts/build.sh android-bridge-test`); `Android/lift/shared/.../SessionContract.kt`, `Android/lift/app/.../session/SetLogger.kt`, `FocusedExercise.kt`, `strings.xml`, and their tests
- Modify: `docs/android.md`

**Interfaces — Consumes:** `CardioDraft` in `SessionDraft.cardio` (rules stay in Swift; Kotlin only draws).

Contract: `ConditioningView` gains `stage: String`, `fields: [CardioFieldView]` (`field, label, number, symbol?`), `needsNumbers: Bool`; `ConditioningDoneView` gains `summary: String`. Requests: `conditioningStart` (as now), `conditioningDone` (now moves to confirming), and `cardioStep` (`field`, `step`), `cardioType` (`field`, `text`, refused → `typedInvalid`), `cardioRate` (`rating`), `cardioLog` (howFar). `SessionRequest` gains `field: String?`. The screen follows the heat controls' layout and the iPhone's words; `-sessionAt cardio` works.

- [ ] **Step 1: Write the failing tests** in `LiveSessionToolsTests`: `conditioningDone` confirms first; step, type (good and refused) and rate log the numbers; a miss asks how far; a baseline shows "–" and logs numbers when stepped; a set that isn't in front changes nothing. Kotlin: `ContractTest` reads the new golden files; `LiveTextTest` the done line.
- [ ] **Step 2:** `Scripts/build.sh android-bridge-test` — fails. **Step 3:** Implement both sides and regenerate the golden files.
- [ ] **Step 4:** `Scripts/build.sh android-bridge-test`, `android-test LiftEngine`, `android-build`, `android-lint` — pass; `android-shot` of the ready and confirming stages, at `FONT_SCALE=2` too.
- [ ] **Step 5:** Commit: "Show and log cardio's numbers on Android".

---

### Task 9: Look at it, write it down, open the pull request

- [ ] **Step 1:** On this checkout's own simulators and this Mac, by UDID: a cardio piece ready, running, confirming, how far, done, the summary's line and the finished session, on the iPhone, the iPad (scoreboard), the Mac, Vision Pro, the Watch and Android, light and dark. Fix what's wrong.
- [ ] **Step 2:** Docs: `docs/lift.md` (the progression's rules, logging, `-sessionAt cardio`, the Watch's sample screens, the export), `docs/package-tests.md`, `agent-docs/decisions.md` (every call this plan and its tasks made, with what each costs if wrong), `agent-docs/verification.md` (what was looked at), `CHANGELOG.md` (Unreleased, in the person's words), `docs/images/` if a shown screen changed.
- [ ] **Step 3:** Merge `origin/main` if it moved. Then `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test`; `unit lift`, `unit lift ipad`; `ios`, `watch`, `mac lift`, `vision lift`, `macro` (the shared package changed); `android-bridge-test`, `android-build`, `android-lint`. All pass, no warnings.
- [ ] **Step 4:** A review of the whole branch, fixes, push, and a pull request that says what changed, what was checked and what wasn't.
