# Stadig Macro: Today as a dashboard, and a Supplements tab

December 1, 2026. Design for Stadig Macro 1.1. The mockups are on the design canvas, page **Macro Today, options**: [the picked Today (F)](https://claude.ai/artifact/1zfrqpAQZbM8fXvoCn23wT#artboard-TodayPick), [the Supplements tab](https://claude.ai/artifact/1zfrqpAQZbM8fXvoCn23wT#artboard-SupplementsTab) and [the weigh-in from the Weight tile](https://claude.ai/artifact/1zfrqpAQZbM8fXvoCn23wT#artboard-TodayWeighIn). The other boards on that page are the options that weren't picked.

## Why

Today is cluttered. It's the logger (the day's thread of meals, the usual-food tiles, the composer) with everything else folded under "More today": the plan's asks, the weigh-in, the meal plan, saved meals, done logging, meal timing, supplements, drinks and the week's food. The owner wants Today to be a quick overview of everything instead: a dashboard that answers "am I on track, and what's next?" at a glance. Logging lives on the Log tab, which already has the composer, its meal cards and the now line. The app reopens on the tab it was left on, so people who log mostly will mostly land on Log.

Supplements get a tab of their own, for the people who take them.

## Decided by the owner

- Today is option F: the kcal-left hero, at most two things to act on ("Up next"), a grid of glance tiles, and the rest below the first screen, including E's **This week** card.
- Tabs on a phone: **Today, Log, Supplements, Plan, Progress**.
- The Supplements tab appears only while supplements are turned on in Settings.
- **Log stays as it is**, second. No change to its order or its screen.
- Tapping a glance tile does something (the Weight and Supplements tiles were named; the rest follow suit).

## Goals

- The first screen of Today reads in a couple of seconds: what's left, what's waiting, and the few numbers someone tracks.
- Everything that's on Today now is still reachable, from Today or one tap from it, except the pieces of the thread listed under "What leaves Today".
- Supplements have a home a person can open directly, and Today stays clear of them except for one tile.

## Non-goals

- No change to the Log tab beyond its now-line chips (see "Log"), and none to the logger, the amount sheet or the composer's behaviour.
- No new tracking or new numbers: every number on the new Today is one the app already works out.
- No change to Stadig Lift, the Mac menu bar logger, or the widgets' and Live Activity's look.

## Anti-goals

- Clutter creeping back: Up next never shows more than two rows, and a glance tile shows only for what the person tracks.
- Today turning into a second Progress: months-long charts stay on Progress. Today looks at today and this week.
- Logging getting slower: Today keeps the composer at its foot, so typing a food from Today is the same one field it is now.
- A tab nobody uses: no Supplements tab for people who don't take supplements.

## Approaches considered

Six ways to draw Today were mocked, all on the same day (Wed 11 Nov, 3:05 PM, mid-cut):

- **A, Gauges.** Every number a ruler row in one card. Calm and complete, but nothing to act on and long.
- **B, Tiles.** A 2×3 grid of one-number tiles. The quickest glance, but asks get squeezed into a banner.
- **C, What needs you.** Only what's waiting, as ranked sentences, with the rest folded into "Steady". The shortest on a good day, but numbers like weight and water hide.
- **D, The rest of the day.** A timeline of what's still to come. Distinctive, but half of it is the Log tab again.
- **E, Today in its week.** Each day of the week as a ruler, the trend and the scores. Closest to Progress, least about now.
- **F, Hero, next, glances.** Picked: the hero answers "on track?", Up next answers "what now?", the tiles cover what's tracked, and the rest scrolls. E's This week card joined it below the first screen.

What Log takes over from today's Today:

