# Testing

The logic is the product, so most tests live with the logic in the packages. The apps add tests of their own for what only they do (the app model over a real store, launch options, deep links, widget snapshots) and a few UI tests of first run and the tabs.

| Layer | Where | Framework | Runs with | Runs in CI |
|---|---|---|---|---|
| Unit: engines and models | `Packages/<Package>/Tests` | Swift Testing | `Scripts/build.sh test` or `swift test` in the package | GitHub on every push |
| Simulation: simulated lifters and eaters through the real engines | the same | Swift Testing | the same | the same |
| Integration: an app's model over an in-memory store, everything it publishes to the shared container, cross-app contracts | `Apps/<App>/Tests` | Swift Testing, hosted in the app | `Scripts/build.sh unit lift\|macro`, on the Mac with `… mac` | none: Xcode Cloud has no Test action (`docs/ci-cd.md`); GitHub's `CI` by hand with **apps** |
| End to end: first run and the tabs, on a simulator | `Apps/<App>/UITests` | XCTest (XCUITest) | `Scripts/build.sh ui lift\|macro`, the iPad layout with `… ipad` | none: run before a release; GitHub's `CI` by hand with **apps** |
| Sanitizers: the package tests under TSan and ASan | | | `SANITIZE=thread Scripts/build.sh test` | GitHub, Mondays |
| Android: the shared packages' tests on an emulator, under two time zones, with each package's test count equal to the host's | the same | Swift Testing | `Scripts/build.sh android-test [Package…]` (`docs/android.md`) | GitHub's `Android` workflow on an x86_64 emulator: Mondays, by hand, and on a push that changes its setup |
| Android: the bridge's Swift side (`LiftCore`) | `Android/bridge/Tests` | Swift Testing | `Scripts/build.sh android-bridge-test` | GitHub's `Android` workflow, on a push that touches Android or the packages |
| Android: ViewModels, the design's rules and the build's own checks, on the JVM over a fake bridge | `Android/*/src/test`, `Android/build-logic/src/test` | JUnit 4 | `Scripts/build.sh android-build` | the same |
| Android: the bridge and the screens on a device (instrumented) | `Android/*/src/androidTest` | AndroidX Test, JUnit 4 | `Scripts/build.sh android-connected [:module…]`, on this checkout's phone emulator | GitHub, Mondays |
| Catalog build: real packaged foods' serving fields and the portion each must get | `SERVING_SAMPLES` in `Scripts/food_catalog.py` | | `python3 Scripts/build-catalogs.py check`, and before every catalog build | |
| Leaks: `leaks` on each app's seeded screens, counting only leaks whose allocation runs through the app's own code | `Scripts/leaks.sh`, `Scripts/classify-leaks.py` | | `Scripts/leaks.sh lift\|macro` after `Scripts/build.sh ios\|macro` | by hand, before a release |

What the package tests cover, suite by suite, is in [package-tests.md](package-tests.md).

The app tests of Stadig Lift and Stadig Macro run one at a time (`parallelizable` in their test plans, from the generator). Nearly all of them are on the main actor, so Swift Testing starting them together only queues them for it with each one's clock already running: a test's `eventually`, or the plan's 120-second allowance, could run out behind the rest of the suite. Macro's run took 133 s with 45 timeouts that way, and takes 19 s now; Lift's failed with 14 timeouts at a load average of 66 on the base, and passes in about 23 s.

