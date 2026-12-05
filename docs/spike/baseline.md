# Step 0: baseline (today's renderer)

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

## Results

Phone: ______ (iOS __), profile build, sunset, Reduce Motion off.

| Level | fps | ui avg / p95 (ms) | raster avg / p95 (ms) | worst (ms) | slow @120 | Load time (s) |
|---|---|---|---|---|---|---|
| jar (1 bug, 1 plant) | | | | | | |
| 10 bugs, 7 plants | | | | | | |
| 20 bugs, 15 plants | | | | | | |
| 40 bugs, 30 plants | | | | | | |

## Notes so far

- In the Simulator, 40 bugs took several seconds to appear: each ladybug cuts 28 frames × 4 maps into separate images and builds 28 light passes at load. Check the load time on the phone too. Content-heavy jars will feel this.
- Reference screenshots: `reference/sunset_jar_iphone17.png` (Step 2 must match it) and `reference/stress_40_simulator.png`.