1. **Log as it is** (picked). Its now line already has the usual foods one tap each, and it gains Same as yesterday and the usual saved meals (the owner's choice over leaving them in the logger or putting them in the composer). What fits tonight, Goes with and "Looks right" leave the thread (where they go is below).
2. Log gains the thread's pieces on today: the tiles over the composer, estimates and Looks right inside the meal cards.
3. Log on today becomes the thread, with other days as cards.

Where supplements live:

1. **A fifth tab** (picked), shown only with supplements turned on.
2. On Today: doses as one-tap buttons in a card on the first screen, with the tile's sheet for the rest.
3. Only a tile on Today that opens a sheet of today's doses.

## The design

### Tabs

- Phone: Today (fork and knife, as now), Log (list, as now), Supplements (`pills`, as the sidebar has it), Plan, Progress. Supplements is left out of the tab bar while supplements are off.
- Wide (iPad, the Mac, Vision Pro): the sidebar keeps its order. Its Supplements entry is hidden while supplements are off.
- `AppTab.supplements` stops being sidebar-only. Its `compactFallback` is itself while supplements are on and `.today` while they're off, and turning them off while on that tab goes to Today.

### The setting

- `MacroSettings.tracksSupplements: Bool?` beside `tracksDrinks` and `tracksMealTiming`, kept and synced the way they are.
- When it has never been set, it **follows the stack**, read live: on while the person has a supplement in their stack, off while they don't. Updating from 1.0 changes nothing for someone who uses supplements, and nothing is written at launch, so a new device whose stack hasn't synced in yet can't write "off" over the person's choice. Someone who never touched the toggle and deletes their last supplement sees the tab go, which is right for someone who's stopped. Once set, by the toggle or by adding a supplement, it's what the person chose. *(My call.)*
- Adding a supplement anywhere turns supplements on, the way starting a fast turns meal timing on: the Plan tab's Supplements card (which stays, as the way most people find supplements), the scanner's "add it", and Siri. *(My call.)*
- Settings › Tracking gets a **Supplements** toggle first in the section, the way Drinks and Meal timing have theirs. Today's Supplements row (the stack) stays under it while it's on. The section's footer says what it does in a sentence.
- Turning it off hides the tab, the sidebar entry, Today's Supplements tile and the Watch's Supplements face, and unschedules the reminders. The stack and every dose logged so far stay, and logged doses keep counting toward vitamins and minerals. Turning it back on brings all of it back and schedules the reminders again. *(My call.)*
- With it on and an empty stack, the tab is the ways to add a supplement (barcode, search by name, a photo of the label), as the sidebar's empty Supplements already is.

### Today on a phone, top to bottom

**First screen**

1. **Page header.** The eyebrow Today has now ("Wed, Nov 11 · Cut, week 1 of 4", or "· Your targets", or the mode), the 32-point title **Today** (`PageHeader`, as every other tab has), and Settings as the round button.
2. **The hero.** "kcal left" as the hero numeral over the tall ruler, with "599 eaten" and "2,200 target" under it, or "1,240 eaten · 624 planned" when food is logged for later, as now. Protein, carbs and fat as "g left" over thin rulers in their colours; carbs and fat only while Show carbs and fat is on. While the targets aren't the phase's (a diet break, a deload, illness, vacation, your own targets), the targets' note is one caption line under the ruler. *(Placing the note there is my call; it's in More today now.)*
3. **Up next.** At most two rows, each a sentence with one action. The section isn't there at all when nothing is waiting. See "Up next" below.
4. **Glance tiles.** A two-column grid of the tiles below, each shown only when what it measures is turned on. With an odd number of tiles, the last one spans both columns.
   - **Weight** (always, unless vacation or illness mode with no reading today, as the weigh-in hides now). Before today's reading: "Weigh in" with the last reading under it; a tap opens the weigh-in sheet (`WeighInSheet`, as Progress's scale button does). After it: today's reading and the weekly change, in green on pace and amber off it (`PhasePace`'s colours); a tap opens Progress on its weight card.
   - **Water** (drinks on). Water so far of the day's aim over a thin ruler. Its round + adds the first of `waterSizes`; a tap elsewhere on the tile scrolls Today to the Drinks card.
   - **Supplements** (supplements on, and the day has doses). "2 to take" with the open doses' names, or "All 3 taken". A tap opens the Supplements tab.
   - **Last meal** (meal timing on). Time since the last meal, with last night's overnight fast under it; while a fast runs, the fast's time against its goal instead. A tap opens the fast sheet (`FastSheet`).

**Below the first screen**

5. **This week.** The week as seven vertical rulers, Monday to Sunday, each day's calories against that day's own target, which is drawn as a line. Today is outlined. The numbers are the Week desk's (`WeekDesk.board`, NutritionEngine), so Today and the Week desk never disagree: days ahead carry what the board puts in them (food logged ahead and the meal plan's dishes), and the figure under the rulers is the board's average a day, as the Week desk's foot has it. A second figure for protein goes beside it only if `WeekBoard` already carries protein. A tap on a day opens the Log tab on that day. *(Reusing the board and the tap are my calls.)*
6. **This week's food.** Ultra-processed share against the 20% aim, fermented foods against most days, and fibre, as thin rulers, then the one fix the week calls for (the ultra-processed swap, a short nutrient's food, or a fermented food) with Log. These are `FoodSuggestionsSection`'s actions over the numbers Progress already has.
7. **Drinks** (drinks on). Water with its + buttons, and caffeine against its limit with what's still active at bedtime (`DrinksSection`, restyled).
8. **Your shape.** One row with the scores this app measures and their change this month. A tap pushes Your shape on Today's own stack, with "Today" as its eyebrow. *(Pushing on Today rather than switching to Progress is my call.)*
9. **Done logging today?** Complete and Partly logged, with the note on what complete days teach (`DayStateSection`).

