# Monday weeks: phases and blocks on the calendar week, and a Sunday check-in

December 13, 2026. Design for Stadig Macro and Stadig Lift.

## Why

On Sunday, December 13, the owner was on the last day of a managed reverse diet and opened Replan to see the cut starting the next day, to shop and prep for it. Replan's sheet showed the cut from Monday the 14th; once used, Plan showed it from Wednesday the 16th.

What happened (reproduced in a package test):

- A managed plan lands every change the day after Stadig Lift's deload (`ManagedPlan.decisionWeek`, `apply`), so a diet phase never ends inside a training block. Lift's blocks run from whatever weekday the first one started, so the owner's deload ran Wednesday, Dec 9 to Tuesday, Dec 15, and the cut was put on Wednesday.
- Replan's sheet ends the phase in force at the earlier of its own end and its decision week's end (`ManagedPlan.replan`): its own end, Sunday the 13th, so it offered the cut from Monday. The first analysis after Use this plan decided the reverse diet in that deload week (`ManagedPlan.update` → `decide`) and ended it on the deload's last day, Tuesday. What Replan shows isn't what's saved.
- The weekly check-in is made on Monday and takes effect that day (`CheckIns.next`, `isDue`), so a week's numbers are first known on its first morning. There's no way to see them on Sunday and shop, prep or plan meals to them.

## Decided by the owner

- **Weeks run Monday to Sunday**, as the Week desk, Today's This week and Stadig Lift's week questions already do.
- **Sunday is check-in day.** It wraps up the week that's ending and sets Monday-to-Sunday's targets, which the person sees on Sunday. Sunday itself stays on this week's numbers.
- **Phases run Monday to Sunday.** A decision, a Replan or a phase ending all switch over on a Monday. A plan started midweek begins that day, and everything after it lines up with the weeks.
- **Meal prep** planned on Sunday for the week ahead is sized to next week's targets.
- **Stadig Lift moves to the same weeks.** Blocks start on Mondays and deloads run Monday to Sunday, so the plan's changes still land between training blocks. A block running from another weekday ends on the nearest Sunday, up to three days shorter or longer than planned. Early deloads and vacations line up with the weeks the same way.
- **Replan shows what you'll get**: the sheet and the saved plan follow the same rule.

## Goals

- On a Sunday the person can see next week's calories and macros, and which phase it is, on Today and Plan, and a meal plan made then is sized to them.
- The numbers shown on Sunday for Monday are the numbers Monday has, unless the person changes the plan themselves.
- Every phase of a plan after its first starts on a Monday; every Stadig Lift block after the one running when this ships starts on a Monday; every decision week is a Monday-to-Sunday week.
- Replan's plan is the plan saved, and the next analysis leaves it as it was.

## Non-goals

- A week that starts on the locale's first day (Sunday in the US). The apps' week is Monday-first everywhere, and stays so.
- Changing how a check-in works out its numbers (the 21-day window, damping, the 150 kcal step, the floors, grace weeks).
- Re-sizing a meal plan made before Sunday's check-in. It keeps the targets it was made with, as it does today.
- Widgets and the Watch carrying tomorrow's targets past midnight. They show the day's targets from the app's last write, as today.

## Anti-goals

- Numbers shown on Sunday that change on Monday by themselves.
- A diet phase changing in the middle of a training block.
- Two devices making different plans, blocks or check-ins from the same records.
- A training week or a check-in moved without the person being able to see why (block and plan cards say why a block or phase is a few days longer or shorter).

## Approaches

- **A, picked: a Sunday check-in for a Monday-to-Sunday week, and Stadig Lift's blocks on the same weeks.** Every boundary (check-in, phase, block, deload, decision) falls on the calendar week, so the week planned on Sunday is the week that runs. Costs: Lift's block dates change (a one-off adjustment for blocks running now), and both apps' tests that pin today-relative block and check-in days.
- **B: weeks run Sunday to Saturday.** The check-in and the new targets start Sunday itself. Rejected by the owner: the numbers are seen only the day they start, and the Week desk, This week and Lift's questions all move to a new week.
- **A′: Macro alone.** Macro moves each change to the Monday nearest Lift's deload end and leaves Lift's blocks where they are. Smaller, but a phase and the block planned for it start up to three days apart, and the Sunday preview has to say things like "Monday and Tuesday at maintenance for the deload, then 2,300 from Wednesday". Kept only as the fallback for a deload not yet on the weeks (below).
- **Also weighed for the check-in: a preview on Sunday of Monday's check-in, not saved.** Rejected: Monday's real check-in could differ from what was prepped for.

## Design

### The week (SystemCore)

One set of helpers both apps use, beside `Day.startOfWeek` (Monday): the week's Sunday, the Monday after a day, and the Sunday nearest a day (up to three days either way; a Wednesday's nearest is the Sunday before, a Thursday's the Sunday after). "Snapping" below means ending on the Sunday nearest the day the old rule would have ended on.

