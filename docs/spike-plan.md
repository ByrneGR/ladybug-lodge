# Foundation spike

**Question:** can this codebase add bugs, plants, decor, outfits and backgrounds as *data and art only*, and still run smoothly with a full jar?

**Time box:** about 5 working days. Commits go to the `spike/foundation` branch, not `main`. Keep what works; drop what doesn't. New art (caterpillar, decor, hat, blockout background) is rough placeholder art drawn on the palette, made only to test the pipeline.

**Passing the spike means all of these are true:**

| Check | Target |
|---|---|
| Add a critter of a new body shape | No species-specific code: a sheet, a parts sheet and a manifest entry |
| Add a plant or decor item | Manifest entry + art, no Dart edits |
| Add a background | Layered art + manifest, no Dart edits |
| Full jar (40 critters, 30 plants, 10 decor) | Steady 60 fps in a profile build on an iPhone. Android is untested in this spike: check it on a mid-range phone before committing to the approach |
| Outfit + color variant | A hat that follows every frame, and a recolored ladybug, both from data |
| Look | Sunset jar looks the same as today, side by side with screenshots |

If a step blows its time box by 2×, stop and write down why. That's the finding.

---

## Step 0: Baseline (½ day)

- Add a debug-only **stress toggle** next to the map toggle: it fills the jar with N ladybugs and N mushrooms on random spots and nodes.
- Measure frame time on your iPhone in a **profile build** (`flutter run --profile` over USB). Numbers from the simulator don't count: it draws on the Mac's CPU.
- Take reference screenshots of the sunset jar to compare against after the renderer change.

**Done when:** we have numbers for 1, 10, 20 and 40 critters on today's renderer.

## Step 1: Content manifests (½ day)

Today the same facts live in both Dart and Python (`FRAME`/`FOOT` beside `CritterType`, `PANES` beside `TerrariumArt.windowPanes`), and tests keep the two copies in step. Replace that with one source.

- `assets/content/critters/*.json`, `plants/*.json`, `decor/*.json`, `backgrounds/*.json`: size, foot, shadow, animations, files.
- A `ContentRegistry` loaded at startup behind a Riverpod provider. `PlantType.all` and `CritterType.all` read from it.
- The pipeline scripts read the same JSON.
- One test checks every manifest: files exist, frames fit the sheet, ids are unique, animations name frames that exist.

**Done when:** the ladybug and mushroom load from JSON, and the duplicate constants and their sync tests are gone.

## Step 2: Indexed palette + one lighting pass (1½ days, highest risk)

**Indexed textures.** The pipeline writes each sprite's palette *index* into the red channel, instead of its color.
- The shader reads the index directly. No more 128-color search loop, and the palette can grow to 256.
- Palette families move to a data file (`art/palette/families.json`), so adding a bug's colors is a data edit.
- A color variant is an index→index remap (Step 5).

**Packed maps.** Two textures per sprite instead of four:
- **A:** index (R), occlusion (G), haze share (B), alpha.
- **B:** normal (RG) and response (B), as today.

