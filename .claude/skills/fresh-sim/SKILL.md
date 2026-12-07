---
name: fresh-sim
description: Build the latest origin/main and launch it on a freshly erased iOS simulator with a brand-new save (first ladybug, starting garden), with live progress. Use when the user runs /fresh-sim or asks for a fresh sim, a clean install, a new jar, or to play or check the latest main as a new player.
argument-hint: "[--no-pull] [device type]"
---

# Fresh player on the latest main

Options from the user: $ARGUMENTS

## 1. Show the steps and open the panel

In one message:

- Set the task list to the script's six steps, the first in progress: **Update main**, **Get packages**, **Build the app**, **Wipe the simulator**, **Boot the simulator**, **Install and launch**. With `--no-pull`, mark Update main done (skipped).
- Call the iOS Simulator tool's `attach` action with `device` set to `Critters Fresh`, so the user can watch. If that simulator doesn't exist yet, skip this. The script creates it.

## 2. Run the script and show its progress

Run the script with the **Monitor** tool, so each progress line arrives as an event (`timeout_ms` 1800000; description "fresh-sim progress"). Give the script's absolute path in this skill's folder, since the session may be in any worktree:

```sh
zsh <this skill's folder>/fresh_sim.sh 2>&1    # add --no-pull and/or a device type ("iPhone 17 Pro Max") only if the user asked
```

It prints a line when each step starts and every 10% after that, for example `[3/6] 42% Building the app`. Percentages are estimates based on how long each step took last time. On each event, update the task list in that message, with no other tool call and no text:

- Mark the earlier steps done and the current one in progress.
- Put the percentage on the in-progress step's label, e.g. **Build the app (42%)**.

It finishes with `[done] 100% Launched`, then the commit and `UDID=...`, and exits 0. If it prints `[failed] <step>` and the reason, or the reason and a non-zero exit, stop and tell the user why. For a failed build, include the error lines it printed.

What it does:

1. Fetches `origin/main` and moves a dedicated build worktree, `../ladybug-lodge-sim`, to it (detached and forced, so it never has local changes; `build/` and `.dart_tool/` are kept, so builds are incremental). It creates that worktree if it's missing. It refuses, and changes nothing, if that worktree is on a branch (a chat may be using it). It never checks out anything in the main folder or in any chat's worktree.
2. Runs `flutter pub get`, then `flutter build ios --simulator --debug`, there. The output goes to `../ladybug-lodge-sim/build/fresh-sim.log`.
3. Shuts down and **erases** the `Critters Fresh` simulator (creating it if missing, or recreating it if the device type asked for differs), then boots it. Erasing wipes the `critters_v2` save, so the jar starts as a first-time player sees it: the starting ladybug and the starting garden.
4. Installs and launches `com.byrnegr.littleCrittersV2`.

Run in a terminal, it draws a progress bar instead of printing lines.

This simulator is only ever a throwaway new player. Never point this at the plain `iPhone 17` simulator, which holds the user's own save, or at a simulator another chat is using.

## 3. Reattach, check it and report

Erasing and rebooting the simulator disconnects the panel, so call `attach` again with the printed UDID as `device`. On a just-erased device the first launch shows only the buttons for about ten seconds while Metal compiles the shaders, so wait that long, then take a screenshot to confirm the jar opened. Tell the user in one or two lines: the commit main is at, and that the new player is running.

Leave the simulator booted while the user plays. Shut it down (`xcrun simctl shutdown <udid>`) when they say they're done.
