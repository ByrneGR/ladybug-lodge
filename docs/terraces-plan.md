# The terraced planter

The world's new home, replacing the Ladybug Lodge's flat wooden planter: a big
glazed ceramic planter (a scalloped cream rim, a teal front painted with waves
and a sakura) filling the screen's width, sitting on tatami under one wide,
round-cornered window onto a seaside town (sky and big clouds, green hills, the
sea with a lighthouse, tiled roofs).
Inside, three flat moss terraces run straight across, each held by a low wall
of round pebbles, with a short stone stair between levels at alternating sides.
Nothing else is in the room: the view is the backdrop, and it's compelling
enough on its own.

The garden ships bare. Every plant and decoration is the player's: the log,
water, rocks and sign are things to buy later, never there by default.

The goal for the look is innocent, blissful and not serious, like a classic
handheld adventure game: soft, round, friendly shapes and sunny, clear colors.

## What the blueprint test showed

The blueprint (`art/source/planter/blueprint.png`, 887 × 1774, 1:2)
was shrunk to the game's 352 width (about 2.5 of its pixels per game pixel) and
limited to a fixed set of colors:

- **Its detail matches the ladybug's grain.** Outlines come out a game pixel
  thick like hers, and the roofs, lighthouse and window frame stay
  crisp. (The lodge's painting failed this: its pixels were nearly twice as
  coarse as the game's.) So the room, the window's view and the planter can be
  taken straight from the painting, with no piece-by-piece repainting.
- **It needs about 160 colors.** At 48 the roofs go green and the sea and sky
  band; at 160 they're clean. The shader indexes up to 256, and the sprite
  families take 67 now, so there's room.
- **The moss doesn't survive.** Limited to the palette it breaks into speckled
  blotches, and its lime makes the ferns blend in. The terraces are built from
  data instead (below).

At game scale (with the real ladybug, mushroom and fern) the terraces are about
100, 100 and 140 game pixels deep, and hold about **28 plots**, two staggered
rows each, plus room for bought decorations.

## Taken from the painting, made from data

**From the painting** (snapped 1:1 to the game's grid, locked to the palette):
the room's wall and shoji, the window's frame, its view (sky, clouds, hills,
sea, lighthouse, town), the planter's rim and painted front,
and the tatami strip.

**From data** (so every terrace is exactly flat and the levels read clearly):

- **The moss**: one calm, flat, slightly sage fill per terrace, in broad soft
  patches like `shade_moss` does now, darker along the walls and the rim. A
  little less saturated than the plants, so ferns stand out.
- **The walls**: a row of round pebbles across the planter's width at each
  terrace's front edge, its face showing a few pixels (the painting's barely
  shows), with a soft contact shadow on the moss below. The pebbles are taken
  from the painting's own wall pixels.
- **The stairs**: three steps set into each wall, within its line, at
  alternating sides (right then left, as painted).
- **The rim's inside**: where the moss meets the cream rim, a thin shade.

## The layers

- **One level at a time, as props do now.** Each wall is an `Occluder` (its
  outline the pebble row, its `baseY` its front row), so the existing depth
  rules hold with no new kind of thing: a bug on the upper terrace stands
  behind the wall (its feet are above the wall's `baseY`) and the wall below
  its feet never covers it; a bug on the lower terrace just in front draws in
  front of the wall and the terrace above. Each terrace is flat, so its rows
  sort front to back as the moss does now.
- **Paths**: a trail along each terrace and up each stair (`TRAILS`), with rest
  stops between the plots, following the paths' rules in `terrarium_map.dart`:
  a stair's foot and head are on either side of its wall's `baseY`, and the
  climb is within the stair, never through the wall's face.
- **Flight**: `Flight` already clears occluders by their outlines, and the
  walls are low; the open air above the top terrace is the window's view.
- **Depth haze**: each terrace at one depth, the top farthest, so the haze
  steps back terrace by terrace (`DEPTH_FRONT`, `DEPTH_BACK`).
- **Plots**: two staggered rows per terrace, about 28 in all, generated into
  the map like `PLOTS` now. The top terrace's back row takes only short plants
  (`maxHeight`), so nothing grows into the window's view.

## Phases

1. **A clean blueprint.** (Done: `art/source/planter/blueprint.png`.) The
   painting without the blossom branch and the wind chime in the window, with
   the view painted in behind them; the rest unchanged. The edit that removed
   them softened the whole picture, so only its sky went into the original
   (see the README there).
2. **The art (no game changes yet).** `art/pipeline/build_planter.py`, in
   place of `build_lodge.py`: snap the painting to 352 wide, pick the
   palette from it (the sprite families first, unchanged, then about 100 of
   the painting's colors), draw the terraces, walls and stairs from data,
   split the clouds from the sky, write `terrarium.png`, `room.png`, the sky
   and clouds, the light ramps and the normal, occlusion and depth maps (the
   pebbles as domes, the walls' contact shadows). `--preview` writes the
   before and after. **Go/no-go**: the built art beside the real ladybug,
   mushroom and fern at game scale, on the phone.
3. **The map.** Terraces, walls as occluders, stairs and trails, plots, all
   generated into a `planter_map.dart` (in place of `lodge_map.dart`); the map
   tests pass on every edge and walk. Saves keep their plants: a plant whose
   plot is gone moves to the nearest free one (`settled` does this already).
4. **Retire the lodge.** Remove what belonged to its painting: the waterfall's
   moving water and the pond's life (`build_water.py`, `Water`, `PondLife`),
   the log, rocks and sign (`PROPS`), the incense in the room's corner (there's
   no corner now), and the tree's falling petals and leaf shadows (there's no
   tree now). Each comes back later as something to buy, drawn for the new
   world. Retune what stays for the one wide window: the sun's pools on the
   moss (one pane now, no mullions), the clouds' bands, the birds' rows, and
   `PixelFit`'s core (the whole planter, the room filling above and below).
5. **Bring the window to life.** The sea glinting, the lighthouse's lamp. With Reduce Motion, all still.
6. **The docs.** The design bible, `CLAUDE.md`, `art/README.md`.

## Open questions

- **Canvas height.** The painting is 1:2 (352 × 704); the lodge is 352 × 743.
  Either extend the wall above the window and the tatami below by data to 743,
  or keep 704 and let `room.png` fill. Decide in phase 2, on the phone.
- **Petals.** Without a tree there's nothing for petals to fall from. They
  could drift in through the window from the town's sakura now and then, or
  wait for a bought sakura bonsai.
