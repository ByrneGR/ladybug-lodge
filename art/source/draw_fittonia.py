"""Makes the fittonia's sprite from its painting, on the palette.

    .venv/bin/python art/source/draw_fittonia.py [--big <dir>]

A fittonia (nerve plant): a low mound of round leaves netted with pink
veins, a lime curl of new leaves in its middle. One stage for now, grown;
its younger stages come later. On an 82 x 66 canvas with its foot at
(41, 56), where its stems leave the soil (its front leaves spill forward
past it onto the moss).

`fittonia_reference.webp` is about 165 of its own pixels across, more than
twice the game's size, so it's shrunk here to `WIDTH` (`shrink`), not
snapped 1:1 like the fern: each game pixel is the image pixels it covers,
read by what they are, in order: mostly outline (its darkest greens,
`DARK`), then enough bright vein pink (`VEIN_RED`, `VEIN_SHARE`: under half, so
the veins stay lines rather than taking whole leaves; a leaf's soft pink
flush is leaf, so it averages to a pinkish green or `coral0`), then mostly the lime of
the new curl (`LIME`); else its leaf greens, averaged. Each takes the
nearest of its own colors: the outline `nerve0`, veins the warm pinks
(`VEINS`: coral, blush and the lightest rose, never the darker roses,
which the light would turn purple far back), leaves the fittonia's own greens
(`LEAVES`, the palette's `nerve` family, picked from the painting). Every
leaf pixel on the plant's edge becomes outline, so the silhouette stays
crisp.

`--big <dir>` also writes it eight times over, to look at.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PALETTE = ROOT / "art/palette/palette.json"
REFERENCE = HERE / "fittonia_reference.webp"
OUT = HERE / "fittonia_grown.png"

# The canvas, where the shrunk painting sits on it, and how wide it's shrunk
# to. Keep in step with the manifest's `size` and `foot`.
CANVAS = (82, 66)
AT = (1, 0)
WIDTH = 80

# What a painting pixel is: background (near white or clear), outline,
# vein pink, new-growth lime.
WHITE = 225
DARK = 70
VEIN_SHARE = 0.5
VEIN_RED = 200
OUTLINE = "nerve0"
LEAVES = ["nerve1", "nerve2", "nerve3", "nerve4", "nerve5", "nerve6", "coral0"]
VEINS = ["coral0", "coral1", "rose9", "blush0"]
LIME = ["nerve6", "nerve7"]


def palette() -> dict[str, np.ndarray]:
    data = json.loads(PALETTE.read_text())
    return {c["name"]: np.array([int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)], float) for c in data["colors"]}


def nearest(color: np.ndarray, names: list[str], pal: dict[str, np.ndarray]) -> str:
    return min(names, key=lambda n: ((pal[n] - color) ** 2).sum())


def shrink(img: np.ndarray, width: int, pal: dict[str, np.ndarray]) -> np.ndarray:
    """The painting (RGBA) cropped to the plant and shrunk to [width], as
    palette names ("" where clear)."""
    rgb, a = img[..., :3].astype(float), img[..., 3]
    clear = (rgb.min(-1) > WHITE) | (a < 128)
    ys, xs = np.nonzero(~clear)
    box = np.s_[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    rgb, clear = rgb[box], clear[box]
    h, w = clear.shape
    height = round(width * h / w)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    pink = (r > g + 25) & (r > VEIN_RED) & ~clear
    dark = (rgb.mean(-1) < DARK) & ~clear
    lime = (g > 170) & (r > 150) & (b < 120) & ~pink & ~clear
    out = np.full((height, width), "", object)
    for j in range(height):
        for i in range(width):
            cell = np.s_[j * h // height : max(j * h // height + 1, (j + 1) * h // height),
                         i * w // width : max(i * w // width + 1, (i + 1) * w // width)]
            keep = ~clear[cell]
            if keep.mean() <= 0.5:
                continue
            px = rgb[cell]
            for mask, share, names in ((dark, 0.3, [OUTLINE]), (pink, VEIN_SHARE, VEINS), (lime, 0.5, LIME)):
                if mask[cell][keep].mean() > share:
                    out[j, i] = nearest(px[mask[cell] & keep].mean(0), names, pal)
                    break
            else:
                leaf = keep & ~pink[cell] & ~dark[cell]
                out[j, i] = nearest(px[leaf if leaf.any() else keep].mean(0), LEAVES, pal)
    # The silhouette's edge is outline.
    solid = out != ""
    padded = np.pad(solid, 1)
    inner = padded[:-2, 1:-1] & padded[2:, 1:-1] & padded[1:-1, :-2] & padded[1:-1, 2:]
    out[solid & ~inner & np.isin(out, LEAVES + LIME)] = OUTLINE
    return out


def main() -> None:
    pal = palette()
    names = shrink(np.asarray(Image.open(REFERENCE).convert("RGBA")), WIDTH, pal)
    h, w = names.shape
    canvas = np.zeros((CANVAS[1], CANVAS[0], 4), np.uint8)
    if w + AT[0] > CANVAS[0] or h + AT[1] > CANVAS[1]:
        sys.exit(f"{w}x{h} at {AT} doesn't fit the {CANVAS} canvas")
    for y in range(h):
        for x in range(w):
            if names[y, x]:
                canvas[AT[1] + y, AT[0] + x, :3] = pal[names[y, x]]
                canvas[AT[1] + y, AT[0] + x, 3] = 255
    Image.fromarray(canvas).save(OUT)
    print(f"{OUT.name}: {w}x{h} on {CANVAS[0]}x{CANVAS[1]}")
    if "--big" in sys.argv:
        big = Path(sys.argv[sys.argv.index("--big") + 1])
        big.mkdir(parents=True, exist_ok=True)
        Image.fromarray(canvas).resize((CANVAS[0] * 8, CANVAS[1] * 8), Image.NEAREST).save(big / "fittonia_grown.png")


if __name__ == "__main__":
    main()
