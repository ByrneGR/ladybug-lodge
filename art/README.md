# Art

Cozy pixel art on one shared palette.

- `source/`: painted originals (not bundled). `ladybug_reference.webp` is the ladybug's generated concept art, a reference for drawing its sprite, never used directly. `terrarium_sunset.webp` is the background, drawn on a loose ~5.8 px grid.
- `pipeline/`: scripts that turn sources into game assets. Rerun them rather than editing their outputs.
  - `build_background.py` snaps the background to its true 176 × 264 pixel grid (`assets/images/terrarium.png`), picks the 48 background colors, adds the sprite-only cream, blush, coral, shell and chitin ramps (`CREAM`, `BLUSH`, `CORAL`, `SHELL`, `CHITIN`) and the town's outline color (`INK`) to make the 67-color palette (`palette/palette.json`, `palette/palette.png`, `lib/art/palette.dart`), moves the window to be centered over the jar (`center_window`), snaps the window's town again at its own grid offset and darkens its roof outlines so it stays legible (`resnap_town`, `darken_town`) and draws the room around the jar (`assets/images/room.png`). `--check` verifies every asset pixel is a palette color.
  - `lock_palette.py in.png out.png` snaps any new sprite to the palette.
  - `build_plants.py` writes each plant stage's sprite, normal, occlusion and haze maps under `assets/images/plants/`, draws the soil patch planted plants stand in (`soil_patch`, from data), and the sprite light ramps (`assets/images/sprite_ramps.png`); see its docstring. Rerun it after a plant changes and after `build_lighting.py`.
  - `build_critters.py` writes each critter's sprite, normal, occlusion and haze maps under `assets/images/critters/` from its hand-drawn source; see its docstring. Rerun it after a critter changes.
- `palette/`: the palette, by family (wood, stone, moss, glow, rose, dusk, cream, ink, blush, coral, shell, chitin), darkest first. Cream, blush, coral, shell and chitin are for sprites only, and ink only for the town's roof outlines: the background is never locked to them, and no background color steps into them when lit (only the sprite ramps step rose into blush, and coral into rose).

Setup: `python3 -m venv .venv && .venv/bin/pip install -r art/pipeline/requirements.txt`.

- `build_lighting.py` writes what the light shader needs: the art's normal map (`assets/images/terrarium_normal.png`), its contact shadows and ambient occlusion (`assets/images/terrarium_occlusion.png`: light-ramp steps darker where the hills, rocks and pebbles meet the ground, from the outlines in `terrarium_map.dart`), its depth map for the haze over the far hills (`assets/images/terrarium_depth.png`: 0 at the front hills to 1 at the furthest back, from each hill's and rock's `baseY` and the paths' rows) and the palette's light ramps (`assets/images/light_ramps.png`: each color stepped lighter and darker along palette colors of the same hue). `--preview <dir>` writes before/after images (before is without the newest layer, the haze) and the maps, using `light_model.py`, which mirrors the shader. Rerun it after `build_background.py`.

Light rays, dust and glass shine are not in the art: the game draws them as animated layers. The sun, rim, town and beam light on the art, its contact shadows and the haze over the far hills come from the light shader (`shaders/light.frag`), which steps colors along the light ramps.
