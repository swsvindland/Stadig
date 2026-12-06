# Stadig Lift: Rest-pause and Drop Sets, and Supersets Off Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** In the hard weeks of a block, Stadig Lift can end a safe-to-fail accessory in a rest-pause or drop set (planned, shown, logged and counted on every device). A setting stops Lift pairing lifts as supersets.

**Architecture:**
- **A styled set is one saved set with its parts.**
  - `LoggedSet` and `SetPrescription` (SystemCore) gain two optional fields, `style` and `parts`. The set's own `loadKg`, `reps` and `rating` stay the first set's, so strength code never sees a burst or a drop.
  - Older builds ignore the new fields.
- **`SetStyles` (LiftEngine) is a pure rule.** Each day it decides which slots get a style and works out the parts. The planner, the live session and the Plan screens all call it.
- **The supersets setting gates the pairing in three places:** the generator's time fit, the planner, and the Plan screens. A new `PlanDrift` case asks for a replan.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI, Swift Testing, the local packages `SystemCore`, `LiftEngine` and `ExerciseLibrary`. Apple frameworks only.

**Spec:** `docs/superpowers/specs/2026-12-05-lift-rest-pause-drop-sets-design.md`. Read it before any task. It decides the behaviour; this plan decides names, files and tests.

**Where it runs:**
- **Package tests** (`Scripts/build.sh test SystemCore|LiftEngine`) need macOS.
- **App builds and app unit tests** run on this Mac (`Scripts/build.sh …`). They use this checkout's own simulators.
- **Branch:** `claude/gracious-kalam-f1180b`, in this worktree. Its index is its own, so `git add <your files>` is safe. Never use `git add -A` or a bare `git stash`. Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Global Constraints

- **The styles are called rest-pause and drop set, and nothing else,** in code, comments, tests, docs, commit messages, the branch and the PR. No other fitness brand's name, or the name of a coach's method, appears anywhere (CLAUDE.md).
- Swift 6 language mode, strict concurrency. App targets default to `@MainActor`; packages are nonisolated.
- No third-party code. Never edit `*.xcodeproj`, schemes or `*.xctestplan`; new files in app folders need nothing.
- `Scripts/build.sh lint` clean, zero warnings (`STRICT=1 Scripts/build.sh test <Package>`).
- **Synced and saved records gain only optional fields.** `SetKind` gets no new case. `LoggedSet`, `SetPrescription` and `LiftSettings` read records saved before this change, and an unknown style value reads as none. Nothing in the shared container changes, so there's no schema bump.
- **Only the first set counts for strength.** Strength estimates, progression, trust calibration, finding a weight and the session lessons read the set's own `loadKg`/`reps`/`rating` and nothing else. Never parts.
- **Copy, verbatim:**
  - Style labels: "Rest-pause", "Drop set". In a sentence: "rest-pause", "a drop set".
  - Settings toggles: "Supersets on short days" and "Rest-pause and drop sets".
  - Settings footer lines: "Short sessions pair two lifts to save time; off, they're done one after the other." and "In the hard weeks, an accessory on a machine, cable or dumbbells can end in a rest-pause or drop set: the same work in less time."
  - Replan reason: "Your 30-minute days pair lifts as supersets, and supersets are now off." The number is the block's minutes.
  - The Why?: "Week 4: rest-pause in place of the last two sets, the same work in a minute less."
  - Plan line: "1 × 12, then rest-pause" / "1 × 12, then a drop set".
  - Menu item: "Straight sets instead".
  - A drop's guessed reps: "about 8".
- **Numbers the spec pins:**
  - Hard week: `Progression.targetRIR` ≤ 1.5.
  - Bursts: a third of the first set's target reps, rounded, at least 2. Three are planned and at most four logged. Each takes reps × 3 s + 15 s.
  - Drops: two, each the makeable load nearest 75% of the one before, always at least one step lighter. Each takes reps × 3 s + 10 s.
  - Cap: `FailurePolicy.capPerSession` less the rep-outs already placed. The latest qualifying slots in the session get the styles.
- Interactive views get `accessibilityIdentifier("screen.element")` and readable labels. Screens use `Components/Stadig.swift` (the same file in both apps).
- Dates are passed in; tests use fixed dates (`Fixture.start` in LiftEngine tests).
- Comments say why, in the code's plain voice.

## Review Focus

1. **A Watch a version behind logs a styled set.** Its change has no parts, so the phone logs the first set alone. It counts once and isn't lost. A later correction from the phone with parts works. Covered by Task 5 `olderWatchLogsTheFirstSetAlone`.
2. **The person types a top weight lighter than the planned first drop** (30 kg where the drops were 35 and 25). The drops are worked out again below it, and never come out the same or heavier. Covered by Task 2 `dropsFollowATypedWeight` and Task 8 `draftDropsFollowTheWeight`.
3. **The first set is rated Missed and no bursts or drops are logged.** The set counts once, costs one set's fatigue, and reads "45 kg × 9" with no trailing parts. Covered by Task 1 `emptyPartsCountOnce` and Task 8 `missedWithNoPartsReadsAsOneSet`.
4. **A styled set is swapped mid-exercise to a lift that isn't safe to fail** (a cable curl to a barbell bench press). It becomes two straight sets, so the work isn't cut in half. Covered by Task 5 `swapToAnUnsafeLiftGivesStraightSets`.
5. **A gym in pounds.** Drop weights are loads the gym can make in its own steps (5-lb dumbbells, the stack), never a kilogram figure rounded wrong. Covered by Task 2 `dropsInAPoundGymAreMakeable`.

---

### Task 1: SystemCore: styles and parts in the set records

**Files:**
- Create: `Packages/SystemCore/Sources/SystemCore/Training/SetStyle.swift`
- Modify: `Packages/SystemCore/Sources/SystemCore/Training/Sets.swift` (`LoggedSet` :85-128)
- Modify: `Packages/SystemCore/Sources/SystemCore/Strength/Progression.swift` (`SetPrescription` :18-37)
- Modify: `Packages/SystemCore/Sources/SystemCore/Fatigue/FatigueBudget.swift` (`cost(of:exercise:)` :95-110)
- Create: `Packages/SystemCore/Tests/SystemCoreTests/SetStyleTests.swift`

**Interfaces:**
- Produces:
  - `public enum SetStyle: String, Codable, Sendable, CaseIterable { case restPause, dropSet }`. `label` gives "Rest-pause" or "Drop set"; `phrase` gives "rest-pause" or "a drop set".
  - `public struct SetPart: Codable, Hashable, Sendable { var loadKg: Double; var reps: Int }`, with `init(loadKg:reps:)`.
  - `LoggedSet.style: SetStyle?` and `LoggedSet.parts: [SetPart]?`. The init gains trailing `style: SetStyle? = nil, parts: [SetPart]? = nil`.
  - `SetPrescription.style: SetStyle?` and `SetPrescription.parts: [SetPart]?`, with the same trailing init parameters.
  - `LoggedSet.volumeSets: Int`:
    - 0 when `!kind.countsAsWork`;
    - 2 when `parts` is non-empty;
    - else 1.
  - `LoggedSet.liftedKg: Double`: `loadKg × reps` plus each part's `loadKg × reps`.
  - `SetPrescription.volumeSets: Int`:
    - 0 for a warm-up;
    - 2 when `style != nil`;
    - else 1.

- [ ] **Step 1: Write the failing tests** in `@Suite("Rest-pause and drop sets in the records") struct SetStyleTests`:

