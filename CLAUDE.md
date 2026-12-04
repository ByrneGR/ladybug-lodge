# Little Critters (v2)

A cozy pixel-art bug nursery for iOS and Android: raise named bugs (ladybug, ant, caterpillar, bee, butterfly) in a glass terrarium. Dewdrops are the only currency; nothing dies and missed visits are never punished. Flutter for screens, Flame for the terrarium, Riverpod for state, `shared_preferences` for saving.

v1 (ByrneGR/little-critters) is a parts bin only: take setup, saving and build config from it, never its art or rules.

## Checks

Run both before every commit; they must pass with no issues. Format with `dart format lib test`. Add or update tests with every change.

```sh
flutter analyze
flutter test
```

## Running it

`flutter build ios --simulator --debug`, then launch `build/ios/iphonesimulator/Runner.app`. Bundle ids are `com.byrnegr.littleCrittersV2` (iOS) and `com.byrnegr.little_critters_v2` (Android), so v2 installs beside v1.

## Where things live

- `art/`: sources and the pipeline (see `art/README.md`). `art/pipeline/build_background.py` snaps the painted background to its 176 × 264 grid, picks the palette, moves the window left by `WINDOW_SHIFT` so it's centered over the jar like the jar is on screen (the glass outline stays put), and draws the room around the jar. Keep `TerrariumArt.windowPanes` and `townWindows` in step with the moved window. Rerun it rather than editing `assets/images/terrarium.png`, `room.png` or `lib/art/palette.dart`. `lock_palette.py` snaps new sprites to the palette.
- `lib/art/palette.dart` (generated): the 48 colors by family (wood, stone, moss, glow, rose, dusk), darkest first. Use these for every sprite and effect.
- `lib/art/terrarium_art.dart`: the background's geometry in art pixels: size, the room and where the art sits in it, the glass outline, window panes, lit town windows, the ground band. Keep in step with the pipeline.
- `lib/scene/pixel_fit.dart`: `PixelFit`, the whole-number physical-pixel scale and pixel-aligned origin. The scale fits the jar's core (`TerrariumArt.core`: every planting spot) to the screen's width, so on a phone the jar's sides run a little off-screen (8x on an iPhone 17); a sideways drag slides to them (`TerrariumGame.dragBy`) by whole physical pixels, and on release the view eases back so the jar rests centered (`releaseDrag`, `returnRate`; at once with Reduce Motion). The room fills above and below.
- `lib/scene/terrarium_game.dart`: the Flame scene. World coordinates are art pixels (art top-left is 0, 0). Draw order is `Depth` in `lib/scene/depth.dart`: room, art, the depth-sorted ground band, then light, dust and glass.
- `lib/scene/depth.dart`: `Depth.of(footY)` and `DepthSorted`. Anything standing on the ground (hill fronts now; plants and critters later) sorts by the row its foot is on: lower draws in front.
- `lib/scene/occluders.dart`: hill fronts and rocks cut from the art at load (`OccluderCut`: only moss pixels for hills, everything for rocks), drawn in the depth band so critters can walk behind hills.
- `lib/scene/lighting.dart`: `TimeOfDay` and `Lighting` presets (sunset is the one shown; sunrise and night are drafts) and `LightingClock`, which eases between them. Light layers read `game.lighting`; never hard-code their colors.
- `lib/scene/layers/`: the animated light. `SunGlow` (warm wash from the upper left, shade toward the edges, sky tint), `LightBeams` (slanted beams fading in and out; `intensityAt` for anything that should catch the light), `TownGlow` (flickering lit windows), `DustMotes` (one-pixel specks, bright in beams), `GlassShine` (pixel highlights inside the glass and a glint).
- `lib/world/terrarium_map.dart`: `TerrariumMap`: walk paths (nodes and edges, `route`), planting spots and hill fronts (`Occluder`), as data in art pixels. `sunsetJar` is traced from the background.
- `lib/scene/map_debug.dart`: the debug overlay and `DepthProbe`, shown by `Settings.showMap` (the layers button, debug builds only).
- `lib/save/save_store.dart`: one JSON save under `critters_v2`, in sections. Loading never throws; unknown sections are kept.
- `lib/settings.dart`: `Settings`, saved under the `settings` section.

## Conventions

- **Pixels stay crisp.** Sprites draw with `FilterQuality.none`; anything pixel-art (dust, glass highlights) snaps to whole art pixels. Soft light (glow, beams) may be smooth.
- **Blend modes:** use `screen` to add light and `multiply` for shade. Give every multi-color gradient explicit stops: a `Gradient` that throws mid-render leaves the canvas unbalanced and silently hides every later layer.
- **Data, not art:** paths, spots, hill fronts and light sources are data, so they can move and animate.
- **Reduce Motion** (`MediaQuery.disableAnimationsOf`): the light holds still and the dust doesn't drift.
- User-facing text: short, plain, cozy.

## Git

Commit in small steps; commit and push only when asked.
