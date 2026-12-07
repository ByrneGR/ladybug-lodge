"""Makes the fern's growth stages from its generated painting, on the palette.

    .venv/bin/python art/source/draw_fern.py [--big <dir>]

A lush Boston fern, from a curl in the soil to a clump of arching fronds as
wide as the log: six stages, every one on the same 102 x 72 canvas with its
foot at (50, 61), where the grown fern's base meets the soil (its front
fronds hang forward past it onto the moss), so it stays put on its plot.

The grown fern is `fern_reference.webp` (generated with the planter
painting as its style), snapped here 1:1 to the game's pixels (`snap`: its
grid, about 13 image pixels to one, found where its colors change most;
each cell's middle color; the magenta background and its pink fringe
cleared) and onto the palette's fern greens, the nearest of them. The rest
come from it, so they're the same plant:

- curl: a small curl just out of the soil (`SMALL`, drawn here);
- fiddlehead: the grown fern's own fiddlehead (`HEAD`, copied from its
  pixels) up on a stem;
- crook: a taller frond rising, then bowing over into the curl, little
  leaflets opening in pairs below it (wider lower down, still folded near
  the curl), a small curl beside it;
- fronds: the grown fern with only its two front fronds and its left one,
  round its fiddlehead (`without`);
- grown: the snapped fern;
- overgrown: its two big side fronds browned (the palette's bark and dirt,
  shade for shade, `DRY`) and sagging, with dead leaflets on the soil
  (`FALLEN`), to trim and rake.

To take fronds away, each pixel belongs to the frond whose outline holds it
(`FRONDS`, polygons in the grown fern's pixels traced on a grid, front
fronds last so they win; the painted outlines alone don't split them, as
their greens touch); anything in none is the base. Where a cut leaves a kept
pixel at the new edge, it becomes outline, so the fronds left stay outlined.

Only the fern family (`fern0` the outline, darkest, to `fern6`), and bark
and dirt for the dried fronds, as `art/pipeline/build_plants.py` reads
them. Writes `art/source/fern_<stage>.png`; `--big` also writes them 6x
on moss for a look. Rerun it, then `build_plants.py`, after changing the
fern.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

FERN = [f"fern{i}" for i in range(7)]  # the outline, then darkest to palest
# A browned frond, shade for shade.
DRY = ["bark3", "dirt0", "dirt1", "dirt2", "dirt3", "dirt4", "dirt5"]

W, H = 102, 72
FOOT = (50, 61)
PERIOD = 13.35  # the painting's pixels to one of the game's, about


def rgb(name: str) -> np.ndarray:
    h = PAL[name]
    return np.array([int(h[i : i + 2], 16) for i in (1, 3, 5)], np.uint8)


def rgba(name: str) -> np.ndarray:
    return np.append(rgb(name), 255).astype(np.uint8)


# --- the grown fern, snapped -------------------------------------------------


def edges(img: np.ndarray, axis: int) -> np.ndarray:
    """How much the color changes across each column (axis 1) or row (0)."""
    d = np.abs(np.diff(img.astype(float), axis=axis)).sum(-1)
    return d.sum(0 if axis == 1 else 1)


def grid(signal: np.ndarray) -> tuple[float, float]:
    """The period near PERIOD, and offset, whose lines land on the most change."""
    best = (0.0, PERIOD, 0.0)
    n = len(signal)
    for period in np.arange(PERIOD - 0.15, PERIOD + 0.15, 0.01):
        for offset in np.arange(0.0, period, 0.5):
            idx = np.round(np.arange(offset, n - 1, period)).astype(int)
            score = signal[idx].mean() - signal.mean()
            if score > best[0]:
                best = (score, period, offset)
    return best[1], best[2]


def snap() -> np.ndarray:
    """The painting at the game's grain, on the fern greens, cropped to it."""
    img = np.asarray(Image.open(SOURCE / "fern_reference.webp").convert("RGB"))
    px, ox = grid(edges(img, 1))
    py, oy = grid(edges(img, 0))
    cols, rows = int((img.shape[1] - ox) // px), int((img.shape[0] - oy) // py)
    out = np.zeros((rows, cols, 4), np.uint8)
    greens = np.array([rgb(n) for n in FERN], float)
    for r in range(rows):
        for c in range(cols):
            x0, y0 = ox + c * px, oy + r * py
            cell = img[int(y0 + py * 0.3) : int(y0 + py * 0.7) + 1, int(x0 + px * 0.3) : int(x0 + px * 0.7) + 1]
            color = np.median(cell.reshape(-1, 3), axis=0)
            if color[0] > color[1] + 10:  # magenta, or its pink fringe
                continue
            out[r, c] = rgba(FERN[int(((greens - color) ** 2).sum(1).argmin())])
    ys, xs = np.nonzero(out[..., 3])
    return out[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]


# --- its fronds ----------------------------------------------------------------

# Back fronds first, then front. In the grown fern's pixels (x, y).
FRONDS: dict[str, list[tuple[float, float]]] = {
    "back_left": [(14, 0), (47, 0), (47, 17), (40, 21), (30, 16), (14, 8)],
    "back_right": [(58, 0), (88, 0), (88, 9), (74, 19), (62, 19), (58, 13)],
    "mid_left": [(0, 14), (30, 14), (37, 23), (34, 31), (20, 34), (0, 37)],
    "mid_right": [(71, 14), (103, 20), (103, 40), (86, 40), (78, 33), (71, 25)],
    "low_left": [(0, 33), (18, 33), (26, 40), (21, 48), (10, 56), (0, 56)],
    "low_right": [(81, 35), (97, 38), (97, 57), (86, 57), (81, 46)],
    "curl": [(46, 8), (58, 8), (58, 19), (53, 30), (49, 30), (46, 19)],
    "front_left": [(16, 31), (44, 31), (47, 46), (40, 57), (30, 67), (14, 67)],
    "front_right": [(54, 33), (84, 33), (86, 52), (84, 67), (70, 67), (58, 50)],
}


def inside(poly, x: float, y: float) -> bool:
    hit = False
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            hit = not hit
    return hit


def owners(img: np.ndarray) -> np.ndarray:
    """Each opaque pixel's frond, or "base"; "" where clear."""
    h, w = img.shape[:2]
    out = np.full((h, w), "", dtype=object)
    for y, x in zip(*np.nonzero(img[..., 3])):
        out[y, x] = "base"
        for name, poly in FRONDS.items():
            if inside(poly, x + 0.5, y + 0.5):
                out[y, x] = name
    return out


def without(img: np.ndarray, names: set[str]) -> np.ndarray:
    """[img] with the fronds [names] gone, the new edges outlined, and any
    outline left by the cut touching nothing green cleared (only near the
    cut: the base's own shade is dark too)."""
    img = img.copy()
    gone = np.isin(owners(img), list(names))
    img[gone] = 0
    h, w = img.shape[:2]
    edge = [
        (x, y)
        for y, x in zip(*np.nonzero(img[..., 3]))
        if any(0 <= nx < w and 0 <= ny < h and gone[ny, nx] for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    ]
    for x, y in edge:
        img[y, x] = rgba(FERN[0])
    near_cut = np.zeros_like(gone)
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            near_cut |= np.roll(np.roll(gone, dy, 0), dx, 1)
    dark = (img[..., :3] == rgb(FERN[0])).all(-1) & (img[..., 3] > 0) & near_cut
    for _ in range(2):
        for y, x in zip(*np.nonzero(dark)):
            near = img[max(0, y - 1) : y + 2, max(0, x - 1) : x + 2]
            green = (near[..., 3] > 0) & ~(near[..., :3] == rgb(FERN[0])).all(-1)
            if not green.any():
                img[y, x] = 0
                dark[y, x] = False
    return img


def place(img: np.ndarray) -> np.ndarray:
    """The grown fern's pixels on the stage canvas (they share the foot)."""
    out = np.zeros((H, W, 4), np.uint8)
    out[: img.shape[0], : img.shape[1]] = img
    return out


# --- the young stages, drawn ---------------------------------------------------

# The grown fern's fiddlehead, copied from its pixels (columns 46 to 56,
# rows 9 to 18): FERN indices, "." clear. Its stem leaves its bottom at
# columns 5 and 6 (HEAD_STEM).
HEAD = [
    "....0000...",
    "..06555440.",
    "..06500440.",
    ".0651200440",
    ".0550550430",
    "00551450430",
    ".005550440.",
    "...0000540.",
    ".....0440..",
    "....04410..",
]
HEAD_STEM = (5, 10)  # the stem's top-left, just under the head

# A small curl just out of the soil, its stem at the bottom right.
SMALL = [
    "..0000..",
    ".055440.",
    "05000440",
    "05050030",
    "05500030",
    ".00.0430",
    "....0420",
    "....0310",
]


class Sprite:
    def __init__(self) -> None:
        self.px = np.zeros((H, W, 4), np.uint8)

    def fill(self, x: int, y: int, k: int) -> None:
        if 0 <= x < W and 0 <= y < H:
            self.px[y, x] = rgba(FERN[k])

    def stamp(self, rows: list[str], x0: int, y0: int) -> None:
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch != ".":
                    self.fill(x0 + dx, y0 + dy, int(ch))

    def stem(self, points: list[tuple[int, int]]) -> None:
        """A stem two pixels wide through [points] (its left column), lit
        on the left, darker toward the soil."""
        for i, (x, y) in enumerate(points):
            t = i / max(1, len(points) - 1)
            self.fill(x, y, 4 if t < 0.5 else 3)
            self.fill(x + 1, y, 3 if t < 0.5 else 2 if t < 0.85 else 1)

    def outline(self) -> None:
        """Rings everything drawn in the outline green, outside its edge,
        but not along the soil (rows from the foot down)."""
        a = self.px[..., 3] > 0
        ring = np.zeros_like(a)
        ring[1:] |= a[:-1]
        ring[:-1] |= a[1:]
        ring[:, 1:] |= a[:, :-1]
        ring[:, :-1] |= a[:, 1:]
        ring &= ~a
        ring[FOOT[1] :] = False
        self.px[ring] = rgba(FERN[0])


def line(a: tuple[float, float], b: tuple[float, float]) -> list[tuple[int, int]]:
    """Whole pixels from [a] up to [b], one a row."""
    rows = int(round(a[1] - b[1]))
    return [(int(round(a[0] + (b[0] - a[0]) * i / rows)), int(round(a[1] - i))) for i in range(rows + 1)]


def curl() -> np.ndarray:
    s = Sprite()
    s.stamp(SMALL, FOOT[0] - 5, FOOT[1] - len(SMALL))
    return s.px


def fiddlehead() -> np.ndarray:
    s = Sprite()
    top = FOOT[1] - 24
    hx = FOOT[0] - 3
    s.stem(line((FOOT[0] - 1, FOOT[1] - 1), (hx + HEAD_STEM[0], top + len(HEAD))))
    s.outline()
    s.stamp(HEAD, hx, top)
    return s.px


def crook() -> np.ndarray:
    s = Sprite()
    top = FOOT[1] - 38
    hx = FOOT[0] + 3
    neck = (hx + HEAD_STEM[0], top + len(HEAD))
    pts = (
        line((FOOT[0] - 1, FOOT[1] - 1), (FOOT[0] - 2, top + 26))
        + line((FOOT[0] - 2, top + 25), (FOOT[0] + 1, top + 16))[1:]
        + line((FOOT[0] + 1, top + 15), neck)[1:]
    )
    s.stem(pts)
    for i, (x, y) in enumerate([p for p in pts if top + 13 <= p[1] <= top + 31][::3]):
        side = 1 if i % 2 else -1
        folded, big = y < top + 18, y > top + 25
        # (dx out from the stem, dy, shade) for a leaflet on the right.
        shape = [(1, 0, 4), (1, -1, 5)] if folded else [(1, 0, 4), (2, 0, 3), (1, -1, 5), (2, -1, 5), (3, -1, 4)]
        if big:
            shape += [(3, -2, 5), (4, -2, 4)]
        for dx, dy, k in shape:
            s.fill(x + 1 + dx if side > 0 else x - dx, y + dy, k)
    beside = FOOT[0] - 13
    s.stamp([row.replace("0", ".") for row in SMALL], beside, FOOT[1] - len(SMALL))
    s.outline()
    s.stamp(HEAD, hx, top)
    s.stamp(SMALL, beside, FOOT[1] - len(SMALL))
    return s.px


# --- overgrown -----------------------------------------------------------------

# Dead leaflets fallen on the soil round the foot, for the rake: where each
# starts (x, y).
FALLEN = [(20, 64), (33, 67), (63, 66), (77, 63), (44, 69), (88, 67)]


def overgrown(grown: np.ndarray) -> np.ndarray:
    """The two big side fronds browned and sagging (lower the further out
    they reach, behind the rest), and dead leaflets on the soil."""
    own = owners(grown)
    dry = ("mid_left", "mid_right")
    shade = {tuple(rgb(n)): k for k, n in enumerate(FERN)}
    sag = np.zeros((H, W, 4), np.uint8)
    for y, x in zip(*np.nonzero(grown[..., 3])):
        if own[y, x] in dry:
            dy = int(round(max(0, abs(x - FOOT[0]) - 18) * 0.3))
            if y + dy < H:
                sag[y + dy, x] = rgba(DRY[shade[tuple(grown[y, x, :3])]])
    # Fill the one-pixel tears the sag opens between columns.
    for _ in range(2):
        for y in range(1, H - 1):
            for x in range(W):
                if sag[y, x, 3] == 0 and sag[y - 1, x, 3] and sag[y + 1, x, 3]:
                    sag[y, x] = sag[y - 1, x]
    # Each fallen leaflet: a lit top row over a darker, shifted underside.
    for x, y in FALLEN:
        for dx, dy, k in ((0, 0, 3), (1, 0, 5), (2, 0, 4), (1, 1, 2), (2, 1, 1), (3, 1, 0)):
            if 0 <= x + dx < W and 0 <= y + dy < H:
                sag[y + dy, x + dx] = rgba(DRY[k])
    rest = place(without(grown, set(dry)))
    out = sag.copy()
    out[rest[..., 3] > 0] = rest[rest[..., 3] > 0]
    return out


def main() -> None:
    big = Path(sys.argv[sys.argv.index("--big") + 1]) if "--big" in sys.argv else None
    grown = snap()
    stages = {
        "curl": curl(),
        "fiddlehead": fiddlehead(),
        "crook": crook(),
        "fronds": place(without(grown, {"back_left", "back_right", "mid_right", "low_left", "low_right"})),
        "grown": place(grown),
        "overgrown": overgrown(grown),
    }
    for name, px in stages.items():
        im = Image.fromarray(px)
        im.save(SOURCE / f"fern_{name}.png")
        if big:
            big.mkdir(parents=True, exist_ok=True)
            bg = Image.new("RGBA", im.size, (64, 90, 40, 255))
            bg.alpha_composite(im)
            bg.resize((W * 6, H * 6), Image.NEAREST).save(big / f"fern_{name}.png")


if __name__ == "__main__":
    main()