```swift
@Test func aStraightSetEncodesAsBefore() throws {
    let json = try String(decoding: JSONEncoder().encode(LoggedSet(exerciseID: "cable-curl", loadKg: 20, reps: 10)), as: UTF8.self)
    #expect(!json.contains("\"style\"") && !json.contains("\"parts\""))
}
@Test func oldRecordsReadAsStraight() throws {
    // Encode a set, strip nothing: a record from before has neither key.
    let set = try JSONDecoder().decode(LoggedSet.self, from: Data(oldLoggedSetJSON.utf8))
    #expect(set.style == nil && set.parts == nil && set.volumeSets == 1)
    let planned = try JSONDecoder().decode(SetPrescription.self, from: Data(#"{"kind":"working","loadKg":40,"targetReps":10,"targetRIR":1,"stopAtFormBreakdown":false}"#.utf8))
    #expect(planned.style == nil && planned.volumeSets == 1)
}
@Test func anUnknownStyleReadsAsNone() throws {
    // A later build's third style: the set still reads, as its first set and its parts.
    let set = try JSONDecoder().decode(LoggedSet.self, from: Data(loggedSetJSON(style: "\"cluster\"", parts: #"[{"loadKg":40,"reps":3}]"#).utf8))
    #expect(set.style == nil)
    #expect(set.parts == [SetPart(loadKg: 40, reps: 3)])
}
@Test func styledSetsCountTwiceOnceLogged() {
    var set = LoggedSet(exerciseID: "lat-pulldown", loadKg: 60, reps: 12, style: .restPause, parts: [SetPart(loadKg: 60, reps: 4)])
    #expect(set.volumeSets == 2)
    set.kind = .warmup
    #expect(set.volumeSets == 0)
}
@Test func emptyPartsCountOnce() {
    // Missed on the first set, no bursts done: one set.
    let set = LoggedSet(exerciseID: "lat-pulldown", loadKg: 60, reps: 9, rating: .red, style: .restPause, parts: [])
    #expect(set.volumeSets == 1)
    #expect(set.liftedKg == 540)
}
@Test func plannedStyledSetsCountTwo() {
    #expect(SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 0.5, style: .dropSet).volumeSets == 2)
    #expect(SetPrescription(kind: .warmup, loadKg: 20, targetReps: 5, targetRIR: 5).volumeSets == 0)
    #expect(SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 0.5).volumeSets == 1)
}
@Test func liftedCountsEveryPart() {
    let set = LoggedSet(exerciseID: "seated-leg-curl", loadKg: 45, reps: 12, style: .dropSet,
                        parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)])
    #expect(set.liftedKg == 995)
}
@Test func partsCostOneMoreSetToFailure() {
    let first = LoggedSet(exerciseID: "x", loadKg: 45, reps: 12, rating: .orange)
    var styled = first
    styled.style = .dropSet
    styled.parts = [SetPart(loadKg: 35, reps: 8)]
    let toFailure = LoggedSet(exerciseID: "x", loadKg: 45, reps: 12, rating: .red)
    let expected = FatigueBudget.cost(of: first, exercise: traits).systemic + FatigueBudget.cost(of: toFailure, exercise: traits).systemic
    #expect(abs(FatigueBudget.cost(of: styled, exercise: traits).systemic - expected) < 1e-9)
}
```

Write the helpers `oldLoggedSetJSON` and `loggedSetJSON(style:parts:)` in the suite, with every required `LoggedSet` key. Use the `ExerciseTraits` fixture the SystemCore tests already have as `traits` (`SimulatedLifter.swift` has one).

- [ ] **Step 2: Run them to see them fail**

Run: `cd Packages/SystemCore && swift test --filter SetStyleTests`
Expected: compile errors, because `SetStyle`, `SetPart` and `style:` don't exist yet.

- [ ] **Step 3: Add the types and fields, and give `LoggedSet` and `SetPrescription` their own `init(from:)`**
  - The decoder reads every existing key exactly as the synthesized one does: required stays required, optional is `decodeIfPresent`.
  - It reads `parts` with `decodeIfPresent`.
  - It reads `style` so that a value this build doesn't know comes out as nil: decode it as `String?` and map it through `SetStyle(rawValue:)`.
  - Encoding stays synthesized. Optionals are skipped when nil, so a straight set encodes exactly as before.
  - Put a comment on the decoder saying why: older and newer builds read each other's synced sessions.

- [ ] **Step 4: Change `FatigueBudget.cost`**
  - When `set.parts` is non-empty, add the cost of one more set at the same load and reps rated `.red` (a set to failure).
  - Compute it by calling `cost` on that set, so the multipliers stay in one place.

- [ ] **Step 5: Run the suite and the whole package**

Run: `cd Packages/SystemCore && swift test --filter SetStyleTests`, then `STRICT=1 Scripts/build.sh test SystemCore`
Expected: all pass, with no warnings.

- [ ] **Step 6: Commit**

```bash
git add Packages/SystemCore/Sources/SystemCore/Training/SetStyle.swift Packages/SystemCore/Sources/SystemCore/Training/Sets.swift Packages/SystemCore/Sources/SystemCore/Strength/Progression.swift Packages/SystemCore/Sources/SystemCore/Fatigue/FatigueBudget.swift Packages/SystemCore/Tests/SystemCoreTests/SetStyleTests.swift
git commit -m "Give a logged set a style and its parts, counted but never read for strength"
```

---

### Task 2: LiftEngine: the rule, the prescription and the two settings

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/SetStyles.swift`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Records.swift` (`LiftSettings` :10-77)
- Create: `Packages/LiftEngine/Tests/LiftEngineTests/SetStylesTests.swift`

**Interfaces:**
- Consumes: Task 1's `SetStyle`, `SetPart` and `SetPrescription.style`/`parts`.
- Produces (all `public`, in `enum SetStyles`):
  - `static let hardWeekRIR = 1.5`, `plannedBursts = 3`, `maxBursts = 4`.
  - `struct Candidate: Sendable`, holding one strength slot today, with these fields:
    - `slotID: UUID`
    - `block: SessionBlockKind`
    - `role: SlotRole`
    - `exercise: Exercise`
    - `workSets: Int`
    - `hasHistory: Bool`
    - `loadFactor: Double`
    - `repOut: Bool`
  - `struct Circumstances: Sendable`, holding the day, with these fields:
    - `targetRIR: Double`
    - `experience: TrainingExperience`
    - `settings: LiftSettings`
    - `assessment`, `deload`, `checkIn`, `reentry`, `crunch`, `light: Bool`
    - `repOuts: Int`
  - Both structs get memberwise public inits.
  - `static func style(for exercise: Exercise) -> SetStyle?`: the exercise's half of the rule.
  - `static func plan(_ candidates: [Candidate], _ day: Circumstances) -> [UUID: SetStyle]`. Candidates come in session order; the result is keyed by `slotID`.
  - `static func styled(_ sets: [SetPrescription], style: SetStyle, increments: any LoadIncrements) -> [SetPrescription]`: the last two work sets become one styled set, with its parts.
  - `static func withParts(_ set: SetPrescription, increments: (any LoadIncrements)?) -> SetPrescription`: the parts worked out again from the set's load and target reps. With nil increments, the drops keep their loads and only their reps are worked out again. A drop set with no lighter makeable step becomes rest-pause.
  - `static func burstReps(firstSetReps: Int) -> Int`.
  - `static func dropLoads(from loadKg: Double, increments: any LoadIncrements, count: Int = 2) -> [Double]`.
  - `static func dropGuess(topLoadKg: Double, topReps: Int, dropLoadKg: Double, index: Int) -> Int`.
  - `static func straight(_ sets: [SetPrescription]) -> [SetPrescription]`: each styled set becomes two plain copies, with style and parts nil.
  - `static func seconds(of parts: [SetPart], style: SetStyle) -> Int`.
  - `static func summary(sets: Int, reps: String, style: SetStyle) -> String`, giving `"\(sets - 1) × \(reps), then \(style.phrase)"`.
  - `static func why(style: SetStyle, week: Int, savedSeconds: Int) -> String`.
  - `LiftSettings.supersetsOnShortDays: Bool?` and `LiftSettings.setStyles: Bool?`, both stored. Add init parameters after `mobilityAfterTraining`, defaulting to nil.
  - `LiftSettings.pairsSupersets: Bool { get set }` and `LiftSettings.plansSetStyles: Bool { get set }`. Nil reads as true, the way `offersMobility` does.