**At the foot:** the composer, as every other tab has it (`TabComposer`, a new `.today` kind). It logs to today at now, raises the same matches, shows today's usual foods while focused with nothing typed, and shows the toast and its Undo over the field. Pull down to read Health again, as now.

### Up next

The rule for what's in it goes in NutritionEngine (a new type, `UpNext` or similar), with tests, given `now`, a `Calendar` and what the app already works out. It returns at most two items, in this order of importance *(the order is my call)*:

1. A nutrient over its safe upper limit (today's urgent food action).
2. Plan check: the weekly check-in found a change worth making to the plan, with **Review**.
3. Catch up: yesterday has nothing logged (`logYesterday`), with **Catch up**.
4. The plan is ready or wants a look (`planReady`, `reviewPlan`), with **See plan**.
5. The meal plan's next meal for today that isn't logged, from an hour before its time, with **Log**. *(The window is my call.)*
6. **What fits tonight**: from 5 PM with no meal open and 1,200 kcal or less left (the rules it has now), the best option, saying what it leaves, with **Log**. *(It moves here from Today's tiles; my call.)*
7. The weekly check-in's note ("2,200 kcal a day holds"), on its day and the two after, with **Got it** (`CheckIns.shown`, `checkInPutAway`, as now).
8. Protein behind for the time of day (the `protein` action), with **Log**, which opens the logger.

The analysis's other actions (`whoosh`, `fastWater`, `weighInSoon`) aren't shown on Today; the Weight tile covers weighing in. The first row's action is the solid button and the second's a ghost, since the design allows one accent action on a screen.

### Today on a wide screen (iPad, the Mac, Vision Pro)

The same dashboard in two columns under the page header. The first column holds the hero, Up next and the glance tiles; the second holds This week, the week's food, drinks, Your shape and done logging. Under the two-column width it's the phone's single column. The composer stays at the foot of the first column, as the thread's column has it now, with Vision Pro's `pinnedBar` rule. This replaces `TodayLogger`'s two columns and `RestOfToday`.

### The Supplements tab

On a wide screen today's doses are only ever ticked off in Today's second column (`RestOfToday`), which goes. So the sidebar's Supplements (`SupplementsTab`) gains the phone tab's top, the hero and today's doses, at the head of its list column over the stack, with the selected supplement's editor beside it as now. A reminder's tap lands on the Supplements tab on every size. *(My call.)*

On a phone, as the board: the page header (eyebrow the day, title **Supplements**, a round + to add one), then:

- What's left to take today as the hero ("2 to take today", "1 of 3 taken"), with a short ruler for each time of day that has doses.
- **Today**: the day's doses by time of day, a tap each to mark one taken, and **Take all** for a time with two or more open (`SupplementsSection`'s rows and rules, as they are). The extra-dose menu stays.
- **Your stack**: each supplement, its amount and when, opening its editor (`SupplementEditor`).
- **Reminders**: one row opening the reminder times.
- The composer at its foot, as every phone tab has it.

`SupplementsList` and the sidebar's `SupplementsTab` already hold most of this. The builder chooses whether the phone tab reuses `SupplementsList` with today's doses above it or shares the wide tab's list.

### Log

One change: the chips under today's now line (`LogAgainChips`, single foods now) lead with the whole meals More today offered, so logging a meal again stays one tap on a phone. In the order `LogAgainSection` has them: **Same as yesterday** (unless it's a saved meal, which is offered by its name instead), then the saved meals eaten around now (`usualMeals`), then the single foods as now. A meal's chip says its name or "Same as yesterday" and its calories, and logs it as `logAgain(_:)` and `log(_:)` do now, with the toast's Undo.

