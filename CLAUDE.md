# Little Critters (v2)

A cozy pixel-art bug nursery for iOS and Android: raise named bugs (ladybug, ant, caterpillar, bee, butterfly) in a glass terrarium. Dewdrops are the currency; bugs grow by eating the plants their kind loves (**The food loop**), and nectar and hand-feeding are shelved for now; nothing dies and missed visits are never punished. Flutter for screens, Flame for the terrarium, Riverpod for state, `shared_preferences` for saving.

v1 (ByrneGR/little-critters) is a parts bin only: take setup, saving and build config from it, never its art or rules (watering is the exception, by choice: plants grow only while their soil is wet, as in v1).

## Checks

Run both before every commit; they must pass with no issues. Format with `dart format lib test`. Add or update tests with every change.

Keep the run quick (about 20 seconds): test what matters to the player and what's easy to break, not every tuning constant or animation beat. Tests skip the scene's per-frame relight (`TerrariumGame.relightEachFrame`, off in `test/flutter_test_config.dart`), which is most of a frame's cost; a file whose tests check the light calls `lightEveryFrame()` at the top of `main`. Sweeps sample (a spread of node pairs, not every one).

```sh
flutter analyze
dart tool/test.dart
```

`dart tool/test.dart` runs every test file bundled into a dozen (`flutter test` compiles each file on its own, which is most of its wait), about twice as fast; `flutter test test/<file>_test.dart` still runs one. In a bundle a file's `main` runs beside the others', so flip test switches only through `test/flutter_test_config.dart` (`lightEveryFrame`, `unshelveNectar`, which it puts back per file) or in `setUp`, never another global as `main` runs.

## Running it

`flutter build ios --simulator --debug`, then launch `build/ios/iphonesimulator/Runner.app`. Bundle ids are `com.byrnegr.littleCrittersV2` (iOS) and `com.byrnegr.little_critters_v2` (Android), so v2 installs beside v1.

## Where things live

How each feature works, where its code is and what tunes it is written up by topic in `docs/features/`. Before changing a feature, read its doc; when a change alters how something works, update that doc in the same commit (a new feature gets a section in the doc it fits, or a new doc listed here). Keep this file to the rules and this index, so every chat starts light.

