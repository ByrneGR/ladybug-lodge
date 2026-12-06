# Study: the jar's background at fine pixels

`build_fine.py` runs `build_background.py`'s steps at 352 × 528 (two fine pixels to an art pixel each way) from the same two paintings, locked to the same 67-color palette (read from `art/palette/palette.json`, never picked again; 0 colors off it). It also runs `build_lighting.py`'s normal, occlusion and depth maps at 2x from `terrarium_map.dart`'s occluders ×2, and lights both versions with `light_model.py`. It writes only to `out/`. Nothing in `assets/`, `lib/` or the pipeline changed.

```sh
.venv/bin/python art/studies/background_fine/build_fine.py           # about 2 minutes
.venv/bin/python art/studies/background_fine/build_fine.py --hybrid  # the middle-path image, after that
```

## The images (`out/`)

Every comparison puts current on the left and fine on the right, at the same size on screen.

- `compare_lit_jar.png`: the whole jar, lit. `compare_lit_room.png`: in its room. `compare_painted_*`: the same views, unlit.
- `compare_lit_town.png`, `compare_lit_moss.png`, `compare_lit_frame.png`, `compare_lit_glass_soil.png`, `compare_lit_clouds.png`: close-ups.
- `compare_bed_with_critters.png`: the center bed with `ladybug_fresh` and a grown mushroom on its soil patch (bed2). Both are at their real fine size and lit where they stand.
- `compare_lit_jar_middle_path.png`: the window as it is now (doubled), and the floor and glass below it fine.
- `town_cleanup_steps.png`: the fine town after a plain snap, then resnapped, then resnapped and darkened.
- `terrarium*.png`: the fine art and its maps, at the game's file names.

## What it looks like

**It mostly still reads as pixel art, but more like a downscaled painting.** The painting really is on a loose ~5.8 px grid, so at 2x much of it is just its own pixels doubled. Where the painting has detail finer than that grid, though, it now comes through.

- **Moss: better.** The tufts get finer and the hill silhouettes smoother. On the bed the moss now has the same grain as the ladybug and the mushroom, so they look like they belong there and not pasted on. This is the strongest case for going fine.
- **Soil, roots, pebbles, glass: better.** The roots become thin branching lines instead of blocky veins, and the pebbles come out rounder. The glass outline is a clean one-pixel line.
- **Rocks: about the same,** a little softer and more painterly.
- **Town: a wash.** The steeple survives the snap, spire and all, so the hand-drawn steeple isn't needed. The houses are mostly the same blocks, softer, with a few light fringe pixels where the painting's edges were anti-aliased, and some stray dark specks in the trees.
- **Clouds: about the same,** with slightly smoother edges.
- **Window frame and wall: a little worse.** The wood grain turns into fine speckle, which is noise from the painting's texture, not pixel-art grain. The frame's bevels do get crisper.

## The cleanup at 2x

- **The town's grid offset** had to be fitted again. `TOWN_GRID_OFFSET` is a phase in source pixels, so it doesn't scale. At 2x the best fit is (1.8, 1.7), not ×2 and not 0; at 1x my fit gives (3.5, 1.4), near the pipeline's (2.84, 1.59). The resnap helps less than it did at 1x, because the plain fine snap already keeps the roof lines and the steeple.
- **`darken_town`** works, but at 2x the roofs are two fine pixels thick and it inks only the top one. That leaves a thin ink line, plus scattered dark dots in the lower houses. Its rule would want rethinking (for example, ink only runs of two or more), or just `TOWN_DARKEN` alone.
- **`draw_steeple`** isn't needed: the snap keeps the spire.
- **The window geometry isn't exactly ×2.** The right panes' frame starts one fine pixel early (the right edge sits at 319, not 320). The crossbar casts a one-fine-pixel `rose0` shadow on row 114 that the 1x snap blurred away. That shadow broke the cloud split until I started the lower cloud band a fine row down (115). So `PANES`, `CLOUD_BANDS` and `TerrariumArt.windowPanes` need measuring again in fine pixels, and some edges land on half art pixels.
- **`FLOOR_SCALE` and `FLOOR_OFFSET` don't change.** They're in the paintings' own pixels.
- **The room is the 1x room doubled.** Its planks come from random runs in art pixels, so a fine room would be a small redraw.
- **The snap is about 4x slower** (about 2 minutes for the whole study), which is fine for a pipeline.