- [ ] **Step 1: Write the failing tests** in `@Suite("Rest-pause and drop sets: the rule") struct SetStylesTests`. Build `Candidate`s from `Fixture.catalog.resolve(id)`. The base candidate is `seated-leg-curl`: accessory block and role, 3 work sets, history, `loadFactor` 1, no rep-out. The base `Circumstances` is RIR 0.5, `.intermediate`, `LiftSettings()`, every flag false, 0 rep-outs.

```swift
@Test func styleByExercise() {
    let expected: [String: SetStyle?] = [
        "seated-leg-curl": .dropSet, "cable-curl": .dropSet, "db-lateral-raise": .dropSet,
        "lat-pulldown": .restPause, "leg-press": .restPause, "barbell-curl": .restPause,
        "pull-up": .restPause, "assisted-pull-up": .restPause,
        "barbell-back-squat": nil, "barbell-bench-press": nil, "plank": nil,
    ]
    for (id, style) in expected { #expect(SetStyles.style(for: Fixture.catalog.resolve(id)) == style, "\(id)") }
}
@Test func theBaseDayGetsADropSet() { #expect(SetStyles.plan([base], day) == [base.slotID: .dropSet]) }
@Test(arguments: [
    "novice", "setting off", "week RIR 2", "assessment", "deload", "check-in", "first week back", "crunch", "head cold",
    "main block", "main role", "one set", "no history", "injury ramp", "rep-out",
])
func eachConditionTurnsItOff(_ change: String) { #expect(SetStyles.plan([candidate(change)], circumstances(change)).isEmpty) }
@Test func aHardWeekIsOneAndAHalfOrLess() {
    #expect(!SetStyles.plan([base], with(day, rir: 1.5)).isEmpty)
    let hard: [Int: [Int]] = [3: [2], 4: [2, 3], 5: [3, 4], 6: [3, 4, 5]]
    for (weeks, expected) in hard {
        #expect((0..<weeks).filter { Progression.targetRIR(week: $0, of: weeks) <= SetStyles.hardWeekRIR } == expected)
    }
}
@Test func theCapGoesToTheLatest() {
    let three = [candidate("cable-curl"), candidate("seated-leg-curl"), candidate("db-lateral-raise")]
    #expect(Set(SetStyles.plan(three, day).keys) == Set(three.suffix(2).map(\.slotID)))
    #expect(Set(SetStyles.plan(three, with(day, repOuts: 1)).keys) == [three[2].slotID])
    #expect(SetStyles.plan(three, with(day, repOuts: 2)).isEmpty)
}
@Test func bursts() {
    #expect([12, 8, 6, 5, 10, 15].map { SetStyles.burstReps(firstSetReps: $0) } == [4, 3, 2, 2, 3, 5])
}
@Test func styledTakesTheLastTwoSets() {
    let three = Array(repeating: SetPrescription(kind: .working, loadKg: 40, targetReps: 12, targetRIR: 0.5), count: 3)
    let sets = SetStyles.styled(three, style: .restPause, increments: FixedIncrements(stepKg: 5))
    #expect(sets.count == 2 && sets[0].style == nil && sets[1].style == .restPause)
    #expect(sets[1].parts == Array(repeating: SetPart(loadKg: 40, reps: 4), count: 3))
    #expect(SetStyles.styled(Array(three.prefix(2)), style: .restPause, increments: FixedIncrements(stepKg: 5)).count == 1)
}
@Test func drops() {
    let five = FixedIncrements(stepKg: 5)
    #expect(SetStyles.dropLoads(from: 45, increments: five) == [35, 25])
    #expect(SetStyles.dropLoads(from: 10, increments: five) == [5])
    #expect(SetStyles.dropLoads(from: 5, increments: five).isEmpty)
    #expect(SetStyles.dropLoads(from: 20, increments: FixedIncrements(stepKg: 10)) == [10])  // 15 rounds to 20: one step lighter
}
@Test func dropGuesses() {
    #expect(SetStyles.dropGuess(topLoadKg: 45, topReps: 12, dropLoadKg: 35, index: 0) == 8)
    #expect(SetStyles.dropGuess(topLoadKg: 45, topReps: 12, dropLoadKg: 25, index: 1) == 7)
}
@Test func aDropSetWithNowhereToDropIsRestPause() {
    let set = SetPrescription(kind: .working, loadKg: 5, targetReps: 12, targetRIR: 0.5, style: .dropSet)
    let parted = SetStyles.withParts(set, increments: FixedIncrements(stepKg: 5))
    #expect(parted.style == .restPause && parted.parts?.count == 3)
}
@Test func dropsFollowATypedWeight() {
    let set = SetPrescription(kind: .working, loadKg: 30, targetReps: 12, targetRIR: 0.5, style: .dropSet,
                              parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)])
    #expect(SetStyles.withParts(set, increments: FixedIncrements(stepKg: 5)).parts?.map(\.loadKg) == [25, 20])
}
@Test func dropsInAPoundGymAreMakeable() {
    let exercise = Fixture.catalog.resolve("db-lateral-raise")
    let increments = Gym.preset(.fullGym, unit: .lb).increments(for: exercise)
    let top = increments.round(WeightUnit.lb.toKilograms(30), down: false)
    let loads = SetStyles.dropLoads(from: top, increments: increments)
    #expect(!loads.isEmpty)
    for (before, load) in zip([top] + loads, loads) {
        #expect(load < before)
        #expect(abs(increments.round(load, down: false) - load) < 1e-6)
    }
}
@Test func straightUndoesAStyle() {
    let styled = SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 0.5, style: .dropSet, parts: [SetPart(loadKg: 35, reps: 8)])
    let sets = SetStyles.straight([styled])
    #expect(sets.count == 2 && sets.allSatisfy { $0.style == nil && $0.parts == nil && $0.loadKg == 45 && $0.targetReps == 12 })
}
@Test func partsTime() {
    #expect(SetStyles.seconds(of: [4, 4, 3].map { SetPart(loadKg: 60, reps: $0) }, style: .restPause) == 78)
    #expect(SetStyles.seconds(of: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)], style: .dropSet) == 65)
}
@Test func words() {
    #expect(SetStyles.summary(sets: 2, reps: "12", style: .restPause) == "1 × 12, then rest-pause")
    #expect(SetStyles.summary(sets: 3, reps: "12", style: .dropSet) == "2 × 12, then a drop set")
    #expect(SetStyles.why(style: .restPause, week: 4, savedSeconds: 70) == "Week 4: rest-pause in place of the last two sets, the same work in a minute less.")
    #expect(SetStyles.why(style: .dropSet, week: 3, savedSeconds: 130) == "Week 3: a drop set in place of the last two sets, the same work in 2 minutes less.")
    #expect(SetStyles.why(style: .dropSet, week: 3, savedSeconds: 30) == "Week 3: a drop set in place of the last two sets, the same work in less time.")
}
@Test func settingsDefaultOnAndReadOldRecords() throws {
    #expect(LiftSettings().pairsSupersets && LiftSettings().plansSetStyles)
    let old = try JSONDecoder().decode(LiftSettings.self, from: JSONEncoder().encode(LiftSettings()))
    #expect(old.supersetsOnShortDays == nil && old.pairsSupersets)
    var settings = LiftSettings()
    settings.plansSetStyles = false
    #expect(settings.setStyles == false)
}
```

`candidate(_:)`, `circumstances(_:)` and `with(_:rir:)` / `with(_:repOuts:)` are small helpers in the suite. Each one changes only the named condition: "injury ramp" is `loadFactor` 0.8, and "rep-out" is `repOut` true.

- [ ] **Step 2: Run them to see them fail**

Run: `cd Packages/LiftEngine && swift test --filter SetStylesTests`
Expected: compile errors.

