---
name: fresh-sim
description: Build the latest main and launch it on a freshly erased iOS simulator with a brand new save (new ladybug, starting garden). Use when asked for a fresh sim, a clean install, a new character or jar, or to try what's on main from scratch.
---

# Fresh sim

Builds `origin/main` as it is right now and launches it on a simulator that has just been erased, so the app starts as a first-time player sees it: no `critters_v2` save, the starting ladybug and the starting mushroom.

Run:

```sh
zsh .claude/skills/fresh-sim/fresh_sim.sh            # iPhone 17
zsh .claude/skills/fresh-sim/fresh_sim.sh "iPhone 17 Pro Max"
```

Run it in the background (the build takes a few minutes) and wait for it to finish.

What it does:

1. Fetches `origin/main` and moves a dedicated build worktree, `../ladybug-lodge-sim`, to it (detached, forced, so it never has local changes; `build/` is kept so builds are incremental). It never checks out anything in the main folder or any chat's worktree.
2. `flutter pub get` and `flutter build ios --simulator --debug` there.
3. Finds or creates a simulator named **Critters Fresh** (the device type given, default iPhone 17, latest iOS runtime), shuts it down and **erases** it, boots it, opens Simulator on it, installs `Runner.app` and launches `com.byrnegr.littleCrittersV2`.

On a just-erased device the first launch shows only the buttons for about ten seconds while Metal compiles the shaders; wait before judging the jar blank.

Other simulators (and any save on them) are untouched. The last line prints `UDID=...`; pass it as `device` to the iOS Simulator tool to attach the live panel or take screenshots.

After it finishes, tell the user which commit is running (the script prints it) and attach the simulator panel if they want to watch.
