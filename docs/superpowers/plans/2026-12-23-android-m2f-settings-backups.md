# Stadig on Android, M2f: Settings and backups — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task.

**Goal:** Stadig Lift on an Android phone gets Settings: the person's goals, schedule and measurements, training outside the gym, the gym with its plates and steps, focus areas and how training is planned, saved field by field over whatever changed meanwhile. A person can make a backup file, save or share it, and restore one, on Android or on an iPhone, whichever wrote it. They can take their data out as CSV. The app shows the credits and licences of what it ships.

**Architecture:** As M2b to M2e (`docs/android.md`): rules in packages with tests, moved out of `Apps/LiftTrack` with their bodies unchanged and called by iOS; `LiftApp` in `Android/bridge/Sources/LiftCore` answering whole screens as strict JSON; Kotlin mirrors, view models and words in `:lift:shared`; Compose in `:lift:app` and `:design`. New here: `RecordDatabase` writes a backup straight to a file, one record at a time; two backup files kept in the repo, one written by iOS's code and one by Android's, which each platform must restore; Android's document picker and share sheet, with a `FileProvider` for the share.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md` (lines 187-196 for backups, 332 for the phases). Notes: `.superpowers/sdd/2026-12-11-android-apps/m2-planning-notes.md` (line 21, section 7, rulings M2.3, M2.4 and M2.10, and the carried rows for M2f).

