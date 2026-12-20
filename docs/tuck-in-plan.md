# Tucking a bug in

The bed (`assets/content/things/bed.json`) is in the shop, but bugs don't use it yet. This plan makes rest a care moment: **a sleepy bug wants its bed, you pull the covers back, it climbs in, you pull them up to its chin, and it sleeps.** Sleeping fills its **Cozy** row, like bouncing fills Happy.

It starts simple, as agreed: one bed, one bug, one way to tuck it in. Variations, napping in the sun and fancier beds come later. Those are in "Later" at the end, and so are the risks we talked about.

## The loop

1. **A bug gets sleepy.** A bug that has a bed, is fed, is out of its egg, is rested since its last nap (the bed's `restMinutes`) and isn't full in Cozy can get sleepy. It shows this with yawns (a new `yawn` face), drooping antennae and slower walking. A little "z" bubble appears over its head, and `HungerBubble` gets a third icon. It walks to the bed and waits beside it, swaying.
2. **You tap the bed (or the bug).** The view **zooms in on the bed** and the jar dims around it. The zoom turns a 20-pixel blanket pull into a real swipe.
3. **Swipe down to pull the covers back.** The quilt's top edge follows your finger, from the pillow to the foot. Let go early and it slides back. Pull it past halfway and it snaps open with a soft *fwump* and a light haptic.
4. **It climbs in.** The bug hops onto the foot of the bed, walks up the mattress, turns round and flops onto the pillow with its head in the dent. Its body is hidden where the covers will go. It gives a big yawn.
5. **Swipe up to pull the covers up to its chin.** The quilt follows your finger. The bug snuggles down a row as the covers reach it. Pulled all the way up, the covers settle with a little bounce, the bug's eyes close slowly, and it smiles. You get a heavy then soft haptic and a small burst of "z"s and hearts.
6. **Optional: pat it.** Taps on the covers over it make it wiggle happily, a heart for each. Patting changes nothing but feels nice.
7. **The view eases back out.** The bug sleeps in the bed. A "z" drifts up every few seconds, its breathing makes the quilt rise and fall a pixel, and the bed glows warm.
8. **It wakes up.** After `napTime` (a minute or two for a baby) it stretches, wiggles out, hops down and beams. The Cozy block fills with a sparkle, and the card says "Dotty is cozier!".

If you never tuck it in, it just waits, sleepy, and nothing is lost. If you put it off long enough (`sleepyFor`, say 5 minutes), it curls up and naps **beside** the bed by itself and gets **half** a block. The tuck-in is the better way, never the only one. Away from the jar, naps count like the trampoline's goes: half credit, at most one block a day.

## Why it's different from warming the egg

Warming the egg is a finger held still while a ring fills. Tucking in is two swipes that move something you can see (the quilt), followed by a reveal (the face falling asleep). There's no ring or meter, and no way to fail.

## Art

| Piece | What | Notes |
|---|---|---|
| **The open bed** | `bed.json` frames: `open` (covers turned back to the foot), and quilt pieces drawn separately | The quilt is drawn as its own layer (`quilt_top_<n>`, a few heights from fully back to fully up), so it can follow the finger a pixel at a time. The bed's `rest` frame stays as it is. |
| **The sleeping bug** | For each stage, a head-on-pillow sprite: `asleep`, `drowsy` (eyes half shut), `yawn`, `snuggle` | Only the head and the top of the shell show, so it's the existing face drawing on a lying head. Drawn by `draw_ladybug.py`'s face code, cut at the shoulders. |
| **Sleepy poses** | `yawn`, `droopy` (antennae down), `stretch` on waking | Standing poses in each stage's sheet. Until they're drawn, they fall back to `blinkHalf` and `happy`. |
| **The z bubble** | A third `HungerBubble` icon | Pixel art, on the palette. |
| **Zs and hearts** | Effects, like `NectarTreat`'s hearts | On whole coarse pixels. |

The grown ladybug's head fits the pillow's dent, which is why the bed is 72 × 54. The baby and adolescent are smaller, so their heads sit lower in the dent and the covers come up higher on them.

## Code

1. **Sleepiness** (`lib/world/nap.dart`): `Nursling.nappedAt` (saved), `rested` per thing, and `sleepy` (has a built bed, fed, rested, not full in Cozy, on the ground). `TerrariumGame._sendSleepers` sends one sleepy bug at a time to the bed, like `_sendJumpers`. `Wander.sleepyAt(node)` walks it there and holds it there, swaying.
2. **The tuck-in** (`lib/world/tuck_in.dart`): a small state machine, `TuckIn`, with the phases `closed → pullingBack → open → climbing → inBed → pullingUp → tucked → asleep → waking`. It tracks the quilt's position (0 for up, 1 for back) and follows the finger in phases that take a swipe. It has rules for snapping and sliding back, and the climb's timeline (`Bounce`'s shape: keys over time). It's pure Dart, so it's easy to test.
3. **The zoom** (`TerrariumGame.focusOn(rect)`): eases `camera.viewfinder` (zoom and position) onto the bed and back out, keeping whole physical pixels at each step (`PixelFit` at a higher whole scale, so it stays crisp). This is new. Nothing in the scene zooms today, so it's the riskiest piece. It also needs to scale input (`PixelFit.toArt`). With Reduce Motion, it cuts in and out with no ease.
4. **The screen** (`lib/terrarium_screen.dart`): while a tuck-in is open, the pan handlers drive the quilt, the tool bar hides, and a hint reads "Swipe down to pull the covers back", then "Swipe up to tuck Dotty in". Done or tapped away, it zooms back out.
5. **Drawing it** (`BedSprite`, or `ThingSprite` with an overlay): the bed's frame, then the sleeping head, then the quilt at its row, sorted together. While the bug is in bed, its `CritterSprite` is hidden and its slot is drawn as the head sprite.
6. **Sleeping and waking**: the nap's clock is garden time, so play speed counts. On waking, `Nursling.napped(now)` adds a Cozy block (half for a nap beside the bed), the bug hops out, the nursery is saved, and the screen says "Dotty is cozier!" (`onStatFilled`).
7. **Away**: `Nursling.nappedAway`, the same rules as `playedAway`.
8. **The card**: Cozy's `statNote` gets "Sleepy · Tuck it in", "Napping · Wakes in 1m" and "Naps again in 3m". The idle nudge's tap hint points at the bed when a bug is sleepy.
9. **Needs**: once naps work, the adolescent needs `cozy: 3` (`needs` in `ladybug.json`). A milestone, "Tuck Dotty in", goes after the trampoline.

## Order

1. **TuckIn and sleepiness with placeholder art** (done). The quilt is the bed's `rest` frame slid down, and the bug is its rest frame scaled into the bed, so it can be played and tuned at once. Tests for the state machine, sleepiness, saving and Cozy filling.
2. **The zoom.** (done, then dropped 2026-12-20: it felt odd and didn't last; the covers are swiped on the bed as it stands) On its own, behind a debug button first, to make sure it stays crisp on an iPhone 17 and an SE.
3. **The art.** The open bed and quilt layers, the head-on-pillow sprites for the three stages, and the sleepy poses.
4. **The feel pass.** Haptics, the snap, the settle bounce, the slow eye-close, patting, the zs and hearts, and sound later.
5. **Wiring into progression.** The adolescent's `cozy` need, the milestone, the nudge, the away rules.

Each step lands on main on its own and is playable.

## Things to decide

- **Nap length and rest time** for each stage. My first guess is a 1-minute nap and 3 minutes of rest for a baby, longer for later stages.
- **Whether patting does anything.** For now it's just for fun.
- **The zoom's size.** About 2× is my first guess: big enough to swipe, not so big you lose the jar.
- **Half credit for a nap beside the bed** versus none.

## Later

- **Variations**, so it doesn't get repetitive: it rolls over, gets its foot stuck out, asks for its pillow fluffed, or one day hugs a plushie.
- **More beds** that change the moment: a hammock that rocks, a nutshell crib, a flower bed whose petals close.
- **Sun naps** in the window's pools, which needs no bed.
- **Sleepiness from play**: a trampoline go or a ball game makes it sleepier sooner, so rest follows play rather than a clock.
- **Two bugs** in one bed, for Friends.
