# The carpenter ant pair: bringing in the mockup

**Status: built** on `feature/ant-pair`. The answers to the questions at
the end were the defaults: Randy and Chip, Chip measures while Randy
hammers, and the logic ships with the new art. Where the build went
differently from this plan:

- **One new ramp, not two.** The shader reads at most 256 colors and the
  palette had 251, so only `sage` (4 colors) was added. The maroon is the
  existing `chitin` and `shell` reds (`chitin1`, `shell0`, `shell1`,
  `coral0`), which cover it.
- **Shapes and hand-drawn faces, not whole character maps.** Each ant is
  built from outlined shapes (`Figure.blob`, `capsule`), shaded as domes
  lit from the upper left, plus hand-drawn faces (`Face`), all in one
  script, `art/source/draw_carpenter_ants.py`. That way every pose (arms,
  feet, tool) stays clean at any angle, and facing left is drawn mirrored
  and shaded afresh, so its light stays on the sun's side. The eyes are
  stamped unmirrored. `art/studies/ant_pair/first_pass.py` is the traced
  first pass the shapes were measured from.
- **Work loops are data.** Each manifest's `work`, `blinkEvery`, `fidget`
  and `fidgetEvery` (`WorkLoop`), `stride` and `reach`.

The plan as written:

The mockup (`art/source/ant_pair_reference.webp`) is the look for the two
builders. The logic on `feature/ant-pair` stays as it is: two ants, one each
side of the thing, the second following the first in, taking turns, faster
walking and swinging, and the trampoline built in 0.75 minutes. This plan
replaces only their art, and the bits of logic the art needs.

## What the mockup says

They're a pair because they're opposites in one uniform:

| | **Randy** (left: short and round) | **Chip** (right: tall and lanky) |
|---|---|---|
| Build | stocky, big round head, round baggy trousers | thin, long legs, a head on a long neck |
| Mood | gruff but kind (renamed from Burl and aged up, see `ant-build-story-plan.md`): bushy gray brows, a walrus mustache, a rare small smile | bashful: worried brows, a small smile, scratching his head |
| Suit | sage-green bib overalls with gold-buckled straps, short sleeves, a chest patch | a sage-green jumpsuit with a collar, a button line, a chest pocket, cargo pockets and a gold knee patch, the cuffs rolled |
| Belt | two gold tool pouches, pencils sticking up out of one | one gold pouch |
| Tool | a gold wooden mallet | a gold folding ruler |
| Both | a gold hard hat with the antennae coming up through grommets, pink ball tips on them; maroon ant heads and hands, a maroon gaster peeking out behind; cream faces, pink-red eyes like the ladybug's; brown work boots | |

The mockup has no mustache, so I've left it out. Telling them apart is
already done by Randy being short and Chip tall. Both now stand upright on
two booted legs, where the current ants are drawn on all fours.

## Size

I cut each figure out of the magenta and shrank it onto the palette as a
first pass (`docs/ant_pair_first_pass.png`):

- **Randy: 64 fine pixels tall, antennae and all (38 wide with the mallet).**
  That's the ladybug's own height, so his face comes out the same size as
  hers, and he reads as one of the jar's folk.
- **Chip: 86 tall (29 wide).** The mockup's 1.35 to 1 height ratio is kept.
  He's the tallest thing on the moss. He walks on the ground, so the jar's
  ceiling doesn't matter, but the first-pass check should confirm he never
  covers the hint text or a plant's card.

Hats, faces, belts, pouches, boots, the mallet and the ruler all survive at
this size. The finest details (Chip's buttons and the ruler's ticks) come
down to single pixels, and the hand cleanup decides which of them stay.

## What the first pass shows needs fixing

1. **Two new hand-picked sprite ramps**, like `fern` and `nerve`:
   - `sage`, about 5 colors, for the suits. The nearest palette colors
     turn them into flat `rock` grays, and the olive green is what makes
     it a uniform.
   - `maroon`, about 4 colors, for the ant red. It falls between `shell`
     (too bright a red) and `chitin` (too plum and dark).

   The gold of the hats, buckles, mallet and ruler is already in
   `bark12`–`bark16` and `glow3`; the boots are in `wood`; the faces in
   `cream`; the antenna tips in `coral` and `blush`. Adding the two ramps
   means touching:
   - `build_planter.py`, where the palette and `lib/art/palette.dart` are
     made;
   - `lighting.py`'s list of sprite-only families, so no background color
     steps into them in the light ramps;
   - the palette count noted in CLAUDE.md.
2. **A clean outline.** The shrink leaves a purple fringe from the magenta,
   so each figure needs an outline redrawn in `chitin0`, as the ladybug's is.