**Static things are lit once, together.** Art, hill fronts, plants, soil patches and decor are drawn into two art-resolution buffers (A and B), then lit in **one** pass into one image, as `LitArt` is today.
- In the depth-sorted band they're drawn as cuts of that lit image (how occluders already work), so critters still pass behind them.
- Shadows (plants', decor's and critters') are drawn into the occlusion channel with `BlendMode.lighten` (the darker shadow wins, as now), in band order so hill fronts still hide shadows behind them.
- The buffers rebuild only when something static changes, or a shadow moves an art pixel. Relighting happens only when that or the beams change.
- **Result:** at most 2–3 offscreen renders a frame, however full the jar is.

**Critters are drawn straight to the screen with the shader** (no offscreen image).
- The shader gets the view's origin and scale as uniforms and lights in art pixels.
- They keep gliding at physical pixels.
- `CritterShadow`'s per-critter relit patch goes away.

**Risks to check early:**
- Impeller's 31-uniform limit on Metal: the new uniforms go into existing `vec4`s.
- PNG decoding leaving index bytes exactly as written (wide-gamut colorspace).
- Clouds, birds and smoke need to stay under flying critters. Encode them as indices into buffer A too, since they're palette colors anyway.

**Done when:** the sunset jar matches the reference screenshots, every check passes, and Step 0's 40-critter test holds 60 fps.

## Step 3: A second, different critter (1 day)

Use a **caterpillar**: a segmented body, crawls, no flight. It breaks every rule the ladybug's pipeline guesses from colors.

- **Parts sheets.** Each source sheet gets a matching `<name>_parts.png` painted in a few key colors: dome, cylinder, flat-up, flat-front, outline, mark. `build_critters.py` reads that instead of guessing parts from palette families.
  - Bootstrap the ladybug's parts sheet by dumping today's guessed parts once, then delete the guessing rules.
- **Animations as data.** `CritterPose` becomes a per-type animation table in the manifest (`rest`, `blink`, `walk: [frames]`, optional `liftoff`/`fly`).
- **Behavior.** `Wander` plays animations by name and flies only if the type has `fly`. Movement style (speed, stride, how it turns) comes from the manifest.
- Mirror sprites at runtime (flip X, invert the normal's R channel). The pipeline's pre-mirrored `_left` sheets go away, or stay only if the painted light really needs them.

**Done when:** the caterpillar crawls the paths, and the commit adding it touches no `.dart` or `.py` files: only art, parts and JSON.

## Step 4: One decor item (½ day)

A small decor piece (for example an acorn-cap house) placed at a point in the save, not baked into the art.

- It's drawn and lit like a plant, sorted by its foot, with its own shadow (free after Step 2).
- **Footprint:** path edges crossing it are blocked, and `route` goes around. A test shows a critter never walks through it.
- **Open question to answer, not build:** free placement anywhere needs a walkable mask and generated paths instead of a hand-traced graph. Hills make that harder: the ground behind a hill and the hill's top share screen pixels. Write up "free placement vs. decor slots" with what each costs.

**Done when:** moving the decor's position in the save moves it, its shadow and the critters' routes, with no code change.

## Step 5: An outfit and a color variant (½ day)

- **Anchors:** the manifest gives each critter frame anchor points (`head`, `back`).
- **Accessory:** a hat sheet (one small frame, or one per pose if it needs to tilt), drawn on top at the head anchor and lit with the critter, mirrored with it.
- **Variant:** `ladybug` with a remap (`shell → a yellow family`) is a yellow ladybug. That's one JSON entry and no new sheets.
- Note how readable a ~5×3 px hat is at 8×. That informs whether dress-up needs a close-up view.

**Done when:** a yellow ladybug in a hat walks, turns and flies with the hat in place on every frame.

## Step 6: Backgrounds as layered data (1 day)

- Export today's sunset jar once, from the current pipeline's outputs, as **layers**: sky, clouds, far hills, town, glass and ground, plus maps for occluders, sky and haze. These become the sources. Retire `build_background.py`'s repair steps (grid snapping, `WINDOW_SHIFT`, town re-snap).
- `backgrounds/sunset_jar.json` holds the layers and everything now in `TerrariumArt`: window panes, town windows (as lights), chimneys, cloud bands, bird sky. It also lists the jar's **effects** with their settings.
- `TerrariumGame` builds the effects from that list. `CloudLayer`, `BirdLayer`, `ChimneySmoke` and `HazeShimmer` become a reusable effects library.
- The path graph, planting spots and occluder outlines move into the manifest too.
- **Proof:** a deliberately crude **blockout background** (flat shapes, different window, no town, a different effect list) loads and runs.

**Done when:** the sunset jar looks as it does today from layers + JSON, and the blockout jar runs with no Dart edits.

## Wrap-up (½ day)

- Fill in the targets table with real numbers. Record how many files each kind of addition touched.
- Rewrite CLAUDE.md as rules plus the asset contract (what an artist hands over, what the pipeline does), not a record of every pixel.
- Decide: merge the spike, redo it properly, or rethink the approach.

## Not in this spike

Save versioning and cloud save, rules (growth, dewdrops, raising), UI screens, more times of day. Save versioning is small and should be done right after.
