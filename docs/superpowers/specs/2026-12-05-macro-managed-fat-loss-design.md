# Stadig Macro: a fat-loss plan Macro runs itself

December 5, 2026. Design for Stadig Macro, with a small change to how Stadig Lift sizes its blocks. The first of three projects that came out of comparing the apps with a six-month fat-loss plan the owner is starting; the other two are Stadig Lift's (a weekly check-in with sets that grow when you recover; myo-reps, drop sets and no supersets) and get designs of their own.

## Why

The owner is starting a six-month fat-loss run (cut 10 weeks at 0.75% a week, a 5-week slow gain, a week off, cut 8 more weeks, every training block ending in a deload eaten at maintenance). Stadig Lift can already run that training: its blocks follow Stadig Macro's phases, and a 10-week cut, a 5-week gain and an 8-week cut split into exactly the blocks that run plans. Stadig Macro is what can't:

- A plan Macro recommends is a fixed list of phases, each with one rate. "Choose a different phase" starts one phase of a fixed length at a fixed rate (a cut is always 8 weeks at 0.5%).
- Once a plan starts it's locked. Nothing replans it, and a goal changed in Lift doesn't reach it.
- A cut ends early only when Lift's strength trend falls (a 2-week diet break straight away, mid-block) or once you're lean. Nothing watches for the cut getting too hard: hunger, tiredness, calories sinking.
- A reverse diet is offered only if setup was told "Dieting for months". Macro never learns it from its own plan.
- "Leaner" has no end. The only finish is the lean line (waist under 0.46 of height), and the person has to notice and change the goal.
- Two guards keep any cut near 0.7% a week at most: calories never more than 25% under maintenance, and a check-in that holds whenever the scale moves more than 1% a week ("mostly water"). So a 1% cut can't happen.

Rather than type that schedule into Macro, the owner wants Macro to make those calls itself, by the rules below.

## Decided by the owner

- **Macro decides the plan.** Not a schedule the person types in, and not a proposal to edit: Macro runs it, says what it changed and why.
- **A cut runs at 0.5–1% of body weight a week**, faster while there's more to lose and slower near the end, **and never under 0.5%**: slower than that is too hard to track.
- **A cut runs as training blocks, two or three of them before a slow-gain block.**
- **A mini-cut runs at 1–1.5% a week for 2 to 6 weeks**, and is followed by a long maintenance or a slow gain. It's for a surprise beach trip in two weeks, or for cutting hard for two or three weeks after a long bulk, to feel hunger again.
- **In a slow gain, a flat scale for a couple of weeks is fine** while strength and volume are going up: the gains are still coming.
- **Blocks, in Lift and in Macro, run 4 to 8 weeks with the last week a deload.** Mini-cuts are the exception.
- **Calories never go under resting burn in a cut, and never under 80% of it in a mini-cut.** Resting burn is the energy the body uses at complete rest (Mifflin–St Jeor, `Energy.restingEnergy`).
- **Leaner gets a finish line**: a waist measurement, defaulting to the lean line (0.46 × height), with the person's own number allowed. Reaching it ends the fat loss and offers what's next.
- **The weekly check-in asks how the week felt:** how hungry, how tired, and whether you can keep going. One tap each.
- **Both the answers and the data count.** When you say you're done, that wins over the numbers. When only the numbers say stop, Macro takes the break and you can keep cutting instead.
- **Decisions land on Lift's deload weeks**, not on any Monday, so a diet phase never ends halfway through a training block.
- **Macro gets Replan**, like Lift's: rebuild the plan from today, show why, save only on "Use this plan".
- **"Choose a different phase" stays** as the way to override Macro.
- **Approach A** (below): extend the plan rules Macro already has, not a new campaign record.

## Goals

- A person whose goals include Leaner starts one plan and Macro runs it to the finish line: cuts, the breaks between them, mini-cuts where they fit, and the end, with every change explained.
- The cut's pace follows how far there is to go, within 0.5–1% a week, and the pace shown is the pace the calories deliver.
- A cut stops when the person says it's too hard, when the data does (with a way to keep going), or after its third block.
- Every change of phase in a managed plan lands at the end of a Lift deload.
- A mini-cut can be started for a date (a trip) and is as short as two weeks, without Lift rebuilding its block.
- The person can replan at any time, and is told when their goals no longer match the plan.
- Macro knows how long someone has been dieting from its own records.