What a test waits for that a background task does, it waits for by the change itself where it can (`firstValue` and `waitUntil` in Macro's `TestModel.swift`), not for a number of seconds: the personal foods are ranked at utility priority, and on a busy Mac that has started 45 seconds late. The plan's 120 seconds fails a test whose change never comes, and the rest still run. A `.timeLimit` on a test replaces the plan's rather than adding to it, so a longer one only makes a hang longer.

## Running tests

```sh
Scripts/build.sh test                     # every package
Scripts/build.sh test LiftEngine          # one package
cd Packages/LiftEngine && swift test --filter StepAim   # one suite or test
Scripts/build.sh unit lift                # Stadig Lift's app tests (lift or macro)
Scripts/build.sh unit lift mac            # the same tests, hosted in the Mac app
Scripts/build.sh ui macro                 # Stadig Macro's UI tests
Scripts/build.sh ui macro ipad            # on the iPad, where the desktop layout runs
ONLY=AppUITests Scripts/build.sh ui macro        # one class (or Class/testName; separate several with commas)
SANITIZE=thread Scripts/build.sh test SystemStore
```

The UI tests are few on purpose: first run and a seeded launch through every tab, beside the App Store screenshots. On 2026-11-05 the suites went from 127 tests to 22: they took most of a full check, nothing ran them on a push, and most of the failures on record were the tests' own. What stayed is what the owner never sees in daily use, what costs a new user when it breaks, and a walk through each app's tabs, which catches one platform's layout work breaking another's navigation. They run before a release, on the iPhone and the iPad, and with `ONLY` after a change to onboarding. A new flow doesn't get a UI test: what it decides goes in a unit test, and the screen gets looked at in the running app (the `run-app` skill).

App tests run on a simulator of the checkout's own, "Stadig Tests <checkout>" (an iPhone Pro, created the first time; `Scripts/build.sh simulator` prints its UDID), with a DerivedData folder of its own, so they never take over a simulator or build another session is using. A device after the app picks another of the checkout's own: `ipad` ("Stadig iPad", a 13-inch iPad Pro, for the regular-width layouts), `vision` ("Stadig Vision") or `mac` (this Mac, with the app signed ad hoc; see [ci-cd.md](ci-cd.md)). `SIMULATOR=<udid>` and `DERIVED_DATA=<path>` override them. Every UI test runs on both. Failures print the path of the full log and leave an `.xcresult` next to it (open it in Xcode for screenshots of UI test failures).

Opt-in reports: `SIM_DEBUG=1 swift test --filter simulationReport` (SystemCore), `PRINT_PROGRAMS=1 swift test` (LiftEngine), `PRINT_PLAN=1 swift test --filter SampleWeek` (MealPlanner), `MEAL_AI_EVAL=1 swift test --filter Evaluation` (FoodIntelligence, runs the real models on this Mac).

## The Android tests

The point of running the packages' tests on Android is that Foundation differs there (time zones, ICU, compression), so `android-test` checks it ran the same tests, not just that something passed. For each package it asks the host's `swift test list` how many tests there are (Xcode's swift on the Mac, the one on `PATH` on Linux, in a scratch folder so the package's own `.build` is left alone), runs the Android build of the tests under `TZ=UTC` and then `TZ=America/Los_Angeles`, and fails unless each run's "Test run with N tests" equals the host's count. Before each pass it runs `Scripts/android-probe` on the emulator and fails if Foundation's zone or the hour of a fixed instant isn't that zone's, so a zone that silently didn't take can't pass.

The instrumented tests run on this checkout's phone emulator, 320 by 640 dp with a navigation bar at the foot: `Scripts/build.sh android-connected` boots it, leaves it running, and runs every module's, those of one app (`lift`: `:sharing`, `:alerts`, `:health`, `:swift`, `:lift:app`; `macro`: `:macro:swift`, `:macro:app`), as CI does in a job for each, or those that are named. It fails when a module ran none, and names each test that failed, with the first line of why and the line it stopped at. Some of Stadig Lift's only tell in a process that ran nothing before them (that no Swift is loaded for an alarm, a restart or the widget): among the others they're skipped, so each runs first in a process of its own (`LIFT_ALONE` in `Scripts/android.sh`), and one that's skipped there fails the run. An emulator that boots on a busy machine can say that its System UI isn't responding, and under that box no app gets a keyboard: the command presses Wait, and stops with a sentence that says so if the box is there again, before any test is run. A bare `./gradlew` finds neither the SDK nor the JDK, and takes whichever device is plugged in. The Wear app's are run by hand on the watch emulator (`Scripts/android.sh android_serial wear`, then `Scripts/build.sh android-gradle :lift:wear:connectedDebugAndroidTest` with its `ANDROID_SERIAL`). `WalkThroughTest` goes once through the pages of the real Stadig Lift, from tab to tab; what a page does is tested in a class of its own, not there. What each has is in [package-tests.md](package-tests.md).

A Compose test has a clock of its own, which hardly moves while the test waits for the phone. A text field takes a press within a double tap's time of the last one (300 ms, by that clock) for the second of two: it picks a word, and doesn't ask for the keyboard. So a test that puts the keyboard away and taps the field to have it back calls `letADoubleTapPass()` before that tap, however long it has waited; both apps have it. A touch sent to a place on the screen needs the place as it is once the sheet has followed the keyboard down, which is after the phone says the keyboard is gone (`waitUntilTheKeyboardIsDown` in Macro's `LoggerTest` waits for both).

The device tests of a rest's alarm go by the phone's real `AlarmManager` and allow the app no exact alarms, as on a phone where nobody has: the listener's alarm needs none. `RestEndTest` fails on an emulator where an older run allowed them, and says how to take that back. They measure seconds, so they only count while the Mac is awake.

## The log path's budget

Logging a food and changing day in Stadig Macro should take the main thread no more than a frame: a p95 of 16 ms at 5 years of history (`LongHistory`, 12 foods a day). The steps are signposted (`LogPath`, under Points of Interest in Instruments), and two reports time them over 1, 5 and 10 years. Neither fails on timing, and both are opt-in, since seeding takes a while:

```sh
cd Packages/NutritionEngine && BENCHMARKS=1 swift test -Xswiftc -O --filter AnalysisBenchmarkTests   # the engine's pieces
OPTIMIZED=1 TEST_RUNNER_BENCHMARKS=1 ONLY=LogPathBenchmarkTests Scripts/build.sh unit macro          # the app model's steps, in a store on disk
```

The report is in the run's log (`/tmp/system-dd-<checkout>-MacroTrack-test.log`). Judge the budget on these optimized builds: a plain Debug build runs several times slower than what ships. Run them with nothing else building, and treat a simulator's numbers as a Mac's: a phone's are slower. `LogPathBenchmarkTests` runs as the app does once launched, with the analysis off the main thread: `log` and the steps under it are what a tap holds the main thread for, and "On screen" is until the analysis is back and SwiftUI has updated Today; `-seedLongHistory` runs the real app over the same history, for Instruments.

## Lift's long history

Saving a session, opening the app and changing a setting all have Stadig Lift work out its analysis, summary and history rows again, over every session there is and on the main thread, so what those cost is what a tap waits for. `HistoryBenchmarkTests` reports them over 1, 3 and 5 years of `LongTraining` (four sessions a week, through the real planner and a live session), with reading the sessions back, the export and a search as it's typed:

```sh
cd Packages/LiftEngine && BENCHMARKS=1 swift test -Xswiftc -O --filter HistoryBenchmarkTests
```

Three habits keep it cheap, in both apps:

- **Read trust once.** `TrustState.score` and `bias` go over every observation. A loop over sets takes `trust.reading` first and passes that.
- **Share what's been worked out.** `LiftAnalysis.bests` has every lift's best of each session; ask it rather than `StrengthEstimator.sessionBests` again.
- **Ask a time zone once.** Going over years of dates, use a `WallClock`, which gives `Day(_:timeZone:)`'s day and the calendar's time of day without going through the zone's rules for each.

To compare two versions on a Mac that's busy with something else, count instructions (`proc_pid_rusage`'s `ri_instructions`) or processor time rather than the clock on the wall: the work is the same whatever else is running.

## Writing tests

- **New logic goes in a package, with its tests.** If a view model or the app model grows a rule, move the rule into the package and test it there; the app test then only checks the wiring.
- **Swift Testing** (`import Testing`, `@Test`, `#expect`, `#require`) for everything except UI tests, which need XCTest.
- **Deterministic:** pass dates and calendars in rather than reading `Date()`; seed anything random; keep timing thresholds generous or out of unit tests. The simulations already use fixed seeds.
- **Catalog tests skip themselves** when a catalog isn't installed (`Scripts/fetch-catalogs.sh` gets them), so a fresh clone still passes.
- **App tests** create their app model over an in-memory store and a temporary shared container, never the real ones. The test host launches the app in a minimal mode under XCTest, so nothing touches Health, iCloud or notifications.
- **UI tests** launch with `-uiTesting` (an in-memory store, no permission prompts, no animations) plus the DEBUG launch arguments that set up the screen under test (`-seedSampleData`, `-tab plan`, …; each app's doc lists them). Find elements by accessibility identifier (`screen.element`, such as `today.startSession`), never by position, and wait with `waitForExistence` rather than sleeping. Each app's `UITests/Support` has the launch helpers.
- **UI tests on the iPad.** In regular width iPadOS puts the tabs in a bar along the top, where a section shows as one item (Stadig Lift's Training and Records, Stadig Macro's Food and Review) that opens its first destination, and the whole sidebar is on the toggle at the bar's start. So tests move between tabs with `app.openTab("Progress")`, which taps the iPhone's tab bar or, on an iPad, opens the sidebar, taps the row and closes the sidebar again if it still covers the screen; `app.tabButton(_:)` is the button in either bar, and `-tab` starts a test on any destination. A flow the iPad does differently stays one test where it can (Stadig Macro's tab walk visits the iPad's Week desk too). Two things the iPad does that the iPhone doesn't: a number field's pad is a popover beside it, and a tap anywhere else only closes the popover, so close it before tapping on (Stadig Macro's `closeNumberPad`, which taps the bar above the field, or the highest words above it on a page with no bar, as onboarding's); and a toolbar's search can be a button until tapped (Stadig Macro's `foodSearchField`).
- **A full iPad toolbar.** With the tabs in a bar along the top, an iPad's toolbar folds its later items into a **More** menu, so a test finds them with `app.toolbarItem("toolbar.weighIn", title: "Weigh In")`, which opens the menu if it has to; `app.logButton("search")` does that for the ways to log.
- **Containers.** SwiftUI gives a `Table`'s or a `List`'s rows to accessibility, and not always the container's identifier: wait for a row (`session.outlineItem`, a row's text) rather than the table. An identifier on a bare stack is given to every element inside it, over their own, so a stack that's identified as a whole (`session.screen`, `mealPlan.week`) gets `.accessibilityElement(children: .contain)` first.
- **App Store screenshots.** Each app's `UITests/StoreScreenshots.swift` isn't a test: it walks to the store screens and saves each as a PNG, and only when `Scripts/store-screenshots.sh` sets `STORE_SCREENSHOTS` (through `TEST_RUNNER_STORE_SCREENSHOTS`); every other run skips it. A screen in the set that moves or loses an identifier fails it there, not in CI. `Store/README.md` has the rest.
- **The accessibility audit.** Each app's `UITests/AccessibilityAudit.swift` runs Apple's audit (`performAccessibilityAudit`) over the main screens with sample data, launched once dark and once light and scrolled a screen at a time; like the screenshots it's skipped unless asked for, since it takes a few minutes a screen on a busy Mac: `TEST_RUNNER_ACCESSIBILITY_AUDIT=1 ONLY=AccessibilityAudit Scripts/build.sh ui lift` (or `macro`). It checks hit regions, descriptions, traits and text without an element; each issue is printed to the run's log as an `AUDIT|` line, `ISSUE` or `ignored`, and an issue fails the test. `UITests/Support/Audit.swift` leaves out what the audit can't judge in these apps, each with why: text without an element to point at (chart axes and ruler scales said in words elsewhere), small hit areas on things that aren't controls, the keyboard's suggestions, food markers, and contrast under a bar or a scroll edge. Dynamic Type and clipped text are left to screenshots at xxxLarge and accessibility3 (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryXXXL` or `…AccessibilityXL` as launch arguments), since the audit flags caption2's floor, the numerals' deliberate caps and system rows, and only predicts clipping for every one-line label. Contrast runs only with `ACCESSIBILITY_AUDIT=contrast`, on a simulator with Increase Contrast on (`xcrun simctl ui <udid> increase_contrast enabled`, and `disabled` after): at the default contrast its reading of small type fails greys that pass 4.5:1 by their colours ([design.md](design.md)). Appearance is set before each launch (`XCUIDevice.shared.appearance`): a running app doesn't take it up.
- **Leaks:** an object that owns observers, timers or tasks gets a test that it deallocates (`weak var` after the scope ends, then `#expect(object == nil)`).
