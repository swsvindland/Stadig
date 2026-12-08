# Stadig Macro: one camera, two modes — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The phone logger's camera opens on Barcode with a Barcode | Photo switch; Photo takes the plate's picture from the camera that's already running, so iOS's camera never opens over the live scanner (the black camera).

**Architecture:** `LiveCamera` learns to take a still and to stop reading frames; `LiveLabelScanner` takes a `paused` flag and hands its foot a shutter. `BarcodeLogView` becomes `CameraLogView`, shown for both `.scan` and `.camera` where there's a live camera, so switching modes changes a parameter of the same scanner instead of swapping views (the camera keeps running). The rules (which screen, whether the switch shows, the hints) are a small `CameraMode` type with unit tests.

**Tech Stack:** Swift 6, SwiftUI, AVFoundation (`AVCapturePhotoOutput`), PhotosUI, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-08-macro-camera-modes-design.md`

## Global Constraints

- Work in the worktree `.claude/worktrees/macro-camera-modes` on branch `claude/macro-camera-modes`; commit only your own files.
- App text says Stadig Macro; no other fitness brand's name anywhere.
- No third-party dependencies. Never edit `*.xcodeproj`, schemes or test plans by hand (new files in `Apps/MacroTrack/iOS/` need nothing: synchronized folders).
- Swift 6 strict concurrency: app code is `@MainActor` by default; `LiveCamera` is `nonisolated` and `@unchecked Sendable`, its work on its one shared queue.
- Screens use `Components/Stadig.swift` (`Ink`, `InkSegmented`, `InkChip`); no system greys, no new accent colours.
- No force unwraps or `try!` on data from files or the camera; log or show errors that matter.
- Interactive views get `accessibilityIdentifier("screen.element")` and readable labels.
- Comments say why, in the code's plain voice. swift-format: 4 spaces, 150 columns (`Scripts/build.sh lint`).
- Done means: lint clean, zero warnings, `Scripts/build.sh unit macro` passes, and Stadig Macro builds for the iOS simulator (`Scripts/build.sh macro`), `mac macro` and `vision macro`.

## Review Focus

1. **Switching Barcode ↔ Photo must not restart the camera.** The scanner has to stay the same SwiftUI view across the switch (same branch, same `.id(scanID)`). Check: Task 3, step 6, by hand with `-liveScanDemo`.
2. **A barcode in view in Photo mode is never looked up.** Pinned by `aPausedScanLooksNothingUp` (Task 1).
3. **A label photo from "Not in the food database" keeps its barcode.** The food it makes must carry the scanned code. Check: Task 3, step 6, by hand (Type the barcode → an unknown code → Photograph the label → shutter → the label's review saves with that code).
4. **A double tap on a shutter reads once.** The shutter is disabled while a still is being taken. Check: Task 3, step 6, by hand.
5. **A read that finds no food comes back to the camera with the reason.** Pinned by `photoHintIsTheReadsProblem` (Task 1). Back on the camera by hand in Task 3, step 6.

---

### Task 1: The camera's rules, and a scan that can pause

**Files:**
- Create: `Apps/MacroTrack/iOS/Log/CameraMode.swift`
- Modify: `Apps/MacroTrack/iOS/Log/LiveLabelScanner.swift` (`LiveScan`: `paused`, guards in `add` and `barcodeSeen`)
- Test: `Apps/MacroTrack/Tests/CameraModeTests.swift` (new), `Apps/MacroTrack/Tests/LoggerSessionTests.swift` (two tests)

**Interfaces:**
- Produces:
  ```swift
  /// What the food camera is doing: reading barcodes and labels live, or framing a photo of the plate.
  enum CameraMode: Hashable {
      case barcode, photo
      init(_ mode: LogMode)              // .camera, .photoLibrary → .photo; anything else → .barcode
      var logMode: LogMode               // .barcode → .scan, .photo → .camera
      static func showsCamera(_ mode: LogMode, liveCamera: Bool) -> Bool
      static func switchShows(composer: Bool, canSeePhotos: Bool, review: MealReview?) -> Bool
      static func hint(_ mode: CameraMode, labelShot: Bool, problem: String?) -> String?
  }
  // LiveScan (MainActor, Observable):
  var paused: Bool   // default false; while true, add(_:parsed:aspect:) and barcodeSeen(_:_:) do nothing
  ```
- Copy, exactly: plate hint `"Get the whole plate in the frame."`; label hint `"Fill the frame with the Nutrition Facts, then take the photo."`

- [ ] **Step 1: Write the failing tests** in `CameraModeTests.swift` (`@MainActor struct CameraModeTests`, Swift Testing):
  - `scanAlwaysOpensTheCameraScreen`: `showsCamera(.scan, liveCamera: true)` and `showsCamera(.scan, liveCamera: false)` are both true (without a camera that screen types the barcode).
  - `photoOpensTheCameraOnlyWhereThereIsOne`: `showsCamera(.camera, liveCamera: true)` true; `(.camera, false)` false; `(.photoLibrary, true)` false; `(.search, true)`, `(.describe, true)`, `(.quickAdd, true)` false.
  - `modesMapBothWays`: `CameraMode(.scan) == .barcode`, `CameraMode(.camera) == .photo`, `CameraMode(.photoLibrary) == .photo`; `CameraMode.barcode.logMode == .scan`, `CameraMode.photo.logMode == .camera`.
  - `switchShowsOnThePhoneWhereTheModelSeesPhotos`: `switchShows(composer: true, canSeePhotos: true, review: nil)` true; `(composer: false, canSeePhotos: true, review: nil)` false (the pane has its ribbon); `(composer: true, canSeePhotos: false, review: nil)` false.
  - `aWaitingPhotoReviewKeepsTheSwitch`: with `canSeePhotos: false` and a `MealReview` whose `mode` is `.camera` → true; with a review on `.describe` → false. (Build the review as `LoggerSessionTests.review(_:mode:)` does: `TestEnvironment().model()`, `model.onboard()`, a `MealGuess` with one banana `GuessedItem`.)
  - `barcodeHasNoHintOfItsOwn`: `hint(.barcode, labelShot: false, problem: nil) == nil`.
  - `labelShotHint`: `hint(.barcode, labelShot: true, problem: nil) == "Fill the frame with the Nutrition Facts, then take the photo."`
  - `plateHint`: `hint(.photo, labelShot: false, problem: nil) == "Get the whole plate in the frame."`; `hint(.photo, labelShot: true, problem: nil)` is the plate hint too (Photo wins).
  - `photoHintIsTheReadsProblem`: `hint(.photo, labelShot: false, problem: "Couldn't see any food in that photo.") == "Couldn't see any food in that photo."`
  - `aPausedScanLooksNothingUp`: `LiveScan(kind: .food, lookup: { _, _ in calls += 1; return nil }, finish: { _ in })`; `scan.paused = true`; `scan.barcodeSeen("036000291452", .upcA)` → `calls == 0`, `scan.newBarcode == nil`; then `scan.paused = false`; same call → `calls == 1`, `scan.newBarcode == "036000291452"`.

  In `LoggerSessionTests.swift`, beside `goingBetweenTheCameraAndThePhotoLibraryDoesntStopARead`:
  - `switchingToBarcodeKeepsAPhotoReview`: `LoggerSession(mode: .camera)`, `session.review = try review(model, mode: .camera)`; `session.mode = .scan`; `session.mode = .camera` → `session.review?.mode == .camera`, `session.review?.items.count == 2`.
  - `switchingToBarcodeStopsAPhotoRead`: `LoggerSession(mode: .camera)`, `session.startRead(.photo, model) { .nothing("") }`, `let read = try #require(session.read)`; `session.mode = .scan` → `read.isCancelled`, `!session.reading`.

