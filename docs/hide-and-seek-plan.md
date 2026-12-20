# Hide and seek

The ball is the jar's most game-like part: active, quick, and played with the bug, not at it. Hide and seek is the second game for a player who has watered and trimmed everything and wants to stay. It's the quiet counterpart to the ball: no aim, no timing. **You cover your eyes, the bug hides somewhere in the garden, and you find it.**

The study (`art/studies/hide_and_seek/`, `hide_study.py`) placed the game's real sprites in hiding spots on the real planter, lit as the game lights them. Nothing new is needed for it to look natural: the bug stands a few rows behind what hides it, the depth sort draws the plant over it pixel for pixel, and the light treats both the same. What the study measured (the share of the bug covered):

| Spot | Grown | Baby |
|---|---|---|
| Behind a fern | 86% | 94% |
| Peeking round a fern | 66% | |
| Behind a fittonia | 85% | 89% |
| Between plants | 70% | |
| Behind the bed | 78% | 94% |
| Behind a pebble wall | | 50% |
| Behind the trampoline | | 36% |

About 65 to 95% reads as "hiding, but findable". The trampoline (52 × 24) is too small to hide anything, so it's left out. A bigger garden has more places to hide, which rewards planting.

## The loop

1. **The bug asks to play.** A bug that is rested, fed, out of its egg, on the ground and not full in the game's stat sometimes wants to play hide and seek. It walks toward the front, bounces and shows a bubble with peeking eyes (a new `HungerBubble` icon). Tap it to start. Its card also gets a Play button.
2. **Cover your eyes.** Two big pixel leaves close over the jar like hands (an overlay, not the scene). The bug counts "3, 2, 1" in the hint, and soft scurrying ticks come through as haptics. The leaves part and the bug is gone. Hiding takes about 3 s.
3. **It hides.** The spot is picked by coverage (see **Hiding spots**). While the leaves are closed it scampers there along the paths. If it can't get there in time it's simply placed, as if it ran. It crouches in its hiding pose, facing a random way.
4. **Seek.** The tool bar and milestone card hide, and the hint says "Where's Dotty?". There are two ways to find it:
   - Tap the bug, wherever any of it shows.
   - Tap the thing it's behind: "You're behind the fern!" That's how hide and seek is played, and it's kind to small fingers.

   A wrong tap rustles whatever it lands on (a plant leans, grass parts, the moss puffs) and gives a haptic that is stronger the closer the tap was: warmer, colder. There's no penalty and no limit.
5. **The hints get stronger over time**, so the bug is always found:
   - From the start, the spot gives a small tell now and then: the plant rustles or the grass parts.
   - After `hintAfter` (about 8 s), its antennae twitch above the leaves.
   - After about 15 s, it giggles: a little shake and a sound later.
   - After about 25 s, it peeks: its head leans out round the side and pops back.
   - Another bug in the jar may glance toward the spot (its existing glance at other bugs).
6. **Found!** The bug jumps out with its surprised face, then hops for joy. Hearts pop up, it beams, and you get a medium haptic and "Found Dotty!".
7. **Rounds.** A game is `rounds` (3) finds. Each round hides deeper: the first round picks spots 60 to 75% covered, the last 85 to 95%. It never uses the same spot twice in a game. Three finds fill a block of the stat (`HideAndSeek.rounds`, like `BallGame.returns`) if the bug is rested and not full; after that it rests (`rest`). A tired or full bug still plays for fun.

If you leave mid-game (close the jar, take out a tool, or tap away from the jar), the bug pops out by itself, waves and goes back to its day. Nothing is lost.

## Hiding spots

`HidingSpots` (`lib/world/hiding_spots.dart`) finds the spots the moment a game starts, from what's in the jar right now:

1. **Candidates**: a few feet just behind each grown plant's foot (straight behind it, and to each side to peek round), behind each built thing, and just behind each pebble wall. Each one must be reachable on the walk graph (the nearest node, plus a small step off it, which `Wander` already does when stepping aside).
2. **Coverage**: for each candidate, the share of the bug's frame (this stage, its hiding pose) that the sprites and walls sorted in front of it would cover, counted on the real pixel masks. The study did this in numpy; the game does it the same way, from each look's alpha read once and cached (`ui.Image.toByteData`, per cell). Forty candidates against a 76 × 68 mask is quick, and it runs while the leaves are closed.
3. **Kept**: the round's band of coverage; nothing under the top row's buttons (bank, book) or off-screen on a small phone (`PixelFit`); not the spot from the last round.
4. **Picked**: at random among those kept, weighted toward the middle of the band. With none in the band, the nearest band is used, and with none at all (a bare jar), the bug can't play yet: "Grow some plants to hide behind".

## Art

