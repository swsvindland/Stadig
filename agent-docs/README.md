# Agent docs

The working notes that coding agents keep while they work on Stadig. They're written for the next agent and for the owner, so they're short, dated and blunt. Every session reads them, so every line costs. For how the apps work and how to build them, read [docs/](../docs/README.md) instead.

- [decisions.md](decisions.md): product calls an agent made without the owner's sign-off, the most recent near the top, each with what was decided, why, and what's still open. "You" in an entry is the owner; "mine to check" and "yours to check" say whose review it's waiting on.
- [verification.md](verification.md): the latest full check, what was checked by hand on a simulator or a device, and what hasn't been yet.
- [android-foundation-report.md](android-foundation-report.md): the Android foundation phase's report to the owner (2026-12-11): each check's result, the sizes, the bridge, and the go or no-go recommendation. Behaviour and commands are in [docs/android.md](../docs/android.md).

## Keeping them

The rules are in [CLAUDE.md](../CLAUDE.md), under "Docs to keep current". In short:

- A call the owner didn't make goes in `decisions.md` in the same change, not in a code comment or a commit message.
- Anything looked at by hand goes in `verification.md`, with the date and what wasn't run. A new full check replaces the last one rather than adding to it.
- One to three sentences an entry: the call, the why when it isn't obvious, and what's open. Behaviour belongs in `docs/`, test counts and run logs nowhere.
- When a call is settled, superseded or no longer true, change or delete its entry instead of adding history. Git keeps the old text.

Everything else an agent needs is beside the code: the instructions in `CLAUDE.md` (and `AGENTS.md`, which points to it), and the project's skills in `.claude/skills/` for building and testing, running an app, adding a feature, reviewing, committing and releasing.
