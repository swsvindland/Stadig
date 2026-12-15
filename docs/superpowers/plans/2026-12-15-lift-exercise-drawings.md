# Exercise drawings (pilot) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Five drills show how they're done, step by step with a drawing each, on the exercise's page and one tap from a session.

**Architecture:** The steps are library data (`ExerciseGuide` in `ExerciseLibrary`, looked up by exercise id, outside `Exercise` so nothing stored changes). The drawings are template SVGs in Stadig Lift's asset catalog, made by a CoreGraphics script in the repo from the open set's files. One new view file draws the steps and the session's button.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, CoreGraphics (authoring script only).

**Spec:** [docs/superpowers/specs/2026-12-15-lift-exercise-drawings-design.md](../specs/2026-12-15-lift-exercise-drawings-design.md)

## Global Constraints

- No third-party dependencies. No other fitness brand's name anywhere, commit messages included.
- Every drawing is under CC BY-SA 4.0 and credits Everkinetic and Bryl Lim; the code stays GPL-3.0.
- An exercise without a guide looks exactly as it does today, on its page and in a session.
- No motion, so no Reduce Motion case.
- `SessionFocus.swift` and `SessionScreen.swift` get one button each and nothing else: another session is editing them.
- `Exercise`, the stored records, the shared container and the Android bridge don't change.
- Interactive views have an `accessibilityIdentifier` and a readable label; hit targets are at least 44 points.
- Lint clean, zero warnings, iPhone, iPad, Mac and Vision Pro all build.

## Review Focus