The heart of it: `lib/scene/terrarium_game.dart` (the Flame scene, `TerrariumGame`, and most of the jar's rules in play), `lib/terrarium_screen.dart` (the screen round it: tool bar, cards, the shop), `lib/world/` (the rules, as plain Dart), `assets/content/` (every kind as a manifest), `art/` (sources and the pipeline; `art/pipeline/build_all.py` rebuilds or `--check`s it all).

- [`docs/features/art-pipeline.md`](docs/features/art-pipeline.md): How the art is made: the design bible, the pipeline scripts and what they write, the palette, the background's geometry and the one pixel size. Covers `docs/design-bible/`, `art/`, `art/pipeline/build_critters.py`, `art/pipeline/build_icons.py`, `lib/art/palette.dart`, `lib/art/terrarium_art.dart`, **One pixel size everywhere.**.
- [`docs/features/opening.md`](docs/features/opening.md): The opening cutscene's mockup and the game's first pass of it. Covers `docs/opening-cinematic/`, **The opening**.
- [`docs/features/scene.md`](docs/features/scene.md): How the jar is drawn: the Flame scene, depth sorting, pixel fit, the light shader, the post process, the light in the air, the room's bulbs at night, the breeze, grass and fluff, the room's cat and teacup, the map, debug tools. Covers `lib/scene/pixel_fit.dart`, `lib/scene/terrarium_game.dart`, `lib/scene/depth.dart`, `lib/scene/occluders.dart`, `lib/scene/lighting.dart`, **The room's bulbs**, **The light shader**, `lib/scene/glow_and_grade.dart`, `lib/scene/layers/`, `lib/scene/breeze.dart`, **Foreground motion**, **The room cat**, **The teacup**, `lib/world/terrarium_map.dart`, `lib/scene/stress.dart`, `lib/scene/map_debug.dart`.
- [`docs/features/window.md`](docs/features/window.md): The view through the window: its days, clouds, birds, the trees in the breeze, the robin on the roofs and the sea. Covers **Days through the window**, `lib/scene/layers/cloud_layer.dart`, `lib/scene/layers/birds.dart`, `lib/scene/layers/tree_sway.dart`, `lib/scene/layers/roof_bird.dart`, `lib/scene/layers/sea.dart`.
- [`docs/features/content-and-saves.md`](docs/features/content-and-saves.md): Manifests and the content registry, the garden's save, the save file and settings. Covers `assets/content/<kind>/<id>.json`, `lib/world/garden.dart`, `lib/save/save_store.dart`, `lib/settings.dart`.
- [`docs/features/plants.md`](docs/features/plants.md): Plant kinds, stages, watering rules, plots, the plant sprite, growing all the way up and bites. Covers `lib/world/plants.dart`, `lib/world/moss_bed.dart`, `lib/scene/plant_sprite.dart`, **Growing all the way up**, **Bites**.
- [`docs/features/tending.md`](docs/features/tending.md): The tool bar and the tools: watering, planting, moving, sowing, painting, terrain, terraces and misting. Covers **The tool bar**, **Watering**, **Planting**, **Moving**, **Sowing**, **Painting**, **Terrain**, **Terraces**, **Misting**.
- [`docs/features/litter.md`](docs/features/litter.md): Debris, the rake and its pile, the rope basket, litter's rules and overgrowth with the shears. Covers **Debris**, `lib/world/debris.dart`, **Raking**, **The rope basket**, **Overgrowth**.
- [`docs/features/food-loop.md`](docs/features/food-loop.md): What grows, feeds and grows up: the food loop (with Scout's letter and the ball), nectar, a bug's food and card, feeding and grazing. Covers **The food loop**, **Nectar**, **What a bug eats, and its card**, **Feeding**, **Grazing**.
- [`docs/features/critters.md`](docs/features/critters.md): Critter kinds, stages and poses, raising, eggs, Scout's deliveries and her visit, the ladybug at each stage, the Roly Poly, idle and walking, flight and habits, the critter sprite. Covers `lib/world/critters.dart`, `lib/world/nursery.dart`, **Eggs**, **Scout's deliveries** (`lib/world/deliveries.dart`), **Scout's visit** (`lib/scene/scout_visit.dart`), **The baby ladybug**, **The adolescent ladybug**, **The ladybug**, **The Roly Poly**, `lib/world/idle.dart`, `lib/scene/critter_sprite.dart`.
- [`docs/features/hide-and-seek.md`](docs/features/hide-and-seek.md): The hide and seek game. Covers **Hide and seek**.
- [`docs/features/things.md`](docs/features/things.md): Stats and the trampoline, the bed, the boombox and CDs, the waterfall, building with the carpenter ants, moving in and their headlamps at night. Covers **Stats and the trampoline**, **Calling a bug over**, **The bed**, **The boombox and CDs**, **The waterfall**, **Building**, **Moving in**, **Headlamps**.
- [`docs/features/progression.md`](docs/features/progression.md): A new player's first minutes and session, the pacing of the first days, play speed, dewdrops and the shop, greetings, welcome back, the field book, milestones and their demos. Covers **Getting a home ready**, **The first session**, **Play speed**, **Dewdrops**, **Saying hello**, **Welcome back**, **The field book**, **Demos** (`lib/demo/`), **Milestones**.

## Conventions

- **One pixel size.** The game's unit is the fine pixel: world coordinates, manifests, the map and every tuning constant are in it, and one pixel of every shipped image is one of it; what isn't redrawn at fine pixels yet keeps its coarse look, two pixels each way (`TerrariumArt.coarse`, `snapCoarse`). More in `docs/features/art-pipeline.md`.
- **Pixels stay crisp.** Sprites draw with `FilterQuality.none`; anything pixel-art (dust, glass highlights) snaps to whole pixels (coarse ones, for effects not yet redrawn). Soft light (glow, beams) may be smooth. Critters and the clouds are the exception that proves it: they're drawn at their fractional place to the nearest physical pixel (still crisp squares), so they glide rather than hop; critters' shadows stay on the art's grid.
- **Blend modes:** use `screen` to add light and `multiply` for shade (and `color` only for the night bulbs' hue, in `SunGlow`). Give every multi-color gradient explicit stops: a `Gradient` that throws mid-render leaves the canvas unbalanced and silently hides every later layer.
- **Data, not art:** paths, plots, props and light sources are data, so they can move and animate.
- **Reduce Motion** (`MediaQuery.reduceMotionOf`, iOS's Reduce Motion, or `MediaQuery.disableAnimationsOf`, Android's Remove animations; iOS doesn't set the second): the light holds still, the dust and clouds don't drift, no gusts blow and the breeze doesn't breathe (the moss doesn't rustle, plants, grass and the trees through the window don't sway, no seed fluff drifts) and the leaf shadows hold still, no birds fly, the sea doesn't lap, glint or carry boats and the lighthouse doesn't flash, the window's day changes at once without dissolving and no snow falls in it, the cup of tea comes and goes without the hand, and critters don't fly, glance about or turn to look at a plant (they still walk and keep their distance).
- User-facing text: short, plain, cozy.

## Git

**One chat, one worktree.** Several chats often run on this repo at once, and in one folder they share one working tree, so they overwrite each other's edits and break each other's tests. So when a new chat starts work that edits files, first give it its own worktree on a new feature branch cut from `main`, and work only there: `git worktree add ../ladybug-lodge-<topic> -b feature/<topic> main`, then work in that folder (run `flutter pub get` there first). Never `git checkout` or `git switch` in the main folder (`ladybug-lodge/`): that changes the branch for every chat in it. A chat that only reads or answers questions needs none. When its work is approved and committed, it goes to `main` as below; then remove the worktree (`git worktree remove ../ladybug-lodge-<topic>`) and delete the branch once it's merged.

Commit in small steps; commit and push only when asked. A commit the user approves goes straight to `main` and is pushed there, unless they say otherwise (another branch, a PR, or not to push): if you're on a side branch, fast-forward `main` to it (`git push origin HEAD:main`, and update the local `main`). Never force-push `main`; if it can't fast-forward, stop and ask.
