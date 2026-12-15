# Stadig Lift: drawings that show how to do an exercise

## Why

Someone using Stadig Lift for the first time said a visual aid would help, mobility drills most of all, because the written description is vague. Every exercise has one line of text and nothing to look at.

What you decided: illustrations, not a figure the app animates and not filmed clips; and "take the open illustrations, and then generate svg's to cover the gaps". Everything else below is my call, for you to correct.

## Goals

- Someone who has never done a drill can do it from its page.
- From a session, that page is one tap away.
- An exercise without drawings looks as it does today.
- Every drawing looks like one set, whoever made it.

## Non-goals (for now)

- **No motion.** The positions show together, so there's nothing to pause and Reduce Motion needs no case of its own.
- **No drawings on the Watch, in widgets or on Android.** The words and the order of the steps live in the package, so either can follow.
- **No lifts.** The pilot is drills and one warm-up.

## Anti-goals

- A drawing that shows something our words don't say. A wrong picture is worse than none.
- A session page that changes for exercises with no drawings.

## Approaches

| | For | Against |
|---|---|---|
| A jointed figure the app draws and animates | Covers everything, moves, about 1 KB a drill | Looks like a mannequin; you preferred the illustrations |
| **The open set, with matching drawings made for the gaps (chosen)** | Looks like a person, free, consistent | Each drawing checked by eye; the set's licence carries over to ours |
| Short filmed clips | Clearest when filmed well | Filming, size, and a photograph on an ink page |

## The pilot

| Drill | Positions | Where the drawings come from |
|---|---|---|
| Wall Slides | 2 | Adapted from a press in the set |
| 90/90 Hip Switches | 3 | The set's seated upper body, the rest drawn |
| Couch Stretch | 2 | Adapted from the set's kneeling stretch |
| Cat-Cow | 2 | The set's, cleaned |
| World's Greatest Stretch | 3 | The set's two, cleaned, and one made for the last move |

They're on the options page at <https://claude.ai/artifact/66WCuU4xozH2npZ83rbKXU>, except the last one, still to make.

## What a person sees

**The exercise's page.** Under the name, a card with a row for each step: the drawing, its number and a sentence. The steps replace the one-line cue, which says the same thing shorter. Muscles and the rest follow as they do today. At the accessibility text sizes the sentence goes under its drawing. In a wide window the steps sit side by side.

**In a session.** A small still of the drill sits at the right of the exercise's name, at least 44 points to hit. It opens the exercise's page over the session, the sheet the menu's About this exercise opens now. It goes while resting, as the advice does. The cue or the plan's advice stays where it is. `SessionFocus.swift` gets this one button and nothing else, since another session is working there.

**VoiceOver.** Each step reads as one thing, "Step 1 of 3" and its sentence; the drawing itself is hidden, because the sentence says what it shows. The session's button reads "How to do Wall Slides".

**Colour.** The drawings are template images in `Ink.text`, so they follow light, dark, Increase Contrast and Vision Pro's glass.

## How it's built

- **The steps are library data.** `ExerciseGuide` in `ExerciseLibrary`: an exercise's id and its steps, each a drawing's name and a sentence, looked up by id. It isn't a field of `Exercise`, so nothing that's stored or synced changes.
- **The drawings are the app's.** One SVG a position in Stadig Lift's asset catalog, cropped so a drill's positions share one frame and line up.
- **The drawings can be made again.** The script that cuts, re-poses and merges outlines uses Apple's CoreGraphics only and goes in the repo, with the set's files it starts from and a recipe for each drawing.
- **No new dependency.** The set's files are copied in, not installed as a package.

## The licence

The set is Everkinetic's artwork, extended by Bryl Lim, under CC BY-SA 4.0. So:

- Every drawing here, the ones made to match included, is under CC BY-SA 4.0. The code stays under the GPL.
- An `ATTRIBUTION.md` beside the source files names both artists, links the licence, and lists which drawings are unchanged, cleaned, adapted or new. `README.md` and `CONTRIBUTING.md` point to it, as they do for the food data.
- The app credits them in Settings, under the paragraph about the Stadig apps.

**Before release: permission for the App Store.** An earlier version of this section said that keeping the files open in the repo is the usual answer to the App Store's copy protection. That was too easy. The licence forbids applying copy protection that restricts what it allows, and Creative Commons' [FAQ](https://creativecommons.org/faq/#can-i-use-effective-technological-measures-such-as-drm-when-i-share-cc-licensed-material) says no to a site that copy-protects every upload "without express permission from the licensor". Publishing the same files openly elsewhere doesn't settle it. So ask for that permission. It's one person's to give: the set's manifest lists Bryl Lim as the creator of all ten files the pilot is made from, and none of them as traced from Everkinetic (76 others are). This is a reading of the licence, not legal advice.

The manifest doesn't say how the drawings that aren't traced were made.

## Tests

- **Package:** every guide's id is in the library; each has at least two steps; no sentence is empty or used twice in a guide; no drawing is named twice.
- **App:** every drawing a guide names is in the asset catalog, and every one in the catalog is named by a guide; the session offers the button only for an exercise with a guide.
- **By eye:** the five drills on iPhone, iPad, the Mac and Vision Pro, in light and dark, and at an accessibility text size.

## The rest of the library

1. **The other 50 drills, warm-ups and stretches.** The set names 16 of them; 34 are to make. Each of the 16 is checked against our words first: its Arm Circles holds weight plates, for one. You look over one sheet of them all before they ship.
2. **The 266 lifts.** The set names 144, matched by name only. Decide after the drills have been in people's hands.
