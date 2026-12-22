---
name: quest-audit
description: Audit the milestones (quests) against the game's features. Add a quest for each new feature that deserves one, then rework the quest order so the player always has something to do and keeps progressing. Use when the user runs /quest-audit, or asks to check for missing quests, add quests for new features, or reorder or re-pace the quests.
argument-hint: "[features to focus on, or nothing for a full audit]"
---

# Quest audit

The milestones are the jar's quests: shown one at a time, each crossed off by something the game reports, each paying dew and exp. New features keep landing without one. This finds those, adds the ones worth a quest, and re-paces the whole list.

Focus from the user: $ARGUMENTS (nothing: audit everything).

## 0. Set up

Editing files, so per CLAUDE.md work in your own worktree cut from `main`: `git worktree add ../ladybug-lodge-quests-<date> -b feature/quests-<date> main`, then `flutter pub get` there. Do every edit and run every check there.

## 1. Read what's there

- `lib/world/milestones.dart`: the `Milestone` enum. **Its order is the quest order**: `Milestones.current` and `reached` go by enum index, saves go by name, so reordering the enum is safe. It also has `inPlay` (shelved ones left out), `forEarning`, `trueIn`, `titleFor`, `hintFor`, `stepsFor`, and `Caretaker` (the exp per level).
- `docs/milestones-plan.md`: its latest dated **The order** section is the act-by-act table, with why each quest sits where it does, and a list of features deliberately given no quest. Start from it. Don't re-argue a choice it records unless the game has changed under it.
- Where quests are crossed off: `grep -n "Milestone\." lib/terrarium_screen.dart` (the screen's `_did`, the game callbacks wired in `_configure`), plus `trueIn` (checked at load and every second).
- `test/milestones_test.dart`: the full-order test, the budget tests (ball, trampoline), the terrace-level test and the final level.

## 2. Find features with no quest

List the player-facing features (the feature docs in `docs/features/`, indexed in CLAUDE.md's **Where things live**, and `git log --oneline` since the date of the last **The order** section) and check each against the enum. For each one with no quest, decide:

**Worth a quest**: something the player *does* or *aims for*, which a nudge would help them find or try: a new toy, tool, game or skill shot (a flip, a header, a bullseye), a thing to buy and use, a new place unlocked, a growing-up payoff, a long goal (a stat full).

**Not worth one**: it happens by itself with nothing to do (the window's days, welcome back, a first flight on its own), it's already taught by something else (the field book opens itself), it isn't in the jar yet (shelved, or a pitch like Scout's eggs), or it's a near repeat of a quest already there (one terrace quest, not two).

Then show the user the shortlist, the ones you'd add and the ones you'd skip, a line of reasoning each, and wait for a go-ahead before writing code. Skip asking only if they said to just do it.

## 3. Add each quest

For each new one:

1. **Enum entry** with `dew` and `exp`: small skills 3–5 dew / 10 exp, real steps 5–10 / 15, big payoffs (growing up, first flight) 15 / 30, a long capstone 10 / 20.
2. **Words**: `titleFor` (what to do, naming the bug: `${bug ?? 'your bug'}`), `hintFor` (how, a few words), `stepsFor` (2–4 short steps for the help card). Keep them short, plain and cozy. No "evolve", no menus named that don't exist.
3. **How it's crossed off**, in this order of preference:
   - **Already true in the save** → `trueIn` (e.g. a stage reached, a stat full, a plant on some plot). Gets old saves and anything done in the background for free. If it needs data `trueIn` lacks, add a named parameter and pass it from `_didInJar`.
   - **Something that pays** → `forEarning`.
   - **A moment** → an existing game callback wired in `_configure` (`..onX = (...) => _did(const [Milestone.x])`), or add a `void Function(...)? onX` to `TerrariumGame` where the moment happens and wire that.
4. **A quest done with a thing from the shop**: add its name to the thing's manifest (`quests` in `assets/content/things/<id>.json`; the ball's are `Ball.quests`), so getting the thing queues it and it can come up ahead of its turn while the next in order waits on time (`lib/world/quest_queue.dart`). A new kind of thing also needs a say in `TerrariumGame._usable` if a bug can't always have a go on it.
5. **Reduce Motion**: check that the quest can still be done with it on. Some features don't run at all with Reduce Motion (the balloon, first flight's show, dance hops). Give those another way to cross off (the bullseye counts any sweep), or use `trueIn`.
6. **Helpers that key on a quest**: `toolWanted` (the tool it introduces comes up with it), `spotToNudge` (the idle finger: e.g. it taps the ball for every ball quest), the shop's tags and `_wantsBall`. Extend them if the new quest belongs with one.

## 4. Rework the order

Simulate a new player minute by minute, using the real timings in `docs/features/` and the manifests (`assets/content/`): plant `growHours` and waterings, the baby's 6 min fed plus Happy 3, the adolescent's 4½ min, litter every 3–6 min, overgrowth 12–15 min after grown, thing prices and build times, `BallGame.rest`, trampoline and bed `restMinutes`, hide and seek's `allTended` and invite timer. Then order by these rules:

- **Fill every wait.** While the player waits on something slow (a plant growing, a bug's fed time, a build), the quest on show is something to do meanwhile. The slow thing crosses itself off in the background and shows up done.
- **A skill right after its toy.** A toy's first skill quest follows its first use while it's fresh (play → power, trampoline → flip). Save the hardest skill (a header) for later, and spread same-toy quests apart so no toy runs three in a row.
- **Follow the unlocks.** A quest that needs a level must come after the exp that reaches it (the middle terrace at level 3, the back at 4: `Terraces.opensAt`, `Caretaker.expFor`). Put it right after the level up that announces the unlock.
- **Afford it in time.** Each purchase must be affordable when its quest shows: `Wallet.startingDew`, minus the seeds and toys bought before it, plus the dew of the quests before it (the ball and trampoline budget tests). Add a budget test for any new costly quest.
- **Group by act.** Acts follow the bug's life (the egg's home, the baby, room to grow, growing up, grown), so each act has one goal everyone can name.
- **Pair quests that one action does.** Put two that a single action can do back to back (planting a new kind up the steps does both terrace and variety), so it's a double win.
- **End on a long goal**, something that keeps them coming back, not a one-tap chore.
- **Don't move the onboarding** (letter, warm, sow, water, rake, hatch) without a reason. It's tuned in `docs/onboarding-plan.md`.

Total the exp in the new order and note where each level lands.

## 5. Tests and docs

- `test/milestones_test.dart`: update the full-order test (one list, commented by act), the final level, `inPlay.last`, and any order-specific `indexOf` checks. Add a `trueIn` test for each new `trueIn` quest (done and not done), a test for any level gate or budget it relies on, and a `spotToNudge` or `toolWanted` check if you extended one.
- `docs/milestones-plan.md`: add a dated italic note at the top, and a new dated **The order** section (act table with the why, how each new quest is crossed off, and the list of features given no quest).
- `docs/features/progression.md`: the **Milestones** section's quest list and the "level N with X" line.
- `dart format lib test`, `flutter analyze` and `flutter test` must pass with no issues.

## 6. Report

Tell the user:
- the quests added, each with how it's crossed off;
- the features skipped, and why;
- the new order act by act, a line of why each;
- where levels land;
- that it isn't played through yet. Offer `/fresh-sim` to feel the pacing.

Don't commit until the user says so. When they do, follow CLAUDE.md's Git section: rebase onto `origin/main`, push to `main`, rerun the checks, then remove the worktree and delete the branch.
