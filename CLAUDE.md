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

- `art/`: sources and the pipeline (see `art/README.md`). `art/pipeline/build_lighting.py` writes the art's normal map (`terrarium_normal.png`: R and G the facing, B how much light changes it; hills and rocks are domes inside the occluder outlines it reads from `terrarium_map.dart`), its occlusion map (`terrarium_occlusion.png`: contact shadows, how many light-ramp steps darker each pixel is where the ground meets a hill or rock above it, along each hill's and rock's foot, and in the gaps between pebbles; built from those outlines and the pebbles it finds, never from the colors), its depth map (`terrarium_depth.png`: how far back each ground pixel is, 0 at the front hills to 1 at the furthest back, for the haze; every moss pixel of a hill and every rock pixel is as far back as its `Occluder.baseY`, the paths and loose moss as their own row, mapped between `DEPTH_FRONT` and `DEPTH_BACK`; the wall, soil and pebbles get none) and the palette's light ramps; `--preview <dir>` writes before/after images. Rerun it after `build_background.py` or after moving an occluder. `art/pipeline/build_background.py` snaps the painted background to its 176 × 264 grid, picks the palette, moves the window left by `WINDOW_SHIFT` so it's centered over the jar like the jar is on screen (the glass outline stays put), and draws the room around the jar. Keep `TerrariumArt.windowPanes` and `townWindows` in step with the moved window. Rerun it rather than editing `assets/images/terrarium.png`, `room.png` or `lib/art/palette.dart`. `lock_palette.py` snaps new sprites to the palette.
- `lib/art/palette.dart` (generated): the 48 colors by family (wood, stone, moss, glow, rose, dusk), darkest first. Use these for every sprite and effect.
- `lib/art/terrarium_art.dart`: the background's geometry in art pixels: size, the room and where the art sits in it, the glass outline, window panes, lit town windows, the ground band. Keep in step with the pipeline.
- `lib/scene/pixel_fit.dart`: `PixelFit`, the whole-number physical-pixel scale and pixel-aligned origin. The scale fits the jar's core (`TerrariumArt.core`: every planting spot) to the screen's width, so on a phone the jar's sides run a little off-screen (8x on an iPhone 17); a sideways drag slides to them (`TerrariumGame.dragBy`) by whole physical pixels, and on release the view eases back so the jar rests centered (`releaseDrag`, `returnRate`; at once with Reduce Motion). The room fills above and below.
- `lib/scene/terrarium_game.dart`: the Flame scene. World coordinates are art pixels (art top-left is 0, 0). Draw order is `Depth` in `lib/scene/depth.dart`: room, art, the depth-sorted ground band, then light, dust and glass.
- `lib/scene/depth.dart`: `Depth.of(footY)` and `DepthSorted`. Anything standing on the ground (hill fronts now; plants and critters later) sorts by the row its foot is on: lower draws in front.
- `lib/scene/occluders.dart`: hill fronts and rocks cut from the art at load (`OccluderCut`: only moss pixels for hills, everything for rocks), drawn in the depth band so critters can walk behind hills.
- `lib/scene/lighting.dart`: `TimeOfDay` and `Lighting` presets (sunset is the one shown; sunrise and night are drafts) and `LightingClock`, which eases between them. Light layers read `game.lighting`; never hard-code their colors.
- **The light shader** (`shaders/light.frag`) lights anything with a normal map: the jar's art now, plants and critters later. `SceneLight` (`lib/scene/scene_light.dart`, `Lighting.scene`) is the rig: a warm sun from the upper left, the dusk sky as ambient, a warm rim on edges turned up toward the window, each lit town window (`TerrariumArt.townWindows`) as a small fill, and the sunbeams (`LightBeams.lights`) as light that falls on surfaces facing up toward them, drifting and pulsing with the beams drawn in the air. The art already has painted shading, so light is relative to what a flat surface in the jar's middle gets at sunset (`SceneLight.neutral`), and it doesn't scale colors: it steps each palette color up or down its light ramp (`light_ramps.png`), then tints it with the light's color, so lit pixels stay on the palette. The occlusion map's steps (times `SceneLight.shadeSteps`, which matches the pipeline's `SHADE_MAX`) are subtracted from the light's own before the ramp is read, whatever the surface's response, so contact shadows stay on the palette too. Keep them soft: about two steps at a seam, fading over a few pixels. **Aerial perspective** (depth haze) reads the depth map: far pixels step up their ramps (`hazeLift`, plus `hazeFlatten` more per unit darker than `SceneLight.hazePivot`, so far colors flatten together), the light's and the contact shadows' steps shrink by `hazeSoften`, and the light's tint gives way to the haze's (`hazeColor`, by `hazeTint`). The moss ramp only gets yellower as it steps lighter, so the cool shift comes from the tint. It's per time of day in `SceneLight` (sunset a cool blue dusk air, sunrise a paler mist, night bluer and hardly lighter); keep it gentle (the back hills still look like moss) and leave the front hills (depth 0) exactly as they were. `LitArt` (`lib/scene/lit_art.dart`) lights the art at its own size into an image, only when the light or the beams change (beam brightness is rounded to 1/256; with Reduce Motion the beams hold still, so it's lit once), and draws it crisp; the occluder sprites cut their pixels from that lit image. `SceneLight.relativeAt`, `rampShiftAt`, `hazeStepsAt` and `tintAt` are the shader's math in Dart (a test checks the shader against them); `art/pipeline/light_model.py` is the same in numpy for previews. Keep all three in step with the shader's uniform order (`SceneLight.apply`). Uniform arrays must be `vec4` and last: Impeller pads smaller array elements, which shifts every uniform after them (tests run on Skia and won't catch it). On Metal, Impeller gives each uniform declaration (samplers aside) its own buffer slot and there are only 31: past that the shader fails to build on iOS and the art isn't drawn, so pack new values into `vec4`s (like `uHazeTint` and `uHazeShape`); a test counts them.
- `lib/scene/glow_and_grade.dart`: the camera's post process (`camera.postProcess`). `Grade` is the whole frame's color grade (exposure, warmth and tint, saturation, contrast about a pivot, a lift that tints the shadows) as one color matrix on a layer around the world; `Bloom` draws the world a second time through a bright pass (mostly luminance, a little of each channel, so saturated but dim colors like the pink sky don't glow) and a blur, screened on top inside the grade. Both are in `Lighting` (`grade`, `bloom`) per time of day. No image is made per frame. Keep grades gentle and test them per channel: a grade that pushes one channel turns the sky hot pink while its brightness barely moves.
- `lib/scene/layers/`: the animated light in the air, over the lit art. `SunGlow` (a faint warm haze from the upper left, shade toward the edges, sky tint), `LightBeams` (slanted beams fading in and out, not over the window's sky panes (`skyShare`), which they'd wash out; `intensityAt` for anything that should catch the light), `TownGlow` (flickering lit windows), `DustMotes` (one-pixel specks, bright in beams), `GlassShine` (pixel highlights inside the glass and a glint).
- `lib/world/terrarium_map.dart`: `TerrariumMap`: walk paths (nodes and edges, `route`), planting spots and hill fronts (`Occluder`), as data in art pixels. `sunsetJar` is traced from the background.
- `lib/scene/map_debug.dart`: the debug overlay and `DepthProbe`, shown by `Settings.showMap` (the layers button, debug builds only).
- `lib/save/save_store.dart`: one JSON save under `critters_v2`, in sections. Loading never throws; unknown sections are kept.
- `lib/settings.dart`: `Settings`, saved under the `settings` section.

## Conventions

- **Pixels stay crisp.** Sprites draw with `FilterQuality.none`; anything pixel-art (dust, glass highlights) snaps to whole art pixels. Soft light (glow, beams) may be smooth.
- **Blend modes:** use `screen` to add light and `multiply` for shade. Give every multi-color gradient explicit stops: a `Gradient` that throws mid-render leaves the canvas unbalanced and silently hides every later layer.
- **Data, not art:** paths, spots, hill fronts and light sources are data, so they can move and animate.
- **Reduce Motion** (`MediaQuery.reduceMotionOf`, iOS's Reduce Motion, or `MediaQuery.disableAnimationsOf`, Android's Remove animations; iOS doesn't set the second): the light holds still and the dust doesn't drift.
- User-facing text: short, plain, cozy.

## Git

Commit in small steps; commit and push only when asked.
