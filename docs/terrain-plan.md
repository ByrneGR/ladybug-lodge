# The Terrain tool

A spin-off of the Paint button: **tap a patch of ground and it turns from moss to sand to pebbles and back to moss.** Today every jar has the same ground under it, and only what's planted on it differs. Terrain gives players a second layer to lay out their jar with: a sandy bed for one plant, a pebble path between two, moss everywhere else.

**Built** (steps 1 to 4, in one go): see **Terrain** in `CLAUDE.md` for where it all lives. As built, the patch map is `terrain/patches.png` (each pixel's plot, the next nearest and whether it takes that one's ground, for the dither), the swap is the game's own scattered dither (`_swap`) rather than the window's `Dissolve`, and there's no debug button. Later (2026-12-20) the patches one a plot gave way to **tiles on one grid** (`TerrainTile`, `lib/world/terrain_tiles.dart`): nearest-plot patches came out as diamonds, so no path could be laid straight; now columns run half a plot apart straight down every terrace and rows match its rows of plots, each plot's foot in the middle of a tile, and saves key the ground by tile id.

It starts small, as agreed: three terrains (**Moss**, **Sand**, **Pebbles**), one tool, and the same toast as Paint. What each terrain might *do* (sand that keeps rake lines, footprints, the ball rolling differently) is in "Later" at the end.

## The loop

