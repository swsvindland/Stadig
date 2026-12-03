# Stadig Lift: lifts first, cardio that progresses, and mobility you measure

December 3, 2026. Design for Stadig Lift. Three connected changes, built and shipped in this order:

1. **Session order and time.** Lifts first, then cardio, then an optional mobility block after your hour.
2. **Cardio that progresses.** Each cardio piece is a level and an amount ("StairMaster, level 8 until 120 floors") that goes up week to week, like a lift, instead of minutes in a heart-rate zone.
3. **Mobility you measure.** More drills that rotate, a few new ones, tests you can take without a tape measure, one of them in every session, so Agility moves with the week's work.

## Why

Cardio after lifting (10 to 30 minutes on a StairMaster, bike, rower or treadmill) is there to get fitter, lose some fat and not get winded climbing the stairs at home. Today it's prescribed as minutes in a heart-rate zone and logs nothing from the machine, so it never asks for more and there's nothing to beat. Heart-rate zone training earns its keep in hour-plus endurance work. For a short piece after lifting, progressing the work itself does more.

That changes how a session spends its time. Cardio needs its own time, set by its target, so something else has to give when the hour is full. The warm-up and mobility are the least useful minutes: the ramp-up sets before each lift already warm you up. Mobility moves to the end, where it's optional once the hour is up.

Mobility has its own problems. The library has 26 drills and 15 stretches, but each session takes the first one or two drills for one area, in library order, so the same pair comes up every time. The upper back has drills but no test, so they never appear. Agility moves only when the five monthly tests are retaken, so a month of doing the drills shows nothing until test day. And two of those tests need a tape measure.

## Decided by the owner

