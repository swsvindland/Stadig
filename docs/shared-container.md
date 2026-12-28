# The shared container

Stadig Lift and Stadig Macro each own their own database and publish small files for each other into the App Group container, `group.dev.svindland.stadig` (`SystemStore`'s `SharedContainer`). The record contract under each app's database (`StoredRecord`, its migrations, the newest-wins rules, the backup file) is in `SystemRecords`, which `SystemStore` re-exports. Each file is a versioned envelope, `{schemaVersion, writtenBy, writtenAt, payload}`, written atomically under file coordination, with a change notification the other app hears. What a file is, when one is written and which copy wins are `SharedFiles`' in `SystemRecords`, where Swift on Android has them too; the App Group, the coordination and the notification are `SharedContainer`'s. The keys are the `SharedKey` extensions in `Packages/SystemRecords/Sources/SystemRecords/SharedKeys.swift`; the payload types are in `SystemCore`. A file that can't be read is named in the log by its path, the kind of error and its place in the file, with nothing of what was in it.

## The files

| File | Written by | Read by | What it is |
|---|---|---|---|
| `core/profile.json` | Stadig Lift, Stadig Macro (whichever is set up first, then either) | both, and Macro's Watch app | `SharedProfile`: setup answers asked once, training days and recurring classes |
| `core/life-modes.json` | both | both, and Macro's Watch app | `[LifeModePeriod]`: vacations, crunch and the rest, merged a period at a time with tombstones (schema 2; version 1 files decode as they are) |
| `core/calendar.json` | Stadig Lift | Stadig Macro and its Watch app | `SystemCalendar`: the current block, deloads and check-ins |
| `apps/liftTrack/summary.json` | Stadig Lift | Stadig Macro and its Watch app; the stats | `AppSummary`: stats, recent sessions, strength, fatigue, measurements, mobility, steps (schema 2 since 2026-12-15, for the new mobility tests; version 1 files decode as they are) |
| `apps/macroTrack/summary.json` | Stadig Macro | the stats | `AppSummary`: stats |
| `apps/liftTrack/scores.json`, `apps/macroTrack/scores.json` | each app its own, from its store | both, for the stats | `ScoreHistory`: the app's scores day by day, for how each has moved (schema 1, new 2026-11-13) |
| `apps/macroTrack/nutrition.json` | Stadig Macro | Stadig Lift | `NutritionSummary`: the phase and the plan's phases after it (`upcoming`, which Stadig Lift fits its blocks to), maintenance, day-by-day logging, a running fast |

What an app makes of them is in `SystemCore`. The life modes are one rule for both: `LifeModePeriod.synced(file:own:)` merges the shared ones with the app's own, a period at a time, and says which the store lacks and whether the file does. A profile edited in the other app is taken up by Stadig Macro everywhere, and by Stadig Lift on Android: `SharedProfile.adopted(over:onboarded:)` is the shared one when the app is set up and it's newer to the millisecond, or says something else in the same millisecond (or each app would keep its own for good), and `SharedProfile.newest(_:shared:)` the one an edit begins from. On Android Stadig Lift takes up all but the training days and classes, and those too when Stadig Lift itself wrote the file ([android.md](android.md#what-stadig-lift-makes-of-them)); on the Apple devices it keeps its own once it's set up. On both it puts those in the file's (`sharing(over:writtenBy:now:)`). A read that finds nothing new writes nothing, or the two apps would wake each other in turn. `NutritionSummary.inForce(today:now:timeZone:)` is Stadig Macro's plan for as long as it's worth going by (28 days, and a fast for eight), with its phase moved on to the last that has begun. It's for Android, where Stadig Lift asks it; the iPhone goes by the plan for as long as the file is there.

## Files from apps that left

Stadig had two more apps until 2026-11-11, the hub and Stadig Mind. What they wrote (`hub/…`, `apps/knowledge/…`, and the `apps/macroTrack/meals.json` Stadig Macro wrote for the hub) can still be on devices and in iCloud. Nothing reads, rewrites or deletes those files. `AppID.knowledge` and `.hub` stay cases, and so does `TrainingPriority.Source.hub`, so a profile, a life mode or a saved block either one wrote still decodes (`LegacyDataTests` in `SystemStore`).

## Between devices

The App Group only reaches the apps on one device. `FamilySync` (`SystemStore`) mirrors every file in the container into the family's CloudKit database, `iCloud.dev.svindland.stadig`, which both apps list beside their own, and writes newer copies from other devices back. Newest wins by the envelope's `writtenAt` (one no file can hold, in a damaged backup, counts as the oldest: `Date.asStamp`; so does the `updatedAt` of a profile or a life-mode period, as it's read), and a file on disk at a newer schema than the incoming copy is never replaced. It carries files by path, not by key, so a file no app reads any more travels like any other. Deletes aren't carried; the files that need them (life modes) keep tombstones inside.

## Changing a payload

The apps ship on their own schedules, so what one writes the other must still read, and so must the copy of either app someone hasn't updated.

- An optional field with a default needs no bump: older readers skip it. That's how `NutritionSummary.fast` and `NutritionSummary.upcoming` were added.
- Anything else is a schema version bump on the key, a `migrate` step on the `SharedKey`, and a migration test. A reader never overwrites a file at a newer schema than it knows.
- The two apps' summaries share a type but not a version (`AppSummary.schemaVersion(of:)`): Stadig Lift's is 2 because `mobility` can name a test an older reader doesn't know, Stadig Macro's is still 1. An older copy of either app can't read a version 2 file, and shows no training from Stadig Lift until it's updated.
- `ContractTests` in `SystemCore` hold each payload in the shape the apps write today.
- A dictionary's key is a `String`, an `Int` or a `CodingKeyRepresentable` enum. Any other makes a list in the dictionary's own order, another at every launch, and the file would be written again each time with nothing new in it: write such a one sorted, as `FatigueLoad` does. A `Set` is no better. `ContractTests` fills every payload and checks.
- Dates are whole milliseconds since 1970 (`SystemJSON`). Stamp in whole seconds: a date that doesn't come back the same looks like a change on every read.

## Stats

There are six: Strength, Physique, Endurance, Agility and Discipline from Stadig Lift, Vitality and Discipline from Stadig Macro. Each app publishes its own as `StatReading`s in its summary. There's no overall level.

The rule is that each app shows its own stats, and once both apps are set up each shows all six, labelled with the app that decides each one. The merging is `StatsBoard` in `SystemCore`, so both apps give the same answer, and `SystemStore` reads it from the container:

- `StatsBoard.lines(shared:today:timeZone:)` (`SystemStore`) reads both summaries from the container and returns a `StatLine` for each of `StatsBoard.shown`, in the same order every time. `StatsBoard.lines(lift:macro:today:timeZone:)` (`SystemCore`) is the same from summaries in hand, which is how Stadig Lift passes its own before it's written.
- `StatLine.apps` says which app a stat comes from: Stadig Lift, Stadig Macro or both. `sources` has each app's own number and label. `app` is the one that would decide it before anything is published. A stat both publish (Discipline) is the average of their scores and the worse of their trends.
- `StatsBoard.bothApps(shared:today:timeZone:)` (or `bothApps(lift:macro:…)`) says whether both are publishing. `StatsBoard.isSetUp(_:today:timeZone:)` says whether one is: its summary is fresh, whether or not there's a score in it, so somebody who set Stadig Macro up today isn't told to get it.
- A summary older than 28 days (`StatsBoard.staleDays`) counts as nothing, and a summary from any other app is ignored.

### How each has moved

Each app records its own scores as it publishes them, and publishes the history they make in `apps/<app>/scores.json` beside its summary: a `ScoreHistory` (`SystemCore`), one reading a day for each stat (the day's last, to a tenth), every one for the last nine weeks, then each week's and each month's last, and the first, for two years.

- **The app's own store keeps them, a record a day** (`ScoreDayRecord` in `SystemRecords`, kind `score-day`, its id from the day by `StableID`, the same on every platform), so they reach the person's other devices through the app's own CloudKit container a day at a time: what two devices recorded adds up, and a reinstall gets every day back. `RecordStore.recordScores(_:app:on:now:)` (`SystemStore`) saves the day's record when its scores change and returns the history all the records make, both worked out by `ScoreHistory.recorded` (`SystemRecords`); the records are all kept (a few dozen bytes a day) and only the published history is thinned. Stadig Lift on Android keeps the same records by the same rule, and publishes the same file. So does Stadig Macro on Android keep its own, though it publishes nothing yet.
- **The file is drawn from the store**, written when the history changes. `FamilySync` carries it like any other file, newest wins, so a device whose store hasn't caught up can briefly publish fewer days; it writes the rest when they arrive, and no app answers another device's copy with its own, so the two never take turns.
- `StatsBoard.lines(shared:today:)` reads both apps' histories with their summaries, and each `StatLine` carries `change`, how far it moved this month (`ScoreChange`), or nil with nothing to measure from. `StatLine.change(over:today:)` measures any `ScoreWindow`: `.month` ("+2 this month", since this date last month), `.year` ("+12 this year", since this date last year, or "+5 since October" when the readings began inside it; Stadig Lift's Progress on Year), `.since(month:)` ("+3 since August", from the score as that month began) or `.sinceCheckIn` ("since the last check-in"). Under a point either way is steady. A stat both apps publish moves by the average of their changes.
- `StatsBoard.lookBack(today:)` is the three-month window Body's Physique uses, and `StatsBoard.earlier(_:today:)` Your shape's dashed outline from it.
- It's a file of its own rather than a field of `AppSummary` because every copy of either app rewrites its summary, and an older one would drop the field each time; nothing but this version writes `scores.json`. `AppSummary` and its schema are unchanged. An app that records no history (an older copy) just shows no change for its scores.

`StatsBoardTests`, `ScoreHistoryTests` and `ContractTests` (`SystemCore`), `ScoreDaysTests` and `StableIDTests` (`SystemRecords`), `SharedStatsTests` and `LegacyDataTests` (`SystemStore`) cover it.
