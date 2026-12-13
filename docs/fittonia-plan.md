# Fittonia plan

**Status:** the grown fittonia is in the game, from the painting shrunk to
80 pixels wide (`art/source/draw_fittonia.py`, its own `nerve` greens), as
its four stages and their grow frames (sprout, pair, mound, grown,
16 frames a stage); the crowding rule is in (`MossBed.crowding`).
Fainting is still to come. It was first 70 wide; at 80 it
holds its own beside the fern and two along a row just touch. Its height
came out 56 above its foot rather than 38 (the painting looks down on it),
so a fern in front of it hides 38%, as much as a fern in front of a fern on
the top terrace (whose rows are 38 apart, not 40). A share alone can't tell
those apart, so the rule became: taller plants go behind shorter ones.

A nerve plant: a low mound of round, deep-green leaves netted with pink
veins, a pale lime curl of new leaves in its middle. It's the fern's
partner: short where the fern is tall, rounded where the fern is airy, pink
where the fern is all green. Planted together they should read as one
terrarium, not two plants in a row.

## Sizes

What's in the planter now (game pixels):

| | width | height above foot |
|---|---|---|
| plot pitch along a row | 77 | |
| rows on a terrace | 38–39 over | 40 back |
| soil patch | 52 | |
| fern, grown | 102 | 61 |
| ladybug | ~48 body | ~60 |
| **fittonia, grown** | **80** | **56** (planned ~38) |

The fittonia is a ground cover: a little over a soil patch wide and about
two-thirds the ladybug's height, so the ladybug looks over it and the fern
stands above it. Canvas about 76 × 48, foot about (38, 42), the front
leaves spilling a few rows forward past the foot onto the moss, like the
fern's fronds.

## Art

The painting attached is about 165 pixels wide (its pixels are 8 image
pixels), more than twice the target. Snapped as is it would be bigger than
the fern. Two ways to get it to size:

1. **Regenerate it at the game's grain** (recommended): the same picture,
   asked for at about 70 pixels wide with the planter painting as its style,
   as the fern was (`fern_reference.webp`), then snapped 1:1 by a
   `draw_fittonia.py` modeled on `draw_fern.py` (`snap`, the palette's
   nearest colors).
2. Shrink this one about 2.3× and clean it up by hand.

At 70 wide, a leaf is about 20 pixels long, so it keeps a 1-pixel midrib and
two or three side veins a side; the fine branching goes. Keep what makes it
a fittonia: the dark outline, back leaves a shade darker than front ones
(that's its depth), the two pink-flushed front leaves, and the lime curl.

Colors: the leaves' greens must sit darker and cooler than the moss (the
moss is a bit lime and the fern already blends into it); the pink veins
make it stand out anyway, which the fern can't. The veins should come from
the sprite-only pinks (coral, rose, blush), never the background's, so the
light ramps keep them pink rather than purple far back. Run it through
`lock_palette.py`; a family or two of new leaf greens may be needed, added
the way `cream` and `chitin` were.

Stages, every one on the same canvas, like the fern (`growFrames` 16):

1. **sprout**: two tiny paired leaves, veins only as a pink midrib;
2. **pair**: four leaves in a cross, the first side veins;
3. **mound**: six or seven leaves, the lime curl showing;
4. **grown**: the painting's clump, eleven-odd leaves.

Lighting: `shape: "foliage"` (one leafy dome) works to start. Later it
could get a dome per leaf, found from the outline the way the mushroom's
caps are, which would make each leaf catch the sun.

## The manifest

`assets/content/plants/fittonia.json`: `name` "Fittonia" (or "Nerve
plant"), its stages and shadows (a wide, low oval: about halfWidth 28,
halfHeight 6 when grown), `shape: "foliage"`, `patch: "soil_patch"`,
`sheds: ["leaf"]`, `growFrames` 16, `wetHours` a little shorter than the
fern's (it's thirsty).

Its paint colors (`colors`, the vein tones) are the real varieties:
pink (default), red, and white veins, named like nail polish shades as the
mushroom's are.

## Later: fainting

A fittonia is famous for flopping flat when it's dry and standing back up
within the hour of a watering. That fits the game well: nothing dies, but
a dry fittonia droops (one extra look per stage, its leaves lowered and
dulled) and perks up with a pop when watered. Missing a visit costs
nothing; watering is just rewarding. Its own step, after the plant ships.

## Living beside the fern

Plants sort by their foot's row, so what decides how they look together is
how much a plant in front hides the one behind it.

On one terrace, a plot in the front row is 40 rows in front of its
neighbors in the back row and 38 over, so their leaves always overlap
sideways (a fern is 51 each side of its foot, a fittonia 35). What a plant
in front hides of the one behind is how far it rises above the back
plant's foot (its height less 40), as a share of the back plant's height:

| front ↓ / back → | fern behind | fittonia behind |
|---|---|---|
| fern in front | 21 of 61: **34%** | 21 of 56: **38%** |
| fittonia in front | 16 of 61: 26% | 16 of 56: 29% |

So:

- **fittonia in front of anything** reads perfectly: it covers only the
  back plant's base, like bedding at its feet. That's the terrarium look.
- **fern in front of a fern** hides about a third: layered fronds, lush.
- **fern in front of a fittonia** hides 38% of it: the fittonia
  becomes a pink smear under the fronds. This is the one pairing to stop.

Along a row (77 apart):

| pair | overlap |
|---|---|
| fern, fern | 25 pixels (a quarter of each) |
| fern, fittonia | 14 pixels: leaves tuck under fronds |
| fittonia, fittonia | 3 pixels: just touching, a carpet |

All of those look right: touching or nearly, never smothered. So the row
pitch can stay as it is.

## How close: the rule

**Taller plants go behind shorter ones: a plant taller than its neighbor
behind may hide at most 30% of it** (`maxHidden`, tunable). Plants as tall
or shorter in front may hide more, so ferns layer behind ferns. The plots
stay fixed, one plant each; one more check goes in `MossBed.whyNot`, both
ways:

- planting a tall plant in front of a short one already there: "It'd hide
  the plant behind it";
- planting a short plant behind a tall one already there: "The plant in
  front would hide it".

The planting guide shows such a plot like a `tooTall` one (a faint rim), so
it's plain why it's left out. With today's two plants that means: a fern
can't go in the row in front of a fittonia. Everything else is allowed,
including a whole jar of ferns (no taller than each other).

Why a rule rather than fixed plots by height (front rows short-only): it
lets a player make a fern bank or a fittonia carpet; it only stops the one
pairing that looks wrong. It also scales: each new kind just needs its
height, no new plot data.

What this gives, filled: ferns along the back rows, fittonia spilling over
the front edges of each terrace, the pink and the moss showing between.
Touching, layered, nothing lost.

Also checked: the top terrace's back row (`r1`, `maxHeight` 65) takes both;
the fittonia's shorter height leaves more of the window showing.

## Steps

1. The art: `fittonia_reference.webp` at the game's grain, then
   `art/source/draw_fittonia.py` (four stages and their grow frames).
   Check it beside the fern on the planter before going on.
2. The manifest and `build_plants.py`: sprites, normals, occlusion, haze,
   paint tones. The content test covers its files.
3. The seed tray shows it with the fern (it reads `content.plants`).
4. The neighbor rule in `MossBed.whyNot` and the guide, with tests: the
   table above, both ways, and a full fern jar still allowed.
5. The design bible's pictures and CLAUDE.md.
6. Later: fainting.
