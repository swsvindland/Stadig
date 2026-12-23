# App Store listing text

What's entered in App Store Connect for each app, English (U.S.): the 1.0 text as of 2026-11-13, and 1.1, set up on every platform on 2026-12-09 with the same text and a What's New. Each app has three versions, iOS (with the Watch app), macOS and visionOS (renumbered 1.1 on 2026-12-08, as it was never approved at 1.0), and all three carry the same text below; screenshots differ per platform (`Store/README.md`). App Store Connect is the source of truth; change it there and here together. The copy comes from the site (`Site/src/content/site.ts`), so a claim that changes there changes here too. Limits: subtitle 30 characters, promotional text 170, keywords 100, description 4,000.

Both apps share these:

| Field | Value |
| --- | --- |
| Price | Free, all 175 countries or regions |
| Category | Health & Fitness (Lift's second: Sports; Macro's: Food & Drink) |
| Age rating | 9+ (12+ in Brazil and Vietnam): every content question None or No, except "Health or Wellness Topics", Yes |
| Regulated medical device | No |
| Privacy Policy URL | https://stadig.dev/privacy |
| App Privacy | Data Not Collected (published) |
| Support URL | https://stadig.dev/support (the site's support form, which files a GitHub issue; the site gives no email address) |
| Copyright | 2026 Sam Svindland |
| Sign-in required | No |
| Release | Manually, after approval |

## Stadig Lift

- **Subtitle:** Strength training that adapts
- **Marketing URL:** https://stadig.dev/lift
- **Content rights:** no third-party content (the exercise library taken as our own; see `agent-docs/decisions.md`)
- **For 1.2, which has the exercise drawings:** they're Bryl Lim's and Everkinetic's, under CC BY-SA 4.0 ([whose each is](../Scripts/exercise-drawings/ATTRIBUTION.md)), so two answers change. The owner answers the first in App Store Connect; nobody has asked the artists, so don't say they've given permission.
  - Content rights: yes, it has third-party content, used under its licence.
  - Point 6 of each platform's review notes, in place of "It contains no protected third-party material; its exercise library is our own": "Its exercise library is our own. The line drawings on some exercise pages are by Everkinetic and Bryl Lim, used under the Creative Commons Attribution-ShareAlike 4.0 licence and credited in Settings, under Credits."
- **For 1.2, a point 7 in each platform's review notes** (App Review refused visionOS 1.1 of both apps on 2026-12-15 under guideline 1.4.1, for health recommendations and calculations without citations): "7. Sources: the app's health numbers and recommendations cite the studies and guidelines behind them, with links. They're in Settings, under Sources, and a Sources link on the screens that give them opens the ones for that screen (for example under Strength on Progress, and beside the estimated one-rep max in Program). Each says which rules are the app's own." On visionOS the first paragraph also ends with "Version 1.2 answers App Review's guideline 1.4.1 message on version 1.1: see point 7."
- **Promotional text:** Your program, written for you. Every set filled in and adjusted to how the last one felt. Free, with no account and no ads, and it works offline.
- **Keywords:** `workout,gym,weightlifting,RPE,progressive overload,deload,program,planner,powerlifting,log,tracker`

**What's New in 1.2** (iOS and macOS, from the changelog's Unreleased; visionOS has none, as it's the first release there):

```text
Cardio that goes up as you get fitter. Each piece has a target, like "Level 8 until 120 floors". Say how it went, and the next one asks for more, the same or less.

Mobility you measure. An hour's session has one short test for your weakest area, then drills that change from session to session. No tape measure needed.

Drawings that show how to do a drill, step by step. More are coming.

Also new:
• Look ahead or go back during a session: tap any exercise to see it, correct a set or do it now.
• Rests that fit you, shorter when you're ready early and longer when you need it.
• Strength blocks stop further from failure and add fast sets, and supersets never need two barbells.
• Blocks start on Mondays, and a deload can start the next one.
• Endurance judges VO₂ max by your age and sex as the research measured it, so your score may go up.
• Sources: the studies behind the numbers, with links, in Settings and on the screens that use them.

Fixed: short sessions keep to their time, and a superset gives you the full rest after its second lift.
```