- **Cardio progresses by output, not heart rate.** A level (the machine's speed or resistance) and an amount of work, raised week to week. For example: level 8 until 250, then level 8 until 300, then level 9 until 250. Heart-rate zones stop being the aim.
- **Cardio is budgeted like a lift**, with its time set by its target.
- **Cardio holds 20 minutes of an hour, ahead of accessories,** keeping the 10–20 minutes the owner does now. This was chosen over 15 minutes (one or two more accessories) and over accessories first (cardio would barely progress).
- **When the hour is full, the warm-up and mobility give way first.** The ramp-up sets are the warm-up.
- **The order is lifts (with their ramp-up sets), then cardio, then mobility, stretching and light work.**
- **The hour covers lifts and cardio.** Mobility comes after it as an optional extra, the way the sauna does: if there's time left you carry on, and past the hour the app offers it with Do it and Skip. The hour is a guide, since some days have a bit more time and some a bit less.
- **The 5-minute bike or rower opener and the dynamic warm-up drills go.**
- **The weak-area drill moves from before the lifts to the mobility block.**
- **When lifts and cardio don't both fit,** accessories' extra sets go before cardio's time does. At 30 minutes, cardio stays a quest for a free block, as now.
- **"Light work" means corrective band work** (band pull-aparts, face pulls, band external rotations), not accessories like curls, which stay with the lifts.
- **Mobility gets more variety:** drills rotate, the upper back gets a test, and the library fills its gaps.
- **Agility moves on measured results, not on time spent.** Each session's mobility block starts with one test. Every test must be easy to take and to measure: a hold the app times, or a rating against your own body. Never a tape measure.
- **One set of tests, used everywhere.** Sessions take one; the monthly check-in takes them all.
- **Old tape-measure results carry over.**
- **The yoga screen stops saying yoga counts toward Agility.**
- **Skipping the mobility block (and its test) costs nothing.**
- **Cardio gets its own small model** (approach 1 below), not lift sets.
- **The three parts are built in the order above.**

## Goals

- Every cardio piece has a target you can beat, and the target goes up when you beat it.
- An hour session is an hour of lifting and cardio. Mobility never pushes the session past the hour without the person choosing it.
- Mobility shows something different across a week, aimed at the weakest area.
- Agility moves within days of real improvement, not only on test day.

## Non-goals

- **No change to how the Endurance score is worked out.** Weekly cardio minutes, VO₂ max, resting heart rate and the monthly benchmark still feed it. Feeding it the cardio progression's numbers is a possible follow-up.
- **No change to lift progression,** rest timing or rests ended by heart rate.
- **No change to the monthly cardio benchmark** or to the rule that switches cardio to intervals when it stalls.
- **No change to Stadig Macro** beyond reading the shared file's new version.
- **No change to outside activities** beyond the yoga wording.

## Anti-goals

- **Cardio turning into paperwork.** You log two numbers (pre-filled with the target) and one tap for how it went.
- **Sessions quietly running long.** Anything past the hour is asked, never assumed.
- **Mobility becoming a chore.** No tape measure, one test a session at most, and the whole block can be skipped.
- **A bad day dragging a score down.** One poor hold mustn't drop Agility, and noisy session results mustn't trigger "see a physio".
- **Broken history.** Exercise ids never change, and old sessions, logs and test results still decode and still count.

## Approaches considered

**How cardio progression is stored:**

1. **Its own small model (picked).** Each cardio entry in the library declares its two numbers, and progression rules live in `LiftEngine` with tests. It costs new logging controls on every screen a session runs on.
2. **Cardio as a lift**, with level in the weight field and the amount in reps. Rating, progression, history and charts come free, but everything that reads weights (the Strength score, estimated one-rep maxes, plate maths, the summary's lifts that moved) would have to learn to skip it, and screens would show "8 kg × 120". Dropped for the long tail of leaks.
3. **A separate model per machine.** Four machines don't need four engines. Dropped.

**Session order** and **mobility** each had one sensible way, described below.

## Part 1: Session order and time

### The order

1. **Main lifts**, each with its ramp-up sets (`Warmup.swift`) as its warm-up.
2. **Accessories.**
3. **Cardio**, at its target (Part 2).
4. **Mobility** (optional): the area's test, its drills, stretches for what was trained, light band work (Part 3).
5. **Sauna or steam room** (optional), as now.

`SessionBlockKind`'s case order is the session order today. The builder decides how to express the new order. Old cases (`warmup`, `limiter`, `cooldown`) stay decodable, because saved sessions and programs contain them.

### Fitting the time (`ProgramGenerator.fitTime`)

**Cardio gets a fixed slice of each day, reserved when the block is planned.** `fitTime` runs once a block (and on "Short on time?"), so the slice sits beside the lifts it was fitted with. That keeps the sets the program desk and the Watch show stable from session to session. The day's target (Part 2) is chosen when the session is planned (`SessionPlanner`), inside the slice. Minutes the target doesn't use go to the mobility block, inside the hour. *My call.*

The hour is filled in this order of priority:

1. Main lifts.
2. The existing "every scored lift each week" rule (agent-docs/decisions.md, 2026-10-28), unchanged. A scored lift the week would otherwise miss still outranks cardio.
3. **Cardio's slice: 20 minutes of an hour, ahead of accessories.** That's the owner's call, keeping the 10–20 minutes they do now; lifting at an hour gets about what it gets today. *My call*, the other lengths: 12 minutes for 36–55 min sessions, 25 for 76–95, 30 for 96+.
4. Accessories, in the day's order, at their planned sets as time allows. Any that don't fit become quests for a free block, as now.
5. Accessories' extra sets and the main lifts' extra sets, within the recovery budget, as now.

The warm-up, limiter and cool-down blocks no longer take time from the hour. Time left over after all of that leaves the session short of the hour, which simply means the mobility block fits inside it. Today's leftover time goes to conditioning. It no longer does, because cardio's length now comes from its slice and target. The existing "About 45 minutes today, under your 60…" message stays.

**When a day's target would run past its slice,** cardio is planned at the same level for the slice's minutes, and that piece doesn't count for or against the progression. Part 2's rules keep this rare: the level goes up before the amount outgrows the window, and the window's top is the slice.

### Goals

*My calls, in the spirit of the owner's.*

- **Fitter, or a lagging aerobic base,** raises cardio's slice and window a step (5 minutes at an hour), where it used to add Zone 2 minutes. The reason line drops "Zone 2".
- **More mobile** plans the mobility block inside the hour, after cardio, with its time reserved by `fitTime`. It stays skippable, but it isn't an extra past the hour, and the weak-area drill gets the longer block (two drills becomes three).
- Other goals change nothing here.

### Blocks already running when this ships

*My call.* `SessionPlanner` translates a stored day as it plans it:
- The warm-up and limiter blocks are dropped.
- The cool-down becomes the mobility block.
- Cardio is planned the new way.

Nothing is refit or synced on its own. A running block keeps the accessories it was fitted with around the old warm-up, so its sessions may come in a few minutes short. That just means the mobility block fits inside the hour. The next block (or "Short on time?") fits the new way.

Part 1 ships before Part 2 has targets, so until then cardio is planned as its slice's minutes, as it is now.

**Short sessions (35 minutes or less):** the ramp-up sets are the warm-up, as now. The weak-area drill still happens in a lift's rests (`restFiller`), as now. Cardio stays a quest. The mobility block is still offered at the end.

### The mobility block in the live session

- It's planned like the sauna: after the session's time, never counted in the hour.
- When you reach it and **it will finish inside your hour**, it runs like any other block, each item skippable.
- When you reach it and **it would run past your hour**, the app asks first: "You're at 0:55. Mobility is about 10 more minutes." **Do it** or **Skip**. Skip goes to the sauna offer if there is one, otherwise to finishing.
- **Once started, it isn't interrupted** if the hour passes partway through. *My call.*
- **The same on every session screen:** phone, floor mode, the iPad scoreboard, the Mac and the Watch.
- **Skipping it counts against nothing:** not Discipline, not adherence, not the summary's skipped list, not `SessionLessons`. The builder checks each place that counts skipped items.
- **Today, the program desk, the widgets and the Live Activity** show the session's minutes as lifts plus cardio, with mobility as an optional extra like the sauna ("+10 min mobility").

### Settings

"Stretching cool-down" (off by default) becomes **"Mobility after training"**, on by default and on for existing users too, because almost everyone has cool-down off and keeping that would hide the new block from them. Turning it off stops the block being offered. *My call.*

## Part 2: Cardio that progresses

### What each piece is

Every `conditioning` entry in the library gains a progression spec: its **intensity** (what you set or hold) and its **amount** (how much work), each with a label, unit, step and sensible range.

| Entry | Intensity | Amount |
|---|---|---|
| StairMaster (steady) | level | floors |
| Bike (steady) | level | distance |
| Rower (steady) | pace held, per 500 m (lower is harder) | metres |
| Treadmill incline walk | speed (incline noted once as a setting, not progressed) | distance |
| Interval pieces (StairMaster, bike, rower, treadmill, jump rope) | the work interval's level or pace | rounds |
| Outdoor run | pace | distance |
| Brisk walk | pace | distance |

The builder settles steps and ranges per entry. *My call:* StairMaster floors step by 10 and levels by 1. Ids never change. Names drop "Zone 2": "StairMaster Zone 2" becomes "StairMaster". The heart-rate zones in `ConditioningSpec` and `ConditioningPlan` stay decodable but stop being shown as the aim.

### The target and how it moves

*All of this is my call, tuned by the builder against a simulated lifter over weeks.*

- **Each entry has its own progression.** It runs across sessions and days for that exercise id. A swap to another machine uses that machine's progression.
- **The first time on a machine** there's no target: "StairMaster · 12 minutes at a level you can hold". Then you log the level and the amount, and that sets the baseline.
- **A cardio window per session length**, in minutes. Its top is cardio's slice (Part 1): 8–12 for 36–55 min sessions, 10–20 for 56–75, 15–25 for 76–95, 20–30 for 96+.
- **Your rate at each level** (amount per minute, from your own logs at that level) turns a target into minutes for the time budget, and minutes into a starting amount at a new level. A level you've never done is estimated from the nearest one you have.
- **After each piece you rate it with the same three ratings as a set:**
  - **Easy and target met:** the amount goes up two steps.
  - **Just right and target met:** up one step.
  - **Didn't finish:** the target holds.
  - **Two didn't-finishes in a row at the same target:** the amount drops one step.
  - **Doing more than the target counts:** the next target builds on what you did, if you met it.
- **When the next amount would take longer than the window's top,** the level goes up one and the amount drops back to what the window's bottom takes at the new level. That's the owner's "8 to 300, then 9 to 250".
- **Interval pieces:** rounds go up until they reach the window. Then the work level goes up one and rounds go back to where they started. The rest interval's level is recorded, not progressed.
- **Easy (deload) weeks:** same level, the window's bottom amount, no change to the progression. An interval piece becomes the steady piece on the same machine.
- **A piece logged without numbers** (just marked done) leaves the progression alone. Heart rate is still recorded.

### Logging

The piece shows its target: "StairMaster · level 8 until 120 floors · about 15 min". When it's done you confirm or correct the two numbers (pre-filled with the target) and tap easy, just right or didn't finish. The time comes from the session clock.

Heart rate is still recorded (average, minutes per zone) and shown as information while you go, with no zone aim. It keeps feeding the Endurance score and the workout saved to Health. The rating and numbers join `ConditioningLog` as optional fields, decoded leniently like the rest of the live session (agent-docs/decisions.md lists the types that decode leniently).

On the Watch, the conditioning screen drops the zone aim for the target, elapsed time and heart rate. The two numbers are confirmed there or on the phone. The builder picks the controls.

## Part 3: Mobility you measure

### The tests

Every test is a hold the app times, or a rating against your own body.

| Area | Test | Measure | Status |
|---|---|---|---|
| Hips | 90/90 switches | rated: can't · with effort · mostly clean · clean | as now |
| Hips | Deep squat hold | the app times it, up to 60 s | as now |
| Ankles | Knee to wall with the toes a fist's width away (about the 10 cm standard) | rated: can't · heel lifts · touches with effort · clean | replaces knee-to-wall in cm |
| Hamstrings | Standing toe touch, knees straight | where you reach: knees · shins · ankles · toes · palms flat | replaces sit-and-reach in cm |
| Shoulders | Overhead reach at the wall | rated, as now | as now |
| Upper back | Open book: lie on your side, knees stacked, open the top arm | rated by whether the back of your hand reaches the floor, knees together | new |

Scoring maps each to 0–100 the way `MobilityTest.score` does now. *My call:* toes is 100 on the toe touch, and palms flat counts no more. The old cm tests stay as cases so their results decode, but the check-in no longer offers them. A hold has a start button, counts up, stops when you tap or at 60 s, and has "It hurt", as the check-in does.

### Agility

- **Agility is the average of each current test's score.** *My call:* each test's score is its best result in the last 14 days, falling back to its latest result when there's none that recent. Improvement shows the day it happens, a bad day doesn't drag the score down, and a real loss shows within two weeks.
- **Old results carry over:** a retired cm test's result stands in for its replacement until the replacement has been taken.
- **The upper back counts toward the average only once it has a result,** so adding it doesn't move anyone's score on its own.
- **The weak area** is the area with the lowest score under 90, ties going to the first test in order (as now), and now including the upper back. When nothing is under 90, sessions cycle through the areas, least recently measured first.
- **"See a physio"** still comes from a test marked "It hurt". *My call:* the "got worse three times running" rule looks at weekly bests, not at every session result, so normal day-to-day noise can't trigger it.
- **Session test results and check-in results are the same kind of result** (`MobilityResult`), with one history.

### What's in the block

About 10 minutes, built from:

1. **The test** for the weak area (or the next area in the cycle).
2. **Two drills for that area, rotating** through every drill the library has for it, least recently done first. It's deterministic for a given date, so tests can pin it.
3. **Up to three stretches** for the muscles trained that day (`Drills.stretches`, the old cool-down's).
4. **Light band work** on days with upper-body pressing or pulling: band pull-aparts, face pulls, band external rotations (today filed as warm-up moves).

### Library additions

About 15 new entries, new ids only, each tagged the way the library's entries are (kind, mobility targets, muscles, equipment). Candidates the builder confirms or swaps:

- **Wrists:** wrist circles, quadruped wrist rocks, a wrist extensor stretch. Wrists aren't a tested area, so these come in on pressing days through the stretches and light work.
- **Hips and adductors:** hip circles (CARs), adductor rock-backs, a half-kneeling adductor stretch.
- **Upper back:** side-lying windmill, thoracic bridge.
- **Shoulders:** shoulder circles (CARs).
- **Spine:** supine spinal twist.
- **Calves:** bent-knee calf stretch (soleus).
- **Light work:** tibialis raises.

## Shared data

`AppSummary.mobility` publishes `[MobilityResult]`, whose `MobilityTest` raw values older copies of either app can't decode. New tests therefore need `AppSummary`'s schema version bumped, with a migration test, following [docs/shared-container.md](../../shared-container.md). The builder checks whether anything else published carries the new fields. Nothing in Part 2 is expected to be published.

## Tests

- **LiftEngine:**
  - The progression rules, each case above.
  - A simulated lifter over about 12 weeks on a StairMaster: the level goes up, no piece runs past the window, easy weeks hold, misses hold, then step down.
  - `fitTime`'s new priorities: cardio's target before extra sets, no warm-up, the mobility block outside the hour.
  - Short sessions; the scored-lift rule still winning.
  - The live session's mobility prompt before and after the hour.
  - Old saved sessions and programs decoding.
- **SystemCore:**
  - The new tests' scoring.
  - Agility over the 14-day best, retired tests standing in, the upper back joining.
  - The weak area including the upper back, and the cycle when nothing is weak.
  - The physio rule over weekly bests.
  - The payload migration.
- **ExerciseLibrary:**
  - Every conditioning entry has a progression spec.
  - The new entries are tagged.
  - The drill rotation.
- **App unit tests** (`Scripts/build.sh unit lift`): logging a cardio piece and a mobility test through the app model.
- **No new UI tests,** per the repo's rule. The first-run and tab-walk UI tests run if onboarding or the tabs change.
- **Each part builds for iPhone, iPad, the Mac, Vision Pro and the Watch,** and gets looked at in the running app (the `run-app` skill), with new DEBUG launch arguments for a cardio piece and the mobility block.

## Docs to update

- **`docs/lift.md`:** the session order, conditioning, mobility, Agility and the check-in, plus the new DEBUG launch arguments.
- **`agent-docs/decisions.md`:**
  - The owner's calls above, recorded as theirs, including that output replaces heart-rate zones as the aim, against the design doc's Zone 2 framing.
  - The calls marked *my call* here, as the agent's.
- **`docs/package-tests.md`:** the new suites.
- **`docs/shared-container.md`:** the schema bump.
- **`docs/design.md`:** only if a screen's look changes beyond new controls.
- **`docs/images/` and `Store/`:** if a screen they show changed.

## Left to the builder

- How the new block order is expressed in `SessionBlockKind`.
- Steps and ranges per cardio entry.
- The controls for entering numbers on each screen.
- The exact library entries and their tagging.
- The prompt's wording.
- Every threshold marked *my call*, tuned against the simulated lifter and checked in the app.
