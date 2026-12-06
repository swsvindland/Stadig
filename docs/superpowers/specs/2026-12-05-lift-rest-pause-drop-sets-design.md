# Stadig Lift: rest-pause sets, drop sets, and a way to turn supersets off

December 5, 2026. Design for Stadig Lift. Two set styles Lift plans in the hard weeks of a block and logs on every device, and a setting so Lift never pairs lifts as supersets.

## Why

The owner trains in a busy commercial gym and is starting a six-month fat-loss phase. Supersets, which Lift uses on 30-minute days, mean holding two stations at once, and in a crowded gym that rarely works: "Do separately" gets tapped more than the pairing gets done. The owner much prefers two styles that stay at one station:

- **A rest-pause set:** one hard set, then a few short bursts at the same weight with a few breaths between.
- **A drop set:** a hard set, then straight on at a lighter weight, and again.

Both pack a lot of hard work into a short time, which suits a phase where recovery is tighter. Lift has no way to plan or log either today: a burst logged as its own set reads as a terrible set (4 reps at a 12-rep weight), and drags the strength estimate and next time's weight down with it.

## Decided by the owner

- **Lift plans them, in the hard weeks of a block, at any session length.** Chosen over short days only (too rare to matter at an hour) and over only-when-you-ask (Lift would never recommend them).
- **On safe-to-fail accessories only**, never the main lifts or a lift that isn't safe to fail, like a barbell squat or bench. Drop sets on isolation work where the weight changes in seconds; rest-pause on the rest.
- **One replaces the last two straight sets** of that accessory and counts as two sets toward the week's volume.
- **Two a session at most**, sharing the allowance of sets to failure with rep-outs, and none for people in their first year.
- **How a set runs:** rest-pause is a first set to about one rep left, then bursts of a third of its reps about 15 seconds apart, up to four, stopping the first time one falls short. A drop set is a top set to about one rep left, then two drops of about a quarter each, as many reps as you can, resting only as long as the change takes.
- **Logged whole, at the end.** One step in the session: you do all of it on your own timing, then log it once, every part filled in as planned, correcting what came out different, and rate the first set. No countdown between bursts. Bursts and drops are reps only, never rated.
- **Only the first set counts for strength.** It's rated like any set and drives estimates and next time's weight; bursts and drops count only as volume.
- **It reads as one line everywhere afterwards:** "180 × 12 + 4 + 4 + 3", "45 × 12 → 35 × 8 → 25 × 7".
- **Two settings in Training:** supersets on short days, and rest-pause and drop sets. Both on by default, Lift's alone.
- **"Straight sets instead"** in the exercise's menu, as "Do separately" breaks up a superset.
- **Approach 1 below:** one saved set with its parts, the style worked out when the day is planned.

## Goals

- In a hard week, an accessory on a machine, cable or dumbbells can end in a rest-pause or drop set, and it's planned, shown, logged and counted the same way on the iPhone, iPad, Mac, Vision Pro and Watch.
- With supersets off, Lift never pairs two lifts, in a new block, a refit or today's session.
- Strength estimates, next time's weight and rating trust move exactly as they would if the bursts and drops had never been done.
- An older build, on another device or the Watch, reads every session with these sets without failing.

## Non-goals

- **No turning an unplanned set into one mid-session.** Lift plans them; the person can only undo one (Straight sets instead).
- **No countdown or timer between bursts or drops.**
- **No change to how the generator sets weekly volume** or how many sets a slot has. A styled set stands in for two of them.
- **No styles on main lifts, timed work or anything not safe to fail.** The library's safety tier decides, so the bar accessories it marks safe to fail (barbell and EZ-bar curls, shrugs, the seal row, wrist curls, the rollout) can get rest-pause, and the squat, bench and deadlift never can.
- **No other set styles** (sets with short rests inside them for strength, forced reps and so on).
- **No change to Stadig Macro**, and nothing published in the shared container changes.
- **"Straight sets instead" isn't on the Watch,** as "Do separately" isn't.

## Anti-goals

- **A set to failure where failing isn't safe.** The rule uses the library's safety tier and nothing else.
- **Bursts and drops moving the strength numbers.** A 4-rep burst is never read as a 4-rep set.
- **Broken history on an older device.** No new set kind, no new case in anything an older build decodes strictly.
- **Logging as paperwork.** One step, everything pre-filled, one tap when it went as planned.
- **Any other fitness brand's name, or its methods' names,** anywhere in code, text or docs. These are rest-pause sets and drop sets.

## Approaches