| Piece | What | Notes |
|---|---|---|
| **Cover eyes** | `coverEyes`, 2 frames | Its arms (the happy pose's nubs) over its eyes, swaying as it counts. Shown on its card's Play and as the leaves close. |
| **Hiding** | `hide` | A crouch a row lower than `crouch`, eyes open and looking up and to one side. The study used the happy `crouch`, which reads well but looks like giggling. |
| **Peek** | `peekLeft`, `peekRight` | The head leaned out over its shell with `frame(lean=...)`, as in the biting poses, eyes wide. |
| **Giggle** | `giggle0`, `giggle1` | Eyes shut tight, shaking a pixel. |
| **Found** | `surprised` exists, then `happy` and the joy hop | Nothing new. |
| **The baby's tell** | a tail-wag frame | Its curled tail is the part that pokes out (94% covered behind a fern). |
| **Invite icon** | peeking eyes in a bubble | On the palette, whole coarse pixels. |
| **The leaves** | two big leaf "hands" | A screen overlay in the `fern` greens, drawn crisp. |

Each new pose falls back to an existing one until it's drawn (`CritterPose.fallback`): `hide` → `crouch`, `peek` → `curious`, `giggle` → `happy`, `coverEyes` → `blink`.

## Code

1. **The rules** (`lib/world/hide_and_seek.dart`): `HideAndSeek`, a small state machine with the phases `inviting → counting → hiding → seeking → found → (next round) → done`. It holds the hint timeline, the round's coverage band and the tap rules (`SeekTap`: `found`, `warmer(distance)`, `miss`). It's pure Dart, so it's easy to test.
2. **The spots** (`lib/world/hiding_spots.dart`): candidates and coverage, as above. It takes the pixel masks as plain data, so it's tested without images.
3. **The scene**:
   - A hiding bug turns off the plant fade (`PlantSprite.brushOf` skips it) and is never cheered or glanced at mid-game.
   - The tells reuse the brush lean (`PlantSprite`), grass parting (`partingNow`) and other bugs' glances (`Wander.glancingAt`).
   - The hiding pose, peek and giggle are `Cheer`-like timelines on `Wander`.
4. **The screen** (`lib/terrarium_screen.dart`): the leaf overlay, the hint, hiding the tool bar, and routing taps to the game before the bug card. The warmth haptic is a light, medium or heavy impact by distance.
5. **The stat**: `Nursling.played` for the game's stat, `rest` between games; the card's `statNote` gets "Wants to play hide and seek" and "Plays again in 2m". No away credit: you have to be there to play.
6. **Reduce Motion**: the leaves cut in and out. Nothing shakes or rustles; the hints are still shown (antennae up, the peek as a still frame).

## Order

1. *Done.* **Rules and spots with placeholder poses.** Started from a debug button; `crouch` and `curious` stand in. Tests for the state machine, the coverage counts (checked against the study's numbers), reachability and nothing under the buttons. Playable at once.
2. **The tells and hints.** Rustles, antennae, giggle, peek, the warmth haptic. *Done, but for the grass parting and the giggle's sound (with the sounds, step 4).*
3. *Done.* **The art.** The new poses for the three stages, the invite icon and the leaves. (Each pose is one frame facing right, mirrored for left, rather than `peekLeft` and `peekRight`.)
4. *Done, but for sounds.* **The feel pass.** The found burst, the scamper, sounds later. (The scamper is felt, not seen: the leaves hide it.)
5. *Done.* **Progression.** The invitation, the card's Play button, the stat, and maybe a milestone after "play" ("Find Dotty three times"). (The milestone comes after the nap, since a game needs grown plants.)

Each step lands on main on its own and is playable.

## Things to decide

- **Which stat.** Happy, like the ball and trampoline, or **Friends**, which nothing fills yet. My suggestion: Friends, since it's the game most about being together with the bug, and bug-seeks-bug (Later) fits it too.
- **Rounds per block** (3) and the coverage bands.
- **Whether the bug really runs to its spot** while your eyes are covered, or appears there. Running is nicer if it fits in the 3 s; appearing always works.
- **How long before each hint.** About 8, 15 and 25 s as a first guess.

## Later

- **You hide, it seeks**: you drop the ball (or a pebble from sowing) behind a plant while it covers its eyes, and it sniffs about the jar for it, getting warmer.
- **Bug seeks bug** with two bugs: one counts, one hides, and you can help either.
- **Better hiding places from the shop**: a flowerpot, a mushroom house, a leaf pile. Each is bought décor that's also a hiding spot, now that the trampoline is too small.
- **Under the quilt**: a lump in the bed that giggles (the tuck-in's covers already draw over a bug).
- **Hiding in the debris pile** before it's raked.
