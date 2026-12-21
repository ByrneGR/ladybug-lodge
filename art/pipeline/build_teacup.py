"""Snaps the teacup on the window's sill to the game's coarse grid and palette.

    python art/pipeline/build_teacup.py [--preview <dir>]

Its painting (`art/source/teacup/teacup_reference.webp`, generated art: a
cream cup with a scalloped teal band on its saucer, a dark brown outline,
on a clear background, or on white, cut away flood-filled in from the
edges so the cup's creams stay), cropped to the cup and split into `WIDTH` fine
pixels across (as tall as keeps its shape). Each pixel is clear if
most of its cell is, the outline (`OUTLINE`) if enough of its cell is the
painting's dark line (`LINE_SHARE`, so thin lines survive the shrink), and
otherwise its cell's median color locked to the palette's nearest in
`FAMILIES` (cream glaze, teal band, the tea's ambers). Then the outline is
closed round the silhouette and lone specks take their neighbors' color
(`despeckled`). Written to `assets/images/teacup.png`, a fine pixel each,
as the ladybug and plants are drawn (`COARSE` 2 would double a coarse
snap instead). Rerun it after changing the painting; never edit the
output.
"""

import json
import re
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

from lighting import PALETTE as OUT_JSON, load_palette

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source/teacup/teacup_reference.webp"
OUT = ROOT / "assets/images/teacup.png"

# Pixels across the cup and saucer, at `COARSE` fine pixels each.
WIDTH = 34
# Fine pixels a pixel of the snap: 1, the fine grain.
COARSE = 1
# The palette families it may use.
FAMILIES = ("cream", "lacquer", "bark", "wood", "glow")
# The outline's color, and how much of a cell must be dark line for it.
OUTLINE = "wood2"
LINE_SHARE = 0.3
# A pixel this close to white (each channel) is background.
WHITE = 236
# The painting's outline color, and how near a pixel must be to it to be
# line (by color, not darkness: the band's shaded teal is as dark).
LINE = (75, 42, 30)
LINE_NEAR = 60


def cut_out(rgb: np.ndarray) -> np.ndarray:
    """Whether each pixel is the cup: everything but the white reached from
    the image's edges."""
    h, w, _ = rgb.shape
    white = (rgb >= WHITE).all(-1)
    outside = np.zeros((h, w), bool)
    todo = deque()
    for x in range(w):
        todo.extend([(0, x), (h - 1, x)])
    for y in range(h):
        todo.extend([(y, 0), (y, w - 1)])
    while todo:
        y, x = todo.popleft()
        if not (0 <= y < h and 0 <= x < w) or outside[y, x] or not white[y, x]:
            continue
        outside[y, x] = True
        todo.extend([(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)])
    return ~outside


def snap(rgb: np.ndarray, solid: np.ndarray, palette: np.ndarray, names: list[str]) -> np.ndarray:
    ys, xs = np.nonzero(solid)
    top, bottom, left, right = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    cell = (right - left) / WIDTH
    height = round((bottom - top) / cell)
    line = ((rgb - np.array(LINE)) ** 2).sum(-1) < LINE_NEAR**2
    allowed = [i for i, n in enumerate(names) if re.sub(r"\d", "", n) in FAMILIES]
    outline = names.index(OUTLINE)
    out = np.full((height, WIDTH), -1)
    for j in range(height):
        for i in range(WIDTH):
            y0, y1 = int(top + j * cell), int(top + (j + 1) * cell)
            x0, x1 = int(left + i * cell), int(left + (i + 1) * cell)
            s = solid[y0:y1, x0:x1]
            if s.mean() < 0.5:
                continue
            dark = line[y0:y1, x0:x1] & s
            if dark.mean() >= LINE_SHARE:
                out[j, i] = outline
                continue
            colors = rgb[y0:y1, x0:x1][s & ~dark]
            median = np.median(colors, axis=0)
            d = ((palette[allowed].astype(float) - median) ** 2).sum(-1)
            out[j, i] = allowed[int(d.argmin())]
    # Close the outline round the silhouette.
    closed = out.copy()
    for j in range(height):
        for i in range(WIDTH):
            if out[j, i] < 0:
                continue
            for dj, di in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                y, x = j + dj, i + di
                if not (0 <= y < height and 0 <= x < WIDTH) or out[y, x] < 0:
                    closed[j, i] = outline
    return despeckled(closed, outline)


def despeckled(cells: np.ndarray, outline: int) -> np.ndarray:
    """Each lone pixel (not the outline) that matches none of the four
    beside it takes the color most of them have: specks of a stray shade
    read as noise at this size."""
    out = cells.copy()
    h, w = cells.shape
    for j in range(1, h - 1):
        for i in range(1, w - 1):
            c = cells[j, i]
            if c < 0 or c == outline:
                continue
            around = [cells[j + dj, i + di] for dj, di in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            if c in around:
                continue
            kept = [a for a in around if a >= 0 and a != outline]
            if kept:
                out[j, i] = max(set(kept), key=kept.count)
    return out


def main() -> None:
    preview = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    palette = load_palette().astype(np.uint8)
    names = [c["name"] for c in json.loads(OUT_JSON.read_text())["colors"]]
    rgba = np.asarray(Image.open(SOURCE).convert("RGBA"))
    rgb = rgba[..., :3].astype(float)
    # Its own clear background if it has one, else cut from its white.
    clear = rgba[..., 3] < 128
    solid = ~clear if clear.any() else cut_out(rgba[..., :3])
    cells = snap(rgb, solid, palette, names)
    h, w = cells.shape
    img = np.zeros((h, w, 4), np.uint8)
    img[cells >= 0, :3] = palette[cells[cells >= 0]]
    img[cells >= 0, 3] = 255
    fine = Image.fromarray(img).resize((w * COARSE, h * COARSE), Image.NEAREST)
    fine.save(OUT)
    if preview:
        preview.mkdir(parents=True, exist_ok=True)
        fine.resize((w * 24, h * 24), Image.NEAREST).save(preview / "teacup_x12.png")
    print(f"teacup: {w * COARSE} x {h * COARSE}")


if __name__ == "__main__":
    main()
