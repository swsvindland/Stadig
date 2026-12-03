# Verified, and not yet

Each entry is dated, and the newest comes first.

## Latest full check

2026-11-29, `main` at `cfa60e2` (1.1), catalogs at `catalogs-20261121-1715`: lint clean, no generator drift, all ten packages' 1,288 tests with warnings as errors, the apps' unit tests on the iPhone (Stadig Lift 117, Stadig Macro 380) and hosted in the Mac apps (116, 382), both apps built for the iPhone, the Watch, the Mac and Vision Pro with no warnings, and the UI tests on the iPhone and the iPad (Stadig Lift's iPhone tab walk after a fix to the test). Not run: the store screenshots and `Scripts/leaks.sh`. Branches merged since ran only what they touched.

Since then, 2026-11-30 (Stadig Mind's and the hub's leftovers removed, `worktree-remove-mind-hub`): lint, every package with warnings as errors (SystemCore 155, SystemStore 92), both apps' unit tests on the iPhone (Stadig Lift 118, Stadig Macro 382), Stadig Lift built for the Mac and Vision Pro with no warnings, and the site's tests. Not run: the UI tests; nothing to look at by eye, as no screen changed.

And 2026-12-01 (`SystemPurchases` deleted, `worktree-remove-purchases`): lint, no generator drift, both apps' unit tests on the iPhone (Stadig Lift 118, Stadig Macro 382), and both apps built for the Mac and Vision Pro with no warnings. Not run: the package tests (no package but the deleted one changed) and the UI tests (no screen changed).

And 2026-12-01 (Stadig Lift's Replan, `claude/wizardly-wright-6mtetm`), in a Linux cloud session with no Mac: swift-format 6.3's strict lint on every changed file; SystemCore's 157 tests and LiftEngine's 196 with warnings as errors, LiftEngine from a copy with the Watch link's zlib calls stubbed (Linux has no `NSData` compression), so its compressed-size test fails there and every other test passes. Not run: no build of Stadig Lift for any platform, its unit tests (two new in `PlanningTests`), the UI tests, and nothing looked at on a simulator. The app's changes were checked by reading only, so build them and look at Plan with `-seedSampleData -outOfStep -tab plan` first.

And 2026-12-01 (Stadig Macro's Today dashboard and Supplements tab, `worktree-today-dashboard`), after its final fix round: lint; NutritionEngine's 366 tests with warnings as errors; Stadig Macro's unit tests on the iPhone (404), the iPad (404) and hosted in the Mac app (406); the iPhone, Mac, Vision Pro and Watch apps built with warnings as errors; and its `AppUITests` on the iPhone and the iPad. Earlier on the branch: `Scripts/leaks.sh macro`, nothing of the app's on its six screens, and `Scripts/store-screenshots.sh macro` on the iPhone, iPad, iPhone Duo and Vision Pro, with a copy standing in for storeassets' import (it isn't installed here), so nothing was framed, validated or exported, and only the Today captures were kept; the final round tightened Today's first screen after them, so they're a little out of date. Not run: the other packages, Stadig Lift, the accessibility audit, and the Mac's store captures (`screencapture` needs Screen Recording for the terminal).

And 2026-12-02 (Today's layout fixes, `fix/today-layout`): lint; Stadig Macro's unit tests on the iPhone (407) and the iPad (407); the iPhone, Mac and Vision Pro apps built with warnings as errors; and its `AppUITests` on the iPhone. The first unit runs, with other sessions' builds pushing the load average to about 950, failed `personalFoodsKnowWhenTheyWereLastLogged` and `searchListsTheCorrectionOnceAndCountsItAsTheirOwn`, both waiting on the personal foods' utility-priority task; alone and in the next full runs they passed. Not run: the package tests (no package changed), the tests hosted in the Mac app and the UI tests on the iPad.

And 2026-12-03 (Log's composer across a resize, `fix/log-composer-resize`, on top of `fix/today-layout`): lint; Stadig Macro's unit tests on the iPhone (408); the iPhone, Mac and Vision Pro apps built with warnings as errors. Not run: the package tests (no package changed), the unit tests on the iPad and the Mac, and the app's own UI tests.

## Verified by hand, still current

- 2026-12-03, Stadig Macro's Log on an iPad mini (A20 Pro, iOS 27.2, `-seedSampleData`), by a throwaway UI test that resizes the window by dragging its corner (iOS 27 opens apps in resizable windows: dragged from the bottom-right corner to x 360, the window is 375 points wide, a compact width; back to x 744 it fills the screen's 756). "banana" typed in the wide Log's composer stays in the field, with its matches, at 375 points, where the composer is the tab's, and back at 756; typed on at 375, it's the same at 756. Before the fix the field at 375 was empty, "banana" was back on widening, and what was typed at 375 never reached the wide field: each width had a composer of its own. Not looked at: Split View beside another app, and the Mac and Vision Pro, which have no compact width. In the runs after 8 AM, with and without the fix, the test's way to Log (the sidebar) opened it on yesterday rather than today; not looked into.

- 2026-12-02, Stadig Macro's Today after its layout fixes (`-seedSampleData -seedToday -seedSupplements -seedMealTiming -seedPlan`, by throwaway UI tests). On a 6.1-inch iPhone 17e at accessibility5, accessibility1 and the default size, weighed in today: the page inside the screen at every size (at accessibility5 it had been 493 points wide, every section clipped), the hero's macros and Drinks' water buttons stacked at the accessibility sizes, and at the default size the Weight tile's pace on a line ("−0.86 a week, faster") with both rows of tiles clear of the composer's fade. On an iPad mini, "banana" typed in portrait's one column stays in the field, with its matches, in landscape's two columns and back in portrait (empty in landscape before). The 13-inch iPad in two columns. Not looked at: the Mac's smallest window (the threshold is unit-tested against its 756 points), Vision Pro and dark mode.
- 2026-12-01, Stadig Macro's Today dashboard and Supplements tab (`-seedSampleData`, with `-seedPlan`, `-seedToday`, `-seedSupplements` and `-seedMealTiming` as needed). Today on the iPhone in dark and light, at accessibility-large and with the trackers on and off; on a 6.1-inch iPhone 16, its first screen holding the hero, two Up next rows and both rows of tiles above the composer's fade; in two columns on the iPad in both orientations and on the Mac at 1,280 points (one column at the Mac's 900-point minimum, from DEBUG captures, not driven); and on Vision Pro and in the store captures (one column on the iPhone and the folded iPhone Duo, two on the iPad, the open Duo and Vision Pro), looked at, not driven. The Supplements tab on the iPhone, seeded, all taken and with nothing due, in the default appearance only, and Vision Pro's Supplements page with its hero and today's doses over the stack. Log's now line at 12:59 (`-seedPlan -tab log`), leading with yesterday's lunch as the saved meal it is, "Chicken and rice · 562", offered once, then the usual foods.
- 2026-12-01, iPhone and iPad, by throwaway UI tests: Up next's two Logs, the Water tile's + and its scroll to Drinks, a This-week day opening Log, Your shape pushed on Today and the composer back after it, typing and pull to refresh (on the iPad the composer, the scroll to Drinks, typing and Your shape); all four tiles, the Supplements tile opening the Supplements tab and the Last meal tile the fast; Settings' Supplements toggle turning them off (the stack's row, Today's tile and the phone's tab going) and on with no stack, the phone's tab then the ways to add one; turned off from their own page, both landing on Today (the iPad had landed on Foods until `RootView` kept the tab one update longer). In the final fix round, on the iPhone: with supplements off, yesterday's foot on Log asks for no doses (it listed them before), and a toast on Today shows over Your shape pushed on it (it was unseen before).
- 2026-11-30, iPhone, Stadig Macro's `nutrition.json` put in the App Group by hand, `-sheet nextBlock`: Stadig Lift's next block takes Stadig Macro's phase ("Stadig Macro has set your phase: lean bulk.").
- 2026-11-30, iPhone and the Mac, `-askRecovery`: Stadig Lift's Today opens on the alert "A sauna or steam room at your gym?".
- 2026-11-29, iPhone at 6:30 PM (`-seedPlan -seedToday -seedUpcoming`): Stadig Macro counts food logged for later: Today's "188 kcal left" over "1,412 eaten · 650 planned · 2,250 target", the Log tab's line, and tomorrow's 1,050 left there and in the logger.
- 2026-11-29, iPhone, iPad and the Mac (`-seedDeload`, `-seedCheckIn`): Stadig Macro's deload week on Today and on Plan beside the next check-in.
- 2026-11-29, iPhone: Stadig Macro's search puts McDonald's Big Mac first for "big mac", offers Chicken McNuggets for "mcdonalds nu", and reads "chick 200" as 200 g.
- 2026-11-29, iPhone, iPad and the Mac (`-gymSauna`): Stadig Lift's sauna on Today's hero, in today's session, on the program desk and the block's days, and in a session (`-sessionAt heat`).
- 2026-11-25, iPhone: Stadig Lift logs a typed 73 kg on 2.5 kg steps as 73 kg, and the next sets carry on at 73.
- 2026-11-25 back to 11-12, the site and GitHub: the site in `astro preview` at desktop and phone widths (pages against their artboards, links 200, text 4.5:1 or better, the support form's refusals and its sent and failed pages), stadig.dev live after the 11-21 push, and the public repository's README, security settings and "Protect main" ruleset.
- 2026-11-21, iPhone (`-showSettings`): Stadig Macro's Food data shows Open Food Facts' notice, its four link rows and the NIH's.
- 2026-11-18: Stadig Lift 1.0 (build 97) and Stadig Macro 1.0 (build 83) released on iOS by hand in App Store Connect.
- 2026-11-13, iPhone, dark and light: Apple's accessibility audit passes both apps' main screens as they were then, looked at up to accessibility3 (Stadig Macro's Today was still the thread: the dashboard and the Supplements tab haven't been audited), and the contrast audit with Increase Contrast passes Stadig Lift's Today, Body and Progress and Stadig Macro's Plan. VoiceOver labels were read, not heard.
- 2026-11-13, Vision Pro simulator: every tab of both apps, Stadig Lift's session, Stadig Macro's logger pane, meal plan and counter mode, and both ornaments.
- 2026-11-13, Watch simulators (45 and 41 mm): the main faces of both Watch apps (Stadig Lift's set, rating, rest and summary; Stadig Macro's today, log again, weigh-in and complications).
- 2026-11-13, iPad in both orientations and the Mac: both apps' wide layouts through every destination; a meal dragged to another day on the iPad's Week.
- 2026-11-13, iPhone: Stadig Lift's real finish (Save, summary, Done) and Progress's Month and Year; Stadig Macro's own targets sheet; Stadig Macro's pages scrolled to their ends clear of the composer.
- 2026-11-12, this Mac: Stadig Macro's menu bar panel with the window closed, driven by keyboard (⌘1, a typed match and Return, Esc), and an estimate from the real on-device model.
- 2026-11-12, iPad and iPhone, by temporary UI tests: Stadig Macro's counter mode (stepping, ±, a typed reading re-portioning), Stadig Lift's set Undo in the dock and the iPad's scoreboard, and Floor mode's gestures.
- 2026-11-12, iPhone (`-stubDescribe`): Stadig Macro asks "Log this for …?" before logging vague words ("whatever was in the fridge").
- 2026-11-05, this Mac: ⌘-clicked foods on Stadig Macro's Log tab go with Delete or Forward Delete, with Undo (checked before the redesign).
- 2026-11-04, this Mac: Stadig Macro left behind another app for 15 minutes comes back on today.
- 2026-10-25, iPhone 18 Pro: "Stadig Lift" and "Stadig Macro" fit under their Home Screen icons at the default text size.
- 2026-10-24, this Mac: the on-device model reads meal plan requests (`PlanAssistant().read`): "just do a high protein Japanese curry" as one dish all week, "lactose intolerant" as no dairy.
- 2026-10-23, Sam's iPhone, Stadig Macro from TestFlight: Settings showed "Not syncing" with CloudKit's error, so `SyncState` gets CloudKit's events on hardware.
- 2026-10-18, this Mac: Stadig Lift's session window closed, resumed, finished and discarded with the main window closed.

## Not verified yet

On hardware:

- Stadig Macro's 2026-11-10 fix on Sam's iPhone, where Scan opened white and the photo camera went dead.
- A real camera: live scanning's frame rate, focus and torch, its barcode detector, curved, glossy or dim labels, the Supplements scanner, photos and label photos in the app, Continuity Camera.
- Apple Intelligence on a phone: timing, the real model's reads of vague words, a phone without it, and Private Cloud Compute (it needs Apple's managed entitlement, then `SystemAIPrivateCloud` in the Info.plist).
- iCloud across devices: a second device's wait (finding records, ending on the first import, Settings before and after the Production schema deploy), duplicates converging, an edit reaching an open app, onboarding keeping a synced setup, life-mode tombstones, `FamilySync`, CloudKit on the Mac, Vision Pro and the Watch, the App Group on the Mac, and an older build on another device (own targets, a phase ended mid-week).
- Both apps on one device: seeded runs put the other app's files in a scratch folder, so Stadig Macro writing `upcoming` for Stadig Lift's next block and Stadig Lift's calendar reaching Stadig Macro's deload week are unseen.
- On a phone: the 2026-11-07 fix for dropped frames after an iCloud import, Stadig Macro's 16 ms log-path budget (measured only on a simulator), and a hold, the swipes and the bar swap under a thumb.
- Health on a device: reads, imports, the sync-id replace for workouts, deletes and Undo leaving nothing behind, a weigh-in deleted in Health leaving Stadig Macro, Stadig Macro's backfill, water and supplement writes.
- Whether deleting a logged food leaves its food correlation in Health: `HealthBridge.deleteFoods` doesn't remove correlations, and a fix could crash, so log a food on a device, delete it and query correlations for its id.
- An iPhone and a Watch together: the round trip, the phone-led session's mirrored workout and how it ends (needs Developer Mode), logging on the Watch into a phone's session (the WatchConnectivity fallback, Save, Discard, Continue on iPhone, the largest message; the engine keeps it under 16 KB).
- On a Watch: live heart rate (guided rest, recovery, zones), Double Tap, the swipes, the Crown, haptics, large text, and the 2026-10-18 changes that were only built (a stale session sent to the phone, Do This Now keeping supersets, timers per set, the context retried, unreadable files set aside, the complication's midnight entry).
- Widgets, Live Activities and complications in real system chrome: the Lock Screen, Dynamic Island, Home Screen, watch face and StandBy (`isActivityFullscreen`, the night red), the live rest and fasting bars, Your Shape over `FamilySync`, Water in fluid ounces, the Mac and Vision Pro.
- Floor mode's real motion and thresholds, haptics, the idle timer and landscape.
- Notifications and Siri: a supplement reminder's Taken (its crash fix is unseen), a fast's phase notifications, "Take my supplements", "Log water", Shortcuts.
- An iPad: another app taking the focus (`appearsActive`; Safari beside Stadig Macro for 10 minutes settles it), Split View, drag to reorder, pointer hover, a hardware keyboard.
- iOS 26: the apps target 26.1 and only iOS 27 simulators are installed.
- Accessibility: VoiceOver heard, Reduce Motion, large text on the iPad, the Mac, Vision Pro and the Watch, and the accent under Increase Contrast on a device.
- Either app's App Store page, or a download from it.

On simulators and this Mac:

- Stadig Lift: tapping an answer to the sauna alert (unit-tested), the next block's Why?, a day's Recovery card, 175 °F, the next block on the iPad, the summary on the iPad and the Mac, a typed weight in pounds off the steps.
- Stadig Macro: Plan's Plan check card and Keep my plan (no launch argument seeds a plan change), the check-in's rows in Today's Up next, food planned for later in the widgets, the Watch and the menu bar, the saved meal sheet (`-sheet meal` didn't open it) and Save as Meal.
- Stadig Macro on the Mac: the menu bar panel since its 2026-11-13 restyle, counter mode's timer sound, History's double-click, ⌘⇧M on a day ahead, ⇧-click, the Sort menu, and light mode.
- Vision Pro: hover and gaze, the ornament's labels, opened menus, onboarding.
- What the UI tests deleted on 2026-11-05 checked, now by eye only: Undo's toast under a food opened over it, the iPad pane's typing surviving a food opened beside it, a past day's foot, a hold selecting a food, a scan trying the stack first, the weigh-in opening on the last weight, and every route past the main tabs.
- Stadig Macro paths with no tests (October): the live-scan state machine, the entry editor's load and save, the time picker, the label review's commas and thousands, cancelling a meal plan mid-plan.
- `Scripts/leaks.sh lift` since the redesign.
- Stadig Lift's store screenshots since 2026-11-13; Stadig Macro's Mac captures (its Today still the thread) and the README's `macro-mac.webp` made from them; framing, validating and exporting with storeassets; and `Scripts/store-screenshots.sh` start to finish with it installed.
- Stadig Macro's Today and Supplements tab: taps through the simulator tool (it needs full Xcode selected: `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`), the other Up next rows (Review, Catch up, See plan, Got it, Not now, protein's Log), the week's food Log, the Supplements tile done, the Supplements tab and Log's meal chips in dark mode and at the accessibility sizes, saving an estimate's amount on a device, a narrow iPad split, the Mac and Vision Pro driven, Settings' Tracking on the Mac, and the Watch's Supplements page going while they're off.
- The site in Safari, Firefox, the light theme, a real phone and a screen reader; the Vercel redirects; the support form on Vercel (real headers, an issue filed, its labels); a push "Protect main" should refuse; `Scripts/fetch-catalogs.sh` from a fresh checkout.

## Known gaps

- 2026-12-02: at accessibility5 on a 6.1-inch iPhone, Stadig Macro's Today fits the screen, but inside their cards Drinks' chips cut to a letter or two ("C…") and Your shape's row to its first score ("Vitality 9…").
- 2026-11-29: "big mac" lists two Big Mac rows (USDA's 563 kcal, the survey's 535) and suggests "big y macaroni".
- 2026-11-25: Stadig Lift's weight field opens with the cursor after the weight, not selecting it.
- 2026-11-13: on Vision Pro, as on the iPad: the meal plan's narrow columns, History's truncated ones, the Week's Now chip over a 12:30 meal, faint `.secondary` footnotes on glass.
- The contrast audit with Increase Contrast fails Stadig Macro's Log tab's "+ 5 PM" slot, though it reads 10:1 or better. Today's dashboard hasn't been audited.
- Sync errors read bare ("CKErrorDomain error 2"): Core Data keeps only the domain and code.
- Still on Stadig Macro's main thread: launch's read and first analysis (about 0.9 s in Debug at 2 years) and `reload`'s sort after an import.
- The Watch doesn't recover an interrupted HealthKit workout (a relaunch starts a new one with the same sync id), and records a session as one strength workout.
- A session run from the Watch saves to Health with Save to Health off: `PhoneContext` doesn't carry the setting. It and its `Gym` decode strictly, so a new required field would set a running session aside.
- A workout imported from Health and deleted there stays in Stadig Lift.
- Progress photos from before October's quality pass stay large in the store and in sync.
- A typed body fat has no age limit, so an old reading beats this week's tape estimate.
- A weigh-in deleted in Health before a device's first read of changes stays in Stadig Macro.
- An older build that saves Stadig Macro's plan drops a phase's mid-week end, and the phase overlaps what follows by up to 6 days.
- Activities and weigh-ins take their day from the phone's current time zone.
- Two of Stadig Macro's model tests read the real clock.

## Tooling notes

- A simulator can't check a camera, Apple Intelligence (`-stubDescribe` stands in; the real model runs on this Mac), the Watch's Double Tap and Crown, a hardware keyboard's Return, Escape and arrows (XCUITest sends characters and ⌘ shortcuts only), iCloud (a store with no account waits its 10 s, then onboards), iOS 26, or two iPad apps side by side.
- Widgets, Live Activities and complications can only be drawn with `ImageRenderer` in a scratch harness, which can't draw a timer bar.
- When the simulator panel's access request goes unanswered, nothing can be tapped; a temporary UI test, deleted after, drives the taps.
- A locked Mac screen stops window captures and `unit <app> mac`.
- Under heavy load (load average in the hundreds) `unit lift` times suites out at 120 s with no assertion failing: rerun them with `ONLY=`.
- A UI test can fail after passing its steps while XCTest's `waitForPendingCrashlogs` waits 5 minutes for an unrelated crash on the Mac.
- Stadig Lift's sample data is seeded back from today: the phone's tab walk failed every weekend until 2026-11-29, and `AppModelTests`' sample summary has passed only on a Wednesday, Sunday and Monday since 2026-11-25.
- The UI test plans retry a failure once (`retryOnFailure`), so a flaky test can pass unnoticed.
- A device's logs: `log collect --device-udid <udid>` after reproducing on the installed build.
- GitHub's Monday sanitizer run has never finished clean: on 2026-11-30 the thread sanitizer passed and the address sanitizer hit the packages job's 40-minute limit.