Otherwise the screen is unchanged. It now gets the foods from words worked out in place (the composer's estimates), which landed on Today's thread before. They're marked as estimates wherever they're listed, as now (≈, "· estimate").

### What leaves Today, and where it goes

| On Today now | After |
| --- | --- |
| The thread of meals, opening a food in place (`InlineAmount`) | Log's meal cards and the amount sheet |
| Usually around now tiles over the field | The composer's usual foods while focused, and Log's now-line chips |
| Goes with … tiles | The composer's usual foods while focused, which already switch to Goes with while a meal is open |
| What fits tonight tiles | Up next's What fits tonight row |
| The fresh meal's highlight and Undo in its header | The toast and its Undo over the composer, as on every other tab |
| "Working out …" and "Log this for …?" rows | Over the composer, as `TabComposer` already shows them |
| **Looks right** under estimated foods | Gone from the phone. The Mac's menu bar keeps it, since its Today is unchanged. Estimates stay marked as estimates; saving the food's amount in the amount sheet confirms it *(my call; the builder checks whether saving already clears the mark)* |
| The week's check-in card | Up next (Plan check, or the weekly check-in's note) |
| More today: the plan's asks | Up next |
| More today: the weigh-in | The Weight tile |
| More today: From your plan | Up next for the next meal; the rest are on Log, where plan meals already show |
| More today: Same as yesterday and saved meals | Log's now-line chips, ahead of the single foods (the owner's choice), and the logger's suggestions as now |
| More today: done logging, drinks, the week's food | Below the first screen |
| More today: meal timing | The Last meal tile |
| More today: supplements | The Supplements tile and tab |

`TodayLogger`, `TodayComposer`, `InlineAmount`, `MoreToday`, `RestOfToday`, `WeekCheckInCard` and Today's own estimate rows go once nothing uses them. Anything the Log tab or the wide Log pane still shares (`EntryRow`, `LogAgainSection` and the like) stays.

### Links, reminders, Siri, the Watch

- Widgets, controls and links that land on today keep landing on the **Today** tab (`MacroTrackApp`'s `default: model.tab = .today`). Logger links still open the logger.
- A supplement reminder's tap (`showDoses`) opens the **Supplements tab** instead of scrolling Today. `pendingSupplementsScroll` goes.
- The `supplements` link opens the Supplements tab while supplements are on, and the stack sheet (`showSupplements`) while they're off.
- The fast reminder and the `fast` link stay on Today, which shows the fast in its Last meal tile, and the fast sheet as now.
- The Watch's Supplements face follows the setting. If that needs the setting in the wrist snapshot, it goes there the way `tracksMealTiming` does.

## Tests

- **Package (NutritionEngine):** Up next's rule, with fixed dates and a `Calendar`: at most two items; the order above; What fits only from 5 PM and not while a meal is open; the plan meal's window; the check-in note only on its days and until it's put away. This week reuses `WeekDesk.board`, which has its tests; anything it adds for Today (protein, say) gets its own.
- **App unit tests:** the tabs shown with supplements on and off; the setting following the stack while never set, and adding a supplement turning it on; leaving the Supplements tab when the setting goes off; a reminder's tap opening the Supplements tab; Today's tiles per setting (drinks, meal timing, supplements); the Weight tile's two taps; Log's now-line chips leading with Same as yesterday and the usual saved meals, and a Same as yesterday that's a saved meal offered once, by name.
- **UI tests:** the tab walk (`testSeededLaunchShowsEachTab`) with the new tab order, and Supplements with a seeded stack; first run still reaching Today; the store screenshot of Today retaken. These run before the release on iPhone and iPad (the `release` skill).
- Every screen changed is built for the iPhone, iPad, the Mac and Vision Pro and looked at in the running app (the `run-app` skill), with `verification.md` updated.

## Docs

- `docs/macro.md`: rewrite the "Today is the logger" bullet as the dashboard. Update the check-in bullet (now in Up next), "One composer, on every tab" (Today has `TabComposer` too), "Supplements, ticked off" (the tab and the setting), "The day, meal by meal" (the now line's meal chips), the wide Today bullet, the links, and the DEBUG launch arguments (`-tab supplements`).
- `agent-docs/decisions.md`: the calls marked *my call* above, unless the owner signs them off.
- The README's images and `Store/` with `docs/screenshots.md`, for the screens that changed.
- The design canvas already shows F, the weigh-in and the Supplements tab with the decided tab order.

## Left to the builder

- How Up next's rule is named and shaped, and which existing analysis it reads.
- Whether the phone's Supplements tab reuses `SupplementsList` or the wide tab's list.
- The wide Today's exact column widths and the width it falls back to one column at.
- Accessibility identifiers (`today.*`, `supplements.*`) and VoiceOver labels for the new tiles and rows, following `docs/design.md`'s rules (a number and its unit read as one phrase, tiles at least 44 points to hit).
- Dynamic Type: the tile grid stacks to one column at the accessibility sizes, as `docs/design.md` describes for shared lines.
