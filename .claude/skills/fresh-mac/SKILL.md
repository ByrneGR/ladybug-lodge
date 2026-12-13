---
name: fresh-mac
description: Build the latest origin/main as a release (full-speed) Mac app and open it, with live progress. Use when the user runs /fresh-mac or asks for the Mac app, a release or full-speed build, or to play the latest main at real speed on the Mac.
argument-hint: "[--no-pull] [--new-player]"
---

# The latest main, at full speed on the Mac

The iOS simulator only runs Flutter's debug build, which is always slower. This builds the same code as a release Mac app, so the game runs at the speed players will get. It's a window on the Mac, with clicks for taps.

Options from the user: $ARGUMENTS

## 1. Show the steps

Set the task list to the script's four steps, the first in progress: **Update main**, **Get packages**, **Build the app**, **Open it**. With `--no-pull`, mark Update main done (skipped).

## 2. Run the script and show its progress

Run the script with the **Monitor** tool, so each progress line arrives as an event (`timeout_ms` 1800000; description "fresh-mac progress"). Give the script's absolute path in this skill's folder, since the session may be in any worktree:

```sh
zsh <this skill's folder>/fresh_mac.sh 2>&1    # add --no-pull and/or --new-player only if the user asked
```

It prints a line when each step starts and every 10% after that, for example `[3/4] 42% Building the app`. Percentages are estimates based on how long each step took last time. On each event, update the task list in that message, with no other tool call and no text:

- Mark the earlier steps done and the current one in progress.
- Put the percentage on the in-progress step's label, e.g. **Build the app (42%)**.

It finishes with `[done] 100% Opened`, then the app's path and the commit, and exits 0. If it prints `[failed] <step>` and the reason, or the reason and a non-zero exit, stop and tell the user why. For a failed build, include the error lines it printed.

What it does:

1. Fetches `origin/main` and moves the throwaway build worktree, `../ladybug-lodge-sim`, to it. It's the same worktree `fresh-sim` uses (detached and forced; `build/` and `.dart_tool/` are kept, so builds are incremental), so don't run the two skills at once. It creates the worktree if it's missing, and refuses, changing nothing, if that worktree is on a branch (a chat may be using it). It never checks out anything in the main folder or in any chat's worktree.
2. Runs `flutter pub get`, then `flutter build macos --release`, there. The output goes to `../ladybug-lodge-sim/build/fresh-mac.log`.
3. Quits the copy of the app that's running, if any (it's the old build), and opens the new one.

The Mac app keeps its own save, apart from any simulator's, and the script keeps it unless asked. `--new-player` wipes it first, so the jar opens as a first-time player sees it.

Run in a terminal, it draws a progress bar instead of printing lines.

## 3. Report

Tell the user in one or two lines: the commit main is at, and that the Mac app is open. Give them the command to open it again later:

```bash
open ../ladybug-lodge-sim/build/macos/Build/Products/Release/little_critters.app
```

with the path written out in full.