1. **One saved set with its parts, the style worked out when the day is planned (chosen).** The logged set stays one working set and gains its style and its parts (weight and reps for each burst or drop). Older builds ignore the new fields and read it as the first set alone, which is what the strength numbers should see anyway. A pure rule in LiftEngine decides each day from the week, the exercise, experience and settings, so settings act at once and the current block gets the styles without a replan. The cost: the few places that count sets (volume, the recovery budget, the summary's set count, the export) each learn to count a set's parts.
2. **Each burst and drop saved as its own set, with new set kinds.** Counting comes free, but a new `SetKind` case makes older builds fail to read synced sessions (the reason mobility reused `SessionBlockKind.cooldown`), and about sixty places that read set kinds would each have to learn to keep them out of strength estimates, trust and progression. It also fits whole-set logging badly: one step writing several sets.
3. **The style stored on the block's slots, per week.** Plan screens read it directly, but the current block gets nothing until a replan or the next block, and changing either setting needs a replan.

## The design

### The two styles

`SetStyle` (SystemCore): `restPause` and `dropSet`. Decoded leniently: a style this build doesn't know reads as none, so a later third style can't make a set unreadable.

**Rest-pause.** The first set is the slot's work set as the week prescribes it (its weight and target reps from the progression), aiming at about one rep left. Then up to four bursts at the same weight, each aiming at a third of the first set's target reps, rounded, at least 2 (12 → 4, 8 → 3, 6 → 2), about 15 seconds apart. A burst that falls short of its aim ends the set; the short count is its last part. The plan (and so the logger's pre-fill) is three bursts, the usual count after a first set near failure, so "as planned" is the common case; the logger can add a fourth or take bursts off.

**Drop set.** The top set is the slot's work set as the week prescribes it, aiming at about one rep left. Then two drops, each the weight the gym makes for the exercise (its own weight steps, the stack, the dumbbell rack) nearest to 25% lighter than the one before, and always at least one step lighter: 45 → 35 → 25 kg on a 5 kg stack. A drop below the lightest the gym makes, or to nothing, isn't planned, so some drop sets have one drop. Each drop is as many reps as you can. Its reps aren't a target, but the logger fills in a guess (see Logging).

The drops follow the top set's weight: when a rating on an earlier set changes the styled set's weight (autoregulation), or the person types a different weight, the drop weights are worked out again from it.

### Where and when Lift plans them

`SetStyles.plan` (LiftEngine), a pure function of the slot, the exercise done today (after any stand-in), the week's target reps in reserve, the day's circumstances, the person's experience and settings, and what's already planned to failure. The session planner calls it for every strength slot, and the Plan screens call the same function to show it, so they always agree.

A slot gets a style when all of these hold:

- the setting is on, and the person isn't a novice;
- the slot is an accessory (not the main block, not a main-role lift);
- the exercise is safe to fail (`SafetyTier.safeToFail`), isn't timed and has reps;
- it's a hard week: the week's target is 1½ reps or fewer in reserve (`Progression.targetRIR`), which in a four-week block is weeks 3 and 4;
- the day isn't the assessment, a deload or check-in, a first week back, crunch mode, a head cold, or an injury ramp for that exercise (`loadFactor < 1`), and the exercise isn't still finding its weight (no history yet);
- the slot has at least two work sets that day.

Which style: **a drop set** for an isolation exercise (`!isCompound`) on a cable, a pin-stack machine (`.machine`) or dumbbells, where the weight changes in seconds; **rest-pause** for everything else that qualifies (compound accessories like the leg press, machine press and pulldown, plate-loaded and Smith work, bodyweight and assisted work).

How many: rep-outs are placed first (`chooseRepOuts`, as now), and the styles take what's left of `FailurePolicy.capPerSession` (2 for anyone past their first year; 3 in the assessment and check-ins, where no styles go anyway). When more slots qualify than the cap allows, the ones latest in the session get them, since that's where isolation work sits and where the earlier lifts are left as they were.

What changes in the prescription: the slot's last two work sets become one styled set. A 3-set leg curl in week 4 is one straight set and one drop set; a 2-set one is a single drop set. The slot's set count, the week's volume and the generator are unchanged: the styled set stands in for two.

### Supersets: the setting

`LiftSettings` gains `supersetsOnShortDays: Bool?` (nil, every record saved before it, reads as on). Off means:

- the generator's time fit (`fitTime`, which a new block, a replan and "Short on time today?" all use) never pairs lifts;
- the session planner never pairs today's lifts, even on a day stored with a pair: it drops the pairing the way crunch mode already does;
- while it's off, no screen that shows a day shows a pair (the program desk's letters, the Superset pills, the inspector's "Superset with"), as screens leave mobility out while it's off;
- a block running or waiting that was planned with pairs gets a Replan reason (a new `PlanDrift` case): "Your 30-minute days pair lifts as supersets, and supersets are now off." Replanning refits those days without them. Until then those days are done one after the other and run a few minutes over. Turning it back on raises no Replan reason: days without pairs are only a few minutes longer, and the next block, a replan or a refit pairs them again.

What a 30-minute day looks like with it off: the two main lifts one after the other with their full rests, as the fit already thins them, and usually no time left for an accessory. The styles can't win that time back (see the time note below), so a short day gives up its accessories when supersets go.

### Rest-pause and drop sets: the setting

`LiftSettings` gains `setStyles: Bool?` (nil reads as on). Off, `SetStyles.plan` gives nothing, so today's session and every Plan screen show straight sets at once. Sessions already under way keep what they were planned with (Straight sets instead undoes one).

Both settings sit in Settings → Training (the Mac's Training pane), next to Conditioning after lifting and Mobility after training: **Supersets on short days** and **Rest-pause and drop sets**, with a footer line each: "Short sessions pair two lifts to save time; off, they're done one after the other." and "In the hard weeks, an accessory on a machine, cable or dumbbells can end in a rest-pause or drop set: the same work in less time."

### Time

A styled set saves about a minute to a minute and a half on the exercise (one set and one rest fewer, a few short bursts or drops more). The session's estimate counts it (`estimatedSeconds(of:)` learns the parts: each burst its reps at 3 s plus 15 s, each drop its reps at 3 s plus 10 s for the change). Hard weeks simply come in a little shorter; the time isn't given back as more sets.

The planner's "About 40 minutes today, under your 60" note blames the recovery budget, so it must not fire because of time the styles saved: it's judged on the session as if its styled sets were straight.

### Logging

A styled set is one step in the session, like any set. The person does all of it on their own timing and logs it once at the end.

- **The phone's logger, the iPad's scoreboard, the Mac's session pane** show the weight, the first set's reps, and the parts in a row, each pre-filled as planned: "180 kg · 12 + 4 + 4 + 4" or "45 × 12 → 35 × 8 → 25 × 8". Tapping a part changes it (the same − and + as reps; for a drop, its weight too). A burst row can be shortened (fewer bursts) when one fell short. Then the usual rating of the first set (Easy, Just right, Missed) logs it all.
- **Floor mode:** a tap anywhere logs it as planned, Just right; swipes are Easy and Missed, as now. To change a part, pick the phone up, as for the weight.
- **The Watch's set face** shows the set as "180 × 12 +4 +4 +4" (or the drops), sized to fit. Tapping any number gives it the crown, as the weight and reps are now; Double Tap logs it as shown, Just right; the rating face is as now.
- **A drop's reps** are pre-filled with a guess, marked as one ("about 8"): the reps the top set's estimate says that weight allows, less what the top set and the drops before it took out of it, using the same fatigue model the session already uses between sets (`SetFatigue`). The exact formula is the builder's call; it needs to land within a couple of reps of a typical drop.

The eyebrow says what it is: "Rest-pause" or "Drop set", where the Watch and phone now say "Rep-out" or "Superset". The usual rest follows the whole set.

`LiveSession.log` and `edit` take the parts; `SessionChange.Kind.log` gains an optional parts value (optional associated values decode as absent, so a phone or Watch a version behind still reads the change and logs the first set alone). Undo takes the whole set back. Tapping a logged styled set corrects its parts as well as its weight, reps and rating.

### What's saved

`LoggedSet` (SystemCore) gains `style: SetStyle?` and `parts: [SetPart]?`, where `SetPart` is a weight (kg, meaning what the exercise's load basis says) and reps. `kind` stays `.working`, and `loadKg`, `reps`, `targetReps` and `rating` are the first set's. A burst's weight is the first set's; it's stored anyway, so a part always reads alone. `SetPrescription` gains the same `style` and planned `parts`. All optional, decoded with `decodeIfPresent`: older records read as straight sets, and older builds ignore the fields and read the first set. Nothing in the shared container changes, so no schema bump.

### How they count

| | Counts |
|---|---|
| Strength estimates, next time's weight, rating trust, finding a weight, "what a session taught" | The first set only, exactly as a straight set. Parts never feed them. |
| The week's volume (sets per exercise and muscle) and the summary's work-set count | 2 when at least one burst or drop was logged, else 1. Planned, a styled set is 2. |
| The recovery budget (`FatigueBudget.cost`) | The first set as now, plus one more set taken to failure for the parts. |
| The session's rests ("Rest ran short") | The rest before the styled set counts as any rest; the pauses inside it never do. Since the set is logged at its end, its `restBeforeSeconds` takes off the time its parts took (their estimate), as it already takes off the set itself. |
| `SessionSummary`'s published `sets` metric | As the summary: 2. |
| The summary's lifted total (`volumeKg`) | Every part's weight × reps, as lifted. |
| CSV export | The `sets` table gains `style` and `parts` columns ("4+4+3", "35x8;25x7" in the gym's unit). The backup is the records, so it carries them already. |

The weekly check-in being built in another session counts sets for volume growth; it should count a styled set as two by the same rule (`LoggedSet.volumeSets` or similar, one place both use).

### Showing them

- **Plan's day cards and day pages, the next block's days, the program desk and its inspector, Today's session list** show a styled slot as "1 × 12, then rest-pause" or "1 × 12, then a drop set", in the weeks it applies, from `SetStyles.plan`. Weeks it doesn't apply show straight sets.
- **The Why?** says why: "Week 4: rest-pause in place of the last two sets, the same work in a minute less." (the minutes from the estimate).
- **The session's list and tape** show the set as one, with a Rest-pause or Drop set pill.
- **The summary, History, the exercise's record:** one line, "180 × 12 + 4 + 4 + 3" or "45 × 12 → 35 × 8 → 25 × 7", the gym's unit, "each" for dumbbells as now.

### Straight sets instead

In an exercise's menu (phone, iPad, Mac; not the Watch) while its styled set is still open: the styled set becomes the two straight sets it replaced, at its weight and the week's target reps, for the rest of the session (`LiveSession.straightSets(item:)`). Like Do separately, it's not undone by Undo, and the next session plans as usual.

### Edge cases

- **A swap mid-exercise** asks the rule again for the new exercise: it may become the other style, or straight sets (a stand-in that isn't safe to fail).
- **A rating that changes the sets after it** (autoregulation, including the push a low-trust lifter gets to check a rating) changes the styled set's weight and reps as it would any work set's; it keeps its style, as a rep-out keeps its kind, and its parts are worked out again from the new weight.
- **Add a set** adds a straight set after the styled one.
- **A missed first set** (Missed) still logs whatever parts were done; progression reads the miss as it reads any.
- **A skipped styled set** counts nothing, as now.
- **A gym without the dumbbells or stack steps to drop** gives fewer drops, never a drop to the same weight.
- **Bodyweight-plus and assisted exercises** only get rest-pause (they're never isolation on a stack), and burst weights mean what the load basis says.

## Tests

LiftEngine and SystemCore package tests (Swift Testing, fixed dates):

- the rule: each condition above in and out (experience, role, safety tier, timed, hard week by block length, every excluded day, injury ramp, the setting, two sets), the style by equipment and compound, the cap shared with rep-outs, latest-in-session first;
- the prescription: bursts a third (rounded, at least 2), up to four; drops 25% rounded down to the gym's steps, one increment lower when equal, fewer when the gym can't go lower; drops worked out again after an autoregulated or typed weight;
- logging: parts through `log`, `edit`, `undo` and `replay`; `SessionChange.log` with parts; a change without parts still logs;
- compatibility: a `LoggedSet` and a `LiveSession` saved before decode as straight; a styled set encodes its first set in the same keys as before; an unknown style decodes as none;
- counting: volume 2 or 1, the fatigue cost, the summary count, the export columns; strength estimates, progression and trust identical with and without parts (a simulated user through a four-week block, styled sets in weeks 3 and 4, landing on the same loads and estimates as the straight version);
- supersets off: `fitTime` and refit never pair; the planner unpairs a stored pair; the drift reason appears and clears; the under-time note isn't triggered by styled time.

App unit tests (Stadig Lift): the two settings reach the planner and the plan screens' rows, the Replan reason through the app model, logging a styled set through the app model to a saved session, Straight sets instead.

No new UI tests: what these decide is in the unit tests. Builds for the iPhone, iPad, Mac, Vision Pro and the Watch, and a look at each logging surface in the running app (`run-app`), with a DEBUG launch argument that puts a seeded session on a styled set.

## Docs

`docs/lift.md` (the set styles, the rule, logging on each device, the settings, the new launch argument), `agent-docs/decisions.md` (the calls below that the owner didn't make), `docs/package-tests.md`, `agent-docs/verification.md` for what was looked at by hand.

## Calls made in writing this up

Not the owner's; they go in `agent-docs/decisions.md` when built.

- **Supersets off leaves a 30-minute day without accessories.** A styled set saves a minute or so, not the nine a superset saves, so the styles can't stand in for supersets on short days as first hoped; short days follow the same hard-weeks rule as any other.
- **The safety tier alone decides,** so safe-to-fail bar accessories (curls, shrugs) can get rest-pause.
- **Three bursts planned, up to four logged.**
- **Drops to the nearest step, at least one step lighter.**
- **Rep-outs take the failure allowance first;** styles go to the latest accessories in the session.
- **Exercises still finding their weight get none.**
- **Turning supersets back on raises no Replan reason.**
- **Straight sets instead isn't on the Watch.**
- **The lifted total counts every part.**

## Left to the builder

- Type and function names, and where in LiftEngine the rule lives.
- The drop-reps guess's exact formula, within a couple of reps of typical.
- The exact layout of the parts row on each logging surface and the Watch face, within `docs/design.md`.
- The DEBUG launch argument's name and what it seeds.
- The CSV column formats.