## Non-goals

- Lift's side of the weekly check-in (how hard sessions felt, recovery between them, missed classes) and sharing answers between the apps. That's the Lift volume project; this one keeps Macro's answers on its own check-in.
- Running bulks the way fat loss is run (a managed plan for Bigger and stronger, a finish line for size). Two bulk rules change here, since the owner set them: the flat-scale grace and the mini-cut that a growing waist calls for.
- Letting "Choose a different phase" set the weeks and rate of anything but a mini-cut.
- Any change to what the apps publish to each other.

## Anti-goals

- A cut that ends or flips because of one bad week or one stray tape reading.
- More time in the app: the questions are three taps on a check-in that's already there, and nothing else asks for attention.
- Lift being told a phase changes partway through a block it has already planned.
- Two devices making two different decisions, or applying one twice.

## How it behaves

### The plan Macro runs

When the person's goals include Leaner and they start the plan Macro recommends, the plan is **managed**: Macro changes it as it goes. Any other plan, one from "Choose a different phase", and any plan saved before this change, is **manual**: it behaves as today, with the weekly plan check suggesting changes to use or keep.

A managed plan starts with a cut (or a mini-cut, below) and lays out the months ahead as a forecast: the cut, a slow-gain block, the next cut, and so on, ending at the finish line. Each cut is forecast as three of Lift's blocks at most, in whole blocks, so Lift's fit splits it evenly. The forecast is what Lift reads to size its blocks, and what the Year card shows. It's redone at every decision, so it reads as "about three cuts", not a promise.

When setup's diet history (or the one Macro has learned) and a measured maintenance well under the formula call for a reverse diet first, as `recommend` does today, the managed plan starts with that block and cuts after it.

### The pace of a cut

Each Monday's check-in sets the cut's rate from how far the waist is from the finish line:

- 10% of height or more above the finish line: 1% of body weight a week.
- At the finish line: 0.5% a week.
- In between, in proportion. At 180 cm with the default finish line (82.8 cm), a 92 cm waist cuts at about 0.75% a week.

The waist is the latest tape Lift has (Macro reads it from Lift's measurements today). Without a waist, the body-fat estimate stands in, 10 points above the finish meaning 1% a week. With neither, the cut runs at 0.5% and Plan asks for a tape measurement in Lift. A tape more than 8 weeks old keeps the last rate and Plan asks for a new one.

The calories for that rate stop at resting burn. When they do, the rate shown is the one the calories deliver, not the one asked for ("Cutting at 0.8% a week, as fast as your resting burn allows"). A check-in still moves calories at most 150 kcal (or 7.5%) a week, so a new rate reaches the plate gradually.

The check-in's hold for a scale moving more than 1% a week changes: it holds only when the trend is losing more than half a percent a week faster than the planned rate. A planned 1% cut isn't water.

### Mini-cuts

- **Pace:** 1.5% a week, as far as 80% of resting burn allows, and never under 1%. Where the floor can't give 1%, the mini-cut runs at what it can and says so.
- **Length:** 2 to 6 weeks.
- **In a managed plan:** Macro plans a mini-cut instead of a cut when what's left to the finish line can be closed in 6 weeks at that pace. That's someone who starts close, or the last push of a long run.
- **From "Choose a different phase":** Mini-cut asks how long, 2 to 6 weeks. With a vacation on the shared calendar starting 2 to 6 weeks from today, it offers "Until your trip" (ending the day before it).
- **After it:** at the finish line, two blocks of maintenance (see the finish line). Otherwise a slow-gain block, then back to cutting.
- **In a bulk:** when the waist grows past its target, the plan check's mini-cut is 3 weeks at mini-cut pace, 1.5% a week as far as 80% of resting burn allows.
- A mini-cut shorter than 4 weeks runs inside Lift's block rather than shaping one (see What Lift does).

### When Macro decides

Macro makes its phase decisions on Lift's deload weeks, read from the shared calendar it already uses for deload maintenance:

- The decision is made as the deload week begins, from everything known then, and takes effect the day after the deload ends, which is the day Lift's next block starts. The deload itself is eaten at maintenance either way.
- An answer given during the deload week can still change the decision. Lift's existing Replan picks that up if its next block was already planned.
- With Lift installed but no deload ahead, or Lift not installed, the decision points are every 5 weeks.

At each decision the cut either carries on, ends for a slow-gain block, or ends at the finish line.

### What ends a cut

Ended by what the person says. Macro applies these without asking:

- "No" to "Can you keep going?" in any week since the last decision.
- "All the time" for hunger, or "Wiped out" for tiredness, two weeks running.

Ended by the data. Macro applies these and offers **Keep cutting**, which carries the cut on for one more Lift block:

- Lift's strength trend falling. Today this ends a cut at once with a diet break; in a managed plan it waits for the deload.
- Calories too low: the cut can't hold 0.5% a week without going under resting burn, at two check-ins running.
- Logging slipping: fewer than half the days complete for two weeks running, after most days were complete.

And by length: a cut always ends after its third block. Keep cutting isn't offered there.

**A "No" far from a deload.** When the answer is "No" and the next deload is more than two weeks away, the next week is a diet break (maintenance) at once, then the cut carries on to the deload, where it ends for a slow-gain block. This week isn't a new phase on Lift's side (see "Left to the builder").

### The slow-gain block

- A lean bulk at 0.25% a week for one block. Its length is a Lift block's, 4 to 8 weeks, usually 5 (4 weeks and the deload).
- A reverse diet (+0.1% a week) for one block instead, when measured maintenance has fallen 250 kcal or more under the formula's (the rule `recommend` already uses).
- **Flat scale grace:** while Lift's strength (and, where Lift's sessions show it, the work done) is going up, a flat scale for up to two weeks doesn't raise calories at the check-in. The check-in says why ("Weight held, strength is climbing: calories hold."). After two weeks, or with strength flat or falling, the check-in moves calories toward the rate as today. This applies to every lean bulk, managed or not.
- Then the cut starts again at the rate the waist calls for. Deload weeks inside the block keep today's behaviour (just under maintenance in a lean bulk).

