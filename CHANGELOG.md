# Changelog

What changed in Stadig Lift and Stadig Macro, newest first, written for the people who use them. Each app has its own version number, the one the App Store shows (`VERSIONS` in `Scripts/generate-project.py`), so a release's heading names the app, its version and the day it reached the App Store. What's on `main` but not yet released is under Unreleased.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), with Added, Changed and Fixed under each app. How to add an entry: [CONTRIBUTING.md](CONTRIBUTING.md#the-changelog).

## Unreleased

`main` has built Stadig Lift 1.3 and Stadig Macro 1.3 since 2026-12-23.

### Stadig Lift

#### Changed

- **Faster with years of training.** The app opens sooner, and saving a session, History, your records and exercise search all take a fraction of the work they did, however long you've been logging.
- Making a backup takes a fraction of the time it did, and restoring one is quicker too, with years of training in it.
- **Apple Health is each device's own.** Settings shows whether Stadig Lift is connected on the device you're holding, and you can disconnect it and connect it again. Turning it off no longer turns it off on your other devices, and it never affects Stadig Macro.

#### Fixed

- In How was the week?, Didn't sits beside Went again. It could drop onto the next class's name, where it was hard to read and to tap.
- Searching an injury's exercises finds a hyphenated name typed with a space: "t bar" finds the T-Bar Row.
- Measure twice in one day and Body goes by the later one. It went by the first, so a waist taken again in the evening could look as if it had grown.
- Plan shows each week of a block once, and moves to Deload on the day the deload starts. A block begun on a Friday, Saturday or Sunday showed its last week before the deload twice and counted a week too many, and one begun midweek stayed on that week for the deload's first days.
- Today's assessment counts its weeks as Plan does when a trip changes them.
- An exercise's own weight step has to be at least 0.01. A smaller one was kept, and listed in your gym as a step of 0.
- A body fat of 0% counts as not measured. It was taken for somebody already as lean as they should get, which changed the advice in both apps.
- Your shape counts the scores you have. It said "Five scores so far" to somebody with two.
- If you've just set up Stadig Macro, Your shape no longer says it's waiting for it.
- VoiceOver says once, not twice, that a score on Your shape isn't measured yet.
- Swap a lift during a session and then swap back, and it no longer says it's instead of itself.
- If you train with your body weight only, crunch mode and a head cold no longer leave some days with nothing to do. Those days keep their first two exercises, or the one they have, and your program moves on. It used to wait on the empty day until the crunch or the cold was over.
- A backup with a number far too big to be real no longer stops the app from opening once it's restored. A number like that is brought back to what could be, or left out.
- On the iPad, the Mac and Vision Pro, Program no longer shows another exercise's weight as a lift's own. When the next session has something else in a lift's place, because you set the lift aside, say, its row had the stand-in's sets and weight.
- On the iPad, the Mac and Vision Pro, Program shows only the weeks a block has. After an early deload it still showed the weeks you skipped, with the wrong dates, and could call one of them done. What you trained after a block's last day is on it now too, under After.
- Plan says the day your next block really starts when a trip is in the way: the day after the trip. It said the day the block was planned for, while Stadig Macro already went by the later one. On the iPad, the Mac and Vision Pro, so does Program.
- On the iPad, the Mac and Vision Pro, Program counts both sessions of a day that comes round twice in one of a block's weeks. That can be the longer week before a deload, or any week you're ahead of the plan in, when the block didn't begin on a Monday. It showed the second one alone, and didn't say it was next while you still had it to do.
- On the iPad, the Mac and Vision Pro, Program shows the longest of a week's holds at the same weight. After 30 seconds and then 45 in one session it said 30.
- Your next session's day is never one you're away on. On a rest day Today and the widget, the Watch, and the line under a finished session could name a day in the middle of a trip. They name the first training day you're home for, or just the session when that's more than a week away.
- On the iPad, the Mac and Vision Pro, a mobility drill you select in Program opens that drill. It could open another one, or nothing.
- On the iPad, the Mac and Vision Pro, Program no longer says "1 × 1" over the cardio of your next session when you select it.

### Stadig Macro

#### Added

- **Disconnect Apple Health, and connect it again.** Both are in Settings. Connecting again checks your last 30 days against Health and saves whatever is missing, without saving anything twice. Foods saved without their protein, carbs or fat, because those were turned off in Health, get them once you turn them on.

#### Changed

- **Faster with years of food.** The app opens sooner, and History, Log Again, your saved and usual meals and the CSV export take a fraction of the work they did, however much you've logged. Changing or deleting a food no longer searches your whole log to find it.
- Making a backup takes a fraction of the time it did, and restoring one is quicker too, with years of food in it.
- **Saving to Apple Health is each device's own choice.** Turning it off on one no longer turns it off on the others, and it never affects Stadig Lift.
- If only protein, carbs or fat is turned off in the Health app, Settings says which.
- When an update can save something new to Apple Health, opening the app asks you about it.

#### Fixed

- Food that Apple Health wouldn't take the first time is tried again, and no longer keeps the foods saved with it out. Settings says when something wasn't taken.
- Favorites you haven't logged yet keep one order in the logger. They used to be shuffled each time the app opened.
- Stopping a caffeine cut-back once you've reached its goal never raises your daily limit, whether it's your own or the usual 400 mg. The limit became the goal, even when that was higher.
- Your usual drinks keep one order when you've had them as often as each other. They could change places each time the app opened.
- A dose you ticked and then took off the plan keeps its place in the day's list. It could move each time the app opened.
- Two supplements with the same name are in the same order everywhere. Editing one moved it.
- A supplement's serving that's almost nothing, or isn't a number, is saved as 1. A dose could count for thousands of times what the label says, or the supplement wasn't saved at all.
- A few packaged foods whose entry has an impossible serving, such as a barcode's digits in grams, start at 100 g instead of that. One of them could stop the app wherever it was listed, such as in your Favorites once you'd starred it.
- Labels that use a decimal comma are read right, by the camera and from a photo. A serving of "37,5 g" was read as 5 g, so the food had over seven times its calories, and a supplement's "2,5 mg" could be saved as 5 mg. If you've saved one from such a label, check it or scan it again.
- A label's ".5 g" is read as half a gram, not 5 g, and a serving of "1 000 ml" as a liter, not 0 ml. The camera also keeps small amounts as printed: a supplement's 0.04 mg was saved as 0 mg, and a spray's serving of 0.25 g as 0.3 g. And when you review a label, from a photo too, its numbers open as printed: fat, carbs and protein were rounded to a tenth, so 0.25 g became 0.3 g, and 112.5 calories to 112. If you've saved one with such numbers, check it or scan it again.
- The day's limits at the foot of a label ("Less than 2,400mg") are no longer taken for the food's own numbers. They could be when the camera cut the line or misread its words, or when the label says it in Spanish or French, and a food was saved with 2,400 mg of sodium. "Menos de 1 g" and "Moins de 1 g" count as half a gram, as "Less than 1 g" does.
- A label's % Daily Value is no longer read as an amount. Older labels give vitamins and minerals only that way, and "Iron 29%" was read as 2 mg of iron.
- What you type on Today no longer goes into your device's own log. When it matched no food, up to 60 characters of it used to be written there.
- A backup with a number far too big to be real no longer stops the app from opening once it's restored. A number like that is brought back to what could be, or left out.
- A meal logged or copied to another day in the last seconds before midnight stays on that day. Its last foods could land on the day after.
- If you go to bed at midnight or later, the Log tab offers hours from 7 AM to the end of the day. It offered midnight to 7 AM instead.
- If you go to bed at midnight or later, the last hours before it count as bedtime for your supplements, on the Watch and for "Take my supplements" too. They counted as evening.

## Stadig Lift 1.2 and Stadig Macro 1.2 (2026-12-17)

### Stadig Lift

#### Added

- **Cardio that goes up as you get fitter.** Each piece now has a target, like "Level 8 until 120 floors, about 15 min". Afterwards, check the two numbers and say whether it was easy, just right or you didn't finish, and the next one asks for more, the same, or less: further at the same level, then a harder level for a shorter piece. The first time on a machine there's no target: do it at a level you can hold and put in what you did. Works for the stair climber, bike, rower, treadmill, walking, running and jump rope, with intervals counted in rounds.
- **Swap a cardio machine mid-session, or fix a number afterwards.** Each machine keeps its own target. Tap a finished piece in the session's list to correct it.
- Cardio's numbers are in the CSV export, in a table of their own.
- **Drawings that show how to do a drill.** Wall Slides, 90/90 Hip Switches, Couch Stretch, Cat-Cow and World's Greatest Stretch have a drawing and a sentence for each step on their own page. In a session, tap the small drawing beside the drill's name to open it. More are coming.
- **Mobility you measure.** An hour's session now has one short mobility test for your weakest area, then drills for that area that change from session to session, stretches for what you trained, and light work for the shoulders and wrists on upper-body days. All of it stays optional, and skipping it costs nothing. On the iPhone, iPad, Mac, Apple Vision Pro and Apple Watch.
- **Mobility tests without a tape measure.** The knee to wall and the toe touch are now rated by how they go, the app times the deep squat hold, and the upper back has a test of its own. Your old results count until you've taken the new test.
- Fifteen new mobility drills, stretches and wrist moves in the library.
- **Where the numbers come from.** Sources, under your Strength, your body, your program and the other screens that give numbers or advice, opens the studies and guidelines behind that screen, each a link to the paper. It says which rules are our own, too. The whole list is in Settings, under Sources.

#### Changed

- **Cardio no longer asks for a heart-rate zone.** Your heart rate and zone still show and are still saved. The StairMaster, Bike and Rower have dropped "Zone 2" from their names; searching for it still finds them.
- **Agility shows progress sooner.** Each test counts its best from the last two weeks, so one stiff day no longer pulls the score down. With the new tests your score can move a little when you first take them.
- Logging yoga no longer says it counts toward Agility. Only the mobility tests do.
- Blocks start on Mondays and deloads run Monday to Sunday; a block running now may end a few days early or late so the next starts on a Monday.
- **Start the next block from a deload.** In a deload, Plan's menu can start the next block: it begins the coming Monday and the deload ends the Sunday before.
- **The time you pick is your longest session.** Setup and Settings ask for the longest session you could do. Past an hour, sessions aim for about an hour, and only the later weeks of a block run longer, with more sets on the same lifts, never past your time.
- **What each length holds.** 30 minutes is lifting only: no cardio, no mobility and no sauna. 45 minutes adds cardio. Mobility and the sauna are offered from an hour.
- **Go back, or look ahead, during a session.** Tap any exercise in the whole session to open it: see its sets, correct one you've logged, or tap Do this now to jump to it. A bar over the timer takes you back to the exercise you're on, and your rest keeps running meanwhile. It works the same on the iPad, the Mac and Vision Pro.
- **Rests that fit you, both ways.** Heavy lifts now start at two minutes' rest and deadlifts at three. From your first session each lift's rest adapts: shorter when you're ready early and the reps are still there, longer when a full rest leaves you well short. Sets of five or fewer learn their own.
- **Strength blocks train for strength.** In a block for strength, your main lifts stop further from failure: about 4 reps left in the first week, 2 in the last. Accessories still get close, since they're what builds size. Easy is what those first weeks should feel like, so it holds the weight for the day, and a session that was easy throughout goes up next time.
- **Fast sets.** In a strength block, the day's first main lift ends with two light sets of 3, lifted as fast as you can with good form. They teach your body to use all its strength at once. They don't count as hard sets, change your next weight or ask how they felt. They start with your next strength block, once you're past the beginner stage.
- **Supersets that need one bar.** A 30-minute day never pairs two barbell lifts. Your first lift keeps its bar, and its partner uses dumbbells, a machine, a cable or your bodyweight. This starts with your next block, or when you shorten a day.
- **How far along you are goes by time.** The percent done counts the minutes each set takes, not the number of sets, so it keeps with the clock.
- The sauna screen says to skip it after alcohol, and to ask a doctor first with a heart condition or in pregnancy.
- Advice that said more than the research does now says less: what a cut does to your lifts, where more steps stop helping, and how much room there is to build.

#### Fixed

- A deload that was under way when blocks moved to Mondays now ends on the Sunday, so the next block starts on Monday with Stadig Macro's week, whatever sessions you missed in it. A next block you'd already planned moves up to that Monday.
- A 30-minute session no longer runs past 30 minutes, or a 45-minute one past 45, however many warm-ups your weights need. When today's would take it over, it drops a set or an accessory and says so.
- A superset gives you the full rest after its second lift. The timer used to give 20 seconds both ways.
- The mobility drill on a short day shows in the full rests, not in a warm-up's short break.
- Endurance judges VO₂ max by your age and sex as the research measured it. The old ranges asked too much of women and of anyone over 40, so your score may go up.
- Endurance no longer says you did under an hour of cardio when you did more and it's your VO₂ max that's low.
- During a superset, Next names the lift you're really going to, and the session says "Warm up both, then alternate" while you warm up. The advice in a rest is for the lift that's next, not the one you just did, and the iPad scoreboard's "Rest after" is the rest you'll really get.

### Stadig Macro

#### Added

- **Connect Apple Health from Today.** A phone or iPad that got your log from iCloud was never asked about Apple Health, so nothing was saved there. Today now offers to connect it. Not now puts the offer away on that device for good, and Settings still has it.
- **Where the numbers come from.** Sources, under your plan, your weight, food quality, nutrients, fasting and the other screens that give numbers or advice, opens the studies and guidelines behind that screen, each a link to the paper. It says which rules are our own, too. The whole list is in Settings, under Sources.

#### Changed

- Starting a fast says who shouldn't without asking a doctor first, whatever its length.
- Advice that said more than the research does now says less: what each vitamin and mineral does, meal timing, breaks from dieting and ultra-processed food.
- The weekly check-in comes on Sunday, with next week's targets, so you can shop and prep for them. Plans change on Mondays, and Replan shows the plan you'll get.
- **Setup asks one less question.** It no longer asks how you've been eating lately, since the first weeks start at maintenance either way. If you're coming off months of dieting, say so in Settings → Lately.
- **Settings says whether Health is really saving.** Connected, not connected, or turned off in the Health app, for the device you're holding, and where to turn it back on.

#### Fixed

- If you said no to Apple Health and allow it later, the food, drinks, supplements and weigh-ins you logged in the last 30 days are saved to it, not only what you log from then on.
- Deleting a food no longer leaves an empty entry behind in the Health app.
- Lean women with plenty of room to build muscle are no longer told to hold at maintenance instead of gaining slowly.
- If you'd rather not give your sex, the calcium target from 51 to 70 is now the higher of the two, 1,200 mg, as at other ages.
- A scale's weigh-ins arrive as soon as you connect Apple Health, without closing the app and opening it again.

## Stadig Lift 1.1 and Stadig Macro 1.1 (2026-12-10)

### Stadig Lift

#### Added

- **Rest-pause and drop sets.** In a block's hard weeks, an accessory's last two sets can become one styled set: drops on isolation work where the weight changes in seconds, short bursts about 15 seconds apart on the rest. It counts as two sets toward the week, and Straight sets instead, in the exercise's menu, turns it back. Settings → Training can turn them off.
- **Sets that climb.** Each week of a block that reads well earns one more work set on a lift, up to a cap set by your nutrition phase: one in a deficit, two at maintenance, three in a surplus. A poor week takes one away.
- **The week's questions.** "How was the week?" on Today asks how hard the sessions were, whether you recovered between them, and whether you went to each regular class that has nothing logged.
- **Rests from how you rest.** A lift's planned rest moves down to the rest you actually take, as long as the sets after those rests keep hitting their target.
- **Replan.** Plan says when a block is out of step with your settings or with Stadig Macro's plan (days a week, minutes a session, a new phase), and Replan rebuilds it from today. It's in Plan's menu and the Mac's Plan menu too.
- **Weight steps for one exercise.** A leg press can go up in 20s while the rest of the gym goes up in 10s: Weight steps, in the exercise's menu during a session, and listed in Settings → Gym.
- **Supersets on your terms.** Do separately breaks a superset up for the rest of a session when the gym's busy, and Settings → Training can turn supersets off.
- **The sauna, asked once.** A gym set up before setup asked about a sauna gets the question on Today, and the sauna is named on Today, Plan and the program. Its thermometer is optional, and starts at 175 °F (80 °C) the first time.

#### Changed

- **Lifts first.** A session starts on its main lift, whose ramp-up sets are the warm-up. Cardio follows with its own slice of the time, ahead of the accessories. The bike or rower opener and the warm-up drills are gone.
- **Mobility after the hour.** The weak area's drills, stretches for the day's lifts and, on upper days, band work come after the session, outside its time. When they'd run past it, the app asks once, Do it or Skip. Mobility after training replaces the stretching cool-down in Settings.
- **Blocks follow Stadig Macro's plan.** When Stadig Macro has a phase planned, the next block ends when the phase does, and a long phase is split into even blocks.
- A superset's warm-ups run straight through before its work sets alternate.

#### Fixed

- A typed weight is kept as typed (85 lb on a 10 lb stack stays 85) rather than snapping to the gym's step.
- A session that hit all its reps no longer leads to a lighter one later in the same block.
- The next day's name is no longer cut short on an iPad's narrow Plan card.
- The session tape on the iPad, the Mac and Vision Pro no longer redraws on every frame while it scrolls.

### Stadig Macro

#### Added

- **A fat-loss plan that runs itself.** With Leaner among your goals, the cut is paced by your waist (1% a week far from the finish, 0.5% near it) and keeps calories at or above your resting burn (80% of it in a mini-cut). At each of Stadig Lift's deloads, Stadig Macro decides whether to carry on, switch to a slow gain or finish, from three one-tap questions and your data. The plan finishes at a waist line on Plan, then holds maintenance for ten weeks.
- **A mini-cut's length**, 2 to 6 weeks or until a trip.
- **Supplements has a tab** while Settings → Tracking → Supplements is on.
- **Replan**, from Plan's header menu and the Mac's Plan menu, and **Goals changed** on Today and Plan.
- **Deload weeks in any phase.** Stadig Lift's deload week is a deload in Stadig Macro too, in a lean bulk as well as a cut, and Plan shows it beside the next check-in.
- **Keep my plan**, beside the plan's suggested change, and a Plan finished card with the next recommendation.
- Settings → Food data links to each catalog's notice and source.

#### Changed

- **Today is a dashboard.** Calories left over the ruler, Up next, tiles for weight, water, supplements and the last meal, then the week. The iPad, the Mac and Vision Pro show it in two columns.
- **Check-ins land on Mondays,** and the plan is looked at once a week, by the check-in, rather than every day. Today shows what the check-in found.
- **Food search reads what's typed.** A brand and a name in any order, typos, the everyday food first for a plain search ("milk" is whole milk), amounts and shorthand ("2 eggs", "cup of rice") and whole sentences ("i had 2 eggs and toast").
- Log's now line leads with Same as yesterday and your usual saved meals.
- **One camera for barcodes and plates.** The camera on the food field opens on Barcode, with a Barcode | Photo switch under it. Photo takes the picture of your plate from the same camera, with a note if you like, or picks one from Photos, for Apple's model to read. A label photo is taken there too.

#### Fixed

- Food logged for later in the day counts in that day's calories and macros everywhere (Today, the logger, the widgets, the Watch) instead of only once its time comes.
- Log's meal and food suggestions are worked out again when you come back to the app and on a new day, so an afternoon away no longer offers breakfast.
- Today fits the screen at the largest text sizes.
- What's typed in Log's composer is kept when an iPad window narrows or widens.
- Today's Weight tile opens Progress on the weight card.
- A stack with every supplement paused still counts as a stack in Settings and on Plan.
- Today no longer stutters while it scrolls.
- The camera for a photo of your plate no longer opens black after the barcode scanner.

### The project

- Open source under the [GPL-3.0](LICENSE) since 2026-11-21, with a [security policy](SECURITY.md), this changelog and a [guide to contributing](CONTRIBUTING.md).
- Xcode Cloud builds `main` only (2026-11-30). Work branches get GitHub's lint and package tests.
- `Scripts/build.sh prune` deletes the simulators and builds a removed worktree leaves behind.

## Stadig Lift 1.0 and Stadig Macro 1.0 (2026-11-18)

The first release, on the App Store for iPhone and iPad with the Watch apps. The Mac and Apple Vision Pro versions go through App Review on their own.

### Stadig Lift

- Every session prescribed from a block planned around your goals, your days, your gym and your time, and every set adjusted to how you rated the last.
- Your shape: six scores out of 100, drawn as a hexagon, that move when you do the work. Stadig Macro shows it too.
- On the iPad and the Mac, the program, the exercise library and your history to study; an iPad in the gym runs the session in two panes.
- The Watch logs and rates sets, and times rest by heart rate.

### Stadig Macro

- Learns your real maintenance from what you log and your weigh-ins, recommends one phase (a cut, a bulk, maintenance and the rest) with its reasons, and adapts your targets each week.
- Logging by search, barcode, a photo or a sentence, with Apple's on-device model and Private Cloud Compute reading them, and the nutrients always from the catalogs: USDA FoodData Central, Open Food Facts and the NIH's supplement labels, all on the device.
- On the iPad and the Mac, a food table, the meal plan as a week and a history of every day.
- The Watch logs again, weighs in and shows the day.
