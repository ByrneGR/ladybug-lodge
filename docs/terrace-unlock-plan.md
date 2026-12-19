# Opening the terraces

The planter has three terraces and 25 plots, and every one is open from the first minute. This plan opens them one at a time: **the front terrace first**, then the middle and then the back as the caretaker levels up. Levels unlock nothing today, so this gives them a job you can see in the jar, gives a new player fewer places to choose from, and makes the planter feel like a home that grows with you.

Only building is locked. Bugs walk, fly, rest and visit on every terrace from the start. The whole planter is their home, and flying needs the open air over the back. Locking the paths would make the jar feel small.

## First: the level on show

Locks only feel fair if you can see them coming, so the caretaker level is on screen all the time first (built: `LevelBadge`, beside the bank). It's a round token with the level number and a gold ring filling toward the next. Tapped, it opens a card with the level and how far to the next. Once terraces open by level, that card also says what's next ("Level 3 opens the middle terrace").

## Built so far

The first pass: the rule, the dashed look of a closed terrace's plots, its tap note, the shop's "More room at Lv 3", the opening wave and note on a level up, and the level card's "Level 3 opens the middle terrace". Not yet: something covering a closed terrace and the ants clearing it.

## The terraces

From `PLOT_ROWS` in `build_planter.py`:

| Terrace | Rows | Plots | Opens |
|---|---|---|---|
| **Front** | r5 to r8 (two of three, two of four) | 14 | from the start |
| **Middle** | r3, r4 | 6 | Caretaker level 3 |
| **Back** | r1, r2 | 4 | Caretaker level 4 |

The levels are a first guess, and they're data, so they can be retuned (below).

## Why front first works with the hiding rules

Taller plants go behind shorter ones (`MossBed.crowding`: a plant in front may hide at most `maxHidden`, 30%, of one behind it). I worried that a front-only start would push players to put ferns in front, then block what they plant behind them later. It doesn't, because the terraces are too far apart:

- The front terrace's back row (r5, y 463) is 87 rows below the middle terrace's front row (r4, y 376).
- The tallest plant, the fern, rises 61 above its foot, so it tops out 26 rows below the middle terrace's plots. It hides nothing up there.

Crowding happens only within a terrace, and the front terrace is open from the start, so nothing a player does early is undone by an unlock. A test should keep this true as taller kinds come in: no plant on one terrace may hide more than `maxHidden` of any plant on the terrace behind it.

## When the lock starts to matter

Today a jar can hold 2 fittonias, 2 ferns (`mostOfAKind`) and a trampoline: 5 plots. The front terrace has 14. So with today's content **no player ever hits the lock**, and the milestones (200 exp in all, Caretaker level 6) open everything by the end of the first session anyway.

That's fine for now. What's built now is the rule and its look, plus a reason for the levels, ready for when the shop grows. The lock starts to matter once a jar can hold more than 14 things: more plant kinds, more items, a second bug wanting its own food. Retune the levels then. Two ways to do it, to decide later:

- Keep tying unlocks to **Caretaker levels**, and give levels more sources than milestones (raising bugs, growing plants, the field book).
- Or let a terrace be **bought with dewdrops** once its level is reached. This fits "décor is bought" and gives dewdrops something big to save for.

## How a locked terrace looks

**Not a gray "locked" label.** In a cozy game a plain number makes players ask why they can't plant on moss that's right there. A locked terrace should read as not ready yet. In steps:

1. **First pass (no new art):** while placing anything, the guide shows the front terrace's plots as now. A locked terrace's plots show nothing lit, just a faint dashed outline of the terrace's edge (`PlotLook.locked`, in `PlantingGuide`). A tap there says why in the hint: "Opens at Caretaker level 3". The milestone pill's level line can say what's coming next: "Level 3 opens the middle terrace".
2. **Later, the look:** something to clear on each locked terrace, such as a fallen bough, a few big stones or a heap of old leaves (bought décor never goes there). Drawn from data like the debris, on the terrace's moss, with occluders so bugs walk round it.
3. **Later, the moment:** reaching the level, the carpenter ants come in by the ladder (`LadderTrip`) and clear it, a short build story of its own (Randy rolls the stones off and Chip saws the bough), and then the terrace's plots light up once with a ripple. Until that art exists, the unlock is a moment of its own: the view eases up to the terrace, its plots light up in a wave left to right, critters nearby look, a medium haptic and "The middle terrace is open!".

## The rules

- **`Plot.terrace`** (0 front, 1 middle, 2 back), written by `build_planter.py` from `PLOT_ROWS` into `planter_map.dart`, never by hand.
- **`Terraces`** (`lib/world/terraces.dart`): each terrace's `opensAt` level, `openAt(level)`, `isOpen(terrace, level)`, `nextToOpen`. Constants for now, all in one place.
- **`MossBed.whyNot`** takes the open terraces and says "Opens at Caretaker level 3" for a plot on a closed one. It's checked before the other reasons, so it's the one shown. `canPlace`, `openSpots`, `freePlots` and `findSpot` go through it.
- **Planting, placing a thing and Move** all go through `whyNot`, so all three respect it. Moving a plant onto a closed terrace says why, like any plot it can't go on.
- **Loading never moves anything.** A plant already on a closed terrace stays where it is (`Garden.settled` ignores the lock), and it still grows, is watered and eaten. There are no real players yet (no save compatibility), but tests and old jars plant anywhere, and nothing should jump.
- **`TerrariumGame.plantOn` without `sow`** (tests, the stress test) ignores the lock, as it already ignores `mostOfAKind`.
- **Litter** still drifts onto any terrace. Raking isn't building.
- **Saved:** nothing new. The open terraces come from the milestones' `exp` (`Caretaker.levelOf`), already saved. Whether a terrace's moment has played is `Settings.terracesOpened` (a count), so it plays once, and plays as the jar opens if the level was reached while it was closed.
- **The shop:** a kind with nowhere to go says so ("No room left") as now. If every open plot is taken but a closed terrace has room, it says "No room · Level 3 opens more".

## Tests

- Every plot has a terrace, and the rows map to the terraces as in the table (generated map).
- A new jar's guide lights only the front terrace, and a tap on the middle says why.
- Reaching level 3 opens the middle terrace's plots, and its moment plays once.
- Move won't drop a plant on a closed terrace.
- A saved plant on a closed terrace loads where it was.
- No plant kind on one terrace hides more than `maxHidden` of one on the terrace behind (cross-terrace crowding stays impossible).
- The first-session pacing test still passes: everything the first session asks for fits on the front terrace.

## Open questions

- **The levels.** 3 and 5 are guesses until levels have more sources, or terraces cost dewdrops.
- **Fourteen plots may be too many to start.** If the front terrace still feels like too much choice, open only its front two rows (r7, r8: 7 plots) at first and the rest at level 2. That's a row-level unlock, which the data allows, but it's not obvious from the art. Try the whole terrace first.
- **What covers a locked terrace,** and whether the ants clearing it is worth a build story of its own or a short shared one.
