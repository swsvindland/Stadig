# Exercise drawings

The drawings on Stadig Lift's exercise pages (`Apps/LiftTrack/iOS/Resources/Assets.xcassets/Guides`, which the Android app is built from too) and the files in [source](source) they're made from are **not** under the repo's GNU General Public License. They're under [Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/) (CC BY-SA 4.0): share and adapt them, commercially too, if you credit the artists, link the licence, say what you changed and keep your versions under the same licence.

## Whose they are

- The original artwork is [Everkinetic](https://github.com/everkinetic/data)'s.
- [Bryl Lim](https://bryllim.com) extended it with more exercises and positions: [Workout Guide](https://github.com/bryllim/workout-guide), whose art is copyright © 2026 Bryl Lim except where it names Everkinetic. The files in `source` are its drawings, unedited, as of commit `aac5992`, taken on 15 December 2026. Its manifest lists Bryl Lim as the creator of all ten, and none of them as traced from an Everkinetic file.
- Stadig changed them as listed here. Every one is recoloured by the app, cropped, and cleaned of tracing specks.

| Drawing | Made from | What Stadig changed |
|---|---|---|
| `wall-slides-1` | `arnold-press-3`, `arnold-press-1` | Dumbbells removed; new hands and shoulder lines; the second drawing's legs; a wall |
| `wall-slides-2` | `arnold-press-1` | Dumbbells removed; new hands; a wall |
| `hip-90-90-switches-1`, `-2`, `-3` | `torso-twist-stretch-1` | The upper body without its plate; new belly, legs, feet and shorts; the floor under the second |
| `couch-stretch-1` | `kneeling-hip-flexor-stretch-1` | Back shin turned up a wall, body tipped forward, the wall and floor |
| `couch-stretch-2` | `kneeling-hip-flexor-stretch-3` | Back shin turned up a wall, the wall and floor |
| `cat-cow-1`, `-2` | `cat-cow-stretch-1`, `-3` | Nothing more |
| `worlds-greatest-stretch-1`, `-2` | `worlds-greatest-stretch-3`, `-1` | Nothing more |
| `worlds-greatest-stretch-3` | `inchworm-2` | One leg swung forward and the other back, the shorts redrawn, mirrored |

[main.swift](main.swift) has each change exactly. `Scripts/exercise-drawings.sh` makes them again.

A new drawing gets a row here. Only use art this licence, or a freer one, covers. Check who made each source file (the set's `manifest.json` says) and name them here, in Settings ▸ Credits and in Android's credit (`exercise_drawing_credit` in `Android/lift/app`'s `strings.xml`).

The licence doesn't allow copy protection that restricts what it permits, so every drawing the app shows is also in this repo as plain SVG, for anyone to take and use under it.
