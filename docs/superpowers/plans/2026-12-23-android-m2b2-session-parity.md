# Stadig on Android, M2b2: the session as iOS has it at 1.3 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task.

**Goal:** The Android screens of Stadig Lift that already exist (onboarding, the session, the summary) say and do what iOS's do on a phone today, after versions 1.2 and 1.3.

**Architecture:** As M2b (`docs/superpowers/plans/2026-12-12-android-m2b-session.md`) and `docs/android.md`: rules in LiftEngine with tests, `LiftApp` in `Android/bridge/Sources/LiftCore` answering whole screens as JSON, Kotlin mirrors and view models in `:lift:shared`, Compose in `:lift:app` and `:design`.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. The gaps come from `.superpowers/sdd/2026-12-13-android-m2c-today/parity-gaps.md` (the row numbers below are its rows; its short paths are explained at its top).

## Global Constraints

- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere, commit messages included.
- No third-party dependencies. What ships on Android is Google's libraries, Kotlin's and the Swift project's.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. When an iOS app model or view holds logic that Android needs, it moves into the package first with its body unchanged, and iOS then calls it. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Kotlin never decodes a record payload and never calculates anything.
- Contract DTOs have no default values; an optional is nullable and a missing key decodes as null. Every DTO has a golden file in `Android/bridge/Contract/`, read by Swift's `ContractTests` and Kotlin's `ContractTest`. Every Swift DTO change lands with its Kotlin mirror in the same task. Goldens are written with `UPDATE_CONTRACT=1 Scripts/build.sh android-bridge-test`, and the diff is read.
- Every user-visible Android string goes in `strings.xml`; package labels and engine sentences cross from Swift as strings. Words match iOS's exactly.
- Interactive elements get `Modifier.testTag` with the iOS accessibility identifier.
- Nothing in LiftCore reads the clock: `today`, `now` and the zone come with the call.
- Typed numbers are read by LiftCore's `TypedNumber`. A write a person can repeat (a double tap, a retry) never doubles a row.
- No icon library: marks are vector drawables in the repo. No dead control. Readable at 200% font. Back is Navigation 3's own; no `BackHandler`.
- Zero warnings: `Scripts/build.sh lint`, `android-build` and `android-lint` clean. A task that changes a Swift package also passes `STRICT=1 Scripts/build.sh test <Package>` and `Scripts/build.sh unit lift`, and builds `ios`, `mac lift` and `vision lift`.
- Commit with explicit paths only (`git add -- <paths>`, `git commit -- <paths>`), never `git add -A`. End every commit message with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`.
- Drive the emulator by this checkout's serial, never the first device. `Scripts/build.sh android-shot` takes screenshots.

---

### Task 1: The small gaps: words, marks, held steppers and the superset's warm-up line

Rows 6, 7, 13, 14 and 16.

- Row 6: the welcome's figure and an icon on each of its four lines, and a symbol on each goal card, as `Onboarding/OnboardingView.swift` draws them. SF Symbols can't ship on Android: draw simple vector drawables of the same idea in the `Ink` style (`docs/design.md`), decorative for TalkBack. `ChoiceCard` in `:design` takes an optional leading mark.
- Row 7: `heat_warning` gains iOS's last sentence, word for word.
- Row 13: holding a minus or plus repeats the step, with iOS's delay and pace, on every stepper built on `StepperButton`, the thermometer included. A tap is still one step, and letting go or leaving the screen stops it. TalkBack still gets one step an activation.
- Row 14: the four onboarding texts take iOS's words of today. Compare every other onboarding, session and summary string with iOS while there, and fix any that differ (list them in the report).
- Row 16: the superset's "Warm up both, then alternate" is a field of its own in the session's DTO, drawn semibold on its own line as iOS does, no longer merged into the advice.

**Tests:** a Compose device test that a held stepper steps more than once and stops on release, and that a tap steps once; `ContractTests`/`ContractTest` with the new field present in one golden and absent in another; `LiveTextTest` or the text tests for changed words where such tests exist.

**Look:** `android-shot` of the welcome, the goals step, the sauna and a superset's warm-up, light and dark, and one at `FONT_SCALE=2`.

**Commit:** "Bring Android's onboarding and session words, marks and steppers up to iOS's"

### Task 2: Look at any exercise in the session, and do it now

Row 1. On iOS a tap on any exercise in the whole session opens it: its sets, a logged set to correct, "Do this now" when it's allowed, and a bar above the rest timer back to the current exercise while the rest runs. Read `Session/SessionFocus.swift`, `Session/ExerciseLook.swift` and `Session/SessionScreen.swift` for the compact width, and LiftEngine's `SessionLook` and `DoNowOffer`, which hold the rules already.

- LiftCore: the session's screen answers for a looked-at item (Kotlin sends the item's id with the call; Swift says what shows), with its sets, whether each can be corrected, its "Do this now" offer and the words for the bar. An id that's no longer in the session looks at the current exercise. Logging, a rest's end and "Do this now" leave the look exactly when iOS does.
- Kotlin: the looked-at id lives in `LiveSessionViewModel` and its `SavedStateHandle`, so a recreate keeps it. The rows gain iOS's chevron and hint.
- Correcting a set from a look uses the existing correction sheet.

**Tests:** LiftCore tests for looking at a done, a current and a later item, for the offer, for a swapped-out id, and for when the look ends; view-model tests for recreate; a device test that opens a later exercise, comes back by the bar, and does another one now.

**Look:** `android-shot` of a later exercise and a finished one, with a rest running.

**Commit:** "Open any exercise of a session on Android, correct it there and do it now"

### Task 3: The measured mobility test, and correcting a cardio piece

Rows 3 and 9.

- Row 3: turn `offersMobilityTests` on in `LiftApp.swift` and show the test as iOS does (`Session/MobilityTestControls.swift`, `Session/SetLogger.swift`, `Session/ExerciseLook.swift`): how to do it, ratings or a hold's clock, "It hurt", Save, and "Take it again" from the finished test's page. The rules are in LiftEngine (`MobilityTestDraft`, `MobilityTestLog`, `MobilityToday`). The hold's clock runs from a start Swift is given, so a recreate or a minute in the background doesn't lose it.
- Row 9: "Correct it" on a finished cardio piece opens a sheet with its numbers and rating (`Session/CorrectCardioSheet.swift`, `LiveSession.correctConditioning`), normalized by Swift as the correction sheet for sets is.

**Tests:** LiftCore tests for a rated test, a timed hold, a painful one, a retake and a test the session ended on; for a cardio correction saved twice, a refused value and an unchanged one; goldens for both shapes; device tests for one of each.

**Look:** `android-shot` of a rated test, a hold running and the cardio correction.

**Commit:** "Take the mobility test and correct a cardio piece in Android's session"

### Task 4: Sources

Row 5. "Sources" under onboarding's last step, the sauna and the summary opens a bottom sheet listing the studies behind the numbers, as iOS does (`Settings/SourceList.swift`, `LiftSources`, `SystemSources`). One DTO and one sheet serve all three and any later page; each study's link opens in the browser. iOS's assessment page has no Sources link, so Android's won't either; M2c uses this sheet for the injury and illness footers (`lifeMode.injury`, `lifeMode.illness`), so take the topics and the screen's name as parameters, as `SourcesLink` does.

**Tests:** a LiftCore test that every place iOS names has sources and every link parses as https; a golden; a device test that the sheet opens and lists them.

**Look:** `android-shot` of the sheet.

**Commit:** "Show the studies behind Stadig Lift's numbers on Android"