- [ ] **Step 2: Run them and see them fail**
  Run: `ONLY=CameraModeTests,LoggerSessionTests Scripts/build.sh unit macro`
  Expected: build fails, `cannot find 'CameraMode' in scope` (and `paused` not a member of `LiveScan`).

- [ ] **Step 3: Implement `CameraMode` in `CameraMode.swift` and `LiveScan.paused`**
  `switchShows` is `composer && (canSeePhotos || review?.mode.isPhoto == true)`. `hint` returns the problem or the plate hint for `.photo`, the label hint for `.barcode` with `labelShot`, else nil. In `LiveScan`, `add` and `barcodeSeen` return at once while `paused` (frames already in flight when Photo is picked land after it). Doc comments on each say why, as the spec does (the pane's ribbon, a waiting review, Photo never looks anything up).

- [ ] **Step 4: Run them and see them pass**
  Run: `ONLY=CameraModeTests,LoggerSessionTests Scripts/build.sh unit macro`
  Expected: all pass (the two session tests may already pass on today's `didSet`; they pin it).

- [ ] **Step 5: Lint and commit**
  Run: `Scripts/build.sh lint` → clean. Commit the three files: "Give Stadig Macro's camera its rules, and let a live scan pause".

---

### Task 2: The scanner's camera takes stills and stops reading on cue

**Files:**
- Modify: `Apps/MacroTrack/iOS/Platform/LiveCamera.swift`
- Modify: `Apps/MacroTrack/iOS/Log/LiveLabelScanner.swift` (`LiveLabelScanner`, iOS and the non-iOS stub)
- Modify: `Apps/MacroTrack/iOS/Supplements/SupplementsView.swift:312-327` (the new `foot` signature)

**Interfaces:**
- Consumes: `LiveScan.paused` (Task 1).
- Produces:
  ```swift
  // LiveCamera
  func takePhoto() async -> Data?       // file data (JPEG/HEIC with orientation) from the running session; nil if not running or it failed
  func setReading(_ reading: Bool)      // false: frames and barcodes go to no handler; the preview and the torch carry on

  // LiveLabelScanner.swift, outside #if os(iOS) so every platform compiles:
  /// A still from the scanner's camera, for a photo of the plate or of a label.
  struct StillShutter {
      let ready: Bool                                            // a camera (or the demo's frames) is there and allowed
      let take: @MainActor (_ maxDimension: Int) async -> CGImage?   // upright, at most maxDimension on its long side
  }

  // LiveLabelScanner.init gains, before `menu`:
  paused: Bool = false, hint: String? = nil,
  // and `foot` becomes:
  @ViewBuilder foot: @escaping (_ reading: Bool, _ shutter: StillShutter) -> Foot
  ```

- [ ] **Step 1: Add the still to `LiveCamera`**
  In `configure()`, add an `AVCapturePhotoOutput` when `session.canAddOutput` allows, with its connection's `videoRotationAngle` 90 where supported (portrait, as the frames). `takePhoto()` captures on the shared queue with a per-capture `AVCapturePhotoCaptureDelegate` holding a `CheckedContinuation<Data?, Never>`, resuming exactly once (`fileDataRepresentation()` or nil on error, logged with `Logger`). Returns nil at once when the session isn't running. `Handlers` gains `reading = true`; `captureOutput` and `metadataOutput` skip their handlers while it's false; `setReading` sets it under the lock; `start` sets it back to true.

- [ ] **Step 2: Give `LiveLabelScanner` its `paused`, `hint` and shutter**
  While `paused`: `scan.paused = true` and `camera.setReading(false)` (on appear and `onChange(of: paused)`, both ways); the reticle is hidden; `reading` is false (no label card); the capsule shows `hint ?? scan.hint`. The foot gets a `StillShutter` whose `ready` is `!denied && (LiveCamera.isAvailable || scan.still != nil)` and whose `take(maxDimension)`:
  - in DEBUG, when `-photo <name>` is given, prepares that file from `URL.documentsDirectory` with `PhotoInput.prepare(_:maxDimension:)`; else, when the demo is running (`scan.still != nil`), returns `scan.still`;
  - otherwise `await camera.takePhoto()` then `PhotoInput.prepare(data, maxDimension:)`.
  The non-iOS stub takes the same parameters. In `SupplementsView` the foot becomes `{ _, _ in EmptyView() }`; supplements never pause.

- [ ] **Step 3: Build and run the existing tests**
  Run: `Scripts/build.sh macro`, `Scripts/build.sh mac macro` and `Scripts/build.sh vision macro`.
  Expected: all three succeed with zero warnings. (`BarcodeLogView`'s foot closure needs `{ reading, _ in foot(reading: reading) }` to compile; Task 3 replaces it.)
  Run: `Scripts/build.sh unit macro` → all pass.

- [ ] **Step 4: Lint and commit**
  `Scripts/build.sh lint` → clean. Commit: "Let Stadig Macro's scanner camera take a still and stop reading on cue".

---

### Task 3: One camera screen with Barcode and Photo

**Files:**
- Rename: `Apps/MacroTrack/iOS/Log/BarcodeLogView.swift` → `Apps/MacroTrack/iOS/Log/CameraLogView.swift` (`git mv`; the struct becomes `CameraLogView`)
- Create: `Apps/MacroTrack/iOS/Log/CameraFoot.swift` (the switch and the two shutter bars)
- Modify: `Apps/MacroTrack/iOS/Log/MealAIViews.swift` (photo read shared; `PhotoLogView` uses it)
- Modify: `Apps/MacroTrack/iOS/Log/LoggerSheet.swift:191-200` (`LoggerContent.method` routing)

**Interfaces:**
- Consumes: `CameraMode` (Task 1); `LiveLabelScanner(paused:hint:…foot:)`, `StillShutter` (Task 2).
- Produces:
  ```swift
  struct CameraLogView: View { let session: LoggerSession; var covered = false; var composer = false }
  /// Reads a photo into the session's review, as `PhotoLogView` always has: loaded and downsampled off
  /// the main thread, shown while the model looks, then named.
  @MainActor enum MealPhotoRead {
      static func start(_ photo: @escaping () async throws -> CGImage?, note: String, session: LoggerSession, model: AppModel,
                        shown: @escaping @MainActor (CGImage?) -> Void)
      static func engine(_ model: AppModel) -> String   // "on your iPhone" / "with Private Cloud Compute", as AnalyzingView is given now
  }
  ```
- Identifiers: `camera.mode` (the switch), `camera.shutter`, `camera.choosePhoto`, `camera.note`, `camera.noteField`, `camera.labelShutter`, `camera.cancelLabel`. `scan.plate` goes (nothing tests it).

- [ ] **Step 1: Share the photo read**
  Move `PhotoLogView.analyze`'s body into `MealPhotoRead.start` (same messages, same `session.startRead(.photo, …)`); `PhotoLogView.analyze` calls it with `shown: { image = $0 }`, and its `AnalyzingView` takes `MealPhotoRead.engine(model)`. No behaviour change: `ONLY=LoggerSessionTests Scripts/build.sh unit macro` passes.

- [ ] **Step 2: Route both modes to one view**
  In `LoggerContent.method`, `if CameraMode.showsCamera(session.mode, liveCamera: LiveScan.isAvailable) { CameraLogView(session: session, covered: covered, composer: composer) } else { switch … }` with the `.scan` case gone from the switch and `.camera, .photoLibrary` still `PhotoLogView`.

- [ ] **Step 3: Build the foot views in `CameraFoot.swift`**
  - `CameraModeSwitch(session:)`: `InkSegmented` with `[(.barcode, "Barcode"), (.photo, "Photo")]`, its selection bound to `CameraMode(session.mode)` and setting `session.mode = $0.logMode`.
  - `ShutterButton(label:identifier:disabled:action:)`: the 64-pt white disc in a ring, as `BarcodeLogView.shutter` draws it now.
  - `PlateShutterBar`: a row of a `PhotosPicker` round button (`photo.on.rectangle`, "Choose a photo", `camera.choosePhoto`), the shutter ("Take the photo", `camera.shutter`), and a note round button (`text.bubble`, filled while a note is typed, "Add a note", `camera.note`); over the row while noting, a one-line field "Anything the photo can't show?" (`camera.noteField`). It reports a picked item's `Data` loader and a shutter tap to its host.
  - `LabelShutterBar`: the shutter ("Take the photo of the label", `camera.labelShutter`) and Cancel (`camera.cancelLabel`).

- [ ] **Step 4: Make `CameraLogView` the camera for both modes**
  New state: `labelShot`, `note`, `noting`, `taking`, `shown: CGImage?`; `photo` is `CameraMode(session.mode) == .photo`. Body, in this order (the scanner's branch must be the same one in both modes):
  1. `photo` with `session.review` → `MealReviewView(session:)`; `photo` while `session.reading` → `AnalyzingView(image: shown, engine: MealPhotoRead.engine(model))`.
  2. The barcode-only branches as now (supplement found, label review, reading the label), each also `!photo`; the not-found screen when `missing != nil && !labelShot && !photo`.
  3. `covered` → `Color.clear`.
  4. `LiveScan.isAvailable && (scanning || photo || labelShot)` → `LiveLabelScanner(kind: .food, …, paused: photo || labelShot, hint: CameraMode.hint(CameraMode(session.mode), labelShot: labelShot, problem: session.readProblem), …)`, keeping `.id(scanID)`.
  5. Else the typed barcode, as now.
  The foot: `labelShot` → `LabelShutterBar`; `photo` → `PlateShutterBar`; else the found food's card or "Logged…" as now. Under each (not under the label bar), `CameraModeSwitch` when `CameraMode.switchShows(composer:canSeePhotos: model.ai.canSeePhotos, review: session.review)`, else, in Barcode, the caption "Point at a barcode or the Nutrition Facts". The old plate shutter goes.
  The plate shutter: `taking = true`, `let image = await shutter.take(1280)`, `taking = false`, then `MealPhotoRead.start({ image }, note: note, session: session, model: model, shown: { shown = $0 })` (a nil image becomes the read's own "Couldn't open that photo" problem). A picked photo goes through `PhotoInput.prepare(data, maxDimension: 1280)` the same way. The label shutter takes at 2000, sets `labelShot = false`, then `read { image }`. Both shutters are disabled while `taking` or `!shutter.ready`.
  The ⋯ menu's "Photograph the label" and the not-found screen's button set `labelShot = true` (the latter also `scanning = true`, keeping `missing` so the food gets the barcode). Where there's no live scanner, not-found offers `labelPhotoChoices` as now. `capturingLabel` and `.cameraCapture` leave this view. `labelShot` is cleared when the mode changes.

- [ ] **Step 5: Build every platform, test, lint**
  Run: `Scripts/build.sh macro`, `Scripts/build.sh mac macro`, `Scripts/build.sh vision macro` → succeed, zero warnings. `Scripts/build.sh unit macro` → all pass. `Scripts/build.sh lint` → clean.

- [ ] **Step 6: Look at it in the running app** (the `run-app` skill, this checkout's simulator)
  With `-inMemoryStore -seedSampleData -liveScanDemo -log scan`: the switch shows under the camera on Barcode; Photo hides the reticle and the label card, shows the plate hint and the shutter row, and the demo's picture keeps moving (the camera wasn't rebuilt: Review Focus 1); back to Barcode, reading resumes. With `-log camera -liveScanDemo -photo <a meal photo in Documents>`: it opens on Photo; the shutter reads the photo (or, where the simulator's model can't see photos, the scanner alone shows); a double tap reads once (4). Type the barcode → an unknown code → Photograph the label → the label hint and shutter → a label review whose save carries the code (3). Screenshots of Barcode and Photo go with the report.

- [ ] **Step 7: Commit**
  Commit the renamed file, `CameraFoot.swift`, `MealAIViews.swift`, `LoggerSheet.swift`: "Give Stadig Macro one camera with Barcode and Photo".

---

### Task 4: Docs and the record

**Files:**
- Modify: `docs/macro.md` (the composer bullets at lines 7 and 23, the Scan and Photo bullets at 26–27, and the DEBUG launch arguments: `-photo` with `-liveScanDemo` now feeds the camera's shutter)
- Modify: `agent-docs/decisions.md` (the calls made without the owner: Photo mode looks nothing up; the note as a button beside the shutter; no switch in the iPad and Mac pane; the supplements scanner untouched; the store's scan screenshot left for the next release)
- Modify: `agent-docs/verification.md` (what Task 3, step 6 saw, and what wasn't: the real camera on an iPhone, which needs a device)

- [ ] **Step 1: Write them**, in the docs' own voice, saying what the app does now (no "now"/"new" framing).
- [ ] **Step 2: Lint and commit**: "Say how Stadig Macro's camera works with Barcode and Photo".
