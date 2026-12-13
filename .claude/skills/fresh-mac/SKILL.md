---
name: fresh-mac
description: Build the latest origin/main as a release (full-speed) Mac app and open it, with live progress. Use when the user runs /fresh-mac or asks for the Mac app, a release or full-speed build, or to play the latest main at real speed on the Mac.
argument-hint: "[player state, e.g. new, keep, a hatched hungry ladybug and a grown fern] [--no-pull]"
---

# The latest main, at full speed on the Mac

The iOS simulator only runs Flutter's debug build, which is always slower. This builds the same code as a release Mac app, so the game runs at the speed players will get. It's a window on the Mac, with clicks for taps.

Options from the user: $ARGUMENTS

## 0. Pick the player's state

The argument is the state the player should be in when the app opens. Turn it into the script's `--state`:

- **Nothing, or "new"** (the default): a brand-new player. The save is wiped, so the jar opens with a starting fern and the ladybug arriving as an egg. Pass no `--state`.
- **"keep", "mine", "my save", "as is"**: `--state keep`. The Mac app's save is left alone.
- **Anything else**, a description in words ("a hatched, hungry ladybug", "three grown ferns and a fittonia, all thirsty"): write a save that matches it as a JSON file in the scratchpad, and pass `--state <its absolute path>`. Leave out anything the description doesn't mention, and the game fills it in (see below).
- `--no-pull` is passed through as is.

### Writing a save

The save is one JSON object with sections, as `lib/save/save_store.dart` writes it. Read how each section is written (`Garden.toJson` and `_plantFrom` in `lib/world/garden.dart`, `Nursling.toJson` and `_fromJson` in `lib/world/nursery.dart`) and the kinds' manifests (`assets/content/`: a plant's stages and `growHours`, the ladybug's stages) before writing one. Times are UTC ISO 8601; use the time now so nothing has moved on when it opens.

- `garden.plants`: each plant's `kind` (`fern`, `fittonia`; the mushroom is shelved), `plot` (`r1c1` to `r8c4`, as in `lib/world/planter_map.dart`; one plant a plot, tall ones not hiding a neighbor), `plantedAt`, `stage` (0 is the first; the last is grown), `growth` in seconds of wet growth (at least its stage's start), `wateredAt` (leave it out for dry soil, so it wants water; just now for wet). A missing `garden` is a first jar's: one fern on `r3c2`.
- `nursery.critters`: each one's `kind` (`ladybug`), `stage` (0 is the egg, 1 grown), `fedFor` in seconds, `fedUntil` (leave it out for hungry), `checkedAt` (now), and for an egg `arrivedAt` (now; set it about a minute back for one ready to hatch). A missing `nursery` is a first jar's egg.

For example, a hatched, hungry ladybug and the starting fern, dry:

```json
{
  "garden": {"plants": [{"kind": "fern", "plot": "r3c2", "plantedAt": "<now>", "stage": 0, "growth": 0}]},
  "nursery": {"critters": [{"kind": "ladybug", "stage": 1, "fedFor": 0, "checkedAt": "<now>"}]}
}
```

The game skips what it can't read rather than failing, so a mistake shows as something missing from the jar: check the description against the jar once it opens if anything looks off. In the report, say in a few words what state it opened in.

## 1. Show the steps

Set the task list to the script's four steps, the first in progress: **Update main**, **Get packages**, **Build the app**, **Open it**. With `--no-pull`, mark Update main done (skipped).

## 2. Run the script and show its progress

Run the script with the **Monitor** tool, so each progress line arrives as an event (`timeout_ms` 1800000; description "fresh-mac progress"). Give the script's absolute path in this skill's folder, since the session may be in any worktree:

```sh
zsh <this skill's folder>/fresh_mac.sh 2>&1    # plus --state from step 0, and --no-pull only if the user asked
```

It prints a line when each step starts and every 10% after that, for example `[3/4] 42% Building the app`. Percentages are estimates based on how long each step took last time. On each event, update the task list in that message, with no other tool call and no text:

- Mark the earlier steps done and the current one in progress.
- Put the percentage on the in-progress step's label, e.g. **Build the app (42%)**.

It finishes with `[done] 100% Opened`, then the app's path and the commit, and exits 0. If it prints `[failed] <step>` and the reason, or the reason and a non-zero exit, stop and tell the user why. For a failed build, include the error lines it printed.

What it does:

1. Fetches `origin/main` and moves the throwaway build worktree, `../ladybug-lodge-sim`, to it. It's the same worktree `fresh-sim` uses (detached and forced; `build/` and `.dart_tool/` are kept, so builds are incremental), so don't run the two skills at once. It creates the worktree if it's missing, and refuses, changing nothing, if that worktree is on a branch (a chat may be using it). It never checks out anything in the main folder or in any chat's worktree.
2. Runs `flutter pub get`, then `flutter build macos --release`, there. The output goes to `../ladybug-lodge-sim/build/fresh-mac.log`.
3. Quits the copy of the app that's running, if any (it's the old build), and opens the new one.

The Mac app keeps its own save, apart from any simulator's. By default the script wipes it before opening, so the jar opens as a first-time player sees it; `--state keep` keeps it, and `--state <file>` replaces it with that save. A bad save file fails at once (`[failed] Reading the save`), before the build.

Run in a terminal, it draws a progress bar instead of printing lines.

## 3. Report

Tell the user in one or two lines: the commit main is at, that the Mac app is open, and the state it opened in. Give them the command to open it again later:

```bash
open ../ladybug-lodge-sim/build/macos/Build/Products/Release/little_critters.app
```

with the path written out in full.
