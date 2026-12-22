# Design bible: Ladybug Lodge

The look of the game in three pieces: the map, one bug and one plant. Anything new should look like it belongs beside these. The pictures are built from the game's own assets by `art/pipeline/build_bible.py` (rerun it after any of them changes), and the bugs and plants page by `art/pipeline/build_bible_page.py`; `plant_ideas.webp` and `plant_ideas_2.webp` are references only.

## Bugs and plants

`bugs-and-plants/index.html` (open it in a browser) is the bible's longer half, in three tabs: **Bugs**, the ladybug through its four stages and Randy and Chip, the carpenter ants, each playing its animations with the game's frame times, with every pose and face; and **Plants**, the fittonia, the fern and the shelved mushroom, each with a player that steps through every growth frame, its bitten looks, its overgrowth drying in and its colors; and **Tank**, the terraced planter by itself, bare (`terrarium.png`), at 1×, 2× or 3×. Each tab has the drawing rules and the palette families it uses. Everything is drawn from the game's own sheets at whole-number scales, crisp. `art/pipeline/build_bible_page.py` writes it (from `art/pipeline/bible_page.html`); rerun it after a bug, an ant, a plant or the planter changes.

## The rules

- **One pixel size everywhere.** The game's pixel is the ladybug's. Every sprite, effect and icon uses it; no doubled pixels, no smooth scaling. Pictures here are scaled by whole numbers, nearest neighbour.
- **One time of day:** bright daytime, light from the upper left, as the map is painted.
- **Sprites get a dark outline in their own hue** (the ladybug's plum, the mushroom's deep rose), never black. The background gets none: its shapes separate by value. That's what makes characters pop off the moss.
- **Shading:** two or three flat tones per surface plus one highlight, in clusters. No dithered gradients.
- **Palette:** every color comes from `lib/art/palette.dart`. New sprites are snapped to it (`art/pipeline/lock_palette.py`).
- **Value:** the moss is mid-value and calm; the wood is warm and quiet; the bugs and plants are the brightest, most saturated things on screen.
- **Cozy, never scary:** round shapes, big friendly faces, soft colors.

## The map

![The Ladybug Lodge, 2x](map.png)

The planter: a teal and cream scalloped ceramic planter on tatami, its moss in three flat terraces stepped down by low pebble walls, with stone stairs at alternating sides, under a wide window onto a seaside town with a lighthouse. The garden ships bare; décor is bought. It's 352 × 704 game pixels (the room around it 432 × 1060), so there's room for many plants and bugs. Built by `art/pipeline/build_planter.py` from one painting (`art/source/planter/blueprint.png`, see its README).

## The bug: the ladybug

![The ladybug at rest, 6x](ladybug.png)

A chibi ladybug standing upright, facing you and turned a little to the right: a big round plum hood with a glossy streak, a cream face with big sparkly eyes, a small smile and rosy cheeks, a bright red shell with big maroon spots, two small plum feet and round coral-tipped antennae. 76 × 68 game pixels with its feet at the bottom middle. Every other bug should match its pixel size, outline and face style.

Source: `art/source/draw_ladybug.py` (after `art/source/ladybug_cute_reference.webp`), manifest `assets/content/critters/ladybug.json`.

## The plant: the mushroom

![The mushroom's four stages on their soil patch, 6x](mushroom_stages.png)

A rosy toadstool in four stages (nub, button, pin, grown), each standing in its patch of turned soil. Grown, it's about as tall as the ladybug. 52 × 64 game pixels, its foot at the bottom middle. It comes in five colors (rose, red, amber, violet, cocoa) by swapping its cap's palette colors.

Source: `art/source/draw_mushroom.py`, manifest `assets/content/plants/mushroom.json`.

### Ideas for more plants

![A planter full of plants, for ideas](plant_ideas.webp)

References for plants to add later, not art to use. The first: the lodge's planter filled with ferns, bamboo, lily of the valley, violets, lavender, daisies, wild strawberries, hydrangeas, hostas, clover, nasturtiums, cyclamen, a Japanese maple, a cherry blossom bonsai, grasses, succulents, mushrooms and a pond lily.

![A second planter full of plants, for ideas](plant_ideas_2.webp)

The second: bleeding hearts, Japanese anemones, snowdrops, irises, astilbe, a pine bonsai on a rock, a ginkgo sapling, camellias, primroses, a rex begonia, trillium, grape hyacinths, a silvery painted fern, a watermelon peperomia, heuchera, a pitcher plant, marigolds, red poppies, golden chanterelles by the log and a golden pond lily.

Each new plant is drawn on its own at the ladybug's pixel size and outlined like the mushroom, with growth stages from a nub in the soil to grown, and a manifest in `assets/content/plants/`.
