# Stadig Lift: the week's questions, and sets that climb when you recover

## Why

You're starting a six-month cut and asked for two things in Stadig Lift.

- **A weekly check-in like Stadig Macro's.** It asks how hard each session felt and whether you recovered between them, and catches the outside training you forgot to log: "i always forget to log my kickboxing and bjj".
- **More sets when time and recovery allow.** You named two cases. One is getting through rests faster than the plan, since "you have them set a bit long anyway". The other is sets rising over the weeks, perhaps once strength gains slow in the cut.

After two rounds of questions you said to dig in and iterate on a pull request. So everything below that you didn't say is my call. Each one is marked, and listed in `agent-docs/decisions.md`.

## What Lift does today

- **After each session it asks "How was it?"**: energy, how sore you came in, and joint pain. Every set has its three-tap rating. Nothing looks back over a whole week.
- **A block's sets are fixed when it's planned.** Lifts you prioritise get a set more from mid-block on. Spare minutes become sets only as far as the recovery limit worked out on the block's first day. Nothing during the block responds to how you're recovering, which is why a session can say "About 45 minutes today, under your 60".
- **Rests come from the plan.** Strength work is 3 minutes and hypertrophy work 2½, never under 2½ for heavy compounds. Heart rate can end an accessory's rest early. The session summary already notices "Rest ran short and you were ready", but the next plan doesn't change.
- **A regular class you don't log is invisible to the fatigue reading.** Block planning assumes declared classes happen. The weekly fatigue reading counts only logged activities, and Discipline marks the class as unknown.
- **"Check-in" already means the end-of-block tests** in the deload, so the new questions need another name: **the week's questions**.

## Goals

- One tap per question, all of them optional, asked once a week on Today.
- Each session of the week asked by name: "How hard was it?"
- One question about recovery: "Did you recover between sessions?"
- Each regular class you didn't log asked by name and day, with a one-tap answer that logs it.
- A way to log anything else from that week.
- Sets climb across a block while you say you're recovering, and come back down when you say you're not. In a cut they climb less, and a stall alone never adds a set.
- Rests follow what you actually rest when the sets hold up, never below each lift's floor. The time that frees up can hold the extra sets.
- An extra set is added only when today's session still fits your minutes.

## Non-goals (for now)

- **No live "one more set?" offer during a session.** It's the other half of "when time allows". The plan-level half comes first because it needs no change to the live session the phone and the Watch share.
- **No kickboxing activity type.** `ActivityType` travels in what Stadig Lift publishes and in the shared profile, and an older build of either app can't decode a new case. Adding one means a schema bump and a migration test of its own. Muay Thai stands in until then.
- **Not on the Watch.**
- **No history of answers on Plan.**
- **No notifications.**

## Anti-goals

- Sets climbing in a week you said you didn't recover.
- A stall in a cut read as a reason for more sets. A cut's stall is expected, and Lift already says so.
- A rest shortened below its floor, or shortened when the shorter rests cost reps.
- Questions that nag. All are optional, and **Done** puts the week away.

## Approaches

1. **Store only the answers, and work out the extra sets from them every time (chosen).** The analysis rebuilds the count from the current block's weeks, the way it rebuilds RPE trust from the session history. Every device agrees, and an answer changed later re-decides the weeks after it.
2. **Store a decision on each week.** Rejected: two devices could decide differently before they sync, and a changed answer wouldn't flow through.
3. **Rewrite the block's stored sets each week.** Rejected: it rewrites a synced mesocycle mid-block and fights Replan.

For "when time allows": the plan-level fit (chosen) against a live offer mid-session (later; see Non-goals).

## Design

### The week asked about (my call)

Lift's weeks run Monday to Sunday (`Day.startOfWeek`).

- On a Sunday the questions are about the week ending that day.
- On any other day they're about last week.

So every day has a week to ask about, and the questions wait until they're answered or put away. The week is asked about only when it had a Stadig Lift session or a regular class. Answers can change until the next week's questions come.

### The questions (shape mirrors Stadig Macro's)

| Question | Answers |
|---|---|
| Each session that week, by day and title: "How hard was it?" | Easy · About right · Hard · Too much |
| "Did you recover between sessions?" | Yes · Mostly · Not really |
| Each regular class that week not logged: "Tue · BJJ" | Went · Didn't |