- [ ] **Step 3: Implement `SetStyles`.**
  - **`style(for:)`** returns nil unless all of these hold:
    - `safetyTier == .safeToFail`
    - `!timed`
    - the exercise is strength work
  - It returns `.dropSet` when all of these hold, and `.restPause` otherwise:
    - `!isCompound`
    - `equipment` is `.cable`, `.machine` or `.dumbbell`
    - `loadBasis` is `.external` or `.perHand`
  - **`plan`** returns `[:]` when any of these hold:
    - `!settings.plansSetStyles`
    - the experience is `.novice`
    - any day flag is set
    - `targetRIR > hardWeekRIR`
  - Otherwise `plan` keeps the candidates that pass all of these:
    - `block == .accessory` and `role == .accessory`
    - `!repOut`
    - `workSets >= 2`
    - `hasHistory`
    - `loadFactor >= 1`
    - `style(for:) != nil`
  - It gives the last `capPerSession(experience:assessment: false) - repOuts` of them their style.
  - **`dropLoads`:** each step is `increments.round(previous * 0.75, down: false)`. When that isn't lighter than the previous load, use `increments.step(previous, direction: -1)`. Stop at a load that isn't positive and lighter.
  - **`dropGuess`** is `max(1, round(topReps × (0.5 + 0.6 × (1 − drop/top)) × 0.8^index))`. Put a comment saying why it doesn't use `SetFatigue`. That model is fit to rests of a minute or more; at the ten seconds a drop takes, it says 18 reps after 12 at a 22% lighter weight.
  - **`why`'s time:**
    - under 45 s: "in less time"
    - under 90 s: "in a minute less"
    - else: "in N minutes less", with N rounded.

- [ ] **Step 4: Add the two settings** to `LiftSettings`: stored optionals, the init parameters, and the accessors next to `offersMobility`.

- [ ] **Step 5: Run the suite and the package**

Run: `cd Packages/LiftEngine && swift test --filter SetStylesTests`, then `STRICT=1 Scripts/build.sh test LiftEngine`
Expected: pass, no warnings.

- [ ] **Step 6: Commit** `SetStyles.swift`, `Records.swift` and `SetStylesTests.swift`: "Decide where rest-pause and drop sets go, and work out their parts".

---

### Task 3: Supersets on short days, the setting

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/ProgramGenerator.swift` (`fitTime` pairing :805-815)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/SessionPlanner.swift` (the strength `PlannedItem`'s `supersetGroup:` argument, :309)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Replan.swift` (`PlanDrift`, `Replan.target`, `Replan.drift`)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Records.swift` (a `PlannedDay` extension)
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift:394` (pass the settings to `Replan.target`)
- Create: `Packages/LiftEngine/Tests/LiftEngineTests/SupersetSettingTests.swift`

**Interfaces:**
- Consumes: `LiftSettings.pairsSupersets` (Task 2).
- Produces:
  - `PlanDrift.supersets(minutes: Int)`, with the text "Your \(minutes)-minute days pair lifts as supersets, and supersets are now off.".
  - `Replan.drift(_:block:schedule:phases:settings: LiftSettings)` and `Replan.target(current:block:upcoming:sessions:schedule:phases:settings:today:)`. Both take `settings` as a new required parameter.
  - `PlannedDay.showingSupersets(_ on: Bool) -> PlannedDay`: when `on` is false, it clears every slot's `supersetGroup`.

- [ ] **Step 1: Write the failing tests** in `@Suite("Supersets on short days") struct SupersetSettingTests`. Build planner contexts the way `GymFloorTests.swift:13` does.

```swift
@Test func shortDaysPairByDefault() {
    let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 30)))
    #expect(m.days.contains { $0.strengthSlots.contains { $0.supersetGroup != nil } })
}
@Test func offNeverPairs() {
    var off = LiftSettings(); off.pairsSupersets = false
    let input = Fixture.input(Fixture.profile(minutes: 30), settings: off)
    let m = ProgramGenerator.generate(input)
    #expect(m.days.allSatisfy { $0.strengthSlots.allSatisfy { $0.supersetGroup == nil } })
    let refit = ProgramGenerator.refit(m.days[0], minutes: 30, input: input)
    #expect(refit.strengthSlots.allSatisfy { $0.supersetGroup == nil })
}
@Test func thePlannerUnpairsAStoredPair() throws {
    let paired = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 30)))
    let day = try #require(paired.days.first { $0.strengthSlots.contains { $0.supersetGroup != nil } })
    #expect(SessionPlanner.plan(day, of: paired, on: Fixture.start, context: context(pairs: true)).items.contains { $0.supersetGroup != nil })
    #expect(SessionPlanner.plan(day, of: paired, on: Fixture.start, context: context(pairs: false)).items.allSatisfy { $0.supersetGroup == nil })
}
@Test func replanAsksOnlyWhileOffAndPaired() {
    // paired (30 min) and unpaired (60 min) mesocycles; schedule matching each so no other drift.
    #expect(Replan.drift(paired, block: paired.block, schedule: schedule30, phases: [], settings: off) == [.supersets(minutes: 30)])
    #expect(Replan.drift(paired, block: paired.block, schedule: schedule30, phases: [], settings: LiftSettings()).isEmpty)
    #expect(Replan.drift(unpaired, block: unpaired.block, schedule: schedule60, phases: [], settings: off).isEmpty)
    #expect(PlanDrift.supersets(minutes: 30).text == "Your 30-minute days pair lifts as supersets, and supersets are now off.")
}
@Test func screensCanHideThePairs() throws {
    let day = try #require(paired.days.first { $0.strengthSlots.contains { $0.supersetGroup != nil } })
    #expect(day.showingSupersets(false).strengthSlots.allSatisfy { $0.supersetGroup == nil })
    #expect(day.showingSupersets(true) == day)
}
```

- [ ] **Step 2: Run them to see them fail.** Run `cd Packages/LiftEngine && swift test --filter SupersetSettingTests`. Expected: compile errors.

- [ ] **Step 3: Gate the pairing.**
  - In `fitTime`, pair only when `input.settings.pairsSupersets`.
  - In the planner, pass `supersetGroup: med || !context.settings.pairsSupersets ? nil : slot.supersetGroup`.
  - Add the drift case and its text.
  - `Replan.drift` appends `.supersets(minutes: mesocycle.minutesPerSession)` when the setting is off and any day's strength slot has a `supersetGroup`.
  - `target` passes `settings` through.
  - Update `AppModel.swift:394` to pass `settings: state.settings` (the `LiftState` field).

- [ ] **Step 4: Run the tests, the package and an app build**

Run: `STRICT=1 Scripts/build.sh test LiftEngine`, then `Scripts/build.sh ios`
Expected: everything passes (the existing `ReplanTests` and `SupersetTests` included), and the app builds.

- [ ] **Step 5: Commit** "Let supersets be turned off, and ask to replan blocks that pair lifts".

---

### Task 4: Styles in today's plan

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/SessionPlanner.swift` (`plan`: the strength case :280-313, the under-time note :375-385)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/SessionTimeline.swift` (`estimatedSeconds(of:)` :22-26)
- Create: `Packages/LiftEngine/Tests/LiftEngineTests/SetStylePlanningTests.swift`

**Interfaces:**
- Consumes: `SetStyles.plan`, `styled`, `straight`, `why`, `seconds(of:style:)` (Task 2).
- Produces:
  - Planned items whose last work set may carry `style` and `parts`.
  - `PlannedItem.estimatedSeconds(of:)` counts a styled set's parts.

- [ ] **Step 1: Write the failing tests.**

  **The fixture.** Add a `hardWeek(experience:settings:)` helper in the suite:
  - generate `Fixture.input(Fixture.profile(experience:), settings:)` with `loadingWeeks = 4`;
  - give every strength exercise in the block two `.working` sets 7 days before `Fixture.start`, at 40 kg × 10, rated `.orange`;
  - plan the block's first training day of week 4 (`block.start.adding(weeks: 3)`, or the next training day).

  **The tests:**

```swift
@Test func aHardWeekStylesTheLatestAccessories() throws {
    let plan = hardWeek()
    let styled = plan.items.filter { $0.workSets.contains { $0.style != nil } }
    #expect((1...2).contains(styled.count))
    for item in styled {
        #expect(item.block == .accessory)
        let exercise = Fixture.catalog.resolve(item.exerciseID)
        #expect(item.workSets.last?.style == SetStyles.style(for: exercise))
        #expect(item.workSets.dropLast().allSatisfy { $0.style == nil })
        #expect(item.note?.contains("Week 4: ") == true)
    }
    // No unstyled qualifying accessory comes after a styled one.
}
@Test func noStylesForANoviceOrWithTheSettingOff() {
    #expect(hardWeek(experience: .novice).items.allSatisfy { $0.workSets.allSatisfy { $0.style == nil } })
    var off = LiftSettings(); off.plansSetStyles = false
    #expect(hardWeek(settings: off).items.allSatisfy { $0.workSets.allSatisfy { $0.style == nil } })
}
@Test func weekOneAndADeloadGetNone() { /* plan week 1's day and the deload's: no styles */ }
@Test func stylesShortenTheEstimateButNotTheUnderTimeNote() {
    var off = LiftSettings(); off.plansSetStyles = false
    let on = hardWeek(), straight = hardWeek(settings: off)
    #expect(on.estimatedMinutes < straight.estimatedMinutes)
    let under = { (p: SessionPlan) in p.notes.contains { $0.hasPrefix("About ") } }
    #expect(under(on) == under(straight))
}
@Test func theVolumeStaysTheSame() {
    var off = LiftSettings(); off.plansSetStyles = false
    let count = { (p: SessionPlan) in p.items.flatMap(\.workSets).map(\.volumeSets).reduce(0, +) }
    #expect(count(hardWeek()) == count(hardWeek(settings: off)))
}
```

- [ ] **Step 2: Run them to see them fail.** Run `cd Packages/LiftEngine && swift test --filter SetStylePlanningTests`. Expected: failures, because nothing is styled yet.

- [ ] **Step 3: Apply the rule in `plan`.**
  - After `repOutSlots`, build one `Candidate` per main or accessory slot in `slots`:
    - `workSets` is the same `sets` the loop computes (after the crunch and first-week-back changes). Lift that computation into a small function both use.
    - `hasHistory` is whether `context.history` has the exercise.
    - `loadFactor` is `life.loadFactor(for:)`.
    - `repOut` is `repOutSlots.contains`.
  - The day's `Circumstances` are:
    - `targetRIR` is the non-assessment `rir`;
    - `crunch` is `med`;
    - `deload` is the `deload` after a head cold;
    - `repOuts` is `repOutSlots.count`.
  - For a styled slot:
    - replace `prescription.sets` with `SetStyles.styled(…, increments: gym.increments(for: exercise))` before the warm-ups are built;
    - append `" " + SetStyles.why(style:, week: week + 1, savedSeconds:)` to the item's `note`, where `savedSeconds` is the estimate of `SetStyles.straight(sets)` less that of the styled sets.

- [ ] **Step 4: Teach the time.**
  - `estimatedSeconds(of:)` adds `SetStyles.seconds(of: parts, style:)` to a styled set's work.
  - The under-time note's `plannedSoFar` maps every item's `sets` through `SetStyles.straight`. Put a comment on it: the note blames the recovery budget, not the time a style saved.

- [ ] **Step 5: Run the tests and the package.** Run `STRICT=1 Scripts/build.sh test LiftEngine`. Expected: all pass, `SessionTimelineTests` and `SessionOrderTests` included.

- [ ] **Step 6: Commit** "Plan rest-pause and drop sets in the hard weeks".

---

### Task 5: The live session and the Watch's changes

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/LiveSession.swift`:
  - `adjustOpenSets` :108-138
  - `retarget` :141-153
  - `log` :319-370
  - `edit` :398-411
  - `addSet` :593-606
  - `swap` :610-636
