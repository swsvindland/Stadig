# Stadig Macro: Today as a dashboard, and a Supplements tab — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace Stadig Macro's logger-style Today with a dashboard (the hero, Up next, glance tiles, This week and the rest below), add a Supplements tab that shows only while supplements are on, and give Log's now line one-tap meal chips.

**Architecture:** The rules go in NutritionEngine with package tests: the supplements setting, What fits tonight's gate, and Up next's selection and order. The app model wires them to the store (`AppModel` extensions, with app tests over the in-memory store). The screens are new SwiftUI views in `Apps/MacroTrack/iOS/Today/` and `Supplements/`, built from `Components/Stadig.swift`. The old thread (`TodayLogger` and friends) is deleted last, once nothing uses it.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI, Observation, Swift Testing (unit), XCTest (UI). No third-party code.

**Spec:** [docs/superpowers/specs/2026-12-01-macro-today-dashboard-design.md](../specs/2026-12-01-macro-today-dashboard-design.md). The mockups are on the design canvas, page "Macro Today, options": the boards `TodayPick` (Today), `SupplementsTab` and `TodayWeighIn`. Read the spec before any task. The plan says what's decided; the spec says why.

## Global Constraints

- Work in a worktree (`.claude/worktrees/`). Commit with the `commit` skill: a private index, only the task's own files, never `git add -A`.
- Never edit `*.xcodeproj`, schemes or test plans. New files in app folders and packages need nothing; the targets use synchronized folders.
- Packages are nonisolated; app code is `@MainActor` by default. Pass `now` and a `Calendar` into logic, and never call `Date()` deep inside a rule.
- Screens use `Components/Stadig.swift`: `Ink`, `.numeral`, `Measure`, `Ruler`, `.card()`/`.tightCard()`, `PageHeader`, `CardTitle`, `SectionEyebrow`, `InkButtonStyle` (`.solid` for the one action on a screen, `.ghost` for the rest). No system grouped greys, rings or extra accent colours. Platform differences go through `Platform/Adaptive.swift`.
- Copy, exactly: "Up next", "This week", "This week's food", "Done logging today?", "Weigh in", "Same as yesterday", "Supplements" (the Settings toggle under Tracking, and the tab's title). Today's eyebrow is the one Today has now ("Wed, Nov 11 · Cut, week 1 of 4").
- Tab order on a phone: Today, Log, Supplements (only while supplements are on), Plan, Progress.
- Every interactive view gets `accessibilityIdentifier("screen.element")` and a readable label. Hit areas are at least 44 points. A number and its unit read as one phrase (`Measure`).
- A task is done when `Scripts/build.sh lint` is clean and `STRICT=1` builds are warning-free. Engine tasks also need `STRICT=1 Scripts/build.sh test NutritionEngine` to pass, and app tasks `Scripts/build.sh unit macro` (iPhone). Screen tasks also build with `Scripts/build.sh macro`, `Scripts/build.sh mac macro` and `Scripts/build.sh vision macro`.

## Review Focus

1. **A new device with no stack yet, and the setting never set.** There's no Supplements tab, and nothing is written to the settings. When the stack syncs in, the tab appears and the setting is still unset. The test is in Task 4.
2. **Turning supplements off while on the Supplements tab, or with reminders scheduled.** You land on Today and the reminders are unscheduled. Deleting the last supplement with the setting never set does the same. The tests are in Tasks 4 and 5.
3. **No calorie target** (the assessment, or eating as usual). There's no What fits tonight and no What fits in Up next; the test is in Task 8. The hero keeps saying what's eaten rather than "kcal left", as `TodayLogger`'s header does now, which Task 9 checks by hand.
4. **Just after midnight.** Yesterday's planned dinner isn't offered, and Up next reads only today's plan meals. The test is in Task 8.
5. **Vacation or illness with no reading today, and every optional tracker off.** There's no Weight tile, and with nothing to show the grid isn't there at all. The test is in Task 8.

---

### Task 1: The supplements setting, in the engine

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Records.swift` (`MacroSettings`, beside `tracksMealTiming`)
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Wrist.swift` (`WristToday`'s init, where `due` is worked out, line ~175)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/SupplementDrinkTests.swift`, `WristTests.swift`

**Interfaces:**
- Produces: `MacroSettings.tracksSupplements: Bool?` (init parameter `tracksSupplements: Bool? = nil`), and `MacroSettings.supplements(hasStack: Bool) -> Bool`, which is `tracksSupplements ?? hasStack`. "Has a stack" means at least one supplement that isn't paused.

- [ ] **Step 1: Write the failing tests**

```swift
@Test("supplements follow the stack until they're turned on or off")
func supplementsFollowTheStack() {
    var settings = MacroSettings()
    #expect(settings.supplements(hasStack: true))
    #expect(!settings.supplements(hasStack: false))
    settings.tracksSupplements = false
    #expect(!settings.supplements(hasStack: true))
    settings.tracksSupplements = true
    #expect(settings.supplements(hasStack: false))
}

@Test("settings saved before the setting existed read as never set")
func olderSettingsDecode() throws {
    var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(MacroSettings())) as! [String: Any]
    json["tracksSupplements"] = nil
    let decoded = try JSONDecoder().decode(MacroSettings.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(decoded.tracksSupplements == nil)
}
```

In `WristTests`, add `theWristLeavesDosesOutWhileSupplementsAreOff`: a state with a stack and a dose open now, and `settings.tracksSupplements = false`. Expect the wrist snapshot's `doses` to be empty and `dosesToday == 0`. With `true`, both are what they are today. Build the state the way the file's existing dose tests do.

- [ ] **Step 2: Run them and see them fail:** `cd Packages/NutritionEngine && swift test --filter "SupplementDrinkTests|WristTests"`. They fail to compile, since there's no `tracksSupplements` yet.
- [ ] **Step 3: Implement.** Add the field, the init parameter and `supplements(hasStack:)`. In `Wrist.swift`, `due` is empty while `!state.settings.supplements(hasStack: state.supplements.contains { !$0.paused })`.
- [ ] **Step 4: Run them and see them pass,** then `STRICT=1 Scripts/build.sh test NutritionEngine`.
- [ ] **Step 5: Commit.** "Add the supplements setting to MacroSettings, followed by the wrist"

### Task 2: What fits tonight's gate, in the engine

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/WhatFits.swift`
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/WhatFitsTests.swift`

**Interfaces:**
- Produces: `WhatFits.mostLeft = 1200.0` and `WhatFits.tonight(_ usual: [FoodEntry], left: Nutrients, eatenToday: [FoodEntry], history: [FoodEntry], now: Date, calendar: Calendar = .current) -> [WhatFits.Option]`. It returns `[]` unless `isEvening(now, calendar:)`, `left.kcal <= mostLeft`, and no meal is open. A meal is open when the last moment of `eatenToday.filter { $0.date <= now }` (`Timeline.moments`) ended under `Timeline.gap` before `now`. Otherwise it returns `options(usual, left: left, history: history)`. This is the rule `TodayComposer.fits(model:now:offered:)` has now, moved into the engine; Task 11 deletes the app's copy.

- [ ] **Step 1: Write the failing tests** (using the suite's `food(_:kcal:protein:)`, `usual` and LA calendar):
  - `tonightWaitsForTheEvening`: with 412 kcal left and nothing eaten, `tonight` at 16:59 is `[]`. At 17:00 it equals `options(usual, left:)`.
  - `tonightWaitsWhileAMealIsOpen`: with a food eaten at 19:30, `tonight` is `[]` at 20:00 and not empty at 20:16.
  - `tonightIsForADayNearlyDone`: at 20:00 with nothing open, 1,201 kcal left gives `[]` and 1,200 gives a non-empty list.
- [ ] **Step 2: Run them and see them fail:** `swift test --filter WhatFitsTests`.
- [ ] **Step 3: Implement `tonight` and `mostLeft`.**
- [ ] **Step 4: Run them and see them pass.**
- [ ] **Step 5: Commit.** "Move What fits tonight's gate into NutritionEngine"

### Task 3: Up next, in the engine

**Files:**
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/UpNext.swift`
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/UpNextTests.swift`

**Interfaces:**
- Consumes: `NutrientReading`, `WeekCheckIn` (`.planCheck(PhasePlan)`, `.targets(CheckIn, previous: CheckIn?)`), `MacroAction` (`kind`), `WhatFits.Option`.
- Produces:

```swift
public enum UpNext {
    public static let limit = 2
    /// How long before a planned meal's time it's offered.
    public static let mealLead: TimeInterval = 3600

    /// One of the meal plan's meals today, as Up next needs it.
    public struct PlanMeal: Hashable, Sendable, Identifiable {
        public var id: String, name: String, time: Date, nutrients: Nutrients, logged: Bool
        public init(id: String, name: String, time: Date, nutrients: Nutrients, logged: Bool)
    }

    public enum Item: Hashable, Sendable, Identifiable {
        case overLimit(NutrientReading)
        case planCheck(PhasePlan)
        case catchUp(MacroAction)
        case plan(MacroAction)            // .planReady, .reviewPlan
        case planMeal(PlanMeal)
        case whatFits(WhatFits.Option)
        case checkIn(CheckIn, previous: CheckIn?)
        case protein(MacroAction)
        public var id: String { get }
    }

    public static func items(
        overLimit: [NutrientReading], weekCheckIn: WeekCheckIn?, actions: [MacroAction],
        planMeals: [PlanMeal], whatFits: [WhatFits.Option], now: Date
    ) -> [Item]
}
```

The order is the spec's: overLimit, planCheck, catchUp (`.logYesterday`), plan (`.planReady`, `.reviewPlan`), planMeal, whatFits (its first option), checkIn, protein (`.protein`). It returns the first `limit` items. Other action kinds (`.weighIn`, `.weighInSoon`, `.whoosh`, `.fastWater`) are never items. Of the plan meals, the one offered is the latest unlogged meal whose `time - mealLead <= now`. Build `NutrientReading`, `PhasePlan` and `CheckIn` fixtures the way `MicronutrientTests` and `WeeklyCheckInTests` do.

- [ ] **Step 1: Write the failing tests** (on Wed 11 Nov 2026, LA calendar):
  - `atMostTwoInTheirOrder`: one of every kind gives `[.overLimit, .planCheck]`. With those two removed, it's `[.catchUp, .plan]`.
  - `aPlannedMealFromAnHourBefore`: dinner at 18:30 isn't an item at 17:29 and is at 17:30. Logged, it isn't.
  - `theLatestPlannedMealThatsDue`: lunch at 12:30 and dinner at 18:30, both unlogged, at 18:00 → the item is dinner.
  - `tonightBeforeTheCheckInsNote`: `.targets` and two What fits options → `[.whatFits(first option), .checkIn]`.
  - `theRestOfTheAnalysisIsntAsked`: actions of kinds `.weighIn`, `.weighInSoon`, `.whoosh` and `.fastWater` alone → `[]`.
- [ ] **Step 2: Run them and see them fail:** `swift test --filter UpNextTests`.
- [ ] **Step 3: Implement `UpNext`.** `Item.id` is the case name joined to its payload's id (`"planMeal.\(meal.id)"`).
- [ ] **Step 4: Run them and see them pass,** then `STRICT=1 Scripts/build.sh test NutritionEngine`.
- [ ] **Step 5: Commit.** "Add Up next's rule to NutritionEngine". Add both suites (this task's and Task 2's) to `docs/package-tests.md` in this commit.

### Task 4: The supplements setting, in the app

**Files:**
- Modify: `Apps/MacroTrack/iOS/Supplements/SupplementsModel.swift`
- Modify: `Apps/MacroTrack/iOS/Platform/SupplementReminders.swift` (`wanted`)
- Modify: `Apps/MacroTrack/iOS/Settings/SettingsView.swift` (the Tracking section)
- Test: create `Apps/MacroTrack/Tests/SupplementsTabTests.swift`

**Interfaces:**
- Consumes: `MacroSettings.supplements(hasStack:)` (Task 1).
- Produces: `AppModel.tracksSupplements: Bool`, which is `settings.supplements(hasStack: !activeSupplements.isEmpty)`. Also `AppModel.setTracksSupplements(_ on: Bool)`, which writes the setting, reschedules reminders and leaves `.supplements` for `.today` when turning them off. `save(supplement:)` sets `tracksSupplements = true` when the supplement is new (its id isn't in `supplements`) and the setting isn't already `true`. Deleting a supplement (`delete(supplement:)`) leaves `.supplements` for `.today` when `tracksSupplements` turns false.

- [ ] **Step 1: Write the failing tests** (`@MainActor struct SupplementsTabTests`, `TestEnvironment().model()` and `model.onboard()` as `SidebarTests` does):
  - `supplementsFollowTheStackUntilSet`: there are no supplements, so `!tracksSupplements` and `settings.tracksSupplements == nil`. After `save(supplement:)` of a new one, `tracksSupplements` and `settings.tracksSupplements == true`.
  - `addingOneTurnsThemBackOn`: after `setTracksSupplements(false)`, saving a new supplement turns them back on, but saving an edit to an existing one leaves them off.
  - `aNewDeviceWaitsForTheStack` (Review Focus 1): with the setting nil and no stack, there's no tab and the setting is unwritten. A supplement then arrives the way a synced record does (as the store's sync tests insert one, not through `save(supplement:)`). Expect `tracksSupplements` and `settings.tracksSupplements == nil`.
  - `remindersWaitWhileSupplementsAreOff` (Review Focus 2): with `supplementReminders = true` and a dose open later today, `SupplementReminders.wanted(model, now:)` isn't empty. After `setTracksSupplements(false)` it's empty.
  - `turningThemOffLeavesTheirTab` (Review Focus 2): on `tab == .supplements`, `setTracksSupplements(false)` lands on `.today`. With the setting never set and one supplement, `delete(supplement:)` lands on `.today` too.
- [ ] **Step 2: Run them and see them fail:** `ONLY=SupplementsTabTests Scripts/build.sh unit macro`. If `ONLY` isn't supported for unit runs, run all of `unit macro`.
- [ ] **Step 3: Implement the model, `wanted`'s guard and the Settings toggle.** The toggle is `Toggle("Supplements", …)`, first in Tracking, with identifier `settings.supplementsTracking`. `supplementsRow` shows under it only while it's on. Lead the Tracking footer with one sentence: "Supplements gives your stack a tab of its own, with today's doses a tap each and reminders when they're due."
- [ ] **Step 4: Run them and see them pass.**
- [ ] **Step 5: Commit.** "Turn supplements on and off in Settings, following the stack until set"

### Task 5: The Supplements tab in the tab bar, links and reminders

**Files:**
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift` (`AppTab.isSidebarOnly`, `compactFallback`)
- Modify: `Apps/MacroTrack/iOS/App/RootView.swift`
- Modify: `Apps/MacroTrack/iOS/Supplements/SupplementsModel.swift` (`showDoses`)
- Modify: `Apps/MacroTrack/iOS/App/MacroTrackApp.swift` (`DeepLink.open`, case `"supplements"`)
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift` (delete `pendingSupplementsScroll` and every read of it; Today's scroll to supplements goes in Task 11)
- Test: `Apps/MacroTrack/Tests/SupplementsTabTests.swift`, `LogTabTests.swift` (the two `showDoses` tests at ~232–244), `DeepLinkTests.swift`

**Interfaces:**
- Consumes: `AppModel.tracksSupplements` (Task 4).
- Produces:
  - `.supplements` is no longer sidebar-only, and its `compactFallback` is itself.
  - The phone's `TabView` has `Tab("Supplements", systemImage: "pills", value: AppTab.supplements)` between Log and Plan while `model.tracksSupplements`, with `.tabComposer(.supplements, isEnabled: !model.pageCoversComposer)`. Its content is `SupplementsPage()`, from Task 6; until then use `SupplementsList()`.
  - The sidebar's Supplements entry shows only while `tracksSupplements`.
  - `RootView` moves `.supplements` to `.today` in `onChange(of: model.tracksSupplements)` when it goes false.
  - `showDoses()` sets `tab = tracksSupplements ? .supplements : .today`.
  - The `"supplements"` link sets `tab = .supplements` while on, and `showSupplements = true` while off.

- [ ] **Step 1: Write the failing tests:**
  - `aRemindersTapOpensTheSupplementsTab`: `showDoses()` gives `tab == .supplements` while on and `.today` while off.
  - `theSupplementsLinkOpensTheTabOrTheStack`: `DeepLink.open(URL(string: "macrotrack://supplements")!, model:)` gives `.supplements` with `!showSupplements` while on, and `showSupplements` while off.
  - Update LogTabTests' `showDoses` tests: they drop `pendingSupplementsScroll` and expect the tab instead.
- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run them and see them pass.** Then `Scripts/build.sh macro`, `mac macro` and `vision macro`, and check in the running app that the tab comes and goes with the toggle (the `run-app` skill, `-seedSampleData`).
- [ ] **Step 5: Commit.** "Give supplements a tab while they're on"

### Task 6: The Supplements tab's screen

**Files:**
- Modify: `Packages/NutritionEngine/Sources/NutritionEngine/Supplements.swift` (a summary of the day's doses)
- Test: `Packages/NutritionEngine/Tests/NutritionEngineTests/SupplementDrinkTests.swift`
- Create: `Apps/MacroTrack/iOS/Supplements/SupplementsPage.swift` (the phone's tab)
- Create: `Apps/MacroTrack/iOS/Supplements/SupplementsHero.swift` (shared with the wide tab)
- Modify: `Apps/MacroTrack/iOS/Supplements/SupplementsTab.swift` (wide: the hero and today's doses at the head of the list column)
- Modify: `Apps/MacroTrack/iOS/App/RootView.swift` (the phone tab's content is `SupplementsPage()`)

**Interfaces:**
- Produces:
  - `SupplementPlan.summary(_ doses: [DueDose]) -> DoseSummary` with `DoseSummary { open: Int, taken: Int, skipped: Int, times: [DoseSummary.Time] }`. Each `Time` is `{ time: DoseTime, done: Int, total: Int }`, where `done` counts taken and skipped doses (`DueDose.open == false`). The times come in `DoseTime.allCases` order, and only times that have doses appear.
  - `SupplementsHero(day: Day)`: "2 to take today" as the numeral (`Measure`), "1 of 4 taken" beside it, then a short `Ruler` per time (`done / total`) with its name under it (`ScaleLabel`). With nothing open it says "All 3 taken", or "3 taken, 1 skipped" as `SupplementsSection`'s summary does. Identifier `supplements.hero`.
  - `SupplementsPage`: `PageHeader` (eyebrow `Format.day(model.today)`, title "Supplements", the round + as the add menu `SupplementsList` has), then `SupplementsHero`, then **Today** (`SupplementsSection(day: model.today)`'s rows as they are), then **Your stack** (the list `SupplementsList` shows, each opening `SupplementEditor`), then **Reminders** (one row to the reminder times, identifier `supplements.reminders`). With an empty stack it's the ways to add, as `SupplementsList`'s empty state is. Use `roomForComposer()`.

- [ ] **Step 1: Write the failing test** `aDaysDosesInSummary`: morning has 2 doses (1 taken, 1 open), evening has 1 open, and bedtime has 1 skipped. Expect `open == 2`, `taken == 1` and `skipped == 1`, with `times.map(\.time) == [.morning, .evening, .bedtime]`. Morning is `done == 1, total == 2`, evening `done == 0, total == 1`, and bedtime `done == 1, total == 1`.
- [ ] **Step 2: Run it and see it fail.**
- [ ] **Step 3: Implement `summary`, then the views.** Reuse `SupplementsList`'s pieces rather than copying them: make what's private there internal if the page needs it.
- [ ] **Step 4: Run it and see it pass.** Then `Scripts/build.sh unit macro`, `macro`, `mac macro` and `vision macro`. Look at the tab on the iPhone and the iPad (`run-app`, `-seedSampleData -tab supplements`): it should match the `SupplementsTab` board.
- [ ] **Step 5: Commit.** "Draw the Supplements tab"

### Task 7: Log's now-line meal chips

**Files:**
- Modify: `Apps/MacroTrack/iOS/Log/SavedMealsModel.swift`
- Modify: `Apps/MacroTrack/iOS/Log/LogTab.swift` (`LogAgainChips`, ~733)
- Test: `Apps/MacroTrack/Tests/LogTabTests.swift`

**Interfaces:**
- Consumes: `usualNow: Moment?`, `usualMeals: [SavedMeal]`, `SavedMeals.meal(for:in:)`, `logAgain(_ moment: Moment, at:)`, `log(_ meal: SavedMeal, skipping:at:)`.
- Produces: `enum NowLineMeal: Identifiable { case sameAs(Moment), saved(SavedMeal) }` and `AppModel.nowLineMeals: [NowLineMeal]`. Same as yesterday comes first unless `SavedMeals.meal(for: usual.entries, in: usualMeals) != nil`, then `usualMeals`, the order `LogAgainSection` uses now. Also `AppModel.log(_ chip: NowLineMeal)`. The chips read "Same as yesterday · 650" (`Format.relative` for the day, as `LogAgainSection` does) and "\(meal.name) · 640". They come before the single-food chips, with identifier `log.againMeal`. The accessibility labels are `LogAgainSection`'s.

- [ ] **Step 1: Write the failing tests:**
  - `theNowLineLeadsWithTheMealsOfNow`: yesterday's two-food lunch at 12:30 isn't a saved meal, and a saved meal is usually eaten around now. At 12:40 today, `nowLineMeals` is `[.sameAs, .saved]`.
  - `aSavedMealIsOfferedOnceByName`: yesterday's lunch *is* that saved meal, so the list is `[.saved(meal)]`.
  - `aMealChipLogsTheMeal`: `log(.sameAs(moment))` logs its foods now with one Undo, as `logAgain(_ moment:)` does.
- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement the model and the chips.**
- [ ] **Step 4: Run them and see them pass.** Then `Scripts/build.sh macro`, and look at Log at lunchtime with `-seedSampleData -seedToday`.
- [ ] **Step 5: Commit.** "Lead Log's now line with Same as yesterday and the usual saved meals"

### Task 8: Today's dashboard model

**Files:**
- Create: `Apps/MacroTrack/iOS/Today/TodayModel.swift` (`extension AppModel`)
- Modify: `Apps/MacroTrack/iOS/MenuBar/MenuBarToday.swift:47` and `Apps/MacroTrack/Tests/OwnTargetsAppTests.swift:40`, to read the eyebrow from its new home
- Test: create `Apps/MacroTrack/Tests/TodayDashboardTests.swift`

**Interfaces:**
- Consumes: `WhatFits.tonight` (Task 2), `UpNext.items` (Task 3), `tracksSupplements` (Task 4).
- Produces:
  - `var todayEyebrow: String` on `AppModel`, moved verbatim from `TodayLogger.eyebrow(_:)`. `MenuBarToday` and `OwnTargetsAppTests` read `model.todayEyebrow`, and `TodayLogger` uses it too until Task 11 deletes it.
  - `func whatFitsTonight(now: Date) -> [WhatFits.Option]`: `left` as `TodayComposer.fits` works it out, the usual foods (`logAgain`'s templates), today's entries up to `now`, and the last 56 days as history. It's `[]` without a calorie target.
  - `func log(_ option: WhatFits.Option)`: its items copied to now (`LogAgain.copy`), one Undo.
  - `func upNext(now: Date) -> [UpNext.Item]`, from:
    - `analysis.micros` readings over their upper limit that aren't hidden (`isNutrientHidden`);
    - `analysis.weekCheckIn`;
    - `analysis.actions`;
    - today's meal-plan meals (`mealPlan(covering: today)`, `plan.meals(on: today)`), each with `time = today.at(hour: slot.hour)`, the recipe's name and nutrients, and `logged = isLogged(_:in:)`;
    - `whatFitsTonight(now:)`.
  - `enum Glance: String, Identifiable { case weight, water, supplements, lastMeal }` and `var glances: [Glance]`. The weight tile is there unless the mode is vacation or illness with no reading today. Water is there while `tracksDrinks`. Supplements is there while `tracksSupplements` and `doses(on: today)` isn't empty. Last meal is there while `tracksMealTiming`. The order is as listed.
  - `enum WeightGlance: Equatable { case weighIn(last: WeighIn?), weighed(WeighIn, weeklyChange: Double?) }`, `var weightGlance: WeightGlance`, and `func openWeight()`. Before today's reading, `openWeight()` sets `showWeighIn = true`; after it, it sets `tab = .progress`.

- [ ] **Step 1: Write the failing tests:**
  - `theTilesFollowWhatsTracked`: the defaults give `[.weight]`. With drinks on it's `[.weight, .water]`. With meal timing on and a supplement due today too, it's `[.weight, .water, .supplements, .lastMeal]`.
  - `awayWithoutAReadingHasNoWeightTile` (Review Focus 5): in vacation mode with no reading today and everything else off, `glances == []`. With a reading today, `[.weight]`.
  - `theWeightTileWeighsInThenShowsTheTrend`: before a reading it's `.weighIn`, and `openWeight()` sets `showWeighIn`. After `weighIn(kg:date:)` today it's `.weighed`, and `openWeight()` sets `tab == .progress`.
  - `noCalorieTargetHasNothingToFit` (Review Focus 3): during the assessment, at 20:00, `whatFitsTonight(now:)` is `[]` and `upNext` has no `.whatFits`.
  - `yesterdaysDinnerIsntOfferedAfterMidnight` (Review Focus 4): a meal plan covers yesterday and today. At 00:10, `upNext` has no `.planMeal`. At 17:30 it has today's dinner. Build the plan the way `PrepCounterAppTests` does.
  - `tonightsUpNextLogsWhatFits`: in the evening with 412 kcal left, `upNext` contains `.whatFits`. Logging it adds its foods and one Undo.
- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement.** Move the eyebrow and update its two callers.
- [ ] **Step 4: Run them and see them pass.**
- [ ] **Step 5: Commit.** "Work out Today's Up next and glance tiles in the model"

### Task 9: Today's dashboard on a phone

**Files:**
- Modify: `Apps/MacroTrack/iOS/Today/TodayView.swift` (`TodayView`'s body. Keep `TodayMore`, `ModeLine`, `ActionsSection`, `FoodActionRow`, `EntryRow`, `LaterMark`, `MomentMealButton` and `DayStateSection`, which other screens use)
- Create in `Apps/MacroTrack/iOS/Today/`: `TodayHero.swift`, `UpNextSection.swift`, `GlanceTiles.swift`, `ThisWeekCard.swift`, `WeekFoodCard.swift`
- Modify: `Apps/MacroTrack/iOS/Composer/TabComposer.swift` (the identifier prefix is `"today"` when `tab == .today`, `"tab"` otherwise, so `today.composer` and `today.usual.N` stay)

**Interfaces:**
- Consumes: Task 8's model API, `WeekModel.weekBoard(_:now:)`, `YourShapeRow`, `DrinksSection`, `DayStateSection`, `FoodSuggestionsSection`'s actions, and the weight-tile destinations (`WeighInSheet`, `FastSheet`).
- Produces the screen, top to bottom, as the spec's "Today on a phone" and the `TodayPick` board:
  - **`PageHeader`**: the eyebrow `model.todayEyebrow`, title "Today", and Settings.
  - **`TodayHero`**: the hero numeral, tall ruler, scale line and macro rulers, moved from `TodayLogger`'s header (its `today.calories` identifier stays) without its typing state. The targets' note (`ModeLine`'s text) goes under the ruler while the mode isn't `.phase`.
  - **`UpNextSection`**: the `upNext(now:)` rows, `today.upNext.N`. The first item's action is `.solid` and the second's `.ghost`. Each action is what the screen offering it now does: `WeekCheckInCard`'s Review and Got it, `PlannedMealRow`'s log, `ActionRow.button`, `NutrientActionRow`, and `log(_ option:)`.
  - **`GlanceTiles`**: two columns of `.tightCard()` tiles, `today.glance.<case>`. An odd last tile spans both columns, and at accessibility sizes there's one column. Water's + is `today.glance.water.add` (the first of `waterSizes`); tapping the rest of that tile scrolls to the Drinks card. Supplements' tile sets `tab = .supplements`, and Last meal's sets `showFast`.
  - The first screen ends here.
  - **`ThisWeekCard`**: `weekBoard(today's Monday, now:)` as seven vertical rulers with each day's target as a line, today outlined. The board's `average` (kcal a day, and protein against `proteinTarget` when it's there) goes under it. Tapping a day calls `show(day:)` on the Log tab. Identifier `today.thisWeek`.
  - **`WeekFoodCard`**: the ultra-processed share against the 20% aim, fermented days and fibre as thin rulers (the numbers Progress's quality views read), then the one non-urgent food action with Log.
  - **`DrinksSection(day: model.today)`**.
  - **`YourShapeRow`**, pushed on Today's stack (`DetailHeader` eyebrow "Today").
  - **`DayStateSection(day: model.today)`**.
  - At the foot, `.tabComposer(.today, isEnabled: true)` and `.refreshable { await model.refreshHealth() }`.
  - `RootView`'s Today tab still shows `TodayView()`. The new view replaces `TodayLogger(wide:)` only in compact width; Task 10 does wide.

- [ ] **Step 1: Build it** (views only; Task 8 tested the rules).
- [ ] **Step 2: `Scripts/build.sh macro`.** Then look at Today on the iPhone with `-seedSampleData -seedToday` at lunchtime and at 8 PM (`-logHour`), with drinks and meal timing on and off. It should match the `TodayPick` board. Run the composer, Up next's buttons, each tile and pull to refresh by hand.
- [ ] **Step 3: `Scripts/build.sh unit macro`** (nothing from Tasks 4–8 should break).
- [ ] **Step 4: Commit.** "Draw Today as a dashboard on a phone"

### Task 10: Today on a wide screen

**Files:**
- Modify: `Apps/MacroTrack/iOS/Today/TodayView.swift`

**Interfaces:**
- Produces two columns under the page header when wide (`sizeClass != .compact`, and the Mac always) and the width is at least 760 points. The first column holds the hero, Up next and the tiles, with `.tabComposer(.today, isEnabled: true)` on it. The second holds This week, the week's food, drinks, Your shape and done logging. Narrower than that, it's the phone's single column. Use `windowTopRoom()`, `hidesNavigationBar()` and Vision Pro's `pinnedBar` rule, as `TodayLogger` does now.

- [ ] **Step 1: Build it.**
- [ ] **Step 2: `Scripts/build.sh mac macro` and `vision macro`.** Look at it on the iPad (full width, and in a narrow split), the Mac and Vision Pro.
- [ ] **Step 3: Commit.** "Lay Today out in two columns where there's room"

### Task 11: Retire the thread

**Files:**
- Delete: `Apps/MacroTrack/iOS/Today/TodayLogger.swift`, `InlineAmount.swift`, `MoreToday.swift`, `RestOfToday.swift` and `WeekCheckInCard.swift`, and `CatchUpSection.swift` if nothing uses it.
- Modify: `Apps/MacroTrack/iOS/Today/TodayView.swift`: delete `WeightSection` and `LogAgainSection` once nothing uses them.
- Modify: `Apps/MacroTrack/iOS/Composer/TodayComposer.swift`: delete `fits`, `mostLeftToFit`, `fits(model:now:offered:)` and `log(_ option:)`. The tiles and Goes with stay; the typing cover uses them.
- Modify: `Apps/MacroTrack/iOS/Composer/ComposerViews.swift:6` (the comment naming `TodayLogger`)
- Keep: `EstimateConfirmRow`, `AppModel.confirmEstimates` and `ThreadEstimates`' "Looks right". The Mac menu bar's Today still shows them.

- [ ] **Step 1: Delete, then follow the compiler** until `Scripts/build.sh macro`, `mac macro` and `vision macro` build with no warnings (`STRICT=1`).
- [ ] **Step 2: Check the amount sheet.** Open an estimated food from Log, change its amount and save. If saving doesn't clear `isEstimate`, leave it, and add a line to `agent-docs/decisions.md`: estimates on a phone stay marked until confirmed from the menu bar.
- [ ] **Step 3: `Scripts/build.sh unit macro`, `unit macro ipad` and `unit macro mac`.** Delete or rewrite any test of the thread itself; the model tests in `EstimateInPlaceTests` stay.
- [ ] **Step 4: Commit.** "Retire Today's thread, now Log and the dashboard have its parts"

### Task 12: UI tests, screenshots, docs and the check by hand

**Files:**
- Modify: `Apps/MacroTrack/UITests/AppUITests.swift` (`testSeededLaunchShowsEachTab`: Today waits for `today.calories` and `todayLogging`. The sample data has a stack, so open "Supplements" and wait for `supplements.hero` too)
- Modify: `Apps/MacroTrack/UITests/StoreScreenshots.swift` (`testToday`: wait for `today.calories`, then `today.upNext.0` if it appears, and save. The thread's taps go)
- Modify: `docs/macro.md`. Rewrite "Today is the logger" as the dashboard. Update "The week's check-in, on Today" (Up next), "One composer, on every tab" (Today has `TabComposer`), "Supplements, ticked off" (the tab and the setting), "The day, meal by meal" (the now line's meal chips), the wide Today bullet, links, and DEBUG launch arguments (`-tab supplements`)
- Modify: `agent-docs/decisions.md` (the spec's *my call* items, one to three sentences each), `agent-docs/verification.md`, `docs/package-tests.md` (if Task 3 didn't), and `docs/images/`, `Store/` and `docs/screenshots.md` for the Today capture

- [ ] **Step 1: Run the UI tests:** `ONLY=AppUITests Scripts/build.sh ui macro` and `ONLY=AppUITests Scripts/build.sh ui macro ipad`. Both pass.
- [ ] **Step 2: Recapture:** `Scripts/store-screenshots.sh macro`. Look at the new Today and Supplements captures.
- [ ] **Step 3: Write the docs.**
- [ ] **Step 4: The full check:**
  - `Scripts/build.sh lint`
  - `STRICT=1 Scripts/build.sh test NutritionEngine`
  - `Scripts/build.sh unit macro`, with `ipad` and `mac`
  - `Scripts/build.sh macro-watch` (the Watch follows the setting)
  - `Scripts/leaks.sh macro`
  - Look at Today, Log, Supplements and Settings by hand on the iPhone, iPad, Mac and Vision Pro.

  Record what was checked in `verification.md`.
- [ ] **Step 5: Commit.** "Test, capture and document Today's dashboard and the Supplements tab"