1. **Take the tool out.** A new button on the tool bar, Terrain (`JarTool.terrain`), right after Paint. Its button lights up like any tool's, and the hint says "Tap the ground to change it". Tap it again, or Done, to put it away.
2. **Tap the ground.** The tap picks the patch of ground under the finger (see **Patches** below). A tap on a plant or a thing picks the patch it stands on, so a planted plot can be changed too.
3. **It turns to the next terrain**, in order: Moss → Sand → Pebbles → Moss. The patch swaps over in a quick dither, a coarse pixel at a time (the window days' `Dissolve`, about 0.3 s), with a little puff of specks in the new terrain's colors and a light haptic. Critters nearby turn to look (`Wander.notice`). With Reduce Motion it just changes.
4. **A toast names it**, the same brown `ColorToast` Paint shows, popping in at the top: "Sand", "Pebbles", "Moss". Each tap gets a fresh one.
5. **It's saved at once**, like a painted plant.

It costs nothing, pays nothing and changes nothing for plants or bugs in this first pass. It's purely how the jar looks.

## Patches

Plot patches are small staggered ovals, so changing only those would make polka dots, not landscapes. Instead, **all the moss is split into patches, one for each plot**: every moss pixel belongs to the nearest plot on its own terrace. So the patches tile the moss edge to edge, the lanes between rows included, and a run of sand plots joins up into one sandy bed.

- **Terraces stay apart.** A patch never crosses a pebble wall, so every terrace is changed on its own.
- **Walls, stairs' stones, the rim and the room are never terrain.** Only moss is.
- **Edges are dithered.** Where two patches with different terrains meet, the border is a few pixels of 4 × 4 ordered dither (as the light pools' edges are), so it reads as pixel art, not a seam. Two neighbors with the same terrain have no border at all.
- **Closed terraces.** Like planting, a closed terrace's patches can't be changed yet ("Opens at Caretaker level 3"; `MossBed.whyNot`'s rule).

The patch map is built by the pipeline (below), not worked out at runtime, so it's data that can be checked and previewed.

## Art

| Piece | What | Notes |
|---|---|---|
| **Sand** | A warm, pale sand over the whole moss area, with soft ripples | From colors the art already has (the wall's tans and the old straw), so it needs no new palette room. Its normals give it a gentle ripple, so the light catches it. |
| **Pebbles** | Small rounded pebbles packed over the whole moss area | The planter's pebble walls' stone colors. Each pebble is a little dome in the normal map with a contact shadow at its foot in the occlusion map, as the walls are. |
| **Moss** | The art as it is | Nothing new. |
| **Specks** | The puff as a patch changes | A few coarse pixels of the new terrain's colors, like `SeekPuff`'s moss specks. |
| **The icon** | `tool_terrain.png` | Drawn from data in `art/source/draw_icons.py` on its 20 × 20 canvas, like the other tools: a little round swatch split three ways, moss, sand and pebbles. |

The palette has 248 of its 256 colors used, so the starters stay on colors already in it. That's part of why these three were picked.

## Code

1. **Terrain kinds** (`assets/content/terrains/<id>.json`, `TerrainKind`, `ContentRegistry.terrains`): each terrain's `name` (what the toast says) and its place in the cycle (`order`). Moss is a manifest too, marked as the art's own ground (`"base": true`), so the cycle is all data.
2. **The pipeline** (`art/pipeline/build_terrain.py`, run after `build_planter.py --write`):
   - draws each terrain over the whole moss area, as `build_planter.py` draws the moss (`draw_moss`), and writes its albedo, normal and occlusion maps to `assets/images/terrain/<id>*.png`, the art's size, clear outside the moss;
   - writes the patch map, `terrain_patches.png`: each moss pixel's plot (its index in `PLOT_ROWS`) in its red, and how far it is from its patch's edge in its green, which the runtime uses for the dither;
   - `--preview <dir>` writes the patches tinted by plot, and the jar with a few patches swapped.
3. **The garden** (`Garden.terrain`, saved as `terrain` in the save's `garden` section: a map of plot id to terrain id, moss left out). Plot ids are never renamed, so this stays stable. `settled` drops an unknown terrain or a plot that's gone.
4. **Drawing it** (`lib/scene/terrain.dart`): when the terrain changes (and at load), it writes each changed patch's pixels from its terrain's images into the art's albedo, normal and occlusion bytes, dithering where it borders a different one, then the art is relit once. This is the same "redraw the ground only when it changes" step the plants' shadows already use (`footShadowsOver`), never per frame. The depth map doesn't change.
5. **The tool** (`JarTool.terrain`, `TerrariumGame.terrainTap`, the screen's `_terrainTap`): as Paint's `paintTap`: it finds the patch under the tap (`TerrainPatches.at`), steps it on, plays the swap and puff, saves, and returns the new kind for the toast. `ColorToast` is shown as it is for paint (its doc comment widened to say it names a terrain too).
6. **What already reads the moss**:
   - The breeze's rustle steps only `turf` pixels, so sand and pebbles don't rustle. That's right as it is.
   - Grass tufts (`Tuft.place`) don't grow on a patch that isn't moss; changing a patch hides or shows its tufts.
   - The rake still combs and gathers on any ground (`MossEdges` is the whole moss area, whatever's on it). Its flecks and the seek puff take the terrain's colors.
   - Litter, plots, paths and walking are unchanged.
7. **Getting the tool.** It comes up like the other tools (`Settings.toolsShown`, `_revealTools`). For the first pass, it shows once the jar has its first grown plant, so a new player isn't handed it with an empty jar.

## Order

1. **Patches and the pipeline.** The patch map, the sand and pebble images, and the previews. Tune the look and the dither in the previews before any game code. Tests: every moss pixel is in exactly one patch, no patch crosses a wall, and every terrain image is the art's size and on the palette.
2. **Swapping in the jar.** `Garden.terrain`, saving and loading, writing patches into the art and relighting, with a debug button that cycles the patch in the middle. Tests: saving round trips, a bad save settles, and a changed patch is lit like the moss around it.
3. **The tool.** The button and icon, the tap, the toast, the dissolve, the puff, the haptic and critters noticing. Reduce Motion.
4. **Wiring in.** When the tool shows, the tufts, and the rake's and seek puff's specks taking the terrain's colors.

Each step lands on main on its own and is playable.

## Things to decide

- **Free or bought?** Décor is meant to be bought. One option is all three free in this first pass, then later terrains (and maybe sand and pebbles too) sold in the shop's Items and added to the cycle once owned. My guess is free for now, to see if players use it.
- **A milestone?** "Change the ground" could go after Paint. Leave it out until the tool has been played with.
- **Patch size.** One patch per plot may feel too coarse at the back terrace (5 plots) and fine at the front (14). If so, the back terrace's patches could be split.

## Later

- **Sand keeps rake lines.** The rake's furrows (`Rake.furrows`) fluff back up on moss after a few seconds. On sand they could stay, so players rake swirls round their plants like a little zen garden. The rake would need to come out without litter on the moss for this.
- **Footprints.** A bug crossing sand leaves little prints that fade, as a ground mark (`GroundMark`), like its shadow.
- **The ball.** It rolls further on moss than on sand, and bounces a little higher on pebbles.
- **Sowing surprises.** Shiny pebbles turn up more often in pebbles.
- **Plants that love a terrain** ("Ferns love moss"), with just a little sparkle as the reward. Never a penalty.
- **More terrains**, sold in the shop: mulch (the soil patch's browns), then clover with tiny flowers (which would need new greens in the palette).