- Modify: `Packages/LiftEngine/Sources/LiftEngine/SessionChange.swift` (`Kind.log`, `apply`)
- Modify: `Apps/LiftTrack/Watch/Model/WatchModel.swift:359`, and every other `.log(` pattern or construction the compiler flags in the apps. Pass `parts: nil` for now; Task 9 passes real parts.
- Create: `Packages/LiftEngine/Tests/LiftEngineTests/SetStyleSessionTests.swift`

**Interfaces:**
- Consumes: Tasks 1 and 2.
- Produces:
  - `LiveSession.log(item:set:reps:loadKg:rating:seconds:heartRatePeak:parts: [SetPart]? = nil, environment:now:)`.
    - The logged set takes `style` from the prescription and `parts` as given.
    - `restBeforeSeconds` has `SetStyles.seconds(of: parts, style:)` taken off, floored at 0.
  - `LiveSession.edit(item:set:reps:loadKg:rating:parts: [SetPart]? = nil, environment:now:)`. Nil keeps the logged parts; a value replaces them, and an empty array means none.
  - `LiveSession.canStraightenSets(item: Int) -> Bool` and `LiveSession.straightSets(item: Int, now: Date = Date())`. The open styled set becomes `SetStyles.straight` of it: two `LiveSet`s, each with `planned` set to its own prescription. Undo is cleared, as `splitSuperset` clears it.
  - `SessionChange.Kind.log(item:set:reps:loadKg:rating:seconds:heartRatePeak:parts: [SetPart]?)`, with `parts` as the last associated value.

- [ ] **Step 1: Write the failing tests** in `@Suite("Rest-pause and drop sets in a session") struct SetStyleSessionTests`.
  - Build a `LiveSession` by hand, the way `SupersetTests.session()` does.
  - Use one `seated-leg-curl` item: a warm-up, a straight set at 45 × 12, and a drop set at 45 × 12 whose parts are `[35×8, 25×7]`.
  - Use a second `lat-pulldown` item with a rest-pause set.
  - Use `FixedIncrements`-like gym steps through `Gym.preset(.fullGym, unit: .kg)`.

```swift
@Test func logsTheStyleAndItsParts() {
    // log the drop set with parts [35×8, 25×6] 200 s after the set before
    #expect(logged.style == .dropSet && logged.parts == [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 6)])
    #expect(logged.restBeforeSeconds == 200 - SetStyles.seconds(of: logged.parts!, style: .dropSet))
}
@Test func undoPutsTheStyledSetBackAsPlanned() { /* log it, undo: open, prescription parts as planned */ }
@Test func editReplacesOrKeepsParts() { /* edit with parts: replaced; edit with nil: kept; edit with []: none */ }
@Test func aRatingBeforeItMovesTheDropsWithTheWeight() {
    // Rate the straight set Missed (.red) at 45 × 9: the drop set's load comes down, keeps .dropSet,
    // and every part is lighter than its new load; replaying (edit the straight set) gives the same.
}
@Test func aShorterRestReworksTheBurstReps() { /* rest-pause: retarget lowers targetReps → bursts = burstReps(new) */ }
@Test func addASetAfterIsStraight() { /* addSet after the drop set: style nil, parts nil */ }
@Test func straightSetsInstead() {
    #expect(live.canStraightenSets(item: 0))
    live.straightSets(item: 0)
    let open = live.items[0].sets.filter(\.isOpen)
    #expect(open.count == 2 && open.allSatisfy { $0.prescription.style == nil && $0.prescription.targetReps == 12 })
    #expect(!live.canStraightenSets(item: 0) && live.undoableSet == nil)
}
@Test func swapKeepsTheStyleWhereItCan() { /* swap seated-leg-curl → cable-curl (with history): the open styled set stays .dropSet */ }
@Test func swapToAnUnsafeLiftGivesStraightSets() {
    // swap the cable curl's item to barbell-bench-press: open work sets == 2 straight sets (count kept), no style.
}
@Test func theWatchSendsParts() {
    // MirroredSession.make(.log(..., parts: [...])) then phone LiveSession.take(change): phone's logged parts match.
}
@Test func olderWatchLogsTheFirstSetAlone() throws {
    // A change encoded without the "parts" key (strip it from the JSON) decodes, and taken logs parts nil:
    // volumeSets == 1. A later phone edit with parts makes it 2.
}
@Test func aStyledSessionRoundTrips() throws { /* encode/decode LiveSession with a styled set: equal */ }
```