3. **Hand cleanup.** An automatic shrink is mush at this size. The ladybug
   went the same way: `art/studies/ladybug_fresh/draw_fresh.py` made a first
   pass, which was then cleaned by hand into `BODY`, a character map.

## How they're drawn

The ladybug's pipeline does this already, so the ants follow it rather than
the current all-in-code `draw_carpenter_ants.py`:

- **`art/studies/ant_pair/first_pass.py`** writes the traced first pass, one
  per ant, for review. Nothing ships from it.
- **`art/source/draw_ant_randy.py` and `draw_ant_chip.py`**: each ant's
  standing figure as a hand-cleaned character map (`BODY`), with the head,
  arms, legs and tool as separate layers. That way the poses move parts
  rather than repaint the whole figure, as `draw_ladybug.py` does with its
  faces, lean and steps. Shared pieces go in a small `ant_parts.py`: the hat
  with its grommets, the antennae, the boots, the belt, and both faces'
  eyes, which are the ladybug's style.
- **Their own faces**, not the ladybug's:
  - Randy: `rest` (the grin, brows set) and `happy` (eyes shut, mouth wide).
  - Chip: `rest` (the bashful smile, worried brows) and `happy` (beaming).
  - Each can blink, so one blink frame each.
- **Facing left the critters' way.** Draw facing right with a **parts
  sheet** (`dome` for the head and gaster, `round_dome` for the hat, `flat`
  for the suit and limbs, `outline`, with marks at half brightness), then
  mirror. Use `build_critters.py`'s `face_left`, which mirrors the painted
  light back so it stays on the sun's side. Either move the ants into
  `build_critters.py`'s visitor path, or have `build_visitors.py` borrow
  `face_left` and the parts reader (`parts.py`). That replaces the current
  draw-twice shading and gives them the same light response the ladybug
  has.

## Frames

The manifests keep their `frames` list. The only change is what each ant
does while building:

- **Shared:** `rest`, `blink`, a 4-frame walk on two legs (`walk1`–`walk4`:
  a stride, the body bobbing a pixel, the gaster swinging the other way),
  and `happy` (a hop with the tool held up).
- **Randy hammers:** `raise` and `strike` with the mallet, as now. His idle
  pose has a hand on his hip, like the mockup.
- **Chip measures**, so the pair does two different jobs:
  - `measure`: the ruler held out against the thing;
  - `mark`: a pencil tap on it;
  - between turns, a `scratch` frame (his hand to his head, as in the
    mockup) now and then while waiting.

  His beat still lands half a swing after Randy's, so they still take turns.

That needs one small logic change. `BuildVisit` hard-codes
`raise`/`strike`/`rest`. Each manifest would name its own work loop
instead, for example `"work": [["measure", 0.24], ["mark", 0.1],
["rest", 0.18]]`, with the beat on the second frame. `BuildVisit.strikes`
then counts Chip's marks, and the swing timing tests run on both loops.

## Logic touch-ups for the new shapes

- **Sizes, feet and shadows per manifest.** The two ants no longer share a
  canvas, which `VisitorKind` already supports.
  `draw_carpenter_ants.py`'s check that the sizes match goes away.
- **`builderStands` per ant**, from a manifest `reach`. The mallet and the
  ruler reach different distances, and Chip is narrower.
- **`BuildVisit.stride`, per ant.** Each walk frame should cover the distance
  that ant's feet actually move, so the boots don't slide. Chip's long legs
  take longer strides.

## Steps (each one reviewed before the next)

1. Add the `sage` and `maroon` ramps. Write the first pass for both ants,
   lit, beside the ladybug and on the moss at 3x. **Check:** the sizes and
   colors feel right in the jar.
2. Hand-clean each ant's standing `rest` into a character map with its
   parts sheet, plus the left-facing version. **Check:** a still frame in the
   jar next to a plant and the ladybug.
3. Walk cycles. **Check:** a GIF of each walking across.
4. Work loops: Randy's mallet, Chip's measuring, and the per-manifest
   `work` change in `BuildVisit`. **Check:** a GIF of the pair working
   side by side.
5. `happy`, `blink` and Chip's `scratch`, the per-ant `reach` and
   `stride`, the tests and the CLAUDE.md update. Retire
   `draw_carpenter_ants.py` and the interim art.

## Questions for you

1. Keep the names **Randy** (short) and **Chip** (tall)?
2. Should Chip **measure** while Randy hammers (one manifest field and a
   few frames more), or should both hammer?
3. Should the logic on `feature/ant-pair` go to `main` now, with the
   interim art, or wait and ship with the new art?