- An exercise made by the person, or one whose id the library doesn't know: no guide, no button, today's page. (Task 2, `noGuideForOthers`)
- A drawing named in the library but missing from the catalog: a blank row nobody notices. (Task 3, `everyDrawingIsInTheCatalog`)
- An accessibility text size: the sentence goes under its drawing and nothing is cut. (Task 5, by eye)
- A long name in a session beside the button: the name wraps and the button keeps its size. (Task 5, by eye, World's Greatest Stretch)
- Light mode and Vision Pro's glass: the drawing is the text's colour, never white on white. (Task 3, `drawingsAreTemplates`; Task 5, by eye)

---

### Task 1: The drawings

**Files:**
- Create: `Scripts/exercise-drawings/Outline.swift` (outline tools), `Scripts/exercise-drawings/main.swift` (a recipe per drawing), `Scripts/exercise-drawings.sh`, `Scripts/exercise-drawings/source/*.svg` (the set's files used, unedited), `Scripts/exercise-drawings/ATTRIBUTION.md`
- Create: `Apps/LiftTrack/iOS/Resources/Assets.xcassets/Guides/<drawing>.imageset/`, twelve of them

**Interfaces:**
- Produces: image names `Guides/wall-slides-1`, `-2`; `Guides/hip-90-90-switches-1`, `-2`, `-3`; `Guides/couch-stretch-1`, `-2`; `Guides/cat-cow-1`, `-2`; `Guides/worlds-greatest-stretch-1`, `-2`, `-3`. `Guides` is a namespaced group. Each image set is one SVG, `template-rendering-intent: template`, `preserves-vector-representation: true`.

- [ ] Draw World's Greatest Stretch's third position: front leg straight, hips back, hands down either side of the front foot.
- [ ] Clean the leftovers: wrist ticks in wall-slides-2, the shoulder in wall-slides-1, the calf and waistband in couch-stretch-1.
- [ ] `Scripts/exercise-drawings.sh` writes every image set, each drill's drawings cropped to one shared frame. Running it twice leaves `git status` unchanged.
- [ ] Look at all twelve together, light and dark, at 132 and 72 points.
- [ ] `ATTRIBUTION.md` names the artists, the source, the licence with its link, and for each drawing whether it's cleaned, adapted or new.
- [ ] Commit.

### Task 2: The steps, as library data

**Files:**
- Create: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/ExerciseGuide.swift`
- Test: `Packages/ExerciseLibrary/Tests/ExerciseLibraryTests/ExerciseGuideTests.swift`

**Interfaces:**
- Produces:

```swift
/// How to do an exercise: its positions in order, each a drawing and the sentence that goes with it.
public struct ExerciseGuide: Hashable, Sendable {
    public struct Step: Hashable, Sendable {
        /// The drawing's name, "wall-slides-1": the exercise's id and the step's number.
        public let drawing: String
        public let text: String
    }
    public let exerciseID: String
    public let steps: [Step]
    /// Every guide, in library order.
    public static let all: [ExerciseGuide]
    /// Nil for an exercise with no drawings yet.
    public static func of(_ exerciseID: String) -> ExerciseGuide?
}
```

- [ ] **Write the failing tests** (`@Suite("Exercise guides")`):

```swift
@Test func everyGuideIsForALibraryExercise() {
    #expect(Set(ExerciseGuide.all.map(\.exerciseID)).count == ExerciseGuide.all.count)
    for guide in ExerciseGuide.all { #expect(ExerciseLibrary.byID[guide.exerciseID] != nil, "\(guide.exerciseID)") }
}
@Test func thePilotIsCovered() {
    #expect(ExerciseGuide.all.map(\.exerciseID).sorted() == ["cat-cow", "couch-stretch", "hip-90-90-switches", "wall-slides", "worlds-greatest-stretch"])
}
@Test func everyGuideHasStepsWorthReading() {
    for guide in ExerciseGuide.all {
        #expect(guide.steps.count >= 2, "\(guide.exerciseID)")
        #expect(Set(guide.steps.map(\.text)).count == guide.steps.count, "\(guide.exerciseID) repeats a sentence")
        for step in guide.steps { #expect(step.text.count > 20 && step.text.hasSuffix("."), "\(step.drawing)") }
    }
}
@Test func drawingsAreNamedForTheirStep() {
    for guide in ExerciseGuide.all {
        #expect(guide.steps.map(\.drawing) == (1...guide.steps.count).map { "\(guide.exerciseID)-\($0)" })
    }
}
@Test func noGuideForOthers() {
    #expect(ExerciseGuide.of("barbell-bench-press") == nil)
    #expect(ExerciseGuide.of("my-own-exercise") == nil)
    #expect(ExerciseGuide.of("wall-slides")?.steps.count == 2)
}
```

- [ ] Run `cd Packages/ExerciseLibrary && swift test --filter ExerciseGuide`. Expected: fails to compile, no `ExerciseGuide`.
- [ ] Implement. `drawing` is built from the id and number, not typed. The sentences, exactly:
  - wall-slides: "Stand with your back flat on the wall, elbows bent, backs of your hands touching it." / "Slide your arms up until they're nearly straight. Keep your ribs down and your hands on the wall."
  - hip-90-90-switches: "Sit tall with your feet wide and both knees down to one side." / "Lift both knees over the top. Keep your hands off the floor." / "Lower them to the other side, then go back."
  - couch-stretch: "Back knee in the corner, shin up the wall, front foot flat. Lean forward to start." / "Squeeze your back glute and come up tall, ribs down. Feel it down the front of your back thigh."
  - cat-cow: "Hands under your shoulders, knees under your hips. Push the floor away and round your whole back." / "Let your belly sink, lift your chest and look up."
  - worlds-greatest-stretch: "Step into a long lunge and bring your elbow down to the inside of your front foot." / "Turn your chest open and reach that arm to the ceiling." / "Put both hands down, then push your hips back until your front leg is straight."
- [ ] Run the same command, then `Scripts/build.sh test ExerciseLibrary`. Expected: pass.
- [ ] Commit.

### Task 3: The exercise's page, and the credit

**Files:**
- Create: `Apps/LiftTrack/iOS/Library/ExerciseGuideSteps.swift` (`ExerciseSteps`, `GuideDrawing`)
- Modify: `Apps/LiftTrack/iOS/Library/LibraryView.swift` (`ExerciseDetailView.header` and `body`), `Apps/LiftTrack/iOS/Settings/SettingsView.swift` (the section with "Stadig Lift is one of the Stadig apps")
- Test: `Apps/LiftTrack/Tests/ExerciseDrawingTests.swift`

**Interfaces:**
- Consumes: `ExerciseGuide.of(_:)`, the `Guides/` images.
- Produces: `struct GuideDrawing: View { let name: String }` (a template image that fits its frame, in `Ink.text`, hidden from accessibility; `static func asset(_ name: String) -> String` returns `"Guides/\(name)"`), `struct ExerciseSteps: View { let guide: ExerciseGuide }`.

- [ ] **Write the failing tests** (`@Suite("Exercise drawings")`, loading `UIImage(named:)` or, on the Mac, `NSImage(named:)`): `everyDrawingIsInTheCatalog` (each step of each guide loads at `GuideDrawing.asset(step.drawing)`), `drawingsAreTemplates` (`renderingMode == .alwaysTemplate`, or `isTemplate` on the Mac), `oneDrillsDrawingsShareAFrame` (a guide's drawings are all the same size).
- [ ] Run `ONLY=ExerciseDrawingTests Scripts/build.sh unit lift`. Expected: fails to compile, no `GuideDrawing`.
- [ ] Implement `ExerciseSteps`: one `.card()`; a row per step with the drawing (132 points wide) and beside it the number in the accent and the sentence; hairlines between. At accessibility text sizes the words go under the drawing. Where `sizeClass.isWide`, steps sit side by side. Each step is one accessibility element, label "Step 1 of 3", value the sentence. Identifier `library.steps` on the card, as a container.
- [ ] In `ExerciseDetailView`, show it right after `header` when there's a guide, and leave the cue out of `header` then.
- [ ] In Settings, under the paragraph about the Stadig apps: "Exercise drawings by Everkinetic and Bryl Lim, some changed or added by Stadig, under CC BY-SA 4.0.", with the licence's name a link to `https://creativecommons.org/licenses/by-sa/4.0/`.
- [ ] Run the tests again, and `Scripts/build.sh lint`. Expected: pass, clean.
- [ ] Commit.

### Task 4: One tap from a session

**Files:**
- Modify: `Apps/LiftTrack/iOS/Library/ExerciseGuideSteps.swift` (`HowToButton`), `Apps/LiftTrack/iOS/Session/SessionFocus.swift` (`FocusedExercise`), `Apps/LiftTrack/iOS/Session/SessionScreen.swift` (`ItemCard`), `Apps/LiftTrack/iOS/App/` (the argument)
- Test: `Apps/LiftTrack/Tests/ExerciseDrawingTests.swift`

**Interfaces:**
- Consumes: `@Environment(\.showExercise)`, `GuideDrawing`.
- Produces: `struct HowToButton: View { let exercise: Exercise }`, which is empty when there's no guide; `HowToButton.drawing(for: Exercise) -> String?` is the still it shows, the guide's last step.

- [ ] **Failing test** `theSessionOffersItOnlyWithAGuide`: `HowToButton.drawing(for:)` is `"wall-slides-2"` for wall-slides and nil for barbell-bench-press.
- [ ] Implement `HowToButton`: the still on the card fill, 72 points square, radius 18, plain button calling `showExercise?(exercise.id)`, hover highlight, label "How to do Wall Slides", identifier `session.howTo`.
- [ ] Place it: in `FocusedExercise`, at the right of the name's stack, not while resting; in `ItemCard`, before the Done mark in the top row.
- [ ] Add DEBUG argument `-drill <id>` (with `-startSession -sessionAt mobility`): the mobility block's first drill becomes that one, so each pilot drill can be looked at in a session.
- [ ] Run `ONLY=ExerciseDrawingTests Scripts/build.sh unit lift`. Expected: pass.
- [ ] Commit.

### Task 5: Look at it everywhere, and write it down

**Files:**
- Modify: `docs/lift.md` (the exercise page, the session, the two arguments, ExerciseLibrary's section), `CHANGELOG.md` (Unreleased, Stadig Lift, Added), `README.md` and `CONTRIBUTING.md` (licence sections), `docs/package-tests.md`, `agent-docs/decisions.md`, `agent-docs/verification.md`

- [ ] `Scripts/build.sh ios`, `mac lift`, `vision lift`: zero warnings. `Scripts/build.sh unit lift`, then `unit lift ipad`.
- [ ] Look at each drill's page (`-exercise <id>`) and its session button (`-startSession -sessionAt mobility -drill <id>`): iPhone light, dark and an accessibility text size; iPad; the Mac; Vision Pro. Tap the button and see the page open. Look at barbell-bench-press unchanged.
- [ ] Update the docs.
- [ ] Commit, whole-branch review, fix, push, open the pull request.
