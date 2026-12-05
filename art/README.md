# Art

Cozy pixel art on one shared palette.

- `source/`: painted originals (not bundled). `terrarium_sunset.webp` is the background, drawn on a loose ~5.8 px grid.
- `pipeline/`: scripts that turn sources into game assets. Rerun them rather than editing their outputs.
  - `build_background.py` snaps the background to its true 176 × 264 pixel grid (`assets/images/terrarium.png`), picks the 48-color palette (`palette/palette.json`, `palette/palette.png`, `lib/art/palette.dart`), moves the window to be centered over the jar (`center_window`) and draws the room around the jar (`assets/images/room.png`). `--check` verifies every asset pixel is a palette color.
  - `lock_palette.py in.png out.png` snaps any new sprite to the palette.
- `palette/`: the palette, by family (wood, stone, moss, glow, rose, dusk), darkest first.

Setup: `python3 -m venv .venv && .venv/bin/pip install -r art/pipeline/requirements.txt`.

- `build_lighting.py` writes what the light shader needs: the art's normal map (`assets/images/terrarium_normal.png`), its contact shadows and ambient occlusion (`assets/images/terrarium_occlusion.png`: light-ramp steps darker where the hills, rocks and pebbles meet the ground, from the outlines in `terrarium_map.dart`), its depth map for the haze over the far hills (`assets/images/terrarium_depth.png`: 0 at the front hills to 1 at the furthest back, from each hill's and rock's `baseY` and the paths' rows) and the palette's light ramps (`assets/images/light_ramps.png`: each color stepped lighter and darker along palette colors of the same hue). `--preview <dir>` writes before/after images (before is without the newest layer, the haze) and the maps, using `light_model.py`, which mirrors the shader. Rerun it after `build_background.py`.

Light rays, dust and glass shine are not in the art: the game draws them as animated layers. The sun, rim, town and beam light on the art, its contact shadows and the haze over the far hills come from the light shader (`shaders/light.frag`), which steps colors along the light ramps.