- **Each tap saves at once.** A tap on the chosen answer takes it back, as in Stadig Macro.
- **Went logs the class** as the declared one: its minutes and effort, on that day at its time of day, with source `.declared`. It then spends the fatigue budget like any logged class.
- **Didn't is kept**, so the class isn't asked about again. Discipline still counts it as unknown, not missed. That's my call: a "Didn't" changing the Discipline score wasn't asked for.
- **Log something else** opens the activity sheet with "When" set to that week's last day.
- **Done** puts the week away. Answering everything puts it away too.

### Reading a week (my calls)

Each finished week of the block's loading reads as one of four:

- **Good**: "Yes" to recovering, or "Mostly" with no session rated Hard, and no session rated Too much. In a cut it takes "Yes" with no session rated Hard. A session that week with joint pain in its "How was it?" stops a week being good (it reads as hold).
- **Poor**: "Not really", any session rated Too much, or half or more of the week's sessions (at least two) left you beat up by their "How was it?".
- **Hold**: anything else that was answered.
- **Unknown**: no answer to "Did you recover between sessions?". Lift can't tell how the week felt, so nothing changes.

### Steps

- **Good adds a step, poor takes one away, and hold or unknown leaves it.**
- **The count is capped by phase:** 1 in a cut or mini-cut, 2 at maintenance, 3 in a surplus (lean bulk or reverse diet).
- **It counts only weeks that begin on or after the block's start** and end before this week, in loading, so each block starts again at none.
- **No extra sets** in a deload, an assessment, a minimum-effective-dose block or crunch mode, a head cold, a re-entry week, or while the Fatigue Budget says strained, overreached or an early deload.
- **What a step is:** one more work set in each session of that week, so with four days a step is four sets a week. Two steps are two sets per session, on two different lifts.

### Where the sets go (my calls)

- **One lift gets one extra set per step**, never two on one lift.
- **Order of choice:**
  1. At maintenance or in a surplus, lifts that have stalled come first.
  2. Then the main lifts, or in a cut the accessories first, since the cut already protects heavy compounds and trims elsewhere.
  3. Then the rest, in session order.
- **Caps:** 5 work sets for a main lift and 4 for an accessory.
- **Only strength work** gets them, never a finding-weight or deload set.
- **The plan's notes say so**: "One more set on Bench Press: you've been recovering well."

### Time

- **Extras are added one at a time**, and each is kept only while the session's estimate still fits the minutes set aside for today. A shortened day ("Short on time?") counts against its own minutes.
- **An extra that doesn't fit is dropped silently.** The session is already as full as the time allows.

### Rests from how you rest (my calls)

- **What Lift reads:** for each lift, the rests taken between work sets in its last two sessions, counting only normal working sets.
- **When it learns:** with at least three such rests, three in four or more followed by a set on target (not missed, the reps there), and the typical rest (median) of those at least 15 seconds under the plan's rest.
- **What it plans:** that median, rounded up to the next 15 seconds and never below the floor: 2½ minutes for heavy compounds, 2 minutes for compounds at 6 reps or fewer, 75 seconds above, 45 seconds for accessories.
- **It never lengthens a rest.** Long rests change nothing, as now.
- **It undoes itself:** if shorter rests start costing reps, the three-in-four test fails and the plan goes back to its own rest.
- **The plan's notes say so**: "Shorter rests on Bench Press: you've been ready before the timer with the reps there."

### Where it shows

- **On Today**, a card of its own under the card of next things: "How was the week?" with the week's dates. It's in both the phone's layout and the wide one (iPad, Mac, Vision Pro).
- **Accessibility identifiers:** `week.effort.<session>.<answer>`, `week.recovered.<answer>`, `week.class.<n>.went|didnt`, `week.logOther`, `week.done`.

### Stored

- **A new record kind `week`** (`WeekRecord`, schema 1) in Stadig Lift's own CloudKit store. Its id is made from the week's Monday, so two devices answering the same week write one record. The newest write wins.
- **Nothing shared with Stadig Macro changes.** A class logged by Went is an ordinary activity record.

## Left to the builder

The exact wording around the questions, the layout of the card at large text sizes, and how the sample data exercises it (`-seedSampleData` should show the card).
