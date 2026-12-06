# Stadig Lift: the week's questions and climbing sets, implementation plan

**Spec:** `docs/superpowers/specs/2026-12-06-lift-week-questions-and-sets-design.md`

**Goal:** Stadig Lift asks once a week how each session felt, whether you recovered, and about regular classes you didn't log. From the answers it adds work sets across a block, as far as phase, fatigue and today's minutes allow. It also plans rests nearer what you actually take when the sets hold up.

**Architecture:**

- **LiftEngine** holds every rule:
  - `WeekAnswers`: the answers.
  - `WeekReview`: which week, which sessions, which classes.
  - `VolumeSteps`: reading weeks, counting steps, choosing lifts.
  - `RestHabits`: learned rests.
- **The analysis** puts the review and the step count on `LiftAnalysis`.
- **`SessionPlanner`** applies the extra sets and the learned rests, through new `PlanningContext` fields.
- **The app:**
  - stores `WeekRecord`;
  - gives the model `answer(_:)`, `answerClass(_:went:)` and `putWeekAway()`;
  - shows the card on Today.

**Branch:** `claude/infallible-wright-6649af` (this worktree), one pull request.

## Tasks

1. **Engine: answers and the week asked about.**
   - Code: `WeekAnswers.swift` and `WeekReview.swift` in LiftEngine.
   - Tests (`WeekReviewTests`):
     - Sunday asks about this week, Monday to Saturday about last week.
     - Sessions are listed in order.
     - A class is unlogged when nothing of its type is logged within a day of it, as Discipline reads it.
     - A skipped class drops out.
     - A put-away or fully answered week isn't due.
     - A week with nothing in it isn't due.
2. **Engine: steps.**
   - Code: `VolumeSteps.swift`.
   - Tests (`VolumeStepsTests`):
     - Reading each answer combination, in a cut and out of one.
     - Folding a block's weeks with the phase cap.
     - Weeks before the block's start and the current week are ignored.
     - Zero in the deload, the assessment, crunch mode, re-entry and under strain.
     - Choosing lifts: stalled first outside a cut, accessories first in a cut, caps, one set per lift.
     - A simulated lifter answering "Yes" every week climbs to the cap and backs off a step after a "Not really".
3. **Engine: learned rests.**
   - Code: `RestHabits.swift`.
   - Tests (`RestHabitsTests`):
     - Learns the median rounded up to 15 seconds.
     - Holds the floor.
     - Needs three rests and three in four on target.
     - Never lengthens a rest.
     - Only the last two sessions count.
4. **Engine: wiring.**
   - Code:
     - `PlanningContext.volumeSteps`, `.stalled` and `.learnedRests`.
     - `SessionPlanner` adds extras and trims them to the minutes, applies learned rests, and adds notes.
     - `Analyst` fills `LiftAnalysis.week` and `.volumeSteps`, and `LiftState.weeks`.
     - `SessionLessons`' context, and the app's, pass the new fields.
   - Tests:
     - A good week adds sets to today's plan.
     - The extras are trimmed to fit 45 minutes.
     - Learned rests shorten the planned rest and the estimate.
     - The analysis counts steps from stored answers.
5. **App.**
   - `WeekRecord` in `StoredRecords.swift`.
   - The model's `weeks`, `answer`, `answerClass`, `putWeekAway` and `logOther`.
   - `Today/WeekQuestions.swift`: the card, chips and identifiers.
   - Today places the card in both layouts.
   - `SampleData` leaves a week to ask about.
6. **App tests (`WeekQuestionsTests`).**
   - Answers are saved and read back after a relaunch.
   - Went logs the declared class on its day, and it leaves the review.
   - Didn't drops the class.
   - Done puts the week away.
   - A good last week gives today's plan more work sets than the block's.
7. **Builds and a look.**
   - Lint.
   - `STRICT=1` package tests.
   - `unit lift`.
   - Builds: `ios`, `mac lift`, `vision lift`, `watch`.
   - The running app on the iPhone simulator, and on the Mac.
8. **Docs.**
   - `docs/lift.md`: a section and the DEBUG argument.
   - `docs/package-tests.md`.
   - `agent-docs/decisions.md`.
   - `agent-docs/verification.md`.
9. **Finish.** Review the change, commit, push and open the pull request.