### Stadig Lift's blocks

- **A block ends on a Sunday.** The generator (the one place blocks are built, `ProgramGenerator` through `LiftSnapshot.generate`) snaps the end of a block that starts on any day but Monday, so the next block starts on a Monday. A block's deload is its last Monday-to-Sunday week. Loading weeks still count from the block's own start (`TrainingBlock.week(of:)`); only a block that starts midweek has a last loading week a few days short or long.
- **Where a midweek start comes from**: onboarding's assessment (today), a block accepted after an assessment finished early (today), Replan of the block running now (today or tomorrow), and a trip in a block's first days pushing its start. Each snaps its end. With Stadig Macro's phases ending on Sundays, `BlockScheduler.fit`'s whole weeks from a midweek start already snap onto the phase's own Sunday.
- **The assessment** ends on the Sunday nearest the end of its three or four weeks, so the first training block starts on a Monday.
- **An early deload** (the Fatigue Budget's) starts today and runs to the Sunday nearest a week on: four to ten days.
- **Vacations.** Near or during the deload, the deload runs through the trip and on to the first Sunday on or after its last day. Early in a block, the block ends on the first Sunday on or after the trip's last day, the trip and the days after it its deload, and the fresh block starts on the Monday. A trip in a block's first days pushes its start to the day after the trip, and the block's end snaps.
- **Blocks running when this ships.** A block running now, or waiting to start, that doesn't end on a Sunday and hasn't begun its deload is snapped once and saved (the same on every device, since it's worked out from the block alone). One already in its deload keeps its dates, and the block after it snaps.
- The published calendar (`SystemCalendar`) carries the same weeks, so Stadig Macro's deloads and Lift's check-in day (the deload's last day, now a Sunday) agree.

### Stadig Macro's phases

- **Every phase ends on a Sunday** and the next starts on the Monday. `PlannedPhase` keeps its shape (start, weeks, `endedEarly`); a phase whose days aren't whole weeks says so with `endedEarly`, as `ManagedPlan.phase(from:through:)` already does. No schema change.
- **A plan begins the day it's started** (Start, Choose a different phase, a mini-cut's length, the plan after a finished one, Replan's new plan where nothing is in force). Its first phase snaps; the rest follow on Mondays. A mini-cut "Until your trip" still ends the day before the trip, and the phase after it snaps.
- **The usual plan's check** (`PhasePlanner.check`, a plan the person runs): a change it finds starts on the day of the check-in that found it, when that's today or later (used on Sunday, it starts Monday), else on the next Monday. The phase before it ends the Sunday before.
- **Managed decisions.** The decision week is Lift's deload running or next, or without Lift, the last week of each five counted from the Monday of the phase's first week. The decision lands on the Monday nearest the day after that week (the day after it, once Lift is on the weeks), and the decided phase ends the Sunday before. This is the one landing rule for `decide`, `apply`, Keep cutting, a carry-on's end and Replan, so a deload that isn't on the weeks yet (one already running when this ships, or published by an older Lift) still lands the change on a Monday.
- **Mini-cuts** run whole weeks from a Monday (the first phase of a plan aside) and their last week, at maintenance, is a Monday-to-Sunday week: Lift's deload where the mini-cut shapes a block, else its own last.
- **Replan** carries on the phase in force to its own end or its decision's landing, whichever comes first, and starts what follows on the Monday after. When the phase's own end falls inside its decision week, it runs to the decision's landing, as the decision will have it. The plan Replan offers is the plan the next analysis keeps (a test: the owner's case, a reverse diet ending Sunday with a Wednesday-to-Tuesday deload running).
- **Plans running when this ships** are put on the weeks once, as Lift's blocks are, worked out from the plan alone so every device saves the same one. A plan the person runs: the phase in force ends on the Sunday nearest its end, and the phases after it keep their kinds, rates and lengths from the Monday after (the last snapped like a first). A managed plan: the phase in force ends where the landing rule puts it (its decision's, when one's made, keeping the decision as it was), and the forecast after it is laid from that Monday. A plan already on the weeks is left as it is. The no-Lift decision grid counts from the Monday nearest the phase's start (the one its snapped weeks count from, so the grid's Sunday is the phase's own; the Monday of its first week would put a Friday-to-Sunday start's decision a week early); a decision already made for a week that overlaps the new one counts as made for it, so moving the grid doesn't decide a week twice.

### The Sunday check-in

- **A weekly check-in is dated the day its targets start.** The one made on Sunday is dated Monday, so "the check-in in force on a day" (the latest dated on or before it) needs no change anywhere: Sunday stays on this week's check-in, Monday takes the new one. Its id comes from that Monday (`CheckIn.id(for:)`), so two devices making it save one record.
- **When it's made**: due from the day before the Monday nearest a week after the last one (`CheckIns.next` is unchanged; `isDue` moves a day earlier). Made on that Sunday, it's dated Monday. When the app isn't opened on the Sunday, it's made on the first day after and dated that day, as a late check-in is now.
- **What it reads**: the same 21 days to yesterday (Saturday, on a Sunday). It's made once and saved, so what Sunday shows is what Monday gets.
- **Which phase it's for**: the phase the plan has on Monday, after the plan's own changes for the week are made. The analysis makes the week's decision first and then the check-in, so a phase starting Monday gets its own numbers (`ManagedPlan.checkInPhase` reads the phase on the check-in's day, and a managed cut's pace is set for that phase).
- **When Monday's phase changes after it's made**, next week's check-in is made again for the new phase, its answers kept: on Sunday, a plan started or Replanned, a phase chosen, the plan check used, Keep cutting, a plan synced from another device, or Lift moving a deload. One rule covers them all: the check-in records which phase it was made for (an optional field, which older builds skip, as `answers` and `waist` were added), the analysis makes it again while the phase on its day is another, and until it has, a check-in made for another phase only lends its maintenance (`Targets.belongs`), as one from before a phase began does now. Own targets set or given up on Sunday carry over to next week's check-in the same way (kept as the person's own, or back to the plan's). Nothing else re-makes it: new data on Sunday doesn't.
- **"The week's check-in"**, where the app means the newest one made (Up next's row, the questions, Got it, Keep my plan, Plan's check-ins), is the newest dated today or tomorrow. On Sunday, once it's made, that's next week's.
- **The week's questions** are asked on Sunday about the week that's ending, on next week's check-in, as Stadig Lift's are. They count toward the plan's next decision, as Monday's did. A "No" on Sunday far from the next decision makes next week (Monday to Sunday) the week at maintenance, so Sunday's preview already shows it; a "No" later in the week starts the week at maintenance that day, as now.

### What the person sees

- **Today, on Sunday**: Up next's check-in row reads as next week's ("Next week · 2,300 kcal a day −150", with why, and **Got it**), with the week's questions under it. It stays through Wednesday: as now, its day (Monday) and the two after, and from Sunday too. The hero and the rest of the day are still today's.
- **Plan, from the check-in until Monday**: the targets card shows next week's calories and macros under today's ("From Monday"), and the phase card names Monday's phase where it changes ("Cut from Monday"). The next check-in row says "Check-in Sunday".
- **The Week desk and This week**: next week's days carry next week's targets as soon as the check-in is made (they already read the check-in in force on each day).
- **Meal prep**: a meal plan is sized to the targets on its first day (a plan made on Sunday starts Monday), not today's.
- **A block or phase a few days off a whole number of weeks** says so in its Why? ("This block ends on Sunday, January 17, two days early, so the next starts on a Monday.").

## Parts left to the builder

- Names and placement of the week helpers, and whether snapping lives in `ProgramGenerator`, `LiftSnapshot.generate` or `BlockScheduler`.
- How the one-off adjustment of running Lift blocks is applied (on load in the app model, or in the analysis and saved), as long as it's deterministic and saved once.
- The exact words of the Sunday row, the "From Monday" line and the Why? sentences, in the apps' voice.
- What the check-in records of its phase (kind and start, or the phase's id with its kind: two managed phases can share an id when they start on the same day) and how the one-off adjustment of running plans is applied, as long as it's deterministic and saved once.

## My calls (not the owner's)

- The check-in record is dated the Monday it starts, not the Sunday it's made, so the "in force on a day" readers stay as they are and an older build on another device reads it correctly.
- The questions on Sunday count toward the next decision, not the one whose week ends that Sunday: the same week-for-week as Monday's answers counted before.
- An early deload runs four to ten days (to the nearest Sunday), not exactly seven.
- A trip ends a block on the first Sunday on or after its last day, never before it.
- A Lift block already in its deload when this ships keeps its dates; one not yet in it is adjusted once.
- Macro lands a decision on the Monday nearest the day after a deload, so it stays on Mondays even with a deload off the weeks.
- A plan check change used after its check-in's Monday waits for the next Monday rather than starting midweek.
- A plan started on a Sunday begins that Sunday, its first phase running a day over its weeks, rather than waiting for Monday.
- Plans running when this ships are moved onto the weeks once, as Lift's blocks are, rather than waiting for their next decision or a new plan: otherwise a plan the person runs would change phase on its old weekday for months, under numbers set on Sunday for Monday.
- Next week's check-in is made again whenever Monday's phase changes, by one rule read from the check-in's own record of its phase, rather than a list of the actions that change it.
- Without Stadig Lift, the decision grid counts from the Monday nearest a phase's start, not the Monday of its first week (found while planning: the two differ for a Friday-to-Sunday start).
- Using a plan check the week after its check-in doesn't reset today's numbers: the plan is saved and the change waits for its Monday. On the check-in's own Monday it starts that day, as now.
