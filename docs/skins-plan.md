# Looks (skins): plan

A **look** gives a bug a new outfit and leaves it the same bug: same size, same feet, same face, same moves. The first is the **Nesting Doll Ladybug**, a lacquered matryoshka ladybug. Now and then it opens at its waist and its smaller selves hop out, line up, and hop back in. Reference: `art/source/ladybug_nesting_doll_reference.webp` (the left doll is the look; the two on the right are the inner dolls for the nesting moment).

In the player's words it's a "look", never a "skin": cozy and plain ("Dotty's new look!").

## What makes a look work here

The ladybug isn't one picture. It's about 90 frames per stage (walk, liftoff, six-frame wing beats with kicks and reaches, faces, eating, biting, ball kicks, the air kick), each with normal, occlusion and haze maps, facing both ways. Gameplay reads the manifest's geometry: `foot`, `mouth`, `head`, `front`, the ball moves' `reach`. A look that redraws all of that by hand would be a month of work and would drift out of step with every new pose.

So **a look is a costume run through the same drawing code**, not a new drawing:

- `draw_ladybug.py` already builds every pose from one traced `BODY` map plus a `KEY` of colors, stamps faces over it, and moves its parts (the shell's seam opens, the head leans, the feet step). A look swaps in its own `BODY` (traced from its reference at the same 36 × 64, anatomy on the same rows), its own `KEY`, and its own ornaments. Every pose then comes for free, including poses added later.
- **Its geometry is the base stage's.** The canvas, `foot`, `mouth`, `head`, `front`, shadow, poses, ball moves and flight are all read from the base manifest. A look only names its sheets. A test checks that a look's sheet has the base's cells and that its bounding box stays within a couple of pixels of the base frame by frame, so nothing (a kick's reach, a header, the trampoline's feet, the hunger bubble) needs retuning.

### Recognizability rules (for this look and every later one)

These go in the design bible beside the art rules.

1. **Keep the face.** The eyes, mouth and blush stamps (`FACES`) are the same pixels in the same place. That's what makes it still Dotty. The doll's face in the reference is already the ladybug's face.
2. **Keep the silhouette.** The round hood over a round body, two stubby feet and two antennae with ball tips. Within ±2 px of the base at every frame (tested).
3. **Keep the anatomy rows.** `HINGE`, `SEAM`, `SHOULDERS`, `SHELL_TOP`, `NECK`, `JOINTS` and `HIP` stay where they are, so flight, leaning and kicking work unchanged.
4. **Change the materials and ornaments.** Colors, gloss, trim, painted motifs and accessories. Here that's the teal hood with a gold scalloped lace edge and a red flower, the teal neck bow, the gold bands, and yellow flowers on the shell.
5. **Stay on the palette, lit like everything else.**

The nesting doll passes all five. Its vertical seam is already in the reference, so flight still opens the shell along it.

## Plan, step by step

### 0. Make room on the palette (blocker)

The palette has 255 of its 256 colors in use (the shader reads an 8-bit index). The doll needs a **teal lacquer** ramp (hood, bow, leaves: about 5 colors). The `room` family's teals are background-lock colors with no sprite ramp, so they can't be lit as a sprite. Its golds can mostly come from `bark` (`#e0c322`, `#e5cd45`, `#ead669`) and `glow`, plus maybe one deeper gold.

- Lower `ROOM_COLORS` in `build_planter.py` from 118 to about 106, freeing roughly 12 slots for this look and the next couple. Rerun `build_planter.py --write`, `build_days.py` and `build_bible.py`, and compare the room and window before and after (the room is a big flat wall and floor, so a few fewer colors there should be invisible).
- Add a hand-picked sprite-only `lacquer` family (teal, darkest first), like `sage` and `fern`.
- Later looks will hit this wall again. If skins become a real line, a follow-up widens the index to 9 bits (red plus a bit of green, a 512-wide ramp texture). That's an engine change worth doing once, not now.

### 1. Looks as content

- New content kind: `assets/content/looks/<id>.json`, read by `ContentRegistry.looks` and the pipeline's `content.py`:

  ```json
  {
    "id": "ladybug_nesting_doll",
    "critter": "ladybug",
    "name": "Nesting Doll",
    "about": "…",
    "price": 150,
    "paintedLight": ["shell", "lacquer", "glow", "bark", "chitin", "cream", "blush", "coral"],
    "stages": {
      "grown": { "sheet": "ladybug_nesting_doll", "source": "ladybug_nesting_doll.png", "parts": "ladybug_nesting_doll_parts.png" }
    },
    "nesting": { "dolls": ["ladybug_nesting_doll_middle", "ladybug_nesting_doll_small"] }
  }
  ```

- A stage the look doesn't list is shown in the base art. So a bought look can be worn by an egg-stage bug and appears when it grows into a stage the look covers.
- `CritterStage.withLook(look)` gives the same stage with the look's sheet and painted light. Batches are per sheet already, so a doll and a plain ladybug in one jar are two batches (one more offscreen render; the stress test should confirm it's fine).
- Tests: every look's manifest names a real critter and stages; its files exist; each sheet has the base stage's poses and canvas; its frames' bounds stay within tolerance of the base.