**What's New in 1.1** (iOS and macOS, from the changelog's Unreleased; visionOS has none, as 1.1 is its first release there):

```text
Rest-pause and drop sets. In a block's hard weeks, an accessory's last two sets can become one styled set that counts as two. Settings → Training can turn them off.

Sets that climb. A week that reads well earns another work set on a lift, up to a cap set by your nutrition phase.

How was the week? Today asks how hard the sessions were, whether you recovered between them, and whether you went to your regular classes.

Also new:
• Lifts first: a session starts on its main lift, cardio follows, and mobility comes after the hour.
• A lift's rest moves down to the rest you actually take, as long as your sets keep hitting their targets.
• Replan rebuilds a block that's out of step with your settings or with Stadig Macro's plan.
• Blocks follow Stadig Macro's plan, ending when its phase does.
• Weight steps for one exercise, and supersets you can break up or turn off.

Fixed: a typed weight stays as typed, and a session that hit all its reps no longer leads to a lighter one later in the block.
```

**Description:**

```text
Stadig Lift writes your strength program, sets every weight, and adjusts each set to how the last one felt. Most training apps are notebooks: you decide what to do and they remember it. Stadig Lift decides.

ONE TAP A SET
Every set comes filled in: the weight, the reps, the plates a side. Lift it, then tap how it went: Easy, Just right or Missed. The next set adjusts, and your rest starts by itself.

A PROGRAM THAT WRITES ITSELF
• Set up once: your days, your time, your equipment and what you want from training.
• A short assessment block finds your real numbers and calibrates your effort ratings. Experienced lifters finish it early.
• Then one block, not a menu, with a Why if you want it. Five weeks and a deload by default, shorter in a cut, longer in a bulk.
• Short on time? Tap 30 or 45 minutes and today's session fits.

IT LEARNS WHETHER TO BELIEVE YOU
Everyone misjudges reps in reserve. Stadig Lift starts from your experience and rebuilds its trust in your ratings from evidence: a rep-out after a rated set shows the truth, and a heavier later set proves more was left.

A FATIGUE BUDGET
Every set has a cost, and so do runs, classes and workouts from Apple Health. Sleep, HRV, resting heart rate, soreness and stress feed the budget. When the signals stack, the deload comes early. Vacation, crunch, injury and illness modes change the plan instead of breaking it.

SCORES THAT MOVE ON REAL TESTS
Strength against bodyweight standards, Endurance from VO₂ max and resting heart rate, Agility from six short mobility tests, Physique from the tape, and Discipline from four weeks of the plan kept. Opening the app moves nothing, and each score names what's holding it back.

ON YOUR WRIST
The Apple Watch app logs and rates sets, times rest by heart rate, ending it early once you've recovered, and shows cardio's target with the clock and your heart rate. A Live Activity holds the rest timer on your iPhone.

ON EVERY SCREEN
iPhone for the gym floor. On iPad, the Mac and Apple Vision Pro, Stadig Lift lays out your whole program and the exercise library. Everything syncs through your own iCloud.

BETTER WITH STADIG MACRO
Stadig Macro learns your real maintenance and picks your phase. Use both, and a cut shortens the block and doesn't treat a stall as a problem, a bulk lengthens it, and both apps show all six scores.

FREE, PRIVATE, OFFLINE
Stadig Lift is free, all of it. No account, no ads, no analytics and no third-party code. The exercise library ships inside the app, so it works in a basement gym. Your data stays on your devices and in your iCloud. Export to CSV and back up whenever you like.

Stadig Lift gives general fitness information, not medical advice. The studies and guidelines behind its numbers are in Settings, under Sources.

Stadig is Norwegian for steady.
```

