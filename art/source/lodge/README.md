# Ladybug Lodge: source images

The background's blueprint is `planter_blueprint.webp` (the whole room, one painting). It's too coarse to use directly: its pixels are about 4.5 source pixels, so it's about 205 pixels across, while the game's grid (the ladybug's) is 352. So each piece is made **on its own, at the game's grain**, and snapped 1:1.

Game scale: the canvas is 352 × 743 (the blueprint's 643 rows, the planter made 100 deeper by `build_lodge.py`). The ladybug's body is about 36 × 64 (76 × 68 canvas). The planter's inside is about 332 across, about 9 ladybugs.

## What to make

Attach two references to every request: the blueprint (for the look) and a ladybug frame (for the pixel size). Ask for **pixel art with every pixel clearly visible, on a plain flat background** (one solid color not in the art, like magenta), front three-quarter view like the blueprint, daytime light from the upper left. One time of day only: the blueprint's daytime.

| File | What | Size in game pixels | Status |
|---|---|---|---|
| `moss.webp` | Seamless moss tile | 128 × 128 | **Have it** (`moss_tile.png`); a bigger one would hide the repeat |
| `moss_big.png` | The same moss, a bigger tile with more variety | 256 × 256 | Wanted |
| `log.png` | The big hollow log a ladybug can walk into | about 130 × 80, opening about 70 tall | Wanted (`log.webp` is a stand-in) |
| `rocks.webp` | Five small rocks and a boulder | 9 to 37 wide | **Have it** (`rocks_snapped.png`) |
| `boulders.png` | Two big mossy boulders | about 50 × 50 and 40 × 30 | Wanted |
| `waterfall.png` | The rock waterfall and its pond | about 130 wide | Wanted |
| `waterfall_water.png` | The same, only its water | same | Wanted (the water moves already, on the stand-in: `build_water.py`, whose regions are retraced when this comes) |
| `sign.png` | The wooden sign, blank board | about 60 wide | Wanted |
| `window_wall.png` | The wall: window, shoji panels and sill, the view out the window **cut out flat magenta** | 352 × about 170 | Wanted |
| `window_view.png` | The view out the window, no clouds | about 264 × 100 | Wanted |
| `clouds.png` | Separate clouds | 20 to 60 wide each | Wanted |
| `planter.png` | The planter box's wooden parts: corner, side rim, front board | pieces, see the prompt | Wanted |
| `tatami.png` | Tatami floor, seamless | 64 × 64 | Drawn from data for now (`build_lodge.py`'s `tatami`); a painted tile could replace it |
| `path.png` | Dirt path with pebbles, seamless | 64 × 64 | Nice to have |

## How to ask for the size

Generators don't hit exact sizes, so ask for the size as pixel art scaled up: "pixel art, 80 pixels wide, upscaled 8× with nearest neighbor, every pixel a crisp square". The pipeline finds the real grid and snaps it, so close is fine. What matters most:

- **Chunky enough:** each art pixel should be a clear square, 6 to 10 image pixels across. If the image comes back looking smooth or painterly, regenerate it.
- **Sized like the table:** a log that comes back 200 pixels wide is too detailed, and one 40 wide too coarse; it can't be scaled to fit without losing the look.
- **Flat background, no shadow on it:** the game draws shadows.

The paths are drawn from data (they follow where critters walk), so they need no image. A close-up of the blueprint's dirt and pebbles (`path.png`, 64 × 64, tileable) would help match it.

## Prompts

Attach the blueprint and a ladybug frame to each, and the moss or rock sheet already made where it says. Each ends the same way, so it's written once here; add it to every prompt:

> Upscaled 8× with nearest-neighbor so every pixel is a crisp square. Same pixel size and style as the attached ladybug. Light from the upper left, bright daytime like the attached painting. Front three-quarter view, like the painting. On a plain flat magenta (#FF00FF) background, with no shadow on the ground. Strict pixel art, no anti-aliasing, no gradients, no blur.

**moss_big** (attach `moss.webp`): Same moss as the attached tile, same pixel size and same clump size, but a larger seamless tileable area: 256 × 256 pixels (upscaled 4× instead of 8×). More variety: some clumps bigger than others, a few sunlit patches where the yellow-green tops catch the light, and a few deeper, darker hollows between clumps, like the painting. Same 5 or 6 greens, calm, mid value. Wraps seamlessly on all four sides. No paths, rocks, flowers or outlines. (No magenta background: it fills the image.)

**log** (attach `log.webp`): A big hollow fallen log, like the painting's: one single round tree trunk lying on its side, its cut open end facing the viewer and a little to the right. The open end is a wide round opening that fills most of the end, with a thin rim of pale wood showing growth rings around it. Inside is a dark, roomy hollow with the inner wall in shadow. The bark is one continuous piece with grooves along the trunk, in muted warm browns (not orange). No bricks, planks, blocks or stonework. A few soft patches of green moss on top. About 130 pixels wide and 80 tall, the opening about 70 tall, big enough for the ladybug to walk inside; its bottom sits flat on the ground. A dark selective outline in deep brown (not black), 2 or 3 flat tones per surface plus one highlight.

**boulders** (attach `rocks.webp`): 2 big mossy boulders in the same style as the attached rocks, side by side with space between: one about 50 pixels wide and 50 tall, tall and chunky with flat-ish faces and a thick cap of soft green moss, like the painting's front-left boulder; one about 40 wide and 30 tall, low and wide, a little moss. Cool greys with a little warmth, the painting's moss greens. A dark selective outline in deep grey (not black), 2 or 3 flat tones per face plus one highlight.

**waterfall** (attach `rocks.webp`): The rock waterfall from the painting: a stack of grey mossy rocks with water falling down it in two steps into a small round pond, ringed by small grey stones. About 130 pixels wide and 100 tall. Rocks in the style of the attached rocks; the water clear sky-blue with white foam where it lands and a few light ripples on the pond. A dark selective outline in deep grey on the rocks.

**waterfall_water** (attach your `waterfall.png`): Exactly the attached waterfall, same size and position, but with only the water drawn (the falls, the foam and the pond's water); everything else, rocks included, plain flat magenta.

**sign**: The wooden sign from the painting: a small gabled roof over a rectangular board on two posts, warm muted browns, little nails at the corners. The board is **blank**, no text. About 60 pixels wide and 50 tall. A dark selective outline in deep brown.

**window_wall**: The painting's wall behind the planter, as a straight-on strip: in the middle a big wooden window with a frame dividing it into four tall panes, a sill below it, shoji panels (wooden lattice over pale paper) on both sides, and a plain wooden wall band under the sill. The four panes are plain flat magenta (the view goes there). 352 pixels wide and about 170 tall (upscaled 4× instead of 8×). Calm, quiet warm wood, no busy wood grain.

**window_view**: Only the view out of the painting's window, as one wide strip: blue sky with **no clouds**, soft green far hills, a Japanese town with tiled roofs below them, a pagoda on the right with a stone wall and trees. About 264 pixels wide and 100 tall. No window frame. Simple and readable at this size: roofs as clean shapes, not noise.

**clouds**: 5 separate small fluffy white daytime clouds, side by side with space between, in the painting's style, 20 to 60 pixels wide each, white with soft blue-grey undersides, flat pixel shading.

**planter**: The painting's wooden planter box, as separate pieces side by side with space between: the back-left corner post where two boards meet; a straight stretch of the side rim (a board seen from above at an angle, about 12 pixels thick), 64 pixels long, that can repeat; a straight stretch of the front board seen face-on (about 24 pixels tall), 64 long, that can repeat; and the front-left corner with its dovetail joint. Warm muted wood, quiet grain, a dark selective outline in deep brown.

**tatami**: A seamless tileable tatami floor tile, 64 × 64 pixels, pale straw with fine woven lines and a dark green cloth border along one edge, like the painting's floor. Calm, low contrast. (Fills the image.)

**path**: A seamless tileable patch of the painting's dirt path, 64 × 64 pixels: warm light brown packed earth with a few small pale pebbles. Calm, low contrast. (Fills the image.)
