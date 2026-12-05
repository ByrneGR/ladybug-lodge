# Step 0: baseline, and Step 2's renderer against it

## Running it on the iPhone

1. **Signing (one time).** The Xcode project has no development team set, so open `ios/Runner.xcworkspace` → Runner target → Signing & Capabilities → pick your team.
2. Plug in the iPhone, unlock it, and trust the Mac.
3. `flutter run --profile` (pick the phone if asked).
4. Tap the **gauge** button (top right) to step through: `jar` (the normal scene, with stats) → 10 → 20 → 40 bugs → off. Each level builds a new jar (seeded, so it's the same every run).
5. Wait about 10 seconds on each level. The overlay at the bottom and the terminal (`[frames] …` lines every 2 s) show the last 240 frames.

**Reading a line:** `fps  ui avg/p95  raster avg/p95  worst ms  slow N@120 N@60 of frames`.
- `ui` is the game's update plus building the frame. `raster` is drawing it on the GPU.
- A frame is slow if its slower thread misses the budget: 8.3 ms at 120 Hz (ProMotion is on), 16.7 ms at 60 Hz.

Simulator numbers don't count: it draws on the Mac's CPU, and debug builds there are capped at 20 fps.

## Results: Mac stand-in (no iPhone)

No phone was available, so the scene is measured as a **macOS profile build** instead: the same Flutter engine, Impeller on Metal and shader, in a phone-shaped window (402 × 874 points at 2×, so 804 × 1748 pixels against the iPhone 17's 1206 × 2622). An M3 Pro's GPU is several times an iPhone's, so treat these numbers as **best case**: what matters is how they change with the number of bugs, and before vs. after Step 2.

How: `--dart-define=STRESS=<bugs>` starts at a level, then 25 s per level, using the last 240 frames (`docs/spike/tools/bench.sh <out-dir> 0 10 20 40` runs them all).

```sh
flutter build macos --profile --dart-define=STRESS=40
build/macos/Build/Products/Profile/little_critters.app/Contents/MacOS/little_critters
```

`offscreen/frame` counts images rendered off screen each frame ([Offscreen](../../lib/scene/offscreen.dart)): each is a GPU render pass of its own.

| Level | fps (display 120 Hz) | ui avg / p95 (ms) | raster avg / p95 (ms) | offscreen / frame | Load (ms) | Images made at load |
|---|---|---|---|---|---|---|
| jar (1 bug, 1 plant) | 116–120 | 0.9 / 1.2 | 6.5 / 8.7 | 3.5 | 175 | 121 |
| 10 bugs, 7 plants | 86–93 | 1.2 / 1.6 | 7.1 / 9.6 | 23–36 | 130 | 1,174 |
| 20 bugs, 15 plants | 60–63 | 1.5 / 1.9 | 7.2 / 9.6 | 53–81 | 105 | 2,352 |
| 40 bugs, 30 plants | **33** | 2.7 / 3.5 | 8.8 / 12 | **140–175** | 117 | 4,702 |

**What it shows.** Frame rate falls about in proportion to the number of lit things, even on an M3 Pro, while each frame's own UI and raster times barely move. The cost is the off-screen renders (each critter, plant and soil patch relights into its own image as the beams drift), which run as GPU passes of their own. On a phone the same 40-bug jar would be several times slower. That's the problem Step 2 has to fix: off-screen renders per frame must stay flat as the jar fills.

Load time is fine on the Mac, but 4,700 small images for 40 bugs (112 per ladybug: 14 poses × 2 facings × 4 maps) is memory and load time a phone will feel.

### After Step 2 (batched renderer)

Same Mac, same window, run with the window **in front** (macOS throttles a window behind others, which stops the frame stats: an earlier run looked like a stall for that reason).

| Level | fps (display 120 Hz) | ui avg / p95 (ms) | raster avg / p95 (ms) | offscreen / frame | Images made at load |
|---|---|---|---|---|---|
| jar (1 bug, 1 plant) | 103–118 | 1.6 / 2.4 | 7.0 / 10 | 3 | 9 |
| 10 bugs, 7 plants | 89–104 | 1.3 / 2.2 | 8.5 / 12 | 4–5 | 9 |
| 20 bugs, 15 plants | 91–103 | 1.3 / 1.9 | 8.5 / 13 | 4–5 | 9 |
| 40 bugs, 30 plants | 50–103 | 2.0 / 3.3 | 6–14 / 12–18 | 4–5 | 9 |

**What it shows.** Off-screen renders stay flat (3–5 a frame) however full the jar is, and load makes 9 images instead of up to 4,702. 40 bugs went from 33 fps to 50–100. Open question: in the 40-bug run the raster time crept up over 50 s (6 to 14 ms) while the renders per frame held flat, so check it on the phone (heat, or something growing).

## Results: iPhone (still to do)

Phone: ______ (iOS __), profile build, sunset, Reduce Motion off.

| Level | fps | ui avg / p95 (ms) | raster avg / p95 (ms) | worst (ms) | slow @120 | Load time (s) |
|---|---|---|---|---|---|---|
| jar (1 bug, 1 plant) | | | | | | |
| 10 bugs, 7 plants | | | | | | |
| 20 bugs, 15 plants | | | | | | |
| 40 bugs, 30 plants | | | | | | |

## Notes

- In the Simulator, 40 bugs took several seconds to appear (it draws on the CPU).
- Reference screenshots: `reference/sunset_jar_iphone17.png` (Step 2 must match it) and `reference/stress_40_simulator.png`.