**App Review notes, iOS** (the answers to App Review's 2.1 "Information Needed" of 2026-11-14, with a recording from an iPhone attached; entered 2026-11-18, approved, and released the same day. 1.1 carries them with item 1 saying the recording is attached to version 1.0, which App Review approved on November 18, 2026):

```text
Stadig Lift is free, with no account, no sign-in and no in-app purchases. Everything works from the first launch.

1. Screen recording: attached, captured on an iPhone. It starts at launch from the Home Screen and follows a whole training session: the warm-up, each set logged with one tap, the rest timer between sets, and the check-in and summary at the end.

2. Purpose and audience: Stadig Lift is a strength-training app for people who lift weights, from beginners to experienced lifters. It writes their training program, sets every weight, and adjusts each set to how the last one felt, so they don't have to plan their training or work out progression themselves.

3. Setup and main features: launch the app and answer the onboarding questions (training days, session length, equipment, experience and goals). It writes the first session of a short assessment block. On Today, tap Start: each set comes filled in, and one tap (Easy, Just right or Missed) logs it and starts the rest timer. Plan shows the week and the block, Progress shows the scores, and Body holds measurements. On iPad, the Mac and Apple Vision Pro the sidebar adds Program and the exercise Library. No login, credentials or sample files are needed.

4. External services: none. There is no server of ours, and no third-party SDK, analytics, advertising or AI service. The app uses Apple frameworks only: CloudKit (the person's private iCloud database, to sync their own devices), HealthKit (optional, not on the Mac) and an optional Apple Watch app.

5. Regions: the app works the same in every region. It is in English, with kilograms or pounds.

6. Regulation and third-party material: Stadig Lift is a fitness app, not a medical device, and gives no medical advice. It contains no protected third-party material; its exercise library is our own.
```

**App Review notes, macOS** (the same answers for the Mac app, with a recording from the Mac attached; submitted 2026-11-21 and approved. 1.1 carries them with item 1 saying the recording is attached to version 1.0, which App Review approved):

```text
Stadig Lift is free, with no account, no sign-in and no in-app purchases. Everything works from the first launch. This is the native Mac version of the same app (one universal purchase), whose iOS version App Review approved and which has been on the App Store since November 18, 2026.

1. Screen recording: attached, captured on a Mac running this Mac app. It starts on Today and follows a whole training session: Start session, the warm-up, each set logged with one click, the rating after a set (Easy, Just right or Missed), the rest timer between sets, and Finish session at the end.

2. Purpose and audience: Stadig Lift is a strength-training app for people who lift weights, from beginners to experienced lifters. It writes their training program, sets every weight, and adjusts each set to how the last one felt, so they don't have to plan their training or work out progression themselves.

3. Setup and main features: launch the app and answer the onboarding questions (training days, session length, equipment, experience and goals). It writes the first session of a short assessment block. The sidebar holds Today; Plan, Program and the exercise Library under Training; and History, Progress and Body under Records. On Today, click Start session: each set comes filled in, and one click logs it and starts the rest timer. Settings is in the app menu (Command-comma). No login, credentials or sample files are needed.

4. External services: none. There is no server of ours, and no third-party SDK, analytics, advertising or AI service. The app uses Apple frameworks only: CloudKit (the person's private iCloud database, to sync their own devices) and notifications (optional, for the rest timer). Apple Health isn't on the Mac, so the Mac app doesn't use HealthKit; its setup and Settings say so.

5. Regions: the app works the same in every region. It is in English, with kilograms or pounds.

6. Regulation and third-party material: Stadig Lift is a fitness app, not a medical device, and gives no medical advice. It contains no protected third-party material; its exercise library is our own.
```

**App Review notes, visionOS** (the same answers for Vision Pro, for the visionOS version renumbered 1.1, with a recording from Xcode's Apple Vision Pro simulator attached, `vision-pro-lift.mp4`, as the owner has no Vision Pro to record on; resubmitted with 1.1 on 2026-12-09, with the same answers as a reply to App Review, opening with a line that points to the notes and the attached recording):

```text
Stadig Lift is free, with no account, no sign-in and no in-app purchases. Everything works from the first launch. This is the native Apple Vision Pro version of the same app (one universal purchase), whose iOS version App Review approved and which has been on the App Store since November 18, 2026.

1. Screen recording: attached. I don't own an Apple Vision Pro, so I can't record the app on a device; the recording is version 1.1 of the app, before the Sources in point 7 were added, running in Xcode's Apple Vision Pro simulator. It starts on Today and follows a training session: Start session, the warm-up sets, each set logged with one tap and rated (Easy, Just right or Missed), the rest timer between sets, Finish now from the session's menu, the check-in (energy, soreness and any joint pain), Save session, and the summary of what the session found, back on Today with the next session.

2. Purpose and audience: Stadig Lift is a strength-training app for people who lift weights, from beginners to experienced lifters. It writes their training program, sets every weight, and adjusts each set to how the last one felt, so they don't have to plan their training or work out progression themselves.

3. Setup and main features: launch the app and answer the onboarding questions (training days, session length, equipment, experience and goals). It writes the first session of a short assessment block. The tab ornament at the window's side holds Today, Training (Plan, Program and the exercise Library) and Records (History, Progress and Body). On Today, tap Start session: each set comes filled in, and one tap logs it and starts the rest timer. Settings is the gear at the top of Today. No login, credentials or sample files are needed.

4. External services: none. There is no server of ours, and no third-party SDK, analytics, advertising or AI service. The app uses Apple frameworks only: CloudKit (the person's private iCloud database, to sync their own devices), HealthKit (optional) and notifications (optional, for the rest timer).

5. Regions: the app works the same in every region. It is in English, with kilograms or pounds.

6. Regulation and third-party material: Stadig Lift is a fitness app, not a medical device, and gives no medical advice. It contains no protected third-party material; its exercise library is our own.
```

## Stadig Macro

- **Subtitle:** Macros that adapt every week
- **Marketing URL:** https://stadig.dev/macro
- **Content rights:** contains third-party content, with the rights (USDA is public domain, Open Food Facts is ODbL, the NIH label database is public); the description ends with the credit
- **For 1.2, a point 7 in each platform's review notes**, as Stadig Lift's: "7. Sources: the app's health numbers and recommendations cite the studies and guidelines behind them, with links. They're in Settings, under Sources, and a Sources link on the screens that give them opens the ones for that screen (for example on Plan, on Today under This week's food, and under the weight trend on Progress). Each says which rules are the app's own."
- **Promotional text:** Learns your real maintenance from your weigh-ins and adjusts your targets every week. Log with one tap, a few letters, a scan or a photo. Free, no account, no ads.
- **Keywords:** `calorie,counter,tracker,TDEE,maintenance,nutrition,food,diet,barcode,scanner,protein,cut,bulk,log`

**What's New in 1.2** (iOS; visionOS has none, as it's the first release there):

```text
Apple Health, connected from Today. A phone or iPad that got your log from iCloud was never asked, so nothing was saved there. Today now offers to connect it, and Settings says whether it's really saving.

Next week's targets on Sunday. The weekly check-in comes a day earlier, so you can shop and prep for the week.

Sources. The studies and guidelines behind the numbers, with links, in Settings and on the screens that use them.

Also: setup asks one less question, starting a fast says who should ask a doctor first, and lean women with room to build muscle are no longer told to hold at maintenance.

Fixed: food, drinks, supplements and weigh-ins from the last 30 days are saved when you allow Health later, deleting a food leaves nothing behind in the Health app, and a scale's weigh-ins arrive as soon as you connect.
```

**What's New in 1.2, macOS** (without the Apple Health lines, as the Mac has no Health):

```text
Next week's targets on Sunday. The weekly check-in comes a day earlier, so you can shop and prep for the week.

Sources. The studies and guidelines behind the numbers, with links, in Settings and on the screens that use them.

Also: setup asks one less question, starting a fast says who should ask a doctor first, and lean women with room to build muscle are no longer told to hold at maintenance.
```

**What's New in 1.1** (iOS; the macOS text leaves out the camera line, as the Mac has no camera scanning; visionOS has none, as 1.1 is its first release there):

```text
Today is a dashboard: calories left, Up next, and tiles for weight, water, supplements and your last meal, then the week.

A fat-loss plan that runs itself. With Leaner among your goals, the cut is paced by your waist and keeps calories at or above your resting burn. At each of Stadig Lift's deloads it decides whether to carry on, switch to a slow gain or finish.

Also new:
• Check-ins land on Mondays, and Today shows what they found.
• Food search reads what's typed: a brand and a name in any order, typos, amounts and whole sentences.
• One camera for barcodes and plates, with a Barcode | Photo switch.
• Supplements has a tab while they're on.
• Replan, Goals changed, Keep my plan, and a mini-cut's length.

Fixed: food logged for later in the day counts toward that day everywhere, Log's suggestions catch up when you come back to the app, and Today fits the largest text sizes and scrolls smoothly.
```

**Description:**

```text
Stadig Macro works out your real maintenance from what you eat and weigh, recommends one phase, and moves your targets a little every week. Calorie counting fails for two reasons: the target is a guess, and logging is a chore. Stadig Macro fixes both.

LOGGING IN A TAP
• Today shows what you usually eat around now. One tap logs it at your usual amount.
• Type "chick 200" and press Return: roasted chicken breast, 200 g, logged. Type "2 eggs, toast, coffee" and all three are logged, with one Undo.
• Scan a barcode, or hold the camera on a Nutrition Facts label and it reads line by line as you pan.
• Take a photo or say what you ate. Apple's on-device model names the foods and amounts; the nutrients always come from the catalog, never from a guess.
• From 5 PM, What fits tonight suggests the foods you usually eat that fit what's left, ranked by the protein they cover.

YOUR MAINTENANCE, MEASURED
Log for a couple of weeks and weigh in daily. A smoothed weight trend against what you ate on complete days gives your real maintenance. Weekly check-ins move it a third of the way and cap any change at 150 kcal, so one bad weigh-in can't swing your week.

ONE PHASE, WITH REASONS
Cut, bulk, maintenance, recomp or a diet break. Stadig Macro recommends one and says why, from your trend, your strength and how long you've been dieting. You can pick another.

MORE THAN MACROS
• Food quality: the ultra-processed share of your calories, and fermented foods by the day.
• Meal prep: a week of prep-friendly meals sized to your targets, with the grocery list and a timed prep day.
• Supplements: scan a bottle and its label comes from the NIH database, offline, with upper-limit warnings.
• Water, coffee and caffeine, if you want them.

WITHOUT OPENING THE APP
Siri, Shortcuts, widgets with buttons, Controls and the Action Button all log. On Apple Watch, see calories left at a glance and log your usual with Log Again.

ON EVERY SCREEN
iPhone for the day. On iPad, the Mac and Apple Vision Pro, compare foods and plan the week. Everything syncs through your own iCloud, and food and weigh-ins go to Apple Health if you like.

BETTER WITH STADIG LIFT
Stadig Lift writes your training program around the phase Stadig Macro picks. Use both, and your steps are read before calories are cut, life modes are shared, and both apps show all six scores.

FREE, PRIVATE, OFFLINE
Stadig Macro is free, all of it. No account, no ads, no analytics and no third-party code. The food, supplement and drink catalogs ship inside the app and work offline. Your data stays on your devices and in your iCloud. Export to CSV and back up whenever you like.

Stadig Macro gives general nutrition information, not medical advice. The studies and guidelines behind its numbers are in Settings, under Sources.

Food data from USDA FoodData Central, Open Food Facts (ODbL) and the NIH Dietary Supplement Label Database.
```

**App Review notes, iOS** (the answers to App Review's 2.1 "Information Needed" of 2026-11-14, with a recording from an iPhone attached; entered 2026-11-18, approved, and released the same day. 1.1 carries them with item 1 saying the recording is attached to version 1.0, which App Review approved on November 18, 2026):

```text
Stadig Macro is free, with no account, no sign-in and no in-app purchases. Everything works from the first launch.

1. Screen recording: attached, captured on an iPhone. It starts at launch from the Home Screen and shows Today: food logged with one tap from the usual foods and by typing a few letters, then the Log tab, changing an entry's amount, and Today's totals.

2. Purpose and audience: Stadig Macro is a nutrition tracker for adults who want to lose, gain or keep their weight. It works out the person's real maintenance calories from what they log and their weigh-ins, recommends a phase (cut, bulk, maintenance, recomp or a diet break) and adjusts their calorie and protein targets each week, instead of leaving them with a guessed target.

3. Setup and main features: launch the app and answer the onboarding questions about the person and their goal; it opens on Today. Food is logged by tapping a usual food, by typing (for example "chick 200" and Return), by scanning a barcode or a Nutrition Facts label, or from a photo or a spoken sentence. Weigh in on Today. Log shows past days, Plan shows the phase and targets, and Progress shows the weight trend and the maintenance estimate. No login, credentials or sample files are needed; any packaged food's barcode or label works for scanning.

4. External services: none of ours. There is no server, and no third-party SDK, analytics or advertising. The app uses Apple frameworks only: CloudKit (the person's private iCloud database, to sync their own devices), HealthKit (optional), the camera (optional, for scanning and photos), Vision (on-device text recognition for labels) and the Foundation Models framework (Apple Intelligence's on-device model, for photo and spoken logging). The model only names the foods and amounts; the nutrients always come from the food data, which comes from USDA FoodData Central (public domain), Open Food Facts (ODbL) and the NIH Dietary Supplement Label Database (public) and ships inside the app. The app makes no network requests for it.

5. Regions: the app works the same in every region, in English, with metric or US units. The one difference is Apple's: photo and spoken logging need Apple Intelligence, which isn't offered on every device or in every region. Where it's missing, those options say why and everything else works.

6. Regulation and third-party material: Stadig Macro is a nutrition app, not a medical device, and gives no medical advice. The food databases are used under their licenses above, credited at the end of the App Store description.
```

**App Review notes, macOS** (the same answers for the Mac app, with a recording from the Mac attached; submitted 2026-11-21 and approved. 1.1 carries them with item 1 saying the recording is attached to version 1.0, which App Review approved):

```text
Stadig Macro is free, with no account, no sign-in and no in-app purchases. Everything works from the first launch. This is the native Mac version of the same app (one universal purchase), whose iOS version App Review approved and which has been on the App Store since November 18, 2026.

1. Screen recording: attached, captured on a Mac running this Mac app. It starts on Today, then the Log tab: two usual foods logged with one click each, a logged food opened and its amount changed, and a food logged by typing a few letters in the field at the bottom of the window.

2. Purpose and audience: Stadig Macro is a nutrition tracker for adults who want to lose, gain or keep their weight. It works out the person's real maintenance calories from what they log and their weigh-ins, recommends a phase (cut, bulk, maintenance, recomp or a diet break) and adjusts their calorie and protein targets each week, instead of leaving them with a guessed target.

3. Setup and main features: launch the app and answer the onboarding questions about the person and their goal; it opens on Today. The sidebar holds Today, Log and Week; Foods, Meal Plan and Supplements; and Plan, Progress and History. Food is logged by clicking a usual food, by typing in the field at the bottom (for example "chick 200" and Return), from the Foods table, by typing a barcode, from a photo chosen from Photos or a file or dropped on the window, or by describing a meal in a sentence (the Log menu has each). A Nutrition Facts label is read from a photo or file, since the Mac has no camera scanning. Weigh in from Today or the Log menu. Plan shows the phase and targets, and Progress shows the weight trend and the maintenance estimate. No login, credentials or sample files are needed; any photo of a meal or a Nutrition Facts label works.

4. External services: none of ours. There is no server, and no third-party SDK, analytics or advertising. The app uses Apple frameworks only: CloudKit (the person's private iCloud database, to sync their own devices), Vision (on-device text recognition for labels) and the Foundation Models framework (Apple Intelligence's on-device model, for photo and described meals). The model only names the foods and amounts; the nutrients always come from the food data, which comes from USDA FoodData Central (public domain), Open Food Facts (ODbL) and the NIH Dietary Supplement Label Database (public) and ships inside the app. The app makes no network requests for it. Apple Health isn't on the Mac, so the Mac app doesn't use HealthKit; its setup and Settings say so.

5. Regions: the app works the same in every region, in English, with metric or US units. The one difference is Apple's: photo and described meals need Apple Intelligence, which isn't offered on every Mac or in every region. Where it's missing, those options say why and everything else works.

6. Regulation and third-party material: Stadig Macro is a nutrition app, not a medical device, and gives no medical advice. The food databases are used under their licenses above, credited at the end of the App Store description.
```

**App Review notes, visionOS** (the same answers for Vision Pro, for the visionOS version renumbered 1.1, with a recording from Xcode's Apple Vision Pro simulator attached, `vision-pro-macro.mp4`, as the owner has no Vision Pro to record on; resubmitted with 1.1 on 2026-12-09, with the same answers as a reply to App Review, opening with a line that points to the notes and the attached recording):

```text
Stadig Macro is free, with no account, no sign-in and no in-app purchases. Everything works from the first launch. This is the native Apple Vision Pro version of the same app (one universal purchase), whose iOS version App Review approved and which has been on the App Store since November 18, 2026.

1. Screen recording: attached. I don't own an Apple Vision Pro, so I can't record the app on a device; the recording is version 1.1 of the app, before the Sources in point 7 were added, running in Xcode's Apple Vision Pro simulator. It starts on Today: three foods logged by typing a few letters in the field at the bottom of the window, then Progress, Plan and History, then the Log tab: a logged food opened and its amount changed, and another's amount typed in grams on the keypad.

2. Purpose and audience: Stadig Macro is a nutrition tracker for adults who want to lose, gain or keep their weight. It works out the person's real maintenance calories from what they log and their weigh-ins, recommends a phase (cut, bulk, maintenance, recomp or a diet break) and adjusts their calorie and protein targets each week, instead of leaving them with a guessed target.

3. Setup and main features: launch the app and answer the onboarding questions about the person and their goal; it opens on Today. The tab ornament at the window's side holds Today, Log, Week, Food (Foods and Meal Plan) and Review (Plan, Progress and History). Food is logged by tapping a usual food, by typing in the field at the bottom (for example "chick 200" and Return), from the Foods table, by typing a barcode, from a photo chosen from Photos or a file, or by saying or typing a meal in a sentence. A Nutrition Facts label is read from a photo or file, since the live camera scanner is only on iPhone and iPad. Weigh in on Today. Plan shows the phase and targets, and Progress shows the weight trend and the maintenance estimate. No login, credentials or sample files are needed; any photo of a meal or a Nutrition Facts label works.

4. External services: none of ours. There is no server, and no third-party SDK, analytics or advertising. The app uses Apple frameworks only: CloudKit (the person's private iCloud database, to sync their own devices), HealthKit (optional), Vision (on-device text recognition for labels) and the Foundation Models framework (Apple Intelligence's on-device model, for photo and described meals). The model only names the foods and amounts; the nutrients always come from the food data, which comes from USDA FoodData Central (public domain), Open Food Facts (ODbL) and the NIH Dietary Supplement Label Database (public) and ships inside the app. The app makes no network requests for it.

5. Regions: the app works the same in every region, in English, with metric or US units. The one difference is Apple's: photo and described meals need Apple Intelligence, which isn't offered on every device or in every region. Where it's missing, those options say why and everything else works.

6. Regulation and third-party material: Stadig Macro is a nutrition app, not a medical device, and gives no medical advice. The food databases are used under their licenses above, credited at the end of the App Store description.
```