### The finish line

- Set on Plan, as a waist in the person's units: the default is 0.46 × height, rounded to half a centimetre (a quarter inch), and shown as "Default" until the person sets their own.
- Plan's phase card shows how far there is to go ("6 cm to your finish line"), from the latest tape.
- Each weekly check-in keeps the waist Macro saw that week, so Macro has its own record of the tape over time. The finish line counts as reached when two tapes on different days are at or under it.
- At the first decision after that, the cut ends and two blocks of maintenance follow (about 8 to 10 weeks: the owner's "long maintenance"). Up next offers to change the goal from Leaner to Bigger and stronger, which Macro can write to the shared profile (`AppModel.save(profile:)`), then replans. Declining lets the maintenance run out into today's "Plan finished".
- Without a waist the finish line is the body-fat estimate's lean line (14% for men, 22% for women), and Lift's lean floor still stops any cut below it.

### The weekly questions

While a cut or mini-cut is in force (its deload weeks included), Monday's weekly check-in in Up next asks three things, one tap each, all optional:

- **How hungry were you?** Not really · Some · A lot · All the time
- **How tired?** Fresh · Fine · Tired · Wiped out
- **Can you keep going?** Yes · Not sure · No

Answering puts the check-in away, as Got it does now. Skipping leaves them unknown, never counted against the cut. They can be changed for the rest of the week from the check-ins page under Plan. They aren't asked on the Watch, which doesn't apply check-ins. A rough sketch of the row:

```
WEEKLY CHECK-IN
2,150 kcal a day  −100
Cutting at 0.8% a week: 9 cm to your finish line.

How hungry were you?   [Not really] [Some] [A lot] [All the time]
How tired?             [Fresh] [Fine] [Tired] [Wiped out]
Can you keep going?    [Yes] [Not sure] [No]
```

### What the person sees when Macro decides

- In the deload week, Up next and Plan say what comes after it and why: "After this deload: 5 weeks of slow gain, then back to cutting. You said you couldn't keep going." A decision the data made has **Keep cutting** beside it.
- The phase card and the Year card show the new forecast.
- Nothing else asks for attention: no extra notifications.

### Replan

- Plan's header menu has **Replan…** (on the Mac, the Plan menu). It opens the recommendation from today, as the recommendation card shows one (phases, Why?, Use this plan), with Choose a different phase under it.
- A plan remembers the goals it was made for. When the shared goals change (in either app), Plan shows a card saying so ("Planned for Leaner; your goals are now Stronger.") with Replan, and Up next a row.
- Replanning a managed plan partway through a cut carries the cut on: it doesn't restart it or its count of blocks.
- A replan that recommends something other than a cut takes effect at the end of the next deload. Choose a different phase still takes effect today.
- Choosing a different phase makes the plan manual; Replan and Use this plan make it managed again.

### Counting from the check-ins

A plan replaced by Replan or Choose a different phase is deleted (`AppModel.start`), so its phases can't be the record of what happened. The weekly check-ins can: they survive every replan, and each one's calories against its maintenance says whether that week was a deficit. Macro counts from them:

- **Weeks and blocks of cutting** since the last slow gain or maintenance, for the three-block rule. The owner's stopgap (two 5-week Mini-cuts chosen by hand, then Replan during the second) counts as one cut in its second block, not a new one.
- **Diet history** for `recommend`: 12 or more of the last 16 weeks in a deficit is "dieting for months", 4 or more of the last 8 is "a few weeks". Until Macro has 8 weeks of check-ins, setup's answer stands.

## What Lift does

What Macro publishes doesn't change (`NutritionSummary.phase` and `upcoming`), and Lift reads it as now. Two of Lift's block rules change, in `BlockScheduler` (SystemCore), to the owner's 4-to-8-week blocks:

- **Blocks are 4 to 8 weeks: 3 to 7 weeks of loading and the deload.** Today's `loadingRange` is 3…8, and `fit` makes blocks as short as 2 weeks (a week of loading and the deload when a phase has two weeks left). Both change; everywhere Lift picks a length (its own default, `fit`, a block split from a long phase) stays within 4 to 8 weeks.
- **A phase with fewer than 4 weeks to run doesn't shape a block.** At a block's start, a phase with under 4 weeks left is joined to the next phase's block and the block is planned for that phase, as one with under a week left is today. A phase shorter than 4 weeks starting or ending inside a block (a short mini-cut, the one-week diet break) isn't a phase change for `phaseChange`, so Lift doesn't offer to replan for it.

Because managed decisions take effect at the end of a deload, a managed phase never ends inside a block Lift has planned. The cut's rate isn't part of how Lift sizes its blocks, so the weekly rate changes don't disturb it. The owner's planned run still comes out as planned: a 10-week cut is two blocks of 5, a 5-week gain one block, an 8-week cut two blocks of 4.

## Approaches

- **A. Extend the plan rules Macro already has.** Chosen. Macro's plan is already a list of phases with a kind, a rate and weeks, and the weekly plan check (`PhasePlanner.check`) already rewrites it. The managed behaviour grows from that check, the answers go on the weekly `CheckIn` record, and everything that reads the phase list (targets, deload maintenance, the Year card, the summary Lift reads) keeps working. There's no single "campaign" to look at; its story is the phases and the check-ins.
- **B. A new campaign record that writes the plan.** It would hold the finish line, the cycles so far and why each switch happened, and generate the phase list each week. It buys a nicer history screen and a home for a future build campaign, at the cost of a new record to sync and migrate and two things that must never disagree. Not chosen; what it would show can be built later from the check-in history.
- **Decisions on any Monday** rather than at deloads. Rejected: diet changes would land mid-block, and Lift would have to offer to rebuild its block halfway through.

## Constraints

- The rules live in NutritionEngine (`PhasePlanner`, `Targets`, the check-in code) and SystemCore (`BlockScheduler`), with package tests; the apps hold the views and the wiring.
- New fields on stored records (the plan's managed flag and goals, the check-in's answers and waist, the finish line in Macro's settings) are optional and decoded with defaults, as the check-in's `planCheck` and `plan` are, so older builds and older records read as they are.
- What the apps publish to each other doesn't change, so no shared schema bump.
- Decisions are deterministic from the data: two devices running the same analysis reach the same decision, and applying it twice changes nothing.
- Dates come in as `today` and a calendar; nothing compares `Date()` deep in the rules.
- Swift 6 strict concurrency, no third-party code, Stadig's components (`Components/Stadig.swift`, the ink sheets) for anything new on screen.

## Calls made without the owner's sign-off

These go in `agent-docs/decisions.md` when built:

- Managed plans are for people whose goals include Leaner; anyone else keeps today's plans, including those `recommend` sends to a cut for their waist.
- The finish line lives in Macro's settings, not the shared profile, so nothing published changes; Lift's Body can show it later.
- The pace curve's ends: 1% at 10% of height above the finish line, 0.5% at it.
- A mini-cut aims at 1.5% and is planned in a managed run when what's left fits in 6 weeks; the bulk's growing-waist mini-cut is 3 weeks.
- The resting-burn floors replace the 25% cap for every plan, managed or not.
- The water hold moves to half a percent a week past the planned rate.
- The answer rules: one "No", or the worst hunger or tiredness two weeks running.
- The data rules: strength falling, calories too low at two check-ins running, logging slipping two weeks running. Keep cutting buys one more block.
- A "No" more than two weeks from a deload gets one week of diet break at once.
- The slow-gain block is one Lift block, a lean bulk at 0.25% a week or a reverse diet at +0.1% when maintenance has fallen 250 kcal under the formula; the flat-scale grace is two weeks.
- No overall time limit: the slow-gain block after every two or three cut blocks is the reset, so there's no extra long maintenance after six months.
- Reaching the finish line takes two tapes on different days; then two blocks of maintenance and the offer to change the goal to Bigger and stronger. A tape over 8 weeks old keeps the last rate.
- The questions are asked only while a cut or mini-cut is in force.
- Blocks of cutting and diet history are counted from the weekly check-ins; diet history takes over after 8 weeks of them.
- A replan that wants something other than the cut waits for the deload.
- With Lift but no deload ahead, or without Lift, decisions come every 5 weeks.

## Left to the builder

- How the one-week diet break far from a deload is held: targets-only (like a deload's maintenance) or a short phase, which Lift now ignores either way. Targets-only is preferred.
- How a managed plan keeps one identity across devices when a decision rewrites it, so newest-wins sync can't leave two.
- Where the deload decision is kept between being made and taking effect (on the plan, or on the deload's check-in), so it's made once and shown consistently.
- What "the work done going up" reads from Lift's published sessions, if anything beyond the strength trend.
- The exact wording, the layout of the questions and of the mini-cut's length on the iPhone, iPad, Mac and Vision Pro, and the DEBUG launch arguments to reach them.
- Rounding of the rate (to 0.05%) and of the finish line in pounds and inches.

## Tests

- NutritionEngine: the pace curve (ends, middle, body-fat fallback, no measurement, stale tape); the resting-burn floors and the pace they deliver; the water hold at a planned 1%; mini-cut pace, length, "until your trip", and when a managed run picks one; each signal that ends a cut, one bad week that doesn't, and the third block; Keep cutting; the slow-gain block's kind and its flat-scale grace; the finish line on two tapes; a "No" far from a deload; blocks and diet history counted from check-ins, across a replan; a manual plan untouched; Replan partway through a cut carrying it on.
- SystemCore: blocks of 4 to 8 weeks from every path; a phase under 4 weeks joined to the next; a short mini-cut inside a block not reported by `phaseChange`; a 10-week cut, 5-week gain and 8-week cut fitting as 5+5, 5, 4+4.
- A simulated person over about 30 weeks, with Lift's deloads as the blocks fall: maintenance drifting down through the cut, tape readings shrinking, answers on some weeks. Their phases must come out cut, slow gain, cut, then maintenance at the finish line, every phase change on a deload's last day, and no cut longer than three blocks.
- The apps: answers saved on the week's check-in and read back after a relaunch; Replan opening on the recommendation and saving only on Use this plan; the goals-changed card; the mini-cut's length and trip end; a decision applied once across two models over the same store; Lift planning its next block from a managed forecast. Built for every platform each app runs on, and looked at in the running apps.

## Docs to update when built

- `docs/macro.md`: the managed plan, the pace and the floors, mini-cuts, the decisions, the questions, the finish line, Replan, the flat-scale grace, and any new DEBUG launch arguments.
- `docs/lift.md`: the Scheduler's block lengths and short phases.
- `docs/package-tests.md`: the new suites and the simulated person.
- `agent-docs/decisions.md`: the calls above.
- `agent-docs/verification.md`: what was checked by hand.

## The owner's start next week

This won't be built by then. Until it is, choosing Mini-cut in Macro (5 weeks long until this ships; built, it asks how long, 2 to 6 weeks, and runs at 1.5% a week) gives the first block as the owner's run plans it (Lift fits 4 weeks and the deload), and choosing it again gives the second. Once this ships, Replan moves the run onto a managed plan; the check-ins count the stopgap as the cut's first blocks, so it isn't restarted.