## What shipping it would take

The plan: geometry stays in art pixels, and the background gets `density: 2` the way sprites have. The map, plots, paths, occluder outlines and hit boxes don't change. Here is each piece that reads the art's pixel grid, what it needs, and a rough size (S is under half a day, M about a day):

| Piece | What it needs | Size |
|---|---|---|
| Pipeline (`build_background.py`, `build_lighting.py`) | A `DENSITY` constant through both (this study's overrides, made real). Re-measure the panes and cloud bands, refit the town offset, rework `darken_town`, drop `draw_steeple`, redraw the room at 2x. In `build_lighting`, scale the hard-coded blur, bump gain and pebble opening. | M+ |
| Shader / `LightPass` | The non-batch path takes `p = uFrame.zw + pixel + 0.5`, one image pixel per art pixel. It needs a density, for example from `uSheet.z` when not batching, as sprites already do, and `SceneLight`'s Dart mirror and its test to match. | S |
| `LitArt` | Light the art at 352 × 528 and draw it at art size (half scale, crisp). The critter-shadow composite draws into a 2x occlusion image (scale its canvas). | S |
| Occluder cuts (`OccluderCut`) | Cut fine pixels: the inside test at `(x + 0.5) / 2` and so on, drawn at half size. The outlines don't change. | S |
| `footShadowsOver` | Its byte loops write a 2x occlusion map. `FootShadow.scaled` already exists for patches, so the ovals get finer for free. | S |
| `groundFacing` | Read the 2x normal map at `(x·2, y·2)`, averaging over a 2x window. | S |
| Clouds | Fine images drawn at half scale. The drift and wrap math stays in art pixels, and so do the `dstIn` sky masks. | S |
| Haze shimmer | Twice as many rows, each with its own phase, so the ripple gets finer. | S |
| Birds, smoke | They're drawn as art-pixel squares, so against a fine sky they'd be the only coarse things. Redraw the bird frames and puffs in fine pixels. | S–M |
| Town glow, `townWindows`, `chimneys`, steeple light | The fine town sits at a different sub-pixel place (a different offset), so the windows and chimneys have to be traced again, some at half art pixels. | M |
| `TerrariumArt` | `windowPanes`, `cloudBands` and `hazeShimmer` at half art pixels where the fine edges fall, plus the pipeline-sync tests. | S |
| `PixelFit` | **A real decision.** The scale is whole physical pixels per art pixel, so a fine pixel is a whole number only when the scale is even. iPhone 17 is 8 (4 px fine pixels), but a 1080-wide Android is 7 (3.5) and an SE is 5 (2.5). Fine sprites already have this problem. Either fit in fine pixels (`floor(physW / 296)`, which makes the jar smaller on those phones) or accept uneven fine pixels. | S to code, a product call |
| Glass shine, dust motes, planting guide ovals | Optional: snap them to fine pixels too, so everything matches. | S |

**Total: about 4 to 6 days** for all of it. Most of that is the pipeline and tracing the town again.

**Performance.** The number of offscreen renders per frame doesn't change (still 3 to 5, `docs/spike/baseline.md`); only the art's own renders get bigger. The art's light pass goes from 46k to 186k fragments each time it relights, which is nearly every frame while the beams drift. The critter-shadow composite goes the same way when critters move. For comparison, the screen is 3.2M physical pixels on an iPhone 17, and the bloom already draws the whole world twice. So the extra 140k fragments is roughly 4% of one screen's fill, through the heavier light shader. The art's images in memory (albedo, index, normal, occlusion, depth, the lit image, the composed occlusion, clouds, sky, haze) grow from about 1.9 MB to 7.4 MB. The CPU byte loops (`footShadowsOver`, `groundFacing`, the palette index at load) are 4x, but they run only at load or when something grows or is planted. I didn't run `tools/bench.sh`, because it measures the game and the game doesn't load a fine background yet. Bench it once the light pass takes a density, on the phone if possible.

## Recommendation

**Take the middle path: make the floor fine, and keep the window as it is.**

Everything that lives in the jar stands on the floor, and the floor is where 2x clearly helps: the moss, the roots, the pebbles and the glass. The window is distant scenery and furniture, and at 2x it gains nothing (the town and clouds) or gets noisier (the frame's grain).

The background would be one 2x image, its window part the current art doubled (`compare_lit_jar_middle_path.png`). So the window's layers and data stay exactly as they are: clouds, haze, birds, smoke, town glow, `windowPanes`, `townWindows` and `chimneys`, and `resnap_town` and `darken_town` at 1x. That drops the M-sized town re-trace and most of the window rows above. What's left is the pipeline's floor at 2x, the light pass's density, `LitArt`, the occluder cuts, the foot shadows, `groundFacing` and the `PixelFit` decision: **about 2 to 3 days**.

The one visible seam is the glass outline, which is coarse above `WINDOW_BOTTOM` and fine below it. It's hard to see at phone size, and the pipeline could draw the outline fine all the way round to remove it.

## Step 1: the foundation (done on this branch)

The game now reads the art's density from its width (`TerrariumArt.densityOf`), and the shader, `LightPass`, `LitArt`, the occluder cuts, the foot shadows, `groundFacing` and the critters' shadows work at it. `PixelFit` scales by a multiple of 2, and `build_lighting.py` scales by the art's density. The game ships at density 1 exactly as before: at 1, `build_lighting.py` rewrites the same bytes. With a density-2 jar swapped in (this study's floor, the window doubled, maps from `build_lighting.py --art ... --out ...`), every test passes, and the jar runs lit on the iPhone 17 simulator (`out/sim_density2_iphone17.png`). `build_background.py` gets its density in step 2, with the floor's cleanup.

## Step 2 study: cleaning the floor up (`cleanup_floor.py`)

The 2x snap has 6.7% orphan pixels on the floor (a pixel with no same-colored neighbor up, down or to the side); hand-placed pixel art has well under 2%. `cleanup_floor.py` tries four strengths, each using only palette colors already in the art, and writes each with its maps and lit previews to `cleanup/<level>/`:

- **light:** orphans and specks (one-color clusters under 3 pixels) merge into their surroundings. Orphans: 0%.
- **medium:** also smooths the moss's silhouettes and keeps its 7 most used colors. Not in the comparisons: it posterizes into blotches.
- **strong:** also shades each hill in bands from its smoothed light, gives hill tops a lit rim and feet a darker edge, and redraws the rocks in 4 bands with an outline.
- **tufted:** strong, plus small hand-designed tuft stamps (`TUFTS`) scattered over the bands, colored from the band under them.

`moss8` (#c19a5d) is a tan that the palette's hue rule files under moss. Tufts and rims leave it out, or they turn the moss pink-speckled.

**What it shows** (`cleanup/compare_*.png`, `sim_tufted.png`):

- **Light** is a safe win. It keeps the painting's richness, takes out the fizz, and the critters sit better on it. It's still a painting, though: soft shading, airbrushed rock, streaky wall.
- **Strong** reads most like designed pixel art at phone size: clear hill shapes, crisp rims, and sprites that pop. Close up, though, it's flat cel shading with contour lines, and the moss stops feeling like moss.
- **Tufted** is the best direction. It has the structure of the bands and rims, with texture as deliberate clusters rather than noise. The tufts are generic, though, and the rocks' redraw is crude (a straight dark bottom line, hard bands).
- **None of them is at the reference bar on its own.** The automatic passes get the structure right: bands, rims, clean clusters, no orphans. What's left is drawing:
  - the rocks;
  - the tuft shapes and where they go (by slope and light, not a grid);
  - the band contours where they wobble;
  - the soil patch;
  - the wall streaks, which these passes leave alone.
- **Load time:** at density 2 the debug build took about 20 seconds to show the jar on the simulator. Dart's per-pixel loops (palette index, occluder cuts, map bytes) are 4x. Measure it in a profile build before shipping.

## Step 2: the polished floor (`cleanup_floor.py`, level `polished`)

`polished` is tufted done more deliberately. Rerun only it with `cleanup_floor.py polished`: levels not named reuse the last run.

- **Bands** are a median of each pixel's step on the moss ramp (`POLISH_MEDIAN`, `POLISH_PASSES`), not a blur, and over all the moss at once. A blur per hill outline washed out the painted creases where one hill overlaps the next (the outlines don't follow the paint exactly), so the hills melted together. The median keeps each crease sharp. A 3 × 3 mode filter then takes out slivers. The moss keeps its 6 most used colors plus its 2 darkest, for the creases' depth.
- **Scallops** (`edge_tufts`): along every edge where a lighter band sits over a darker one, bumps of the lighter color (`SCALLOP_W`, `SCALLOP_H`, `SCALLOP_GAP`) hang into the darker, so the edge reads as clumps of moss rather than a contour. This replaces the grid tufts, which were noise.
- **Blades** (`top_blades`): every few pixels along a hill's top, one or two pixels of the next lighter moss stand up against what's behind (wall, dirt or a further hill). It's the biggest single gain at phone size: the hills get a grassy, drawn silhouette.
- **The fringe** where the front moss hangs over the soil is kept ragged (`FRINGE`): smoothing it lost the best-drawn edge in the painting.
- **Soil:** the roots and pebbles are left as `light` leaves them. Speck merging was breaking the roots.
- **Rocks** (`polish_rocks`) are shaded as domes from their outlines, lit from the sun's side, in 4 of their own colors. They get a dark outline on the shadow side and foot, a lit edge toward the sun and a small highlight. The rock's painted lit top runs past its outline, so `materials` now takes in nearby pixels in the rock's own colors; before, the moss swallowed it.
- **Wall** (`comb_wall`): its streaks are smoothed along each row and snapped to its 4 most used colors, giving clean runs instead of brush marks.

**Where it stands** (`cleanup/compare_*.png`, `sim_polished.png`): it's the best of the levels, with clear hills, real depth in the creases, grassy tops and intact roots. What's still drawing rather than code:

- **The front rock** has a straight dark line along its foot, where its outline's flat bottom is. It wants a hand-drawn rock.
- **The scallops** are evenly sized in places and read as a comb close up. A few hand-placed clumps on the big front hills would lift them.
- **The plants' soil patch** is a dark puddle. That's the 1x `soil_patch` sprite (`build_plants.py`), not the floor. It wants its own fine redraw, with the fine critters and plants.

**To ship it**, `build_background.py` gets a `DENSITY` and runs these passes after the snap (moved into the pipeline, as data and functions in the style of `build_lighting.py`). Then the hand-polish round goes over the output as an edited source rather than in code. Load time still needs measuring in a profile build.

## In the pipeline

`polished` now ships: `build_background.py` has `DENSITY = 2`, and its `fine_floor` snaps the floor painting at the fine grid where it shows (`floor_mask`) and redraws it with `art/pipeline/floor_polish.py`, the polished passes moved over as they are here. Everything else in `terrarium.png` is the art-pixel art doubled, including the glass outline and the shelf, so the outline has no seam. The clouds, sky, haze, room and palette came out byte-identical. `cleanup_floor.py` stays as the study's record; tune the floor in `floor_polish.py` from now on.

**Rocks, second pass** (`floor_polish.rocks`): shaded from a distance transform, they came out in straight facets, like slabs. Now each is an ellipsoid as wide as the rock (`ROCK_DEPTH`, `ROCK_ROUND`), so its bands are crescents, lit from the upper left like the pebbles. The streaky dirt under it is one clean oval cast shadow, tucked toward its shaded side (`ROCK_SHADOW_*`). The band-edge clumps skip `SCALLOP_SKIP` of their spots, so they read less like a comb.

**Load time and frame rate** (macOS profile build, `docs/spike/tools/bench.sh <dir> 0`, the plain jar):

| Art | Load (ms), per run | fps, first clean run |
|---|---|---|
| density 1 (the art before) | 129, 195, 81 | 94–104 |
| density 2 (fine floor) | 97, 151, 133 | 100–118 |

The two are the same within the noise: load is about a tenth of a second either way. Later runs of both dropped to 20–80 fps while the Mac was busy with other work, so only the first runs are compared. The 20 seconds seen in the simulator was the debug build's unoptimized Dart, not the shipped cost. A phone is still worth checking, as the baseline notes say.
