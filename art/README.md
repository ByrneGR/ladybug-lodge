# Art

Cozy pixel art on one shared palette.

- `source/`: painted originals (not bundled). `ladybug_cute_reference.webp` is the ladybug's latest mockup, the one it's drawn after (big low eyes with white sparkles and a rosy glow, a glossy plum hood, a bright shell with big maroon spots), `ladybug_jrpg_reference.webp` the one before it (a 16-bit JRPG restyle: a rounder hood wider than its shell, a rosy shine, hard shading bands), `ladybug_upright_reference.webp` the one before that (`ladybug_reference.webp` the earlier one, on all fours), a reference for drawing its sprite, never used directly. `draw_ladybug.py` draws the ladybug's sheet (`ladybug.png`) and its parts sheet (`ladybug_parts.png`), traced from `ladybug_cute_reference.webp` at its own resolution, its pixels coarse (two of the game's): edit it and rerun it rather than editing those. `lodge/` holds the Ladybug Lodge's pieces (see its README).
- `pipeline/`: scripts that turn sources into game assets. Rerun them rather than editing their outputs.
  - `build_lodge.py` builds the background, the Ladybug Lodge, from `source/lodge/` into `assets/images/terrarium.png` (352 × 743) and `room.png`, splits the window's clouds from its sky (`terrarium_clouds.png`, `terrarium_sky.png`), writes the palette (`palette/palette.json`, `palette/palette.png`, `lib/art/palette.dart`: the sprite families first, then the lodge's), the light ramps (`light_ramps.png`), the normal, occlusion and depth maps (`terrarium_normal.png`, `terrarium_occlusion.png`, `terrarium_depth.png`) and the map (`lib/world/lodge_map.dart`); see its docstring. `--preview <dir>` writes previews.
  - `build_water.py` draws the waterfall's moving water from the built art into `assets/images/water_frames.png` (frames of the water alone, its pixels stepped along its own blues: streaks down the falls, churning foam, rings on the pond); see its docstring. Rerun it after `build_lodge.py`.
  - `lighting.py` is what the scripts share: the palette, the light ramps, the maps' formats and the depth's constants. `light_model.py` mirrors the light shader in numpy for previews.
  - `build_icons.py` snaps the buttons' painted icons (the watering can, `source/watering_can.png`) to their pixel grid and the palette, into `assets/images/icons/`.
  - `build_bible.py` writes the design bible's pictures (`docs/design-bible/`: the map, the ladybug and the mushroom) from the game's assets.
  - `lock_palette.py in.png out.png` snaps any new sprite to the palette.
  - `build_plants.py` writes each plant stage's sprite, normal, occlusion and haze maps under `assets/images/plants/`, draws the soil patch planted plants stand in (`soil_patch`, from data), and the sprite light ramps (`assets/images/sprite_ramps.png`); see its docstring. Rerun it after a plant changes and after `build_lodge.py`.
  - `build_critters.py` writes each critter's sprite, normal, occlusion and haze maps under `assets/images/critters/` from its hand-drawn source; see its docstring. A source drawn at coarse pixels (half its manifest's size, like the ladybug's) is doubled, nearest neighbour, maps and all, so every sheet ships at the game's pixel. Rerun it after a critter changes.
- `palette/`: the palette, by family (wood, stone, moss, glow, rose, dusk, cream, ink, blush, coral, shell, chitin), darkest first. Cream, ink, blush, coral, shell and chitin are for sprites only: the background is never locked to them, and no background color steps into them when lit (only the sprite ramps step rose into blush, and coral into rose).

Setup: `python3 -m venv .venv && .venv/bin/pip install -r art/pipeline/requirements.txt`.


Light rays and dust are not in the art: the game draws them as animated layers. The sun, rim and beam light on the art, its contact shadows and the haze toward the back come from the light shader (`shaders/light.frag`), which steps colors along the light ramps.
