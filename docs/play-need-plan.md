# A bug's stats, and the trampoline

Plants now grow fast while you're there, but a bug's only need is its belly, and one feeding lasts 8 hours. So after the first feeding there's nothing left to do for it. This plan gives every bug **stats**, a few rows of blocks that start nearly empty because it's a new kid, and the jar its first thing that isn't a plant or a bug, a **trampoline**. Once it's in the jar the bug starts jumping, and each go fills its **Happy** row by a block.

It builds the qualities from the Bug Nursery plan: they only fill, never drain, they show as blocks and sparkles rather than numbers, and items fill them. The stats are what the time goes into. Growing up takes enough blocks, and a bug can only use the trampoline so often, so blocks come a few at a time.

## Stats

- **Three rows of five blocks**, shown on the bug's card:

| Stat | Fills from | First item |
|---|---|---|
| **Happy** | play: bouncing, games, toys | the trampoline |
| **Friends** | time near other bugs, introductions | (later) |
| **Cozy** | naps, sun, a bed | (later) |

- **A new kid starts low:** one block in each, just hatched and a bit lost.
- **They only fill.** Nothing drains them, and a bug never loses a block.
- **Growing up needs blocks** as well as fed time. A stage says how many of each it needs to move on (`needs` in the critter manifest). For now only Happy has an item, so the baby needs **Happy 3** to grow up, as well as its 8 minutes fed. Later stages ask for more, across all three.
- **A grown bug** keeps filling them. Five blocks in all three is graduation, in the design plan.
- **Saved** with the bug in the nursery (`Nursling.stats`, blocks each, and the share of the next block filled so far). An old save starts at one block each.

These names are placeholders: "Happy, Friends, Cozy" are short and plain. The design plan says Happiness, Friendship and Strength, and puts bouncing under Strength. A trampoline reads as fun, so Happy is my suggestion.

## The trampoline

The jar's first **thing**: not a plant or a bug, just something on the moss. It's bug-sized and garden-made: **a leaf stretched over a bent-twig hoop on four short twig legs**, a dandelion-fluff pompom at each leg. It's drawn from data like the debris (`art/source/draw_trampoline.py`) in the palette's greens and barks, and lit like a plant.

- **A new kind of content, `assets/content/things/trampoline.json`**, with a size and foot like a plant, a shadow and its frames: at rest, the leaf sagging as a bug lands and springing back. It also has the **spot a bug bounces on**, the **stat it fills** (`fills: "happy"`) and its **rest time** (how long a bug waits between goes). `ContentRegistry` reads it, and a test checks it, like every manifest.
- **It stands on a plot**, so placing it reuses planting: the plot guide, two taps and a ghost of it. A plot holds a plant or a thing. A thing doesn't grow, take water or shed.
- **Saved in the garden** as `things` (kind and plot). `Garden` skips anything it can't read.
- **Buying it:** there's no money yet, so for now the **seed tray gets a second row, "Things"**, with the trampoline, free and one per jar. Once dew exists it costs some. A first jar starts without one: getting it is part of the first session.

## Jumping

1. **It goes over by itself.** Once a trampoline's in the jar, a bug that's rested (not jumped within the trampoline's rest time), fed and on the ground walks to it, like its plant visits, and **hops on**. The leaf sags.
2. **It bounces,** about a dozen happy bounces over 20 seconds, the leaf springing under it. The Happy row fills as it goes, and **a block lights up with a sparkle** when the go is done.
3. **You can join in.** Tap it as it lands for a higher bounce. Three in a row and it **flips** at the top with its happy face. Tapping doesn't change the block it earns, so it's never a chore; it's there because it's fun in the moment. A tap off the beat is just a normal bounce, never a miss or a fall.
4. **Done,** it hops off, lands with a squash and beams. Nearby bugs turn to look, and the nursery is saved.
5. **Then it rests** before the next go: **3 minutes for a baby**, hours for later stages. Its card says "Happy · Jumps again in 2m". This is the time gate. Filling a row takes several goes, each one rest apart.

**While you're away** it still jumps when it's rested, but only every other go counts, and at most one block a day. That way coming back shows something new without the game playing itself.

It's built on the cheer hop (`Cheer`: `lift`, stretch and squash), with a taller hop, so its shadow and sorting already work. A light haptic per bounce, medium for a high one, heavy for the flip.

**With Reduce Motion:** it hops on and bounces low (a few pixels), with no flips or sparkles. The block still fills.

## The first session

The baby has Happy 1 and needs Happy 3, so it needs two goes on the trampoline:

| Time | What's happening |
|---|---|
| 0:40 | Hatched and fed, as now. |
| 1:30 | The Plant button pulses. The tray's Things row has the trampoline. **Place it** beside the fern. |
| 1:40 | The baby goes over and **jumps** (Happy 2). Tap along for flips. |
| 2:00 | It rests for 3 minutes. The plants carry on: water, rake, sow. |
| 5:00 | It's rested, and **jumps again** (Happy 3). This fills the lull. |
| 9:00 | 8 minutes fed and Happy 3: it grows up and takes its first flight. |

## What has to be built

1. **Stats (code):** `Nursling.stats`, a stage's `needs`, growing up checking both, saving, and settling old saves.
2. **The card's rows (code and art):** three rows of pixel blocks on the bug's card, a block lighting with a sparkle.
3. **Things (code):** the new content kind, `Garden.things`, a thing on a plot lit like a plant, the tray's Things row, and placing it with the planting guide.
4. **The trampoline's art (art):** `draw_trampoline.py` and its frames, built like the debris. A plain placeholder drum first.
5. **Jumping (code):** a habit in `Wander` (`Bounce`, like `Cheer` and `HopFlutter`): the visit, hopping on, the bounces with your taps, the flip, hopping off, the rest time, and the away rules. The leaf's sag follows the bug.
6. **The bug's frames (art):** a tuck for the flip, for the baby and the grown ladybug. Until they're drawn it falls back to `stretch`, `crouch` and `happy`.
7. **The nudge (code):** the Plant button pulses for the trampoline while the jar has none and a bug needs Happy.

The order is 1, 3 and 5 with the placeholder trampoline first, so it can be played and tuned. Then 2, then the art (4, 6), then 7.

## Things to decide

- **The stats' names,** and whether the trampoline fills Happy or (as the design plan has it) Strength.
- **Blocks per row:** five, as planned, or more, so later stages have further to go.
- **Whether a full row matters** before graduation: the baby needs Happy 3, and later stages ask for more of each.
- **Away:** half credit, a block a day at most, or nothing until you're back.

## Testing

- **Stats:** a new baby starts at one block, blocks only fill, growing up needs both the fed time and the blocks, and old saves read as one block each.
- **Things:** reading and saving, and that a plot takes a plant or a thing, not both.
- **Jumping:** a rested, fed bug goes and hops on. A go fills a block. It rests, then goes again. Taps make high bounces, three in a row a flip, and don't change the block. With Reduce Motion it bounces low with no flip.
- **By hand:** the first session in a fresh Mac build.