- [ ] **Step 2: Run them to see them fail.** Run `cd Packages/LiftEngine && swift test --filter SetStyleSessionTests`. Expected: compile errors.

- [ ] **Step 3: Implement the session changes.**
  - **`adjustOpenSets`:** for each later set, set `set.style = sets[later].prescription.style`. Then, when there's a style, use `set = SetStyles.withParts(set, increments: environment.increments(for: exercise))`. This also clears a style that the `next` set's copy carried onto a later straight set. A rep-out keeps its kind as now.
  - **`retarget`:** after lowering `targetReps`, apply `SetStyles.withParts(_, increments: nil)` to any styled set it changes.
  - **`addSet`:** clears `style` and `parts` on the copied prescription.
  - **`swap`:**
    - Count open work sets by `volumeSets`, so an open styled set counts as 2.
    - When an open set was styled, `SetStyles.style(for: exercise)` isn't nil, the new prescription has ≥ 2 work sets, and the new exercise has history, apply `SetStyles.styled` to the new sets.
  - **`straightSets` and `canStraightenSets`:** as in Interfaces.
  - **`SessionChange`:** add `parts` to `.log` and pass it to `log` and `edit` in `apply`.

- [ ] **Step 4: Fix the call sites** the compiler shows in `Apps/LiftTrack` (the Watch's `perform(.log(…))` and any `case .log(` patterns). Then build.

Run: `STRICT=1 Scripts/build.sh test LiftEngine`, `Scripts/build.sh ios`, then `Scripts/build.sh watch`
Expected: the tests pass, including the existing `SavedSessionTests`, `SharedSessionTests` and `UndoTests`, and both apps build.

- [ ] **Step 5: Commit** "Log a rest-pause or drop set as one set with its parts, on the phone and the Watch".

---

### Task 6: Counting, the export, and the rule for the Plan screens

**Files:**
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Records.swift` (`SessionRecord` :482-485)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/PhoneScreens.swift` (`SessionTally` :74, `liftedKg` :89)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/HistoryTable.swift:57`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Analysis.swift:579-582`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/Export.swift` (the `sets` table and `work_sets`)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/ProgramLedger.swift` (the `.next` cell :99, `doneCell` :123)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/ProgramLayout.swift` (`WeekSets`, `setsByWeek`)
- Modify: `Packages/LiftEngine/Sources/LiftEngine/SetStyles.swift`
- Create: `Packages/LiftEngine/Tests/LiftEngineTests/SetStyleCountingTests.swift`

**Interfaces:**
- Consumes: Tasks 1, 2 and 5.
- Produces:
  - `SessionRecord.workSetCount: Int`: the sum of `volumeSets`.
  - `SessionRecord.liftedKg`: the sum of `LoggedSet.liftedKg` over the work sets.
  - `SessionTally.sets`, `HistoryTable`'s `workSets`, `Analysis`'s `"sets"` metric and the export's `work_sets` all use `workSetCount`. `"volumeKg"` uses `liftedKg`.
  - The export's `sets` table gains `style` (the raw value, or empty) and `parts` as its last two columns:
    - rest-pause parts read like `4+4+3`;
    - drop-set parts read like `35x8;25x7`, in kg like `load_kg`.
  - `ProgramLayout.LedgerCell.style: SetStyle?`:
    - a done cell takes the style of a logged set that has parts;
    - a next cell takes the plan's;
    - a planned cell takes the rule's (below).
  - Ledger `sets` counts use `volumeSets`.
  - `ProgramLayout.WeekSets.style: SetStyle?`, and `setsByWeek(_:block:styles: [Int: SetStyle] = [:])`, keyed by the loading week's index.
  - `ProgramLayout.styleLine(_ weeks: [WeekSets], reps: String) -> String?`. It's nil without a styled week. It joins runs of consecutive styled weeks with the same sets, for example "Weeks 3–4: 2 × 12, then a drop set" or "Week 4: 1 × 12, then rest-pause".
  - `SetStyles.byWeek(_ day: PlannedDay, of mesocycle: Mesocycle, catalog: ExerciseCatalog, experience: TrainingExperience, settings: LiftSettings, history: [String: [LoggedSet]]) -> [UUID: [Int: SetStyle]]`.
    - It runs `plan` for each loading week, with that week's `targetRIR` and no circumstances (no rep-outs, no life modes), over the day's main and accessory slots and their planned exercises.
    - It's the slot id, then the week index, then the style.

- [ ] **Step 1: Write the failing tests.**

```swift
@Test func aStyledSetCountsTwoEverywhere() {
    // a SessionRecord with one straight set and one drop set with parts: workSetCount 3, liftedKg includes parts,
    // SessionTally.sets 3, HistoryTable row workSets 3, Analysis metric "sets" 3.
}
@Test func theExportCarriesStyleAndParts() {
    // header ends with ["style", "parts"]; the drop set's row ends ["dropSet", "35x8;25x7"]; a rest-pause row "restPause", "4+4+3"; straight "", "".
}
@Test func theLedgerCountsAndMarksIt() { /* done cell sets 2 for one styled set; style .dropSet */ }
@Test func byWeekMatchesThePlanner() {
    // For the hardWeek fixture (Task 4's helper, moved to a shared test helper), byWeek's week-3 styles
    // equal the styles the planner gives that day.
}
@Test func styleLines() {
    #expect(ProgramLayout.styleLine(weeks(styled: [2, 3], sets: 3), reps: "12") == "Weeks 3–4: 2 × 12, then a drop set")
    #expect(ProgramLayout.styleLine(weeks(styled: [3], sets: 2, style: .restPause), reps: "12") == "Week 4: 1 × 12, then rest-pause")
    #expect(ProgramLayout.styleLine(weeks(styled: [], sets: 3), reps: "12") == nil)
}
@Test func stylesLeaveStrengthAlone() throws {
    // A simulated lifter through a four-week block, run twice from the same start: every set as prescribed,
    // rated Just right, styled sets logged with their planned parts (run A) or with none (run B), each run's
    // history fed back into the next day's planning. Then, for every exercise:
    //   - StrengthEstimator.current is equal in A and B;
    //   - Calibration.observations of every session are equal;
    //   - every planned work set's load and reps in weeks 1–4 is equal.
    // And A logged at least one styled set with parts, so the test isn't vacuous.
}
```

- [ ] **Step 2: Run them to see them fail.** Run `cd Packages/LiftEngine && swift test --filter SetStyleCountingTests`.

- [ ] **Step 3: Implement the counts, the export columns, the ledger, `WeekSets.style`, `styleLine` and `byWeek`.** Move Task 4's `hardWeek` fixture into a shared test helper file, so Tasks 4 and 6 use one copy.

- [ ] **Step 4: Run the package**

Run: `STRICT=1 Scripts/build.sh test LiftEngine`, then `Scripts/build.sh ios`
Expected: pass, including `PhoneScreensTests`, `DesktopScreensTests` and `AnalysisTests`, and the app builds.

- [ ] **Step 5: Commit** "Count a rest-pause or drop set as two sets, and export its parts".

---

### Task 7: The app: settings, Plan screens and pairs

**Files:**
- Modify: `Apps/LiftTrack/iOS/Settings/SettingsView.swift` (`TrainingSections` :129-160)
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift`: a `slotStyles(for day: PlannedDay, of mesocycle: Mesocycle) -> [UUID: [Int: SetStyle]]` that calls `SetStyles.byWeek` with the model's catalog, profile experience, settings and history
- Modify: `Apps/LiftTrack/iOS/Program/ProgramRows.swift` (the letters :43-70, the sets line :75)
- Modify: `Apps/LiftTrack/iOS/Program/DeskInspector.swift` (:39 `WeekSetsRow`, :123 partners, :251 pill)
- Modify: `Apps/LiftTrack/iOS/Program/ProgramDesk.swift` (the ledger cell)
- Modify: `Apps/LiftTrack/iOS/Plan/PlanView.swift` (:531, :697)
- Modify: `Apps/LiftTrack/iOS/Today/TodayView.swift` (the session list)
- Modify: `Apps/LiftTrack/Tests/Support/TestApp.swift`
- Modify: `Apps/LiftTrack/Tests/PlanningTests.swift`

**Interfaces:**
- Consumes:
  - `LiftSettings.pairsSupersets` and `plansSetStyles`
  - `PlannedDay.showingSupersets`
  - `SetStyles.byWeek`
  - `ProgramLayout.setsByWeek(_:block:styles:)` and `styleLine`
  - `SetStyles.summary`
- Produces: `TestApp.hardWeek() -> AppModel`, an onboarded model with these:
  - a `.standard` block that started 21 days ago, with `loadingWeeks = 4`, so today is week 4;
  - the assessment blocks deleted;
  - a saved `SessionRecord` 7 days ago with two Just-right working sets for every strength exercise in the block.

- [ ] **Step 1: Write the failing app tests** in `PlanningTests.swift`:

```swift
@Test("Rest-pause and drop sets off plans straight sets")
func setStylesSettingReachesThePlanner() throws {
    let model = TestApp().hardWeek()
    #expect(try #require(model.plan()).items.contains { $0.workSets.contains { $0.style != nil } })
    var settings = model.settings; settings.plansSetStyles = false; model.save(settings: settings)
    #expect(try #require(model.plan()).items.allSatisfy { $0.workSets.allSatisfy { $0.style == nil } })
}
@Test("Supersets off unpairs today and asks to replan a block that pairs")
func supersetsOff() throws {
    // hardWeek on a 30-minute schedule (profile schedule 30 before generating): plan() pairs;
    // settings.pairsSupersets = false: plan() has no supersetGroup, replanFound?.drift contains .supersets(minutes: 30);
    // back on: no .supersets drift.
}
@Test("The Plan screens show the weeks a slot is styled")
func planScreensShowTheStyle() throws {
    // for a day of the hardWeek block, slotStyles has a styled slot in week index 3, and
    // ProgramLayout.styleLine(setsByWeek(slot, block:, styles:), reps:) starts with "Week".
}
```

- [ ] **Step 2: Run them to see them fail.** Run `ONLY=PlanningTests Scripts/build.sh unit lift`. Expected: compile errors.

- [ ] **Step 3: Build the screens.**
  - **Settings:** right under the Training section, a section with no header holding `toggle("Supersets on short days", \.pairsSupersets)` and `toggle("Rest-pause and drop sets", \.plansSetStyles)`. Its footer has the two lines from Global Constraints, one paragraph each.
  - **ProgramRows and DeskInspector:**
    - Draw `day.showingSupersets(model.settings.pairsSupersets)`, so neither the letters, the partners nor the Superset pill show while the setting is off.
    - Under a slot's sets, show `styleLine` (secondary text, `Ink.text2`).
  - **The ProgramDesk ledger:** marks a cell with a style with a small "Pause" or "Drop" tag, using the cell's existing type; the cell's own accessibility label names the style.
  - **PlanView's day cards and pages:** show the `styleLine` under the slot.
  - **TodayView's session list:** shows `SetStyles.summary(sets:reps:style:)` for an item with a styled set. `sets` is the item's `workSets.map(\.volumeSets)` sum.
  - Each new line gets an `accessibilityIdentifier`: `plan.styleLine`, `program.styleLine` and `today.styleLine`.

- [ ] **Step 4: Run the app tests and the builds**

Run:
- `Scripts/build.sh unit lift`
- `Scripts/build.sh mac lift`
- `Scripts/build.sh vision lift`

Expected: tests pass, and the app builds for each.

- [ ] **Step 5: Commit** "Settings for supersets and set styles, and the styles on the Plan screens".

---

### Task 8: The app: logging on the iPhone, the iPad, the Mac and the floor

**Files:**
- Modify: `Apps/LiftTrack/iOS/Components/Format.swift` (`set` :36, `logged` :42)
- Modify: `Apps/LiftTrack/iOS/Session/SetDraft.swift`
- Modify: `Apps/LiftTrack/iOS/Session/SetLogger.swift` (the dock, and `EditSetSheet` :535-600)
- Modify: `Apps/LiftTrack/iOS/Session/ScoreboardSet.swift`
- Modify: `Apps/LiftTrack/iOS/Session/SessionFocus.swift` (the Mac's session pane, :194 eyebrow, :313 menu)
- Modify: `Apps/LiftTrack/iOS/Session/FloorScreen.swift`
- Modify: `Apps/LiftTrack/iOS/Session/SessionScreen.swift` (pills :477, :540; menus :263, :453, :565)
- Modify: `Apps/LiftTrack/iOS/Session/SessionTape.swift`
- Modify: `Apps/LiftTrack/iOS/Session/SessionSummaryView.swift` (`plannedSets` :392 by `volumeSets`)
- Modify: `Apps/LiftTrack/iOS/History/HistoryTab.swift`, and the exercise record wherever it lists sets (through `Format.logged`)
- Modify: `Apps/LiftTrack/iOS/App/SampleData.swift` (DEBUG `-sessionAt rest-pause|drop-set`)
- Modify: `Apps/LiftTrack/Tests/Support/TestApp.swift` (`logNext` passes `parts: prescription.parts`)
- Modify: `Apps/LiftTrack/Tests/SessionToolsTests.swift` and `Apps/LiftTrack/Tests/FormatTests.swift`

**Interfaces:**
- Consumes:
  - `LiveSession.log`/`edit` with `parts`
  - `canStraightenSets`/`straightSets`
  - `SetStyles.withParts`, `maxBursts`
  - `SetStyle.label`
- Produces:
  - `SetDraft.parts: [SetPart]` and `SetDraft.partsEdited: Bool`.
    - `prepare` fills `parts` from the prescription.
    - Changing `load` before any part is touched works the parts out again with `SetStyles.withParts(_, increments: model.gym.increments(for: exercise))`.
    - `log` passes `parts` for a styled set (nil otherwise).
  - `Format.logged(_:exercise:unit:)` and `Format.set(_:exercise:unit:)`:
    - a rest-pause reads "180 kg × 12 + 4 + 4 + 3";
    - a drop set reads "45 kg × 12 → 35 × 8 → 25 × 7", with each drop's load a bare number in the gym's unit and "each" only on the first, as now;
    - with no parts, a set reads as now.

- [ ] **Step 1: Write the failing tests.**

```swift
// FormatTests
@Test func styledSetsReadOnOneLine() {
    #expect(Format.logged(restPause, exercise: catalog.resolve("lat-pulldown"), unit: .kg) == "180 kg × 12 + 4 + 4 + 3")
    #expect(Format.logged(drop, exercise: catalog.resolve("seated-leg-curl"), unit: .kg) == "45 kg × 12 → 35 × 8 → 25 × 7")
}
@Test func missedWithNoPartsReadsAsOneSet() {
    #expect(Format.logged(missedNoParts, exercise: catalog.resolve("seated-leg-curl"), unit: .kg) == "45 kg × 9")
}
// SessionToolsTests
@Test("A styled set is logged once, with its parts, and saved")
func loggingAStyledSet() throws { /* hardWeek, start, logNext until the styled set is logged, finish: the record's set has style and parts; SessionTally.sets counts it 2 */ }
@Test("Straight sets instead turns it back into two sets")
func straightSetsInstead() throws { /* model.update { $0.straightSets(item:) }: two open straight sets */ }
@Test("The draft's drops follow the weight")
func draftDropsFollowTheWeight() throws { /* SetDraft on a drop set; load set 10 kg lighter: every part lighter than the load; edit a part, change load again: parts kept */ }
```

- [ ] **Step 2: Run them to see them fail.** Run `ONLY=FormatTests,SessionToolsTests Scripts/build.sh unit lift`. Expected: compile errors.

- [ ] **Step 3: Build the logging surfaces.** The layout follows `docs/design.md`: `.numeral` for the numbers, `Ink` colours and no new accents.
  - **Dock** (`SetLogger`), **scoreboard** (`ScoreboardSet`) and **Mac pane** (`SessionFocus`):
    - Under the weight and reps, a parts row, each part pre-filled.
    - A burst is − and + on its reps. A drop is the same, plus its weight on a tap, the way the main weight is changed.
    - "Add a burst" (up to `maxBursts`) and removing the last burst.
    - A drop's reps read "about 8" until touched.
    - Rating the first set logs it all.
    - Identifiers: `logger.part.<n>`, `logger.addBurst`, `scoreboard.part.<n>` and `focus.part.<n>`.
  - **Floor:** a tap logs with the draft's parts as they stand. Swipes are as now.
  - **Eyebrows and pills:** show "Rest-pause" or "Drop set" where they now say "Rep-out" or "Superset", for an item whose current or open set is styled.
  - **"Straight sets instead"** (`systemImage: "rectangle.split.1x2"`) sits beside each "Do separately" when `canStraightenSets`. Identifier: `session.straightSets`.
  - **`EditSetSheet`** shows and edits the parts, and passes them to `edit`.
  - **The tape, the summary, History and the exercise record** show the one line from `Format.logged`.
  - **`-sessionAt rest-pause|drop-set`** (DEBUG, with `-startSession`): makes today's last accessory a styled set of that style. Swap it to `lat-pulldown` or `seated-leg-curl` first if it doesn't qualify, then `SetStyles.styled`. It skips everything before the styled set.

- [ ] **Step 4: Run the tests and every build**

Run:
- `Scripts/build.sh unit lift`
- `Scripts/build.sh ios`
- `Scripts/build.sh mac lift`
- `Scripts/build.sh vision lift`

Expected: pass, and all build.

- [ ] **Step 5: Commit** "Log rest-pause and drop sets on the iPhone, the iPad, the Mac and the floor".

---

### Task 9: The Watch

**Files:**
- Modify: `Apps/LiftTrack/Watch/Model/WatchModel.swift` (`SetDraft` :28, `log` :356, `SessionSummary` work and planned sets :77)
- Modify: `Apps/LiftTrack/Watch/Views/SetView.swift`, `RatingView.swift` (:49, :155), `SessionView.swift` (:109-113) and `WatchFormat.swift`
- Modify: `Apps/LiftTrack/Watch/Model/SampleSession.swift` (`-sampleScreen rest-pause|drop-set`)

**Interfaces:**
- Consumes: `SessionChange.Kind.log(…, parts:)` and `SetStyles.withParts`.
- Produces:
  - The Watch `SetDraft.parts: [SetPart]?`.
  - `WatchModel.log(item:set:reps:loadKg:rating:seconds:parts:)`.
  - `WatchFormat.styled(_ set: SetPrescription or LoggedSet, unit:) -> String`, giving "180 × 12 +4 +4 +4" or "45 × 12 → 35 → 25", sized by the face.

- [ ] **Step 1: Build it.**
  - **The set face:**
    - It shows the styled line and the eyebrow "Rest-pause" or "Drop set".
    - Tapping a number gives it the crown, the way the weight and reps work now.
    - Double Tap logs as shown, rated Just right, with the parts.
  - **The rating face** is unchanged but passes the draft's parts.
  - **The summary's sets** count `volumeSets`.
  - **The sample screens** `rest-pause` and `drop-set` show a styled set on the face.

- [ ] **Step 2: Build and check**

Run: `Scripts/build.sh watch`
Expected: it builds. Then follow the `run-app` skill for the Watch: launch with `-sampleScreen rest-pause` and with `-sampleScreen drop-set`, and screenshot both faces.

- [ ] **Step 3: Commit** "Log rest-pause and drop sets on the Watch".

---

### Task 10: Docs, rulings and a look in the running app

**Files:**
- Modify: `docs/lift.md`. Cover:
  - the set styles and the rule;
  - logging on each device;
  - the two settings;
  - supersets off;
  - the Replan reason;
  - the DEBUG arguments `-sessionAt rest-pause|drop-set` and the Watch's `-sampleScreen rest-pause|drop-set`.
- Modify: `agent-docs/decisions.md`. Record the spec's "Calls made" and these plan rulings, each with what it costs if wrong:
  1. **The drop-reps guess is a share of the top set's reps, not `SetFatigue`.** Its fatigue model gives 18 reps at ten seconds. If wrong, a guess a few reps off, corrected by a tap.
  2. **A drop set with no lighter step becomes rest-pause.** If wrong, a lifter at the bottom of a stack gets bursts, not straight sets.
  3. **The styled set keeps the week's reps in reserve,** so Straight sets instead restores it exactly. If wrong, the first set is aimed half a rep easier than "about one left" in week 3.
  4. **The strength test compares the same styled set with and without parts,** not with two straight sets. Trust sees one rated set fewer either way. If wrong, the comparison misses a difference from straight sets that no one asked to keep.
  5. **The export's parts are in kg,** like `load_kg`. If wrong, someone reading the CSV in pounds converts.
  6. **A set from an older Watch keeps its style with no parts and counts once.** If wrong, the History line shows one set where two were done.
  7. **Plan rows get a separate line** ("Weeks 3–4: 2 × 12, then a drop set") under the "3·3·4·4 · 2" summary. If wrong, it's one more line of text per styled slot.
  8. **The Plan screens show the rule without the day's circumstances.** Crunch mode, a head cold and rep-outs aren't known ahead, so a planned day can show a style that the day itself drops. If wrong, the plan promises a style the session doesn't give.
  9. **The Replan reason names the block's minutes.** If wrong, it reads "35-minute" where the spec wrote 30.
- Modify: `docs/package-tests.md`. Add the new suites (`SetStyleTests`, `SetStylesTests`, `SupersetSettingTests`, `SetStylePlanningTests`, `SetStyleSessionTests` and `SetStyleCountingTests`), the simulated block among them.
- Modify: `agent-docs/verification.md`. Record what was looked at, below.

- [ ] **Step 1: Look at it running** (the `run-app` skill), with `-seedSampleData -startSession`:
  - `-sessionAt drop-set`: on the iPhone dock, on the floor (`-floorMode`), and on the iPad scoreboard (`-scoreboard`);
  - `-sessionAt rest-pause`: on the Mac (`swift Scripts/window-shot.swift "Stadig Lift" out.png`; quit it after) and on Vision Pro;
  - Settings → Training on the iPhone and the Mac;
  - the Plan's day page.

  Check, and screenshot each, that:
  - the parts row is pre-filled;
  - a drop reads "about";
  - the pill says Rest-pause or Drop set;
  - Straight sets instead is in the menu;
  - the summary line reads as in Task 8.

- [ ] **Step 2: Write the docs** listed above.

- [ ] **Step 3: Run the full checks**

Run:
- `Scripts/build.sh lint`
- `STRICT=1 Scripts/build.sh test SystemCore`
- `STRICT=1 Scripts/build.sh test LiftEngine`
- `Scripts/build.sh unit lift`
- `Scripts/build.sh ios`
- `Scripts/build.sh watch`
- `Scripts/build.sh mac lift`
- `Scripts/build.sh vision lift`

Expected: lint clean, every test passes, every build succeeds with zero warnings. UI tests aren't run: onboarding didn't change, and nothing here gets a UI test.

- [ ] **Step 4: Commit** "Document rest-pause and drop sets, and the supersets setting".