### 2. Drawing the doll

- Refactor `draw_ladybug.py` so `BODY`, `KEY`, `SHELL_COLORS` and an ornament pass come from a **`Look`** (the base look is today's values, and its output must stay byte-identical, which a test checks). Then add `art/source/looks/nesting_doll.py`, which traces the reference's left doll to 36 × 64:
  - hood: teal lacquer `round_dome` with a glossy streak, a gold scalloped trim round the face, and a small red flower with a gold leaf on its right side
  - antennae: chitin stalks with **shell-red** ball tips (instead of coral)
  - neck: a teal bow under the chin, drawn over the shell's top so it rides with the head's lean (the `neck()` pass)
  - body: glossy red lacquer `dome` with two dark spots up top, a gold band at the waist, two yellow flowers with teal leaves on the lower shell, a gold rim at the bottom, and the seam down the middle
  - feet: unchanged
- The flowers are paint on the dome, so they're part of the `dome` in the parts sheet, not marks: they take the shell's light and gloss.
- The flowers sit on either side of the seam, one on each half of the shell. Flying, each half swings out with its flower. That matches the reference, which already has the seam between them.
- Mirroring: `face_left` mirrors the sheet and puts painted light back on the sun's side. The doll's motifs are symmetric, so mirroring is fine. The hood flower moves sides facing left, and that's fine too.
- `build_critters.py` builds it like any stage (it reads the look's `paintedLight`). `build_bible.py` adds a look page.
- Scope for the first cut: the **grown** stage only. The adolescent is drawn from the grown drawing (`draw_ladybug_adolescent.py` shortens and narrows it), so an adolescent doll is likely a cheap second step once `Look` exists. The baby (a larva) and the egg (a painted doll egg?) come later or never.

### 3. The nesting moment

The showpiece, after the reference's lineup. A matryoshka opens at its waist, not down its seam, so this is its own animation, separate from flight.

**Beats** (about 4½ s):

1. **Wiggle.** It rocks side to side (the egg's wobble feel), and the gold waist band glints.
2. **Open.** The top half (hood and upper shell, above the waist band) lifts straight up with a little pop, tilts, and hangs about 6 px over it: `nestOpen0`–`nestOpen2` poses, drawn by lifting the rows above the waist band.
3. **Out.** The middle doll (about ¾ size) hops up and out to one side and lands with a squash. It opens in turn, its top lifting, and the small doll (about ½ size) hops out further along. They stand in a row, biggest to smallest, as in the reference.
4. **Hello.** Each does its happy face one after another down the line (big, then middle, then small), then all wink together. A light haptic tick as each lands.
5. **Back in.** In reverse: the small one hops into the middle one, which closes with a clack, then the middle one hops into the big one, which closes. It settles with a squash and beams.

**Inner dolls.** Two small sheets drawn by the same `nesting_doll.py` at fine pixels (the middle about 27 × 48 body, the small about 18 × 32), each with a few poses only: `rest`, `blink`, `happy`, `wink`, `crouch`, `stretch`, `openTop0–2`. They have no walk or flight. They're the reference's smaller dolls: same face style, same motifs, fewer flower petals as they shrink. Each is lit in its own batch with its own shadow (a `GroundMark`, like `VisitorShadow`).

**In code**

- `NestingDolls` (`lib/world/nesting.dart`) holds the beats as data: each doll's keys (time, pose, offset from the big doll's foot, hop height), like `BuildStory`'s keys. `Wander` plays it as a habit (`Wander.nest`). It's never two habits at once, starts only from plain rest and is never mid-flight.
- `NestingSprite` (`lib/scene/nesting_sprite.dart`) draws the inner dolls as depth-sorted ground sprites, so a plant or wall in front still covers them.
- **When it plays**
  - now and then while resting (`nestEvery`, about every 4–8 minutes, so it stays a treat)
  - the first time the look is put on (its debut)
  - in the shop's preview of the look
  - now and then as a tap's cheer (`nestCheerChance`, small)
- **Room.** It needs about 40 px clear to one side on the moss, checked against walls and plants like `Wander._room`. Mirrored if the other side has room, skipped if neither does.
- Interrupted (tapped, a ball thrown, called to eat), the dolls hop straight back in fast, never left out.
- **With Reduce Motion it never plays.** The shop shows the lineup as a still picture instead.

### 4. Buying and wearing

- **Owned per kind, worn per bug.** Like League of Legends: buy the Nesting Doll look once, and any of your ladybugs can wear it, but each bug chooses (`Nursling.look`, saved; null for the original).
- **Saving.** A new `wardrobe` save section holds `{"owned": ["ladybug_nesting_doll"]}`. `fromJson` never throws, and an unknown look is dropped (no migrations needed yet).
- **The shop.** A third tab, **Looks**, after Items. Its tiles show the look worn (`PixelSprite`), its name ("Nesting Doll Ladybug") and its price. A tap opens a preview card that plays the nesting moment, with Buy. When the jar has no bug of that kind, the tile says "For ladybugs" but can still be bought.
- **Wearing it.** The bug card gets a small hanger button by the pencil that opens **Looks**: Original plus each owned look for its kind, each as a tile. Picking one closes the card, and the bug changes in a puff (a spin through its `front` frame, cream sparkles, a pop, "Dotty's new look!"). The first time a look is worn, its nesting moment plays as the debut.
- The card shows the look under the bug's name: "Ladybug · Nesting Doll".
- Bought looks work across stages: a doll-wearing bug that's still an egg or baby hatches and grows in its base art, then **grows into** the look (the grow-up chart shows it in the look from the stage the look covers).

### 5. Polish, later

- The grow-up molt as the doll opening: the old self's top lifts off and the bigger self steps out. It's thematically perfect, but needs its own pass on `GrowUpIntro`.
- An adolescent doll; possibly a doll egg (a lacquered egg with a gold band).
- A Looks page in the field book ("Wardrobe"): kept looks with their fun facts (matryoshka history).
- A sound: a soft wooden clack as each doll closes (`build_sounds.py`).

## Open questions

- **Dewdrops or real money?** Recommend **dewdrops first** (priced well above the egg, about 150, as a long save-up), with `price` kept as data so a store can be added later without changing looks. Real-money skins need StoreKit and Play Billing, restore-purchases and receipts. That's a project of its own and best decided once there are a few looks.
- **Per bug or per kind?** Recommend owned per kind, worn per bug (above).
- **Grown only at first?** Recommend yes. The adolescent is a cheap second step.

## Order of work

1. Palette room (`ROOM_COLORS`, `lacquer` ramp), rebuild, and check the room and window by eye.
2. `Look` refactor of `draw_ladybug.py` (base output byte-identical), then draw the grown doll and build it.
3. Looks content kind, `CritterStage.withLook`, `Nursling.look`, the `wardrobe` save section, tests.
4. Wearing from the bug card, then the shop's Looks tab.
5. Inner dolls' sheets, then the nesting moment (habit, debut, preview).
6. CLAUDE.md and the design bible's look rules.

Steps 1–4 ship a wearable look with no animation. Step 5 is the delight, and it's its own commit.
