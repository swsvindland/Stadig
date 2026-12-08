---
name: release
description: Cut a release of Stadig Lift or Stadig Macro to TestFlight and the App Store: version bump, release branch, pre-release checks and what Xcode Cloud does. Use when asked to ship, release, submit for review, bump a version, or prepare a TestFlight build for external testers.
---

# Release an app

Internal TestFlight builds need nothing: every push to `main` archives both apps to TestFlight (each app's Xcode Cloud `Default` workflow). This is for a version going to external testers and the App Store. Full background: `docs/ci-cd.md`.

## Before cutting the branch

- `main` is green: GitHub `CI` passed on the commit, and the app's Xcode Cloud `Default` build of it passed (ask the owner if you can't see it).
- `agent-docs/verification.md`: what's verified on a device, and what isn't. Raise anything unverified that the release depends on.
- `agent-docs/decisions.md`: list the calls still waiting on sign-off that this release ships, for the owner to confirm.
- A new target, or a change to what an app stores: the checks in `docs/app-store-connect.md` ("Before a build reaches people"). Both apps are free, so there are no products to attach.
- Catalogs: the manifest's release holds the catalogs this version should ship (`Scripts/catalogs.manifest`).
- Stadig Macro, App Store releases: `off.db` and its recipe are publicly reachable and the app links to them (`agent-docs/decisions.md`, "The repository is public"). Stop and raise it if they aren't.
- `CHANGELOG.md`: Unreleased lists what this version ships for the app, in its users' words. It's the draft for the App Store's What's New.
- Privacy strings: every Info.plist usage description (in the generator) still says truthfully what the app does.
- Screenshots: if a screen in the store set changed, `Scripts/store-screenshots.sh <app>`, then `storeassets -C Store/<app> validate` and `export` (and `Store/<app>-watch` for Stadig Lift and Stadig Macro); the owner uploads them in App Store Connect. `Store/README.md`.

## Cut it

```sh
git switch -c release/lift-1.1 main          # macro-…
# Scripts/generate-project.py: VERSIONS["LiftTrack"] = "1.1"
python3 Scripts/generate-project.py
Scripts/build.sh lint && Scripts/build.sh unit lift && Scripts/build.sh ui lift && Scripts/build.sh ui lift ipad
git commit -am "Stadig Lift 1.1"              # in a worktree; in the shared checkout use the commit skill
```

Then on `main`, bump `VERSIONS["LiftTrack"]` to the next version ("1.2") and commit: TestFlight rejects builds of an already-approved version, so `main`'s internal builds must always be ahead of what shipped.

Push the release branch when it's cut; the version bump on `main` waits for the owner, like any push to `main`. The release branch's push starts nothing in Xcode Cloud: it builds `main` only (`docs/ci-cd.md`). The owner starts a build of the release branch by hand in App Store Connect (Stadig Lift's manual start is limited to `main`, so its workflow needs that widened first), or adds a Release workflow, then submits the build for review.

## After

- Fixes for the release go on the release branch first, then get merged back to `main`.
- When it's live: tag the shipped commit (`git tag lift-v1.1`), merge the release branch into `main`, and note the version in `agent-docs/verification.md`. In `CHANGELOG.md` on `main`, move the app's entries that shipped (what the release branch holds, not what `main` gained since it was cut) from Unreleased into a heading of their own, `## Stadig Lift 1.1 (<the day it went live>)`, above the last release.
- Versions only go up; build numbers are Xcode Cloud's and never need touching.
