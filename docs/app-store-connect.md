# App Store Connect

How Stadig Lift and Stadig Macro are set up on the store. [ci-cd.md](ci-cd.md) covers builds, Xcode Cloud and cutting a release; the listing's text as entered is in [Store/listing.md](../Store/listing.md).

## What's there

| | Stadig Lift | Stadig Macro |
|---|---|---|
| App Store | [apps.apple.com/app/stadig-lift/id6824198193](https://apps.apple.com/app/stadig-lift/id6824198193) | [apps.apple.com/app/stadig-macro/id6824204323](https://apps.apple.com/app/stadig-macro/id6824204323) |
| Bundle id | `dev.svindland.stadig.lift` | `dev.svindland.stadig.macro` |
| Versions | iOS (with the Watch app), macOS and visionOS, one record | the same |
| Price | Free, in all 175 countries or regions | the same |
| In-app purchases and subscriptions | None | None |
| Privacy Policy URL | `https://stadig.dev/privacy` | the same |
| App Privacy | Data Not Collected | the same |
| Support URL | `https://stadig.dev/support` | the same |

Stadig Lift 1.0 and Stadig Macro 1.0 were released on iOS on 2026-11-18, both apps' 1.1 on 2026-12-10, and both apps' 1.2 on 2026-12-17. What App Review asked, and the answers, are in `Store/listing.md`; where each platform's review stands is in [agent-docs/decisions.md](../agent-docs/decisions.md) ("The App Store").

`main` builds 1.3 of both apps since 2026-12-23, as App Store Connect was refusing its 1.2 archives with 1.2 released (it built 1.2 from 2026-12-13, for the same reason, and 1.1 from 2026-11-25). App Store Connect takes no new builds of a version once it's approved: `main` stayed at 1.0 for a week after the 1.0 release, and its archives from the iOS approval on 2026-11-18 to then didn't reach TestFlight. The macOS 1.0s were approved after their recordings from the Mac. The visionOS versions, rejected at 1.0, were renumbered 1.1 on 2026-12-08 to ship with the 1.1 release, so they take visionOS builds of 1.1.

## Both apps are free

Since 2026-11-11, when purchases were switched off in the code; the code itself was deleted on 2026-12-01. On 2026-11-13 both apps' price was set to Free everywhere. Neither record had a purchase or subscription product, so there was nothing to remove from sale.

So a new version needs nothing from this page beyond the listing.

## Before a build reaches people

Each of these stops a build or a sync, and none of them shows up in a local build.

- **A new target's bundle id.** Xcode Cloud's automatic signing can't register an id or turn on a capability. Register it on developer.apple.com with iCloud and the App Group, or archive once in Xcode ([ci-cd.md](ci-cd.md) has the detail).
- **The CloudKit schema.** A change to what an app stores has to be deployed to Production for its container in the CloudKit Console, or App Store builds won't sync.
- **`stadig.dev`** has to be up: the listing's privacy and support links point at it.
- **The calls waiting for sign-off** that the release would ship: [agent-docs/decisions.md](../agent-docs/decisions.md).

## If a price comes back

The apps were built to sell as a free download with 21 free days, then a one-time purchase or a monthly subscription. That code, the `SystemPurchases` package and each app's `.storekit` file for local testing, was deleted on 2026-12-01; `git checkout 0249f28 -- Packages/SystemPurchases Apps/LiftTrack/LiftTrack.storekit Apps/MacroTrack/MacroTrack.storekit` brings it back, to be linked in the generator again. Its product ids were `dev.svindland.stadig.<lift|macro>.unlock` (non-consumable) and `.monthly` (subscription); none was ever made on the store.

What that takes on the store's side:

- The Paid Apps Agreement, a bank account and the tax forms, once for the account.
- A non-consumable and a subscription group per app, with exactly the product ids the code reads. An id can't be changed once it's made.
- A first purchase and a first subscription each have to be submitted with a new app version.
- Prices need no build: the apps show what the App Store says. The site names no price, so one would go in `Site/src/content/site.ts` and the `offers` in the JSON-LD.

The step-by-step runbook written for that model, with the fields to enter, the note for App Review and the list to test on a device, was this page until the repository was tidied to go public. It's in git: `git show aa3ad07:docs/app-store-connect.md`.