**Builds on:** M2b2 (the Sources sheet), M2c (Today, its Add menu and sauna question), M2d (`docs/superpowers/plans/2026-12-23-android-m2d-plan-library.md`: tabs, Plan's menu, the exercise page) and M2e (`docs/superpowers/plans/2026-12-23-android-m2e-progress-body.md`: photos, `ScoreDayRecord`, Undo). Line numbers are at `9090d6fb`. Earlier parts move some of them, so find code by symbol.

**How claims are marked:** what cites a file and line was read in the code. "(Assumed)" was not checked, and the task that relies on it says what to do if it's wrong. Nothing was built or run for this plan.

## Global Constraints

- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere, commit messages included.
- No third-party dependencies. What ships on Android is Google's libraries, Kotlin's and the Swift project's. M2f names one it already ships: `androidx.core:core` 1.18.0, for `FileProvider` (P211). The document picker is `ActivityResultContracts` in `androidx.activity` 1.13.0, already a dependency.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. When an iOS app model or view holds logic that Android needs, it moves into the package first with its body unchanged, and iOS then calls it. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Kotlin never decodes a record payload or a backup and never calculates anything. Copying a file's bytes and comparing two files is not decoding.
- Contract DTOs have no default values; an optional is nullable and a missing key decodes as null. Every DTO has a golden file in `Android/bridge/Contract/`, read by Swift's `ContractTests` and Kotlin's `ContractTest`. Every Swift DTO change lands with its Kotlin mirror in the same task. Goldens are written with `UPDATE_CONTRACT=1 STRICT=1 Scripts/build.sh android-bridge-test`, and the diff is read.
- Every user-visible Android string goes in `strings.xml`; package labels and engine sentences cross from Swift as strings. Words match iOS's exactly. The exceptions are in Rulings (P200, P202, P203, P206, P213).
- Interactive elements get `Modifier.testTag` with the iOS accessibility identifier.
- Nothing in LiftCore reads the clock: `today`, `now` and the zone come with the call.
- Typed numbers are read by LiftCore's `TypedNumber`. A write a person can repeat (a double tap, a retry) never doubles a row.
- No icon library: marks are vector drawables in the repo. No dead control. No words that promise what the build doesn't do. Readable at 200% font. Back is Navigation 3's own; no `BackHandler`.
- Progress photos leave the app in one way only: inside a backup the person makes, sent where they choose. No upload, no analytics, no copy in the gallery. The backup's own copy in the cache is removed as "Files the app makes" says. A log line names an id, a count or a size, never a value from a record, a file's name or where it went.
- No storage permission of any kind in the manifest, and no lasting access to a folder or a document.
- A backup is reported saved only after what was written has been read back and matches (P204).
- Zero warnings: `Scripts/build.sh lint`, `android-build` and `android-lint` clean. A task that changes a Swift package also passes `STRICT=1 Scripts/build.sh test <Package>` and `Scripts/build.sh unit lift`, and builds `ios`, `mac lift` and `vision lift`. One that changes SystemCore, SystemRecords or SystemStore also passes `unit macro` and builds `watch`, `macro`, `macro-watch`, `mac macro` and `vision macro`.
- Commit with explicit paths only (`git add -- <paths>`, `git commit -- <paths>`), never `git add -A`. End every commit message with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`, or the trailer of the model that wrote it.
- Drive the emulator by this checkout's serial, never the first device. `Scripts/build.sh android-shot` takes screenshots; they go in `.superpowers/sdd/2026-12-11-android-apps/m2f-shots/`.
- New LiftCore files that use `BridgeJSON` or `TypedNumber` import `BridgeSupport`.

## Check these before starting

1. **M2c to M2e weren't built when this was read.** Names from them (`MainTabs`, `PlanKey`, the page scaffold, `PageSheet`, `PlanOptionsView`, `DebugSession.seedSampleData`, the Sources sheet, M2e's held delete and photo index) come from their plans. Use what was built.
2. **The tasks that touch no file under `Android/` are 1, 2 and 3.** They can run in the engine lane while M2d and M2e are being built. Task 2 comes after M2e's Task 2, which moves `ScoreDayRecord` to SystemRecords: the golden backups hold one.
3. **Where the merges are today.** The notes say the gym's and the settings' merges move in M2f. Both have moved already: `Gym.applying(_:from:)` (`Packages/LiftEngine/Sources/LiftEngine/Gym.swift:155-175`) and `LiftSettings.saved(over:today:now:)` (`Records.swift:100-105`). The profile's is still in the app model.
4. **`TEST_RUNNER_` variables.** Task 2 writes iOS's backup from an iOS unit test, asked to by an environment variable. That `Scripts/build.sh unit lift` hands `TEST_RUNNER_UPDATE_BACKUPS` on to the simulator is assumed (xcodebuild documents the prefix). If it doesn't, set the variable in the test for one run and take it out again.
5. **What the document picker does with the name.** With `application/octet-stream`, Android's own picker is assumed to keep "Stadig Lift 2026-12-16.liftbackup" as it is, where another type would add an extension. Task 10 looks at the saved name.

## What iOS shows, and where each thing goes

Compact iPhone only. "T4" is Task 4. Paths are under `Apps/LiftTrack/iOS/`; a bare line number is `Settings/SettingsView.swift`.

### Ways in

| iOS | M2f |
|---|---|
| Today's gear, `today.settings` (`Today/TodayView.swift:174`), a sheet (`App/RootView.swift:38`) | T7, as a page (P199) |
| Plan's menu: "Focus: Shoulders", `plan.focus`, under "Next block" (`Plan/PlanView.swift:144`) | T4 (its words), T7 |
| Plan's menu: "Settings", `plan.settings` | T7 |
| Plan's menu: "Prioritise automatically" | Already M2d's |
| The sauna question's second sentence, "Settings → Gym changes it later." (`TodayView.swift:58`) | T9, once the page is there. M2c left it out. |
| "Done", `settings.done` (87) | No button: Settings is a page, and Back leaves it (P199) |

### Settings (10-103, 139-230, 285-360)

| iOS | M2f |
|---|---|
| "Stadig Lift", "Settings" (20), `settings.screen` | T7 |
| "About you", only once there's a profile (22-41) | T4, T7 |
| "Goals, schedule and experience", `settings.profile`, "Stronger, leaner · 4 days · 60 min" (92-96) | T4, T7, T8 |
| "Training outside the gym", `settings.outside`, "BJJ Tue, Thu · Yoga Sat" (99-102) | T4, T7, T8. With none: "None yet." The Health sentence waits for M3 (P200). |
| Footer "Shared with the other apps in the family, so it's asked once." (39) | **Not shown** until M2g: nothing on Android shares it yet (P200) |
| "Gym": "Equipment and plates", `settings.gym` (43-55) | T4, T5, T7, T9 |
| "Where the numbers come from": "Sources", `settings.sources` (56-66) | T7, over M2b2's list |
| "Heart-rate guided rest" and the section's footer (145, 166) | **Not shown** until the watch reads a heart rate (M4). The stored value is kept, crosses in a backup and is never changed here (P200). |
| "Conditioning after lifting", "Mobility after training", "Prioritise automatically" (146-148) | T4, T7 |
| "Benchmark" (149-152) | T4, T7 |
| "Right now I'm" (153-159) | T4, T7 |
| "Phase from Stadig Macro" (160-162) | M2g. Android has no plan from Stadig Macro to show, so the question always stands. |
| "Supersets on short days" `settings.supersets`, "Rest-pause and drop sets" `settings.setStyles`, and their two footers (171-181) | T4, T7 |
| "Floor mode when set down", `settings.floorMode` (182-193) | M3, with the sensors (P57). The section "Session" holds nothing else, so it isn't there. |
| "Physique": "Focus", `settings.focus` (195-201) | T4, T7 |
| "Proportion targets" and its footer (202-218) | T3, T4, T7 |
| `HealthSection` (219) | M3 (Health Connect) |
| "Your data": "Export CSV" `settings.exportCSV`, "Share 6 CSV files" `settings.shareCSV` (296-303) | T2, T6, T10, with a row to save them (P213) |
| "Make a backup file" `settings.backup`, "Save or share the backup" `settings.shareBackup` (304-310) | T2, T6, T10, as two rows (P203) |
| "Restore from a backup" `settings.restore` (311-313) | T6, T10 |
| "Working through your records…" (314-319), with the three rows disabled | T10 |
| `SyncStatusRows` (320) | M7 (sync) |
| Footer (325) | T10, reworded: there is no iCloud (P202) |
| The alert "Data", `settings.messageOK`; "Restored 42 records." (256-276) | T10 |
| What Stadig Lift is part of (330) | T7: its first two sentences. "Each works on its own; together they share setup, life modes, deloads and your scores." comes with M2g (P200). |
| "Credits", `settings.drawingCredit` (335-343) | T7. M2d put it under an exercise's steps until now (P167); it leaves there. |
| Debug: "Erase everything" (344-348) | T6, T10, in debug builds only, as on iOS (P209) |
| (nothing) | A row "Licences" under Credits: T11 (P210) |

### About you (`ProfileEditor`, 379-468)

| iOS | M2f |
|---|---|
| Heading "Settings", "About you" and the family sentence (391) | T8, without the sentence until M2g (P200) |
| Goals, `settings.goal<Suffix>`, "Pick at least one", "2 picked" | T4, T8 |
| "Days a week", "4 sessions"; "Longest session", "minutes", and the sentence under it; "Preferred days", "Optional" | T4, T8 |
| "Lifting for" | T4, T8 |
| "Basics": "Standards for", "Birth year", "Height", "Weight" (kg, lb), "Length" (cm, in) | T4, T8 |
| "Schedule and goal changes shape the next block. The current block keeps its days." (436) | T8 |

### Outside the gym (`RecurringScreen`, 540-564; `Activities/ActivityViews.swift:6-158`)

| iOS | M2f |
|---|---|
| Heading, "Every week", rows `outside.activity`, "Add an activity" `outside.add` | T8 |
| "None? That's fine. Runs and classes your watch records are picked up from Health anyway." | T8, as "None? That's fine.", which onboarding on Android already says (`outside_none`); the rest waits for M3 |
| The editor: `recurring.save`, `.cancel`, `.remove` | Built for onboarding (`onboarding/RecurringSheet.kt`); T8 uses it |

### Gym (`GymEditor`, 568-712)

| iOS | M2f |
|---|---|
| "Name" `gym.name`, "Plates in" | T5, T9 |
| "Kind" `gym.kind`, "Equipment" `gym.equipment`, "Fixtures" `gym.fixture`, "Recovery" `gym.recovery`, with their notes | T3, T5, T9 |
| "Loads": "Bar", "Plates", three steppers, and each machine's own steps with `gym.exerciseStep.remove` | T3, T5, T9 |
| "A machine that goes up by its own amount, like a leg press in 20s: set it in a session, from its menu's Weight steps." (663) | T9 |

### Focus (`FocusScreen`, 472-515)

| iOS | M2f |
|---|---|
| The page, from Settings or Plan (its eyebrow says which), "Areas", "1 of 2", cards `settings.focus<Suffix>` saved on each tap | T4, T7 |

### Weight steps in a session (`Session/ExerciseSteps.swift`)

| iOS | M2f |
|---|---|
| "Weight steps", `session.weightSteps`, in the exercise's menu (`Session/SessionScreen.swift:313, 548, 688`) and on a looked-at one (`SessionFocus.swift:324`) | T9. Android's answer already carries whether to offer it (`SessionContract.swift:274`). |
| The alert: "Leg Press steps", `steps.field`, `steps.save`, `steps.reset`, "Cancel" and its message | T5, T9 |

### Debug launch arguments

`-openSettings`, `-settingsPage profile|outside|gym|focus|sources` (and Android's own `licences`), `-addActivity`, with iOS's names (`docs/lift.md:391-392`): T7 and T8.

## What moves out of the iOS app

Bodies unchanged. iOS calls the moved code and behaves the same.

| From | To (LiftEngine unless said) | Task |
|---|---|---|
| `AppModel.save(profileEdits:from:)`'s merge (`App/AppModel.swift:543-562`), all but its save | `extension SharedProfile { public func applying(_ edited: SharedProfile, from original: SharedProfile) -> SharedProfile }` | 3 |
| `EditedCopy` (`Settings/SettingsView.swift:752-777`) | `public struct EditedCopy<Record: Equatable>`, with `public init(_ record: Record)` and a new `public init(value: Record, original: Record)` for a copy that comes back from Kotlin | 3 |
| The shown proportion targets (223-225) | `extension LiftSettings { public func shownProportions(for sex: BiologicalSex) -> ProportionTargets }` | 3 |
| The focus tap (499-501) | Already there: `OnboardingGuide.toggling(_:in:)` (`Onboarding.swift:80-88`) decides the same. iOS's `FocusScreen` calls it. | 3 |
| The gym's taps: equipment (614), fixtures (622), recovery with `recoveryAnswered` (632-634) | `extension Gym { public func toggling(_ equipment: Equipment) -> Gym; public func toggling(_ apparatus: Apparatus) -> Gym }`. The recovery rule holds for a recovery room only. | 3 |
| The three steppers' ranges and steps (639-647) | `extension Gym { public var dumbbellMaxRange: ClosedRange<Double>; public static let dumbbellStepRange, machineStepRange: ClosedRange<Double>; public static let stepOfSteps: Double }`: `dumbbellStep...200` by `dumbbellStep`, `0.5...10` and `1...20` by 0.5 | 3 |
| The machines' own steps, by name (684-687) | `extension Gym { public func ownSteps(in catalog: ExerciseCatalog) -> [OwnStep] }`, `public struct OwnStep: Identifiable { id, name, step }` | 3 |
| A typed step's bounds (`ExerciseSteps.swift:63-68`) | `extension GymIncrements { public static func plausibleStep(_ value: Double) -> Double? }`: over 0 and at most 100. The reading of the text stays in iOS. | 3 |
| Day and minute choices (396, 450) | Already there: `OnboardingGuide.dayOptions`, `.minuteOptions`, the same numbers. iOS calls them. | 3 |
| The CSV files and their folder's name (`AppModel.swift:1530-1542`) | `extension Export { public static func folderName(on day: Day) -> String; public static func files(_ state: LiftState) -> [ExportFile] }`, `public struct ExportFile { name, data }` | 2 |
| The backup's name (1544) | `extension Export { public static func backupName(on day: Day) -> String }` | 2 |

**Stays in iOS:** the caption lines (92-102) and `focusSummary` (517-521) are sentences put together from facts, which Kotlin does from its own strings (M2.3); LiftCore sends the labels in iOS's order. `focusDetail` (523-537) is view copy that Android already has. `save(profile:)`, `save(gym:)` and `save(settings:)` are saving and sharing.

## How a page saves, and what a change does to the block

**A page edited field by field** (About you, Outside the gym, Gym). On iOS (752-794):
1. The page opens with a copy and the original it came from.
2. While nothing in it is waiting, it takes whatever the record becomes (`catchUp(to:)`). Once something is changed here, a record that arrives doesn't touch the page.
3. On the way out, with something changed, the merge puts only the changed fields onto the record as it is at that moment. A field nobody touched here keeps what came in. Nothing is written when nothing changed.
4. For the profile a field is one of: goals, days a week, minutes, preferred days, experience, the outside activities (as one list), sex, birth year, height, the weight unit, the length unit. For the gym, `Gym.applying`: name; kind; the unit and all loads as one; equipment, fixtures and exceptions item by item; each machine's own step on its own, unless the unit changed; and once the recovery question is answered it stays answered.

On Android the page keeps the original and the draft in its view model and `SavedStateHandle` (P133's pattern). Swift makes the `EditedCopy` from the two on every call and does steps 2 and 3 with the moved code. Exercise exceptions don't show on the page, so they don't cross: Swift lays the draft's fields over the latest gym on both sides, and the merge sees no change in them.

**When it saves:** when the page is left, as on iOS, and also when the app goes to the background, because Android may end it there without another word (P197). The save runs in `LiftAppModel`'s scope, so leaving the page doesn't cancel it. If it fails, the root's snackbar says so with "Try again", and the edit is held until it's saved or the process ends.

**One setting at a time** (the toggles, the pickers, focus): saved on each tap over the settings as they are at that moment (362-373, 204-209, 499-501). The request says the new value, not "flip it", so a tap sent twice changes nothing the second time, and nothing is written when nothing changes. `LiftSettings.saved` moves the phase answer's day when that answer changed.

**What a change does to the running block.** Nothing on iOS rebuilds a block because a setting changed, and nothing does on Android. Every save reads and analyses again, and:

| Changed | What happens |
|---|---|
| Days a week, longest session | Plan and Today say the block is out of step and offer Replan (`Replan.drift`, `Replan.swift:182-212`). Not during a session or the assessment. |
| "Supersets on short days" off, with pairs in the block | The same offer. Today's session runs the lifts one after the other at once. |
| Rest-pause and drop sets, "Mobility after training" | Every screen that shows a day follows at once, and so does today's session; the stored block stays, so turning it back on brings them back. A session under way keeps what it was planned with (`docs/lift.md:162, 224, 239`). |
| "Conditioning after lifting" | The next time a day is fitted: a new block, a replan, or "Short on time today?" (`ProgramGenerator.swift:805, 960`). The stored days keep their cardio, and nothing is offered. |
| Goals, focus, experience, proportion targets, "Prioritise automatically" | The next block. No offer. |
| The gym's equipment, loads, a machine's steps | Loads round to the new steps and swaps offer what's there, from the next answer on. No offer. |
| Units | What's shown. |
| Outside activities | The recovery they spend and what Today says is later today. |

M2d answers the offer over the bridge already. Tasks 4 and 5 test that a saved change reaches it.

## Backups

**The file.** `BackupFile`, `system-backup` version 1 (`Packages/SystemRecords/Sources/SystemRecords/Backup.swift`), from the same Swift on both platforms: keys sorted, pretty-printed, whole milliseconds, every record with the schema version its row has, deletions included, photos as base64 inside their record. No extension and no media type of its own is registered on Android. The name is iOS's: "Stadig Lift 2026-12-16.liftbackup", the day in the person's zone.

**Shared files.** An iPhone's backup also holds its shared container's files. Android reads past them until M2g. Nothing of Stadig Lift's is lost by that: the profile and the life modes are records too, the calendar, summary and scores are worked out again, and the plan file is Stadig Macro's. Android writes `"shared": {}` until M2g (P196).

**Making one.** Today `RecordDatabase.exportBackup` builds every record, then the whole JSON, in memory (`RecordDatabase.swift:214-222`). With years of photos that's over a hundred megabytes at its peak. Task 2 adds a version that writes to a file, one record in memory at a time, byte for byte the same (P194).

**Never said saved unless it is.**
1. Swift writes to a temporary name in the cache, flushes it to disk (`fsync`), checks its length, then renames it. A failure removes the temporary file and is a storage error.
2. Kotlin copies it to the document the person chose, flushes where the document is a real file (a cloud provider's pipe can't be), closes it, then opens the document again and compares every byte with the file in the cache.
3. Only then does it say "Backup saved". Anything else says "The backup wasn't saved.", and the document is deleted, since half a backup under a backup's name is worse than none. If the provider won't delete it, the message says the file there isn't complete.
4. Closing the picker without choosing says nothing.
5. Nothing is ever said about a shared file: the share sheet doesn't tell the app what became of it.

**Restoring.** iOS's rules, from `RecordDatabase.importBackup` (229-255): newest wins record by record, a newer deletion deletes, a tie keeps what's here, an older schema migrates when read, a newer one is kept and not shown. It merges; it never replaces the store. Everything is in one transaction.

| The file | What happens |
|---|---|
| Not JSON, or some other JSON | "This file isn't a Stadig backup." Nothing changes. |
| Cut short or damaged | The same words, as `importBackup` already maps it. On iOS a damaged body shows Foundation's own message (owner's items). |
| From a newer format | "This backup was made by a newer version of the app. Update the app, then restore it." |
| Stadig Macro's | "This backup is from Stadig Macro. Restore it there." |
| Good, but the store fails halfway, or the app is ended | Rolled back. The store is as it was, and it can be done again. |
| The same file twice | "Restored 0 records." the second time. |
| Over 512 MB | Refused before it's copied, as not a backup (P212). |

A session in progress is left as it is, as on iOS. The words above are Swift's (`SystemStoreError.swift`) and cross in the answer (P205).

**A new phone.** On iOS a new phone gets its data from iCloud. On Android, before M7, a backup file is the only way. If the person sets up first and restores after, onboarding's newer profile, settings and assessment win over the backup's, and Plan shows the new assessment. So Android offers "Restore from a backup" on the welcome too (P206).

**After a restore or an erase, `LiftApp` drops** what it held about the old records: what it read, `savedAnswers`, `savedSettings`, `savedGymID`, M2d's next-block preview, M2e's held delete, its photo index and its score standings. It counts one write. The live session, its draft and its file stay after a restore and go after an erase, with `endings` and `finished`. **In Kotlin** every screen pulls again when the revision moves. What needs more: About you, Outside and Gym catch up unless something in them is waiting; the photo page's picture cache is emptied; and an erase takes back the rest's alarm.

### A big backup on the one Swift thread

Every screen's answer and every save wait for the Swift thread (P4, R41). While a backup is made or restored, the app doesn't freeze, because the main thread is free: "Working through your records…" shows, the screens keep what they had, and a tap that needs Swift is answered when the work is done. Logging a set in a session waits too. A rest's alarm is Android's own and rings on time.

The notes' way out, a second handle for heavy reads (m2-planning-notes.md, "Open risks"), can't be used as written. Another thread in Foundation would read `TZ` while the Swift thread sets it on a zone change, which is what P4 rules out. If it's too slow, the work is cut into steps on the same thread (P207).

**Measured in Task 10,** on the emulator with a release build of the Swift, from files made by LiftEngine's two-year lifter (`LongTraining(years: 2)`, already in its tests): one without photos and one with 100 photos of 500 KB, about 67 MB as base64.

| Measure | Goal for two years | With 100 photos |
|---|---|---|
| Making it, on the Swift thread | 3 s | 10 s |
| Restoring it into an empty store | 5 s | 15 s |
| Memory over before (`VmHWM`), making | 50 MB | 50 MB |
| Memory over before, restoring | 150 MB | 400 MB |

The goals are this plan's own, and an emulator on a Mac is quicker than a mid-range phone, so a real phone is an owner's item. Past a goal: making goes in steps of at most 200 ms, each its own call, with the same bytes; restoring reads the `records` array one record at a time, keeps the rows, and writes them in one transaction at the end. The size of the file without photos is written down for M7, whose limit is 25 MB.

### Android's own backup

The spec gives it to phase 5, M7 (line 332): a file each app writes as data changes, every record but the photos, plus the settings, with a 25 MB limit. M2f doesn't write that file, so Auto Backup stays off (P208):
- `android:allowBackup="false"` stays, and both `data_extraction_rules.xml` files (`:lift:app`, `:lift:wear`) go on excluding every domain from `cloud-backup` and `device-transfer`. The second matters: for an app that targets API 31 or later, some makers' phone-to-phone copy is said to ignore `allowBackup` (assumed), and the rules are what stops it. `fullBackupContent` isn't needed: the lowest level is 31.
- The comment in both says "it holds no data of its own yet". That's no longer so, and it changes to say why nothing is carried and what M7 puts there: an `include` of the app's `backup/` folder in both sections, and nothing else.
- A test reads the merged manifest and the rules, so nobody turns it on by the way.
- No words in the app say Android backs anything up.

### Files the app makes

| File | Where | Goes when |
|---|---|---|
| The backup | `cacheDir/share/backup/` | A new one is made, a restore or an erase succeeds, or the app starts and it's over a day old |
| The CSV files | `cacheDir/share/Stadig Lift Export 2026-12-16/` | The same |
| The file being restored | `cacheDir/restore/` | As soon as Swift has answered, in a `finally`; and at start, whatever its age |

Only `share/` is in the `FileProvider`'s paths. A shared file can't be removed at once: the app it went to may read it a little later.

## Credits and licences

What Stadig Lift's Android app ships, from the native libraries in this checkout's build folders and `libs.versions.toml`. The first two rows' licences were read in the repo. The others are assumed, and Task 11 reads each project's own licence file before it writes a line.

| What | Licence | Needs |
|---|---|---|
| Stadig Lift itself | GPL-3.0 (`LICENSE`, `README.md:146`) | The licence's text and where the source is |
| The exercise drawings (M2d) | CC BY-SA 4.0 (`Scripts/exercise-drawings/ATTRIBUTION.md`) | Who made them, the original, the licence, that they're changed: iOS's paragraph, word for word (337) |
| The Swift runtime, Foundation, Dispatch, Observation, the string and regex libraries (`libswift*`, `libFoundation*`, `libdispatch`, `libBlocksRuntime`) | Apache 2.0 with the Runtime Library Exception | The licence's text |
| ICU, inside `lib_FoundationICU.so` | The Unicode licence | Its text and copyright line |
| swift-java (`libSwiftJava.so`, `swiftkit-core`'s classes, swift-java-jni-core) | Apache 2.0 | The licence's text |
| `libc++_shared.so`, from the NDK | Apache 2.0 with LLVM exceptions | Its text |
| AndroidX, Compose and Material (`libandroidx.graphics.path.so` too), Kotlin, kotlinx, and the small groups they bring (`AllowedGroups.kt:33-41`) | Apache 2.0 | The licence's text |
| SQLite, inside `libLiftCore.so` | Public domain | Nothing. Named anyway. |
| zlib, Bionic, the log | The phone's own | Not shipped |

iOS shows the drawings' credit in Settings ▸ Credits and nothing else, since what it uses is the system's. Android's list is a page of its own, "Licences", kept by hand in the repo with two checks that fail when something ships without a line (P210).

## Order

1. SystemRecords' hardening, and a check of SQLite's source. 2. Backups to a file, the CSV files, and the two golden backups. 3. Settings' rules into LiftEngine. (1 to 3: engine lane, nothing under `Android/`.)
4. LiftCore: Settings, a setting, the profile's page. 5. LiftCore: the gym and weight steps. 6. LiftCore: backup, restore, CSV and erase.
7. Settings and Focus in Compose. 8. About you and Outside the gym. 9. Gym and Weight steps. 10. Backups on the device. 11. Licences, the backup rules, docs and the gate.

3 can run beside 1 and 2. 5 and 6 can run in either order after 4. 8, 9 and 10 need 7.

---

### Task 1: SystemRecords, hardened, and SQLite's source checked

What M1b's review carried to M2f, but for the bridge's own test (Task 4). Behaviour changes only where a rollback fails and in what an open writes.

**Files:**
- Modify: `Packages/SystemRecords/Sources/SQLiteStore/{RecordDatabase,SQLiteConnection}.swift`; `Sources/SystemRecords/{RecordRules,RecordVersion,StoredRecord}.swift` (comments only); `Package.swift` (the `unsafeFlags` comment)
- Modify: `Packages/SystemRecords/Tests/SystemRecordsTests/{RecordRulesTests,RecordDatabaseTests,RecordDatabaseUpgradeTests,Fixtures}.swift`
- Modify: `Scripts/android.sh`, `Scripts/build.sh` if its list of `android-*` commands needs it, `Scripts/android-versions.env`, `.github/workflows/android.yml`

**What changes:**
- **A failed rollback** (`RecordDatabase.swift:260-280`). After a failure, ask `sqlite3_get_autocommit` first. If SQLite has already rolled back (a full disk does that), there is nothing to do and nothing to log. If a `ROLLBACK` fails, close the connection and open the file again, so the next write can't join a transaction left open. A database in memory can't be opened again: it is closed, and the next call throws `.database`. The first error is the one thrown, as now.
- **Opening writes only when it must** (`prepare`, 64-87): the table and `user_version = 1` when the table is missing or the version is under 1. The version is read again inside that transaction. The journal and synchronous pragmas stay on every open.
- **Doc comments** on `RecordCoding`, `RecordVersion`'s init and fields, `RecordOrder` and `RowKey`; and the sentence lost in the move, above `deletionStamp`: "Writing it into every row of the record replaces the tombstone, so other devices agree."
- **`unsafeFlags`** (`Package.swift:24-37`): the comment says these flags matter on the Mac too, where `swift test` in this package compiles CSQLite, and that a package fetched by version couldn't use this one because of them.
- **SQLite's source.** `android_sqlite_check` compares SHA-256 of the committed `sqlite3.c` and `include/sqlite3.h` with `SQLITE_C_SHA256` and `SQLITE_H_SHA256` in `android-versions.env`, prints the file that differs and fails. `android_sqlite_update` prints both sums for the env file. To set them the first time, run `android_sqlite_update` (it checks the zip against sqlite.org's SHA3-256) and see that git shows no change. The new function goes in the script's list of callable ones (P2). CI's Android build runs it before the packages.

**Tests first:**
- `RecordRulesTests`: `aTombstoneStillHoldingItsPayloadNeedsWriting`, which fails if `|| !payload.isEmpty` goes (`RecordRules.swift:33-35`; the fixture empties a deletion's payload, so this one makes its version by hand); `aBackupsOrderIsTimeBeforeId`, with the later record under the smaller id.
- `RecordDatabaseTests`: `aRollbackSQLiteDidItselfIsNoError`; `aFailedRollbackOpensTheFileAgain` (a save after it lands, and the failed batch isn't there), through a test hook beside `nextCommitFailure`; `aFailedRollbackInMemoryRefusesTheNextCall`; `openingAgainWritesNothing`: the main file's bytes and date are the same after a second open and close.
- `RecordDatabaseUpgradeTests.anOlderRowReadsMigrated` also checks that the stored payload's bytes didn't change; `aFileWithATableAndNoVersionGetsOne`.
- Every file test removes its folder (`RecordDatabaseTests.swift:103`, `RecordDatabaseUpgradeTests.swift:19-21`).

**Look:** nothing to see.

**Run:** `lint`; `STRICT=1 Scripts/build.sh test SystemRecords`, then `SystemStore`, `LiftEngine`; `Scripts/build.sh android-test SystemRecords`; `android-packages SystemRecords`; the new check, then once with a byte of a copy changed to see it fail; the full Apple list for a SystemRecords change.

**Commit:** "Harden the SQLite store and check its committed source"

---

### Task 2: Backups straight to a file, the CSV files, and two golden backups

**Files:**
- Modify: `RecordDatabase.swift`; `Packages/LiftEngine/Sources/LiftEngine/Export.swift`; `Apps/LiftTrack/iOS/App/AppModel.swift` (1530-1544)
- Create: `Packages/LiftEngine/Tests/LiftEngineTests/{BackupGoldenTests,ExportFilesTests}.swift`; `Packages/LiftEngine/Tests/LiftEngineTests/Fixtures/Backups/{ios,android}.liftbackup` (P195)
- Modify: `RecordDatabaseTests.swift`; `Packages/SystemStore/Tests/SystemStoreTests/RecordDatabaseParityTests.swift`; `RecordMigrationTests.swift`; `Apps/LiftTrack/Tests/BackupAndMigrationTests.swift`; `docs/android.md:94`

**Interfaces produced:**

```swift
extension RecordDatabase {
    /// `exportBackup(app:created:)`'s bytes, written to `url` with one record in memory at a time.
    /// `url` holds the whole backup or, when this throws, whatever it held before.
    @discardableResult
    public func exportBackup(app: AppID, created: Date, to url: URL) throws(SystemStoreError) -> BackupReceipt
}
public struct BackupReceipt: Sendable, Equatable { public var bytes: Int; public var records: Int /* live ones */; public var kinds: [String: Int] }

extension Export {
    public static func backupName(on day: Day) -> String      // "Stadig Lift 2026-12-16.liftbackup"
    public static func folderName(on day: Day) -> String      // "Stadig Lift Export 2026-12-16"
    public static func files(_ state: LiftState) -> [ExportFile]
}
public struct ExportFile: Sendable { public var name: String /* "sets.csv" */; public var data: Data }
```

- **Writing:** read `kind`, `uuid` and `updatedAt` of every row, sort with `RecordRules.backupOrder`, then fetch, encode and write each record with the pretty encoder, moved in by its depth. The head and the tail (`"shared" : {}`) are the encoder's own output for an empty backup, split at its records. The test that compares bytes is what holds this to `JSONEncoder`'s layout on every platform.
- It writes to a name beside `url`, calls `fsync`, checks the length, and renames. Any failure removes that file. All reads are in one read transaction.
- `exportBackup(app:created:) -> Data` stays for the tests that compare with it. iOS keeps `RecordStore`'s.
- iOS passes `Day.today` to `folderName` and `model.today` to `backupName`, as it does now.
- **The golden backups** hold made-up data with fixed ids and dates, about 40 KB each: settings, a block and a measurement at schema 1, a life mode at 1, a profile, a gym, two finished sessions (one with a drop set), a class, a benchmark, a mobility result, a score day, a photo of a few hundred bytes, a record of a schema this app doesn't know, a kind it doesn't know, two deletions, and text with "Ø", an emoji and a quotation mark. iOS's also has the shared profile and life-mode files.
- **`ios.liftbackup` is written by iOS's code:** a test in `BackupAndMigrationTests` puts the records in through `RecordStore.importBackup` and writes `RecordStore.exportBackup`'s answer, when `UPDATE_BACKUPS` is set. Otherwise it compares every record and shared file with the golden's (`created` is the clock's, so it isn't compared).
- **`android.liftbackup` is written by `RecordDatabase`** from a restore of iOS's, at a fixed `created`, with the same variable on the Mac. On the emulator the same test must make the same bytes.
- **For measuring** (Task 10): a test that runs only when `BIG_BACKUP_DIR` is set writes `two-years.liftbackup` and `two-years-photos.liftbackup` there, from `LongTraining(years: 2)`, the second with 100 photos of 500 KB of seeded random bytes. They are never committed.

**Tests first:**
- `RecordDatabaseTests`: `aBackupFileIsTheEncodersBytes`: empty, one record, many, a deletion, a base64 payload, non-ASCII text; `aFailedWriteLeavesTheOldFile` (a folder that can't be written; a write that stops midway, through a hook) and no temporary file; `theReceiptCountsLiveRecords`.
- `BackupGoldenTests`, on the Mac and the emulator: `iOSsBackupRestores`: each record reads as expected, the old ones migrated; `whatWasRestoredIsWrittenAgainByteForByte`: equal to `android.liftbackup`; `aNewerRecordIsCarriedAndNotShown`; `aSecondRestoreChangesNothing`; `aRestoreThatFailsHalfwayChangesNothing`; `aFileCutShortIsNotABackup`: at ten lengths; `aNewerFormatSaysSo`; `StadigMacrosIsRefused`; `iOSsSharedFilesAreReadPast`.
- `BackupAndMigrationTests` (iOS): `iOSStillWritesTheGoldenBackup`; `androidsBackupRestores`: into a new `TestApp`, onboarded, with the sessions, the block, the measurement and the photo there, and exported again with the same records.
- `RecordDatabaseParityTests.backupsCrossBothWays` gains the v1 and v3 rows of the test above it, and an `insert` step.
- `RecordMigrationTests.mesocycleV1HasNoFocus`.
- `ExportFilesTests`: `theNamesAreTheDays`; `everyTableIsAFile`; `aFileStartsWithTheMarkAndHasTheHeader`.

**Look:** iOS with `-seedSampleData`: Export CSV and Make a backup file, as on `main`.

**Run:** as Task 1, with `STRICT=1 Scripts/build.sh test LiftEngine` and `android-test LiftEngine`.

**Commit:** "Write a backup straight to a file, and keep one from each platform to test against"

---

### Task 3: Settings' rules into LiftEngine

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/{SettingsEdits,GymEditing}.swift`; `Packages/LiftEngine/Tests/LiftEngineTests/{SettingsEditsTests,GymEditingTests}.swift`
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift` (543-562); `Settings/SettingsView.swift`; `Session/ExerciseSteps.swift`; `docs/lift.md` where it names the moved code

**Interfaces produced:** the rows for Task 3 in "What moves out of the iOS app", and nothing else. `EditedCopy` keeps `value`, `original`, `isPending`, `catchUp(to:)` and `saved(_:)`.

- iOS's `save(profileEdits:from:)` keeps its guard, calls `(profile ?? original).applying(edited, from: original)` and saves.
- iOS's `.editing` modifier and every view stay where they are.
- `typedStep` keeps reading the text and hands the number to `plausibleStep`.

**Tests first:**
- `SettingsEditsTests`: `onlyWhatChangedIsTaken`: each of the eleven fields on its own, over a latest that differs in all the others; `theOutsideActivitiesGoAsOneList`; `whatNobodyTouchedStays`; `aCopyCatchesUpUntilSomethingWaits`; `aCopyMadeOfTwoHalvesIsPending`; `aSavedCopyStartsAgain`; `proportionsFollowTheStandardsUntilChosen`.
- `GymEditingTests`: `aRecoveryRoomIsAnAnswerEvenTakenOut`; `aFixtureIsNoAnswer`; `aTapTwiceIsWhereItStarted` (but for the answer); `theDumbbellRangeStartsAtItsStep`; `ownStepsAreByName` ("Leg Press 2" before "Leg Press 10"); `aStepIsOverNothingAndAtMostAHundred`: 0, −1, 0.25, 100, 100.5, not a number.
- iOS's `SettingsEditsTests` pass with only the import changed, if that.

**Look:** iOS with `-seedSampleData -openSettings`, then `-settingsPage profile`, `outside`, `gym`, `focus`; change something on each and come back. The same as on `main`. The Mac's Settings window once.

**Run:** `lint`; `STRICT=1 Scripts/build.sh test LiftEngine`; `android-test LiftEngine`; `unit lift`; `ios`, `mac lift`, `vision lift`.

**Commit:** "Move Settings' edits and the gym's taps into LiftEngine"

---

### Task 4: LiftCore — Settings, one setting at a time, and the profile's page

**Files:**
- Create: `Android/bridge/Sources/LiftCore/{SettingsContract,SettingsScreen,LiftApp+Settings}.swift`; `Android/bridge/Tests/LiftCoreTests/{SettingsScreenTests,ProfileEditTests}.swift`; `Android/lift/shared/.../SettingsContract.kt`
- Modify: `PlanContract.swift` (`PlanOptionsView` gains `focus`), `Onboarding+Answers.swift` (its name lookups shared, not copied), `LiftAppTests.swift`, `ContractTests.swift`, `LiftAppBridge.kt`, `LiftAppModel.kt`, `FakeLiftAppBridge.kt`, `ContractTest.kt`
- Goldens: `settings-screen`, `settings-screen-empty`, `setting-request`, `profile-edit-request`, `profile-edit-screen` (`.json`); changed: `plan-screen`

**Interfaces produced:**

```swift
extension LiftApp {   // public
    func settingsJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String                             // SettingsScreen
    func settingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String         // AppStatus
    func profileEditJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String     // ProfileEditScreen
}
struct SettingsScreen {
    var profile: ProfileFactsView?          // nil: no "About you"
    var gym: GymFactsView
    var conditioning: Bool; var mobility: Bool; var autoPrioritise: Bool; var supersets: Bool; var setStyles: Bool
    var benchmark: String; var benchmarks: [ChoiceOption]
    var phase: String?; var phases: [ChoiceOption]                      // nil: "Not set"
    var focus: [String]; var focusAreas: [ChoiceOption]; var focusLimit: Int; var focusFull: Bool
    var proportions: String; var proportionTargets: [ChoiceOption]      // detail: the footer's first sentence
}
struct ProfileFactsView { var goals: [String] /* labels, in card order */; var daysPerWeek: Int; var minutes: Int; var outside: [OutsideFactsView] }
struct OutsideFactsView { var activity: String /* label */; var weekdays: [Int] }
struct GymFactsView { var name: String; var equipment: Int; var unit: String }
struct SettingRequest {
    var name: String        // conditioning, mobility, autoPrioritise, supersets, setStyles, benchmark, phase, proportions or focus
    var on: Bool?           // a toggle, and focus
    var choice: String?     // a raw value; for phase, nil is "Not set"
}
struct ProfileDraft {
    var goals: [String]; var daysPerWeek: Int; var minutesPerSession: Int; var preferredDays: [Int]; var experience: String
    var recurring: [RecurringAnswer]; var sex: String; var birthYear: Int?; var heightCm: Double?; var weightUnit: String; var lengthUnit: String
}
struct ProfileEditRequest { var action: String /* show, edit or save */; var original: ProfileDraft?; var draft: ProfileDraft?; var typed: TypedText? }
struct ProfileEditScreen {
    var original: ProfileDraft; var draft: ProfileDraft; var pending: Bool
    var goals: [ChoiceOption]; var dayOptions: [Int]; var minuteOptions: [Int]; var sessionLength: String
    var experience: [ChoiceOption]; var sexes: [ChoiceOption]
    var birthYears: Bounds; var shownHeight: Double?; var typedInvalid: Bool
    var activities: [ChoiceOption]; var timesOfDay: [ChoiceOption]; var newActivity: RecurringAnswer; var activityMinutes: Bounds; var intensity: Bounds
    var done: AppStatus?                    // after save
}
```
```kotlin
// LiftAppBridge, and LiftAppModel without the moment
suspend fun settings(nowMillis: Long, zoneID: String): BridgeResult<SettingsScreen>
suspend fun setting(request: SettingRequest, nowMillis: Long, zoneID: String): BridgeResult<AppStatus>
suspend fun profileEdit(request: ProfileEditRequest, nowMillis: Long, zoneID: String): BridgeResult<ProfileEditScreen>
```

- `settingJSON` changes the settings as they are now with the one value and saves `LiftSettings.saved(over:today:now:)` only if something changed. `focus` with `on` at the limit changes nothing. `heartRateGuidedRest` isn't a name it knows: `.invalidRequest` (P200).
- `profileEditJSON`: `show` with nothing answers the latest on both sides; with a copy, `EditedCopy.catchUp` decides. `edit` is the same with `typed` applied. `save` merges with `SharedProfile.applying`, stamps `updatedAt` with the call's now, saves a `ProfileRecord`, and answers `original` and `draft` as saved. With nothing pending it saves nothing and still answers `done`. With no profile it's `.invalidRequest`.
- **Typing:** `typed.field` is `birthYear` or `height`. Text that's refused sets `typedInvalid` and leaves the draft's last value (P198). Empty text clears the field.
- Goals keep the order they were tapped in, as iOS appends; the last can be taken off.
- `PlanOptionsView.focus` is the picked areas' labels, for Plan's menu.
- In `LiftAppTests`: `aNewerFileIsNewerData` already compares the file's bytes; it gains that no `-wal` or `-shm` appeared. `anUnopenablePathIsStorage` uses a path under a regular file, which no user, root included, can make.

**Tests first:**
- `SettingsScreenTests`, seeded, at 2026-12-16 12:00 Europe/Oslo: `beforeSetupThereIsNoAboutYou`; `goalsComeInCardOrder`; `eachSettingIsSavedAlone`: every name, with the others unchanged and the revision one up; `theSameValueTwiceIsOneWrite`; `aThirdAreaIsRefusedQuietly`; `aPhaseAnswerIsDatedToday`, and "Not set" clears it; `proportionsShowTheStandardUntilChosen`; `anUnknownNameOrChoiceIsRefused`; `anOldRecordsSettingsAreSavedUnderTheOneId`; `supersetsOffPutsAPairedBlockOutOfStep`: `todayJSON`'s replan row appears.
- `ProfileEditTests`: `aPageCatchesUpWhileNothingWaits`; `aWaitingEditIsKeptWhenTheProfileMoves`; `savingTouchesOnlyWhatChanged`: another write changes the height between `show` and `save`, both survive; `savingNothingWritesNothing`; `savingTwiceWritesOnce`; `aHalfTypedYearKeepsTheStoredOne`; `anEmptyYearClearsIt`; `heightReadsInTheUnitShown`; `moreDaysPutTheBlockOutOfStep`; `theAssessmentIsNeverOutOfStep`; `goalsAloneOfferNothing`.
- `ContractTests` and `ContractTest` for the files above.

**Look:** nothing yet.

**Run:** `STRICT=1 Scripts/build.sh android-bridge-test`; `android-gradle :lift:shared:testDebugUnitTest`; `android-build`; `android-lint`; `lint`.

**Commit:** "Answer Settings and the profile's page over the bridge"

---

### Task 5: LiftCore — the gym's page and weight steps

**Files:**
- Create: `Android/bridge/Sources/LiftCore/{GymContract,LiftApp+Gym}.swift`; `Android/bridge/Tests/LiftCoreTests/{GymEditTests,WeightStepTests}.swift`; `Android/lift/shared/.../GymContract.kt`
- Modify: `LiftApp+Debug.swift` (`addSauna` uses the new save), `ContractTests.swift`, the Kotlin bridge, model, fake and `ContractTest.kt`; M2c's answer to the sauna question, to share the save
- Goldens: `gym-edit-request`, `gym-edit-screen`, `weight-step-request`, `weight-step-screen`

**Interfaces produced:**

```swift
extension LiftApp {   // public
    func gymEditJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String      // GymEditScreen
    func weightStepJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String   // WeightStepScreen
}
struct GymDraft {
    var name: String; var kind: String; var unit: String
    var bar: Double; var plates: [Double]; var dumbbellStep: Double; var dumbbellMax: Double; var machineStep: Double
    var equipment: [String]; var apparatus: [String]        // raw values, in the package's order
    var ownSteps: [OwnStepValue]; var recoveryAnswered: Bool
}
struct OwnStepValue { var exerciseID: String; var step: Double }
struct GymTap {
    var what: String        // unit, kind, equipment, fixture, recovery, dumbbellMax, dumbbellStep, machineStep or clearStep
    var id: String?         // a raw value, or the exercise for clearStep
    var up: Bool?           // the three steppers
}
struct GymEditRequest { var action: String /* show, edit or save */; var original: GymDraft?; var draft: GymDraft?; var tap: GymTap? }
struct GymEditScreen {
    var original: GymDraft; var draft: GymDraft; var pending: Bool
    var kinds: [ChoiceOption]; var equipment: [ChoiceOption]; var fixtures: [ChoiceOption]; var recovery: [ChoiceOption]
    var dumbbellMax: StepperEnds; var dumbbellStep: StepperEnds; var machineStep: StepperEnds
    var ownSteps: [OwnStepView]                             // by name
    var done: AppStatus?
}
struct StepperEnds { var canLower: Bool; var canRaise: Bool }
struct OwnStepView { var exerciseID: String; var name: String; var step: Double }
struct WeightStepRequest { var action: String /* show, save or reset */; var exerciseID: String; var text: String? }
struct WeightStepScreen { var name: String; var gym: String; var unit: String; var own: Double?; var usual: Double?; var refused: Bool; var done: AppStatus? }
```

- Every tap goes to the moved functions: `converted(to:)`, `switched(to:)`, `toggling(_:)`, the ranges. A stepper's step past an end stops at the end, as SwiftUI's does (assumed; look at iOS's once).
- The name is changed in the draft by Kotlin, letter by letter, without a call.
- The saved gym is stamped now, and the settings point at it when they don't yet, in that order, as `save(gym:)` does (`AppModel.swift:587-598`). One function in LiftCore does it for this page, the weight steps, the sauna's answer and `-gymSauna`.
- `weightStepJSON` works on the person's own gym, never the crunch's stand-in (`ExerciseSteps.swift:70-76`). `save` reads the text with `TypedNumber.decimal` and `plausibleStep`; refused text answers `refused` with nothing saved. A step equal to the usual one clears the exercise's own (`Gym.setting(step:for:)`).
- An exercise that takes no step of its own is `.invalidRequest`: the menu doesn't offer it.

**Tests first:**
- `GymEditTests`: `changingTheUnitBringsItsPlates`; `changingTheKindKeepsTheNameAndTheSauna`; `aSaunaAddedMeanwhileSurvivesADumbbellRackHere`; `theLoadsGoAsOne`; `takingTheSaunaOutIsAnAnswer`: Today doesn't ask again; `dumbbellsStopAtTwoHundred`; `clearingAStepGoesBackToTheGyms`; `exceptionsAreNeverLost`: a gym with `excluded` and `included` keeps both; `aFirstGymIsSavedAndPointedAt`; `savingNothingWritesNothing`.
- `WeightStepTests`: `theFieldStartsAtItsOwnElseTheUsual`; `aCommaReadsAsAPoint`; `twentiesMoveTheSessionsNextStep`: with a session running, minus and plus move by 20; `overAHundredIsRefusedAndSaid`; `theUsualStepClearsIt`; `inACrunchItIsTheUsualGyms`; `resetTwiceIsOneWrite`.
- `ContractTests`, both sides.

**Look:** nothing yet. **Run:** as Task 4.

**Commit:** "Answer the gym's page and a machine's own steps over the bridge"

---

### Task 6: LiftCore — make a backup, restore one, the CSV files, and erase for debug

**Files:**
- Create: `Android/bridge/Sources/LiftCore/{DataContract,LiftApp+Data}.swift`; `Android/bridge/Tests/LiftCoreTests/DataTests.swift`; `Android/lift/shared/.../DataContract.kt`
- Modify: `LiftApp.swift` (one function that drops what's held), `LiftApp+Debug.swift`, `ContractTests.swift`, the Kotlin bridge, model, fake and `ContractTest.kt`
- Goldens: `backup-made`, `restore-answer`, `restore-refused`, `csv-made`

**Interfaces produced:**

```swift
extension LiftApp {   // public
    /// Makes `folder` if it isn't there and writes the backup into it.
    func makeBackupJSON(folder: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String     // BackupMade
    func restoreBackupJSON(path: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String    // RestoreAnswer
    func makeCSVJSON(folder: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String        // CSVMade
    /// Debug builds' "Erase everything".
    func debugErase(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String                         // AppStatus
}
struct BackupMade { var path: String; var name: String; var bytes: Int; var records: Int; var photos: Int }
struct RestoreAnswer { var refused: String? /* why, in Swift's words */; var records: Int; var status: AppStatus }
struct CSVMade { var files: [CSVFileView] }
struct CSVFileView { var name: String; var path: String }
```

- The name's day is `today` in the call's zone.
- **Restore** hands `importBackup` the file's bytes. `.notABackup`, `.backupFromNewerVersion` and `.backupFromOtherApp` answer `refused` with `errorDescription`; anything else throws `.storage`. A file that can't be read is `.storage`.
- After a restore: "After a restore or an erase, `LiftApp` drops" above. The records are read again before the status is made, so a restore on the welcome answers `onboarded`.
- **CSV before onboarding** answers no files, as iOS does; the row isn't reachable then.
- **Erase:** `eraseAll`, the live session and its file, and everything held. The next status isn't onboarded.
- Durations go to the log at `.notice`, with the size and the count: "Made a backup: 412 records, 1.2 MB, 84 ms".

**Tests first:** `DataTests`:
- `theBackupIsTheStoresBytes`; `theNameIsTheDayInTheZone`: 23:30 UTC on 16 December in Kiritimati says the 17th; `aFolderThatCantBeWrittenIsStorage`, and the store still answers.
- `iOSsGoldenBackupRestores`, from the file Task 2 made: onboarded, its sessions in history, its block current; `aRestoreMovesTheRevisionOnce`; `aRestoreOnTheWelcomeIsSetUp`; `aRestoreKeepsTheSessionInProgress`; `aRestoreDropsThePlannedPreviewAndTheHeldDelete`; `refusalsAreAnswersAndChangeNothing`: four files; `aStoreThatFailsHalfwayIsAsItWas`; `newerHereStaysHere`.
- `everyTableIsWritten`; `madeAgainReplacesTheFolder`.
- `anEraseStartsOver`: not onboarded, no live file, and onboarding can be finished again, which `savedSettings` left standing would break.
- `ContractTests`, both sides.

**Look:** nothing yet. **Run:** as Task 4.

**Commit:** "Make and restore Stadig Lift's backups on Android"

---

### Task 7: Compose — Settings, Focus and the ways in

**Files:**
- Create: `Android/lift/shared/.../{SettingsViewModel,SettingsText}.kt` and a test for each; `Android/lift/app/.../lift/settings/{SettingsPage,FocusPage,SettingsRows}.kt`; a gear drawable
- Modify: `MainScreen.kt`/`MainTabs.kt` (keys), `today/TodayPage.kt`, `plan/PlanPage.kt`, the exercise page (the credit leaves), `:design` `Components.kt` (a row with a switch, a row with a menu, a chip; whichever M2c to M2e didn't add), `LaunchArguments.kt`, `MainActivity.kt`, `strings.xml`
- Test: `Android/lift/app/src/androidTest/.../SettingsPageTest.kt` (device); `LaunchArgumentsTest.kt` (JVM)

**Interfaces produced:**

```kotlin
@Serializable data object SettingsKey : NavKey
@Serializable data class FocusKey(val fromPlan: Boolean) : NavKey
class SettingsViewModel(model: LiftAppModel) : ViewModel() {
    val screen: StateFlow<SettingsScreen?>
    fun set(name: String, on: Boolean); fun choose(name: String, choice: String?); fun focus(area: String, on: Boolean)
}
```

- **Where it sits:** a page on the stack of the tab it was opened from, over M2d's page scaffold, so the tab bar hides and Back returns there (P199). Today's gear is `today.settings`, beside Add.
- **Sections** in iOS's order, as ink cards with their eyebrows and footers, in the 560 dp column. The rows for pages that aren't built yet (About you, Outside, Gym, the data rows, Licences) arrive with their tasks: no row opens nothing.
- **A tap shows at once** and is sent; the answer's screen replaces it. A failure puts the old value back and the root's snackbar says so. Taps on different settings are all sent, in order; two on the same one while the first waits send the last.
- **Switch rows** are one target with `Role.Switch`, the words and the switch together. Menus are M2c's `DropdownMenu` style, the picked value said by TalkBack.
- **Words:** iOS's, but for P200 and P202. "4 days" and "9 kinds of equipment" are plurals resources, so one day is "1 day". `SettingsText` builds the captions from facts: "Stronger, leaner · 4 days · 60 min", "No goals · …", "BJJ Tue, Thu · Yoga Sat", "None", "Shoulders, Back", and Plan's "Focus: Shoulders".
- **Focus:** onboarding's cards and words (`onboarding/FocusStep.kt`), split so both pages use one composable; "Areas", "1 of 2"; the eyebrow "Settings" or "Plan". A full list's other cards are at half strength and say why to TalkBack ("Two areas are picked").
- **Sources** opens M2b2's list with every topic (`LiftSources.all`).
- **The credit** is iOS's paragraph with its links, tagged `settings.drawingCredit`. An exercise's page no longer shows it (P167 ends).
- **Arguments:** `-openSettings`; `-settingsPage focus|sources` now, the others with their pages.

**Tests first:**
- `SettingsTextTest`: each caption against iOS's English; one of each count.
- `SettingsViewModelTest`: `aTapShowsAtOnce`; `aFailurePutsItBack`; `twoSettingsAreBothSent`; `theLastTapOnOneWins`; `itAsksAgainWhenTheRevisionMoves`.
- `SettingsPageTest`, over the real bridge, seeded: `theGearOpensItAndBackReturns`; `plansMenuOpensItOnPlan`; `aSwitchStaysAfterLeaving`; `supersetsOffOffersAReplanOnPlan` (with `-strengthBlock`); `aThirdAreaCantBePicked`; `theCreditsLinksOpenTheBrowser` (the intent, not the page); `nothingNamesTheWatchHealthOrICloud`: no node on the page has those words; `atTwiceTheFontNothingIsCut`.

**Look:** `-seedSampleData -openSettings`, `SCROLL=1` and `2`, `-settingsPage focus`; `NIGHT=yes`; `FONT_SCALE=2.0`; beside iOS's with the same arguments.

**Run:** `android-gradle :lift:shared:testDebugUnitTest :lift:app:testDebugUnitTest`; `android-connected :lift:app`; `android-build`; `android-lint`.

**Commit:** "Add Settings and Focus to Stadig Lift on Android"

---

### Task 8: Compose — About you and Outside the gym

**Files:**
- Create: `ProfileEditViewModel.kt` and its test; `lift/settings/{ProfilePage,OutsidePage}.kt`; `lift/onboarding/` pieces split so both use them (goal cards stay onboarding's; the day, minute, weekday, experience, birth year, height and unit controls are shared)
- Modify: `SettingsPage.kt`, `LiftAppModel.kt` (a save that outlives its page), `LaunchArguments.kt`, `strings.xml`
- Test: `ProfilePageTest.kt`, `OutsidePageTest.kt` (device)

**Interfaces produced:**

```kotlin
@Serializable data object ProfileKey : NavKey
@Serializable data object OutsideKey : NavKey
class ProfileEditViewModel(model: LiftAppModel, saved: SavedStateHandle) : ViewModel() {
    val screen: StateFlow<ProfileEditScreen?>
    fun change(edit: (ProfileDraft) -> ProfileDraft); fun type(field: String, text: String); fun leave()
}
```

- **Both pages** edit the same `ProfileDraft`, each with its own copy, as on iOS: Outside changes only `recurring`.
- `leave()` is called when the page leaves the stack and on `ON_STOP`, sends `save` when `pending`, and does nothing otherwise. After a save the copy starts from what was saved, so coming back from Home goes on where it was.
- One call at a time; while it runs only the newest draft waits (P133). `leave()` waits for it, then saves the newest.
- The birth year's line "Enter the full year, 1926 to 2016." shows for refused text, and leaving then changes nothing about the year (P198).
- Goals are chips, two by two, "Pick at least one" or "2 picked"; the sentence under Longest session is Swift's.
- Outside's list, "Add an activity" and the sheet are onboarding's (`OutsideStep.kt`, `RecurringSheet.kt`), with this page's heading.
- **Arguments:** `-settingsPage profile|outside`, `-addActivity`.

**Tests first:**
- `ProfileEditViewModelTest`: `leavingSavesOnce`; `leavingWithNothingChangedSendsNothing`; `goingToTheBackgroundSaves`; `aFailedSaveIsKeptAndTriedAgain`; `aRecreateKeepsTheDraft`; `theNewestDraftIsWhatIsSaved`.
- `ProfilePageTest`: `aChangedDayShowsInSettings`; `aHalfTypedYearKeepsTheOldOne`; `theUnitsChangeTheHeightShown`; `backFromTheKeyboardThenBackSaves`; `atTwiceTheFontNothingIsCut`.
- `OutsidePageTest`: `anActivityAddedIsOnTodaysLater`; `anActivityIsChangedAndRemoved`; `theSheetsCancelChangesNothing`.

**Look:** both pages seeded, empty Outside, the sheet; dark; 200%; `LOCALE=nb-NO` for the height's comma.

**Run:** as Task 7.

**Commit:** "Edit goals, schedule and outside training in Android's Settings"

---

### Task 9: Compose — the gym, and Weight steps in the session

**Files:**
- Create: `GymEditViewModel.kt`, `WeightStepViewModel.kt` and their tests; `lift/settings/GymPage.kt`; `lift/session/WeightStepDialog.kt`
- Modify: `SettingsPage.kt`, `session/SessionTopBar.kt` (the exercise's menu, near 270), the looked-at exercise's menu (`ExerciseLook.kt`), Today's sauna question, `strings.xml`, `LaunchArguments.kt`
- Test: `GymPageTest.kt`, `WeightStepTest.kt` (device)

**Interfaces produced:**

```kotlin
@Serializable data object GymKey : NavKey
class GymEditViewModel(model: LiftAppModel, saved: SavedStateHandle) : ViewModel() {
    val screen: StateFlow<GymEditScreen?>
    fun rename(name: String); fun tap(tap: GymTap); fun leave()
}
class WeightStepViewModel(model: LiftAppModel, exerciseID: String, saved: SavedStateHandle) : ViewModel() {
    val state: StateFlow<WeightStepScreen?>
    fun save(text: String); fun reset()
}
```

- **Taps on the gym** are named edits, so none is dropped while one runs: they queue and go in order. Saving waits for the queue.
- **Kind** is a single choice; the other three groups are chips with a check when there and a plus when not (`HaveChip`, 716-745), each a toggle to TalkBack: "Barbell, on".
- **Loads:** "Bar", "Plates" with two decimals where they have them; "Dumbbells up to 50 kg", "Dumbbell steps of 2 kg", "Stack steps of 5 kg" with minus and plus that repeat when held; "Leg Press steps of 20 kg" with its remove button, "Use the gym's steps for Leg Press".
- **Weight steps** is a dialog with iOS's words: "Leg Press steps"; the number field; "Save"; "Use the gym's 5 kg" when it has its own; "Cancel"; "What it goes up by at Home, in kg. − and + move by it, and the sessions after plan on it." A refused number keeps the dialog open and says "Enter a number over 0, up to 100." (P202). On iOS it closes and saves nothing.
- It shows in the menu when `options.weightSteps` says so, for the current exercise and a looked-at one, and `ItemOptionsView.offersAnything()` (`SessionTopBar.kt:270`) counts it, so an exercise whose only item it is still has a menu. The dock's minus and plus move by the new step as soon as it closes.
- Today's sauna question gains iOS's second sentence: "Settings → Gym changes it later."
- **Argument:** `-settingsPage gym`.

**Tests first:**
- `GymEditViewModelTest`: `quickTapsAreAllSent`; `leavingWaitsForTheQueue`; `aRecreateKeepsTheDraft`; `renamingSendsNothingUntilItLeaves`.
- `WeightStepViewModelTest`: `aRefusedNumberStaysOpen`; `aDoubleTapSavesOnce`.
- `GymPageTest`: `aKindSetsTheEquipment`; `poundsBringPoundPlates`; `theSaunaTakenOutIsntAskedAbout`; `anOwnStepIsListedAndRemoved`; `atTwiceTheFontNothingIsCut`.
- `WeightStepTest`: `aLegPressMovesInTwenties`: set 20 in the session, plus moves by 20, and Gym lists it; `anExerciseWithoutStepsHasNoRow`.

**Look:** the gym page in three scrolls, kg and lb; the dialog over a session, and with a refused number; dark; 200%.

**Run:** as Task 7.

**Commit:** "Edit the gym and a machine's weight steps on Android"

---

### Task 10: Backups on the device: save, share, restore and CSV

**Files:**
- Create: `Android/lift/app/.../lift/data/{AppFiles,DocumentWriter,ShareFiles}.kt`; `lift/settings/DataSection.kt`; `shared/{DataViewModel,DataText}.kt` and tests; `res/xml/shared_files.xml`
- Modify: `AndroidManifest.xml` (the provider), `libs.versions.toml`, `Android/lift/app/build.gradle.kts` (the dependency, and the golden backups as device-test assets from `Packages/LiftEngine/Tests/LiftEngineTests/Fixtures/Backups`), `verification-metadata.xml` if it changes, `LiftAppModel.kt`, `LiftApplication.kt` (old files at start), `onboarding/WelcomeStep.kt`, `body/PhotosPage.kt`, `SettingsPage.kt`, `strings.xml`
- Test: `DataViewModelTest.kt` (JVM); `DocumentWriterTest.kt`, `BackupDeviceTest.kt`, `DataSectionTest.kt` (device)

**Interfaces produced:**

```kotlin
/** Copies a file to a document and proves it arrived. */
class DocumentWriter(private val documents: Documents) { suspend fun save(file: File, to: Uri): SaveResult }
sealed interface SaveResult { data object Saved : SaveResult; data class NotSaved(val partLeft: Boolean) : SaveResult }
interface Documents { fun openToWrite(uri: Uri): ParcelFileDescriptor?; fun openToRead(uri: Uri): InputStream?; fun delete(uri: Uri): Boolean }

class DataViewModel(model: LiftAppModel, files: AppFiles, saved: SavedStateHandle) : ViewModel() {
    val state: StateFlow<DataState>       // working; the backup made; the CSV files made; a message to show
    fun makeBackup(); fun saveBackup(to: Uri); fun makeCSV(); fun saveCSV(folder: Uri); fun restore(from: Uri); fun messageRead()
}
```

- **The work belongs to `LiftAppModel`,** which has one piece of data work at a time and its state, so leaving Settings doesn't stop it, and coming back shows it still going or its message. If the process ends, nothing is half done (Swift renames, or rolls back) and the cache is tidied at the next start.
- **Backup:** "Make a backup file"; then "Save the backup" (`settings.saveBackup`) and "Share the backup" (`settings.shareBackup`) in its place (P203). Save is `CreateDocument("application/octet-stream")` with Swift's name. The made file's path is in `SavedStateHandle`; if the cache lost it while the picker was up, it's made again before it's written. A change of the revision puts the row back to "Make a backup file", so nobody saves yesterday's.
- **Writing:** "Never said saved unless it is", above. The document is opened with "wt", or "rwt" where that's refused.
- **Share:** `ACTION_SEND` through `Intent.createChooser`, the file as `EXTRA_STREAM` and as `ClipData`, `FLAG_GRANT_READ_URI_PERMISSION`, `application/octet-stream`. The provider is `androidx.core.content.FileProvider`, authority `${applicationId}.files`, not exported, with `<cache-path name="share" path="share/"/>` and nothing else. It runs before `Application.onCreate` and never calls Swift, so P4 holds.
- **CSV:** "Export CSV"; then "Save 6 CSV files" (`settings.saveCSV`, a folder picked with `OpenDocumentTree`, no lasting permission taken; each file written as a backup is) and "Share 6 CSV files" (`settings.shareCSV`, `ACTION_SEND_MULTIPLE`, `text/csv`) (P213).
- **Restore:** `OpenDocument` for any type, since no picker knows the extension and iOS's filter doesn't exist here. The bytes are copied to `cacheDir/restore/` (stopping past 512 MB, P212), handed to Swift, and removed in a `finally`. Then a dialog "Data" with "Restored 42 records." or Swift's words, and "OK" `settings.messageOK`.
- **The welcome** gets "Restore from a backup" (`onboarding.restore`) as a quiet button under Continue. A good one opens the app; one with no finished setup in it says how much was restored and stays (P206).
- **Beside the photos** (M2e's page), under its note: "They're kept on this phone only. A backup from Settings carries them to another."
- **Debug row** "Erase everything", in debug builds only: `debugErase`, the rest alarm taken back, the cache's files gone, and onboarding.
- While working: "Working through your records…" with a progress ring, and the three rows disabled, said to TalkBack once.

**Tests first:**
- `DataViewModelTest`: `twoTapsMakeOneBackup`; `aCancelledPickerSaysNothing`; `notSavedIsSaid`, with and without a part left; `aFileTheCacheLostIsMadeAgain`; `anEditPutsTheRowBack`; `leavingSettingsKeepsTheWork`; `theRestoreCopyIsAlwaysRemoved`: good, refused, failed.
- `DocumentWriterTest`, on real files and a fake that misbehaves: `whatIsSavedIsWhatWasMade`; `aDocumentThatStopsMidwayIsNotSaved`; `aDocumentThatSwallowsBytesIsNotSaved`: no error on writing, one byte short on reading; `aDocumentThatChangesAByteIsNotSaved`; `aPipeThatCantBeFlushedIsFine`; `aFailedDocumentIsDeleted`; `aLongerOldFileIsCutShort`.
- `BackupDeviceTest`, over the real bridge in the app's process: `anIPhonesBackupRestores`: the golden's sessions are in history and its block on Plan; `androidsBackupIsTheGolden`: that restore, written at the fixed moment, is `android.liftbackup` byte for byte; `aPhotoComesThrough`; `theOtherApps`, `aNewerOne`, `aPictureRenamed`: Swift's words, and nothing changed.
- `DataSectionTest`: `restoringOnTheWelcomeOpensToday`; `theProviderServesOnlyWhatIsShared`: a path to `lift.sqlite` or `restore/` has no address; `noStoragePermissionIsAskedFor` reads the merged manifest.

**Look, by hand:** save to Downloads, and see its name (check 5); open it again from there; share to a mail app and to another folder; fill the emulator's storage with a big file and save, which must say it wasn't saved; a cloud folder if the emulator has an account, else an owner's item. An iPhone simulator's backup, made by hand from `-seedSampleData`, restored here, and the other way. The rows, the working state, the dialogs: light, dark, 200%.

**Measure:** the table in "A big backup on the one Swift thread". Make the two files with `BIG_BACKUP_DIR`, `adb push` them to Downloads, restore each into an empty app through the picker, make a backup again; read the durations in the log and `VmHWM` in `/proc/<pid>/status` before and after. While one is restored, tap through the tabs and log a set. Write the numbers in `agent-docs/verification.md`, and take P207's way if one is past its goal. Clear the app's data afterwards.

**Run:** as Task 7, with `android-connected :lift:app`; `android-size` (the download shouldn't move); `android-bridge-test` if P207's way was needed.

**Commit:** "Save, share and restore backups on Android, and take the data out as CSV"

---

### Task 11: Licences, the backup rules, docs and the gate

Two commits: the licences and the rules; then the docs.

**Files:**
- Create: `Android/lift/app/src/main/assets/notices/` (`notices.json` and one text file for each licence); `lift/settings/LicencesPage.kt`; `Android/build-logic/.../CheckNotices.kt` and its test; `LicencesTest.kt`, `BackupRulesTest.kt` (device)
- Modify: `SettingsPage.kt`; both `data_extraction_rules.xml` (comment); `Scripts/android.sh` (`android_build` runs `checkNotices`)
- Docs: `docs/android.md` (Settings; backups; the files in the cache; line 23's "Android's own backup" said to be M7's; line 94), `docs/lift.md` (the launch arguments at 386; what Android's Settings leaves out; 112 and 140 for Android's words), `docs/package-tests.md`, `docs/shared-container.md` (Android reads past a backup's shared files), `docs/architecture.md:44`, `CLAUDE.md` (the SQLite check is no longer carried), `agent-docs/decisions.md` (P193 on), `agent-docs/verification.md`; `CHANGELOG.md` only if Android's lines are kept there by then

- **`notices.json`:** each entry has a name, a licence's text file, a copyright line where the licence wants one, the native libraries it covers by file name, and the Maven groups. Texts are copied from each project's own release at the version that ships, whole and unedited. ICU's comes from the Swift project's Foundation ICU repository at the toolchain's tag.
- **Two checks (P210):** `checkNotices`, beside `checkAllowedGroups`, fails when a group on the release classpath has no entry; `LicencesTest.everyLibraryInTheAppIsNamed` lists `lib/*/*.so` in the installed APK and fails on one that has none.
- **The page** (`settings.licences`, "Licences", "The open-source software Stadig Lift is built with"): Stadig Lift first ("Stadig Lift is free software under the GNU General Public License, version 3.", with a link to its source), then the rest by name; a row opens its text, which scrolls and can be selected.
- **`BackupRulesTest.nothingLeavesByItself`:** the installed app's `allowBackup` flag is off, and the rules exclude all five domains in both sections.

**The gate,** from clean: `lint`; `STRICT=1 Scripts/build.sh test`; `unit lift`, `unit macro`; every Apple build; `android-packages`, `android-test`, `android-bridge-test`, `android-build`, `android-lint`, `android-connected`, `android-size`; the emulator legs on CI (M2.12).
- Retake the shots of Tasks 7 to 10 on the phone, and Settings and Gym once at `SIZE=foldable` and `SIZE=tablet`.
- By hand: TalkBack through Settings, About you, Gym and a restore. The app killed with About you open and something changed: it's saved. The phone's zone changed with Settings open. `adb shell bmgr backupnow dev.svindland.stadig.lift` says the app isn't allowed.
- Install a release build once, signed with the debug key, and make, save, share and restore a backup in it: R8 shrinks it, and no test runs one.
- Read every new string once against P200: nothing says the Watch, Health, iCloud, sync or an automatic backup.

**Run:** the gate.

**Commits:** "Show what Stadig Lift is built with, and pin that nothing is backed up by itself"; "Write down Settings and backups on Android".

---

## Rulings

- **P193.** The first three tasks touch nothing under `Android/`, so they run in the engine lane. The bridge's own piece of M1b's hardening list goes with Task 4. If it's wrong: a merge.
- **P194.** `RecordDatabase` gets a second way to make a backup, straight to a file, one record at a time, held to `JSONEncoder`'s bytes by a test. Why: photos make the old way take several times the file's size in memory. If a later Foundation lays JSON out differently, the test fails and the file is still valid JSON. iOS keeps its own way.
- **P195.** The two golden backups live in LiftEngine's test fixtures, not in `Android/bridge/Contract`. Why: LiftEngine's tests run on the Mac and the emulator, and iOS's tests, the bridge's and the app's can all read them there. If it's wrong: two files move.
- **P196.** Until M2g Android reads past the shared files in an iPhone's backup and writes none. Stadig Lift loses nothing by it. An Android backup restored on an iPhone brings the profile back into Stadig Lift, but Stadig Macro there sees it only once Stadig Lift next saves it. If it's wrong: M2g's work earlier.
- **P197.** The pages save when they're left, as on iOS, and also when the app goes to the background. Why: Android ends background apps without calling them. Cost: an edit half thought through is saved if the person leaves the app in the middle.
- **P198.** Refused text in Birth year or Height leaves the stored value. On iOS a half-typed year clears it, and with P197 a locked phone would be enough to lose it. Onboarding stays as it is. If it's wrong: one branch.
- **P199.** Settings is a page on the stack of the tab it was opened from, not a sheet, and has no Done. Why: it has pages of its own, and Back is what Android people use. If it's wrong: the pages move into a sheet.
- **P200.** What has nothing behind it on Android isn't shown, and neither are words about it: heart-rate guided rest and its footer (M4), Health and the two sentences about it (M3), iCloud and the sync rows (M7), floor mode (M3), the phase from Stadig Macro, "Shared with the other apps in the family…" and "Each works on its own; together they share…" (M2g). Stored values are kept. If it's wrong: a row to add.
- **P201.** The merges, the taps and the ranges move to LiftEngine, `SharedProfile.applying` too, though the profile is SystemCore's. Its list of fields is Stadig Lift's page, not a rule both apps share. If Stadig Macro wants it, it moves down.
- **P202.** Android's own words, where iOS's would be untrue or say nothing. Your data: "Everything is yours and portable. A backup file holds every record, your progress photos too, and restores on another Android phone or an iPhone. Restoring merges: the newest copy of each record wins." Weight steps: "Enter a number over 0, up to 100." Counts of one are singular: "1 day", "Restored 1 record.".
- **P203.** "Save the backup" and "Share the backup" are two rows. iOS's share sheet has Save to Files in it; Android's has no such thing on every phone.
- **P204.** "Backup saved" is said only after the document has been read back and compared. Cost: a big file is read once more, and a cloud provider may answer from its own copy, which proves the provider has it, not that it's uploaded. The words don't claim more.
- **P205.** A refused backup is an answer with Swift's words, not an error. `BridgeProblem` carries no words, and these three sentences are iOS's. If it's wrong: three cases in Kotlin.
- **P206.** "Restore from a backup" on the welcome, which iOS doesn't have. Why: before M7 the file is the only way to a new phone, and restoring after setting up leaves onboarding's newer answers and assessment in front of the old ones. If the controller doesn't want it: one button and its test go, and Settings has to warn.
- **P207.** Backups run on the one Swift thread. If they miss their goals they are cut into steps there, never moved to a second thread or handle, which would break P4. Cost: a tap waits for as long as the measurements say.
- **P208.** Auto Backup stays off until M7, which writes the file the spec wants it to carry. Turning it on now would carry nothing, and the database is where it never goes (M1.12). Cost: until M7 only a backup file protects a person, and Settings says what that file is without saying anything is automatic.
- **P209.** "Erase everything" is for debug builds, as on iOS. A person clears the app's data in Android's settings.
- **P210.** The licences are a list kept by hand, with two checks. Google's plugin for it would add a Play services library to the app and doesn't know the Swift libraries. Cost: someone adds a line when something new ships, because the build fails until they do.
- **P211.** `androidx.core:core` is named at 1.18.0, the version the build already resolves (`verification-metadata.xml:533`), not the notes' 1.19.1. Why: nothing new ships. If 1.18.0 turns out to be only for tests or Wear, take what the phone's release classpath resolves.
- **P212.** A file over 512 MB is refused as not a backup before it's copied. Someone will pick a video, and it would be read whole into memory. That's over 700 photos. If someone really has more, the number changes.
- **P213.** The CSV files can be saved to a folder as well as shared, for the reason in P203. No lasting permission is taken. If it's wrong: one row goes.
- **P214.** A backup isn't encrypted and Android says nothing about that, as on iOS. It holds body measurements and photos in plain JSON. See the owner's items.
- **P215.** No file association: tapping a `.liftbackup` in a file manager doesn't open the app. iOS declares the type and has no handler for opening one either (`Info.plist` exports it; no document types were found there).

**Found against the notes, the spec, the docs and CLAUDE.md:**
- M2e's plan (line 796) says M2f turns Android's own backup on. The spec gives it to phase 5, M7 (P208). That sentence should change when M2e is built.
- The notes have the gym's and the settings' merges moving here; both moved in earlier parts. Only the profile's is left.
- The notes say a slow backup would run on a second handle. P4 rules out a second thread in Foundation (P207).
- The notes' backup holds "Lift's records and its own shared files". Android has no shared files before M2g (P196).
- The notes say `androidx.core` 1.19.1 is to be added; 1.18.0 is already there (P211).
- The hardening list asks for the newer-file test to check the file is untouched. It already compares the main file's bytes (`LiftAppTests.swift:208-217`); only the `-wal` and the bad path are left.
- `data_extraction_rules.xml` says the app "holds no data of its own yet". It does since M2a.
- CLAUDE.md says the check of the committed SQLite files "is carried to M2"; Task 1 makes it, and Task 11 changes the sentence.
- `docs/android.md:23` lists Auto Backup as what stands in for iCloud on a new phone. It doesn't before M7.
- Android's onboarding clears a number it refuses (`Onboarding+Answers.swift:78-96`) and M2c's check-in keeps the last one. About you keeps it (P198), so the shared code needs both.

## Owner's items

1. **Restore on the welcome (P206)**, on Android only for now. iOS could use it too: someone who turned iCloud off and has a file meets the same problem there.
2. **What a backup file says about a person.** It's plain JSON with photos in it, on both platforms. Should the apps say so where it's made, or offer a password?
3. **The drawings on Google Play.** The CC BY-SA sign-off was for the App Store (`agent-docs/decisions.md:64`). Already on the list; the credit is in place after Task 7.
4. **A real phone:** how long a two-year backup takes on a mid-range one, and saving to a cloud folder.
5. **The benchmark's stairs label**, which the owner's list already has as a trademark question, shows in Settings' picker too.
6. **iOS bugs found while reading.** Read, not run, and not planned here:
   - A damaged backup shows Foundation's decoding message: `BackupFile(data:)`'s last line throws it as it is (`Backup.swift:44`), and Settings shows `localizedDescription`. "This file isn't a Stadig backup." is there to be used.
   - Leaving About you with a half-typed birth year clears the stored one: the field sets the year to nil while it isn't a full year (`OnboardingView.swift:554`), and the page then saves that change.
   - Restoring after setting up on a new device without iCloud: onboarding's newer profile and settings win, and its new assessment is the current block over the restored one.
   - Weight steps: Save with a number that's refused closes the alert and saves nothing, without a word (`ExerciseSteps.swift:43-45`).
   - Counts of one read as plurals: "Restored 1 records." (276), "1 kinds of equipment" (48), "1 days" (95), "1 sessions" (395).
   - The gym's name can be emptied, which leaves " · 9 kinds of equipment" (48) and "at , in kg". All goals can be taken off, under words that say to pick at least one, and that is saved.
   - Export CSV before there's a profile makes nothing and says nothing (`AppModel.swift:1531`). `exportCSV` takes the day from `Day.today` and the backup from `model.today`, so the two can name different days around midnight.
   - A backup made on Android leaves Stadig Macro on that iPhone without the shared profile until Stadig Lift next saves one (P196).

## Carried on

| What | To |
|---|---|
| Shared files in a backup, written and read; the family sentences; the phase from Stadig Macro | M2g |
| Health's section and sentences; floor mode; Settings on wide screens | M3 |
| Heart-rate guided rest | M4 |
| The profile's merge and this backup code for Stadig Macro | M5g |
| Auto Backup's file and rules, its size against 25 MB (Task 10's number), sync rows, `docs/backup-format.md` | M7 |
| Licences for the Wear app and Stadig Macro, from the same files | M4, M5 |
| Opening a backup from a file manager | Not planned |

## Not settled from the code

- What M2b2 to M2e named their sheets, scaffolds, menu rows and view models, since they weren't built.
- Whether the picker keeps the backup's name with `application/octet-stream`, and whether a cloud provider takes "wt" (Task 10 looks).
- How long a big backup takes and how much memory it needs. The goals are this plan's own.
- Whether `unit lift` passes `TEST_RUNNER_` variables on.
- Whether `JSONEncoder`'s pretty layout is the same on Android's Foundation as on the Mac's. Both should come from the same Swift source; Task 2's emulator run says.
- Whether SwiftUI's stepper stops at the end of its range or refuses the step (Task 5 looks at iOS once).
- Whether R8 leaves everything the share needs. Release builds are shrunk (`stadig.android-application.gradle.kts:14-15`), and no test runs one: Task 11's gate installs a release build once and saves, shares and restores a backup in it.
