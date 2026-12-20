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
- grown, bitten: its outer fronds' tips notched (`carve`, from the
  manifest's `bites.sites`), each look `fern_grown_bitten_<left>_<right>.png`;
- grown, overgrown: its back and low fronds browned (the manifest's
  `overgrowth`; `art/pipeline/overgrowth.py`), each an overlay drying in from its tip,
  `fern_grown_over_<piece>_<k>.png`, to saw off with the shears;
- overgrown (old, unused: `draw_debris.py` takes its colors): its two big side fronds browned (the palette's bark and dirt,
  shade for shade, `DRY`) and sagging, with dead leaflets on the soil
  (`FALLEN`), to trim and rake.

To take fronds away, each pixel belongs to the frond whose outline holds it
(`FRONDS`, polygons in the grown fern's pixels traced on a grid, front
fronds last so they win; the painted outlines alone don't split them, as
their greens touch); anything in none is the base. Where a cut leaves a kept
pixel at the new edge, it becomes outline, so the fronds left stay outlined.

Between stages it's drawn `growFrames` frames a stage (the manifest's;
`fern_<stage>_g<k>.png`, k of growFrames of the way), so it's seen
growing: the curl lifts on a stem and opens into the fiddlehead
(`rising`); the stem grows taller and bows into the crook as its leaflets
open from the bottom up and a small curl pushes out of the soil beside it
(`crook(t)`); then the clump and first fronds (`unfurling`, the crook
behind them till they've covered it) and the rest of the fronds
(`filling`, the low ones first) grow out from the foot along the plant's
own pixels (`spreading`, `along`), their growing tips outlined.

Only the fern family (`fern0` the outline, darkest, to `fern6`), and bark
and dirt for the dried fronds, as `art/pipeline/build_plants.py` reads
them. Writes `art/source/fern_<stage>.png`; `--big` also writes them 6x
on moss for a look. Rerun it, then `build_plants.py`, after changing the
fern.
"""

from __future__ import annotations

import heapq
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/pipeline"))
from content import bitten_looks, grow_frames  # noqa: E402
from overgrowth import creeping, dried, safe  # noqa: E402
from regrowth import regrowing  # noqa: E402

SOURCE = ROOT / "art/source"
MANIFEST = json.loads((ROOT / "assets/content/plants/fern.json").read_text())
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
    """[img] with the fronds [names] gone ([cut])."""
    return cut(img, np.isin(owners(img), list(names)))


def cut(img: np.ndarray, gone: np.ndarray) -> np.ndarray:
    """[img] with the pixels [gone] cleared, the new edges outlined, and any
    outline left by the cut touching nothing green cleared (only near the
    cut: the base's own shade is dark too)."""
    img = img.copy()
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
    return [(int(round(a[0] + (b[0] - a[0]) * i / max(1, rows))), int(round(a[1] - i))) for i in range(rows + 1)]


def ease(t: float) -> float:
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def ease_in(t: float) -> float:
    """Starts gently and keeps its pace to the end, so nothing finishes
    early and holds."""
    t = min(1.0, max(0.0, t))
    return t * t * (2 - t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def emerging(s: Sprite, rows: list[str], x0: int, share: float) -> None:
    """[rows] (a curl) pushed up out of the soil, [share] of it showing."""
    n = int(round(len(rows) * ease_in(share)))
    if n:
        s.stamp(rows[:n], x0, FOOT[1] - n)


def curl() -> np.ndarray:
    s = Sprite()
    s.stamp(SMALL, FOOT[0] - 5, FOOT[1] - len(SMALL))
    return s.px


def rising(t: float) -> np.ndarray:
    """Between the curl and the fiddlehead, [t] of the way: the curl lifts
    on a growing stem, then opens out into the fiddlehead's head as the
    stem stands up to its height. Each half steps a pixel at a time at an
    even pace (`steady`), not eased: eased, its last pixels held for most
    of a second and it looked stuck just before the fiddlehead."""
    s = Sprite()
    if t < 0.5:
        lift = steady(t / 0.5, 8)
        y0 = FOOT[1] - len(SMALL) - lift
        if lift:
            s.stem(line((FOOT[0], FOOT[1] - 1), (FOOT[0], y0 + len(SMALL))))
            s.outline()
        s.stamp(SMALL, FOOT[0] - 5, y0)
        return s.px
    return fiddlehead(17 + steady((t - 0.5) / 0.5, 7))


def steady(share: float, steps: int) -> int:
    """How many of [steps] whole steps are taken [share] of the way, each
    taken an even share apart, the last only at the end."""
    return min(steps, int(share * steps + 1e-9))


def fiddlehead(height: int = 24) -> np.ndarray:
    s = Sprite()
    top = FOOT[1] - height
    hx = FOOT[0] - 3
    s.stem(line((FOOT[0] - 1, FOOT[1] - 1), (hx + HEAD_STEM[0], top + len(HEAD))))
    s.outline()
    s.stamp(HEAD, hx, top)
    return s.px


def crook(t: float = 1.0) -> np.ndarray:
    """The crook, or [t] of the way to it from the fiddlehead: its stem
    grows taller and bows over, leaflets open up it from the bottom, and a
    small curl pushes up out of the soil beside it."""
    s = Sprite()
    # Eased in only: eased out too, it reached the crook's shape frames
    # before the crook and sat there, looking stuck.
    grow = ease_in(t)
    top = FOOT[1] - int(round(lerp(24, 38, grow)))
    hx = FOOT[0] + int(round(lerp(-3, 3, grow)))
    neck = (hx + HEAD_STEM[0], top + len(HEAD))
    # Barely begun, the bow's lowest bend would be under the foot: it's
    # held at the foot, so the stem never goes below it.
    low = min(top + 26, FOOT[1] - 1)
    bowed = (
        line((FOOT[0] - 1, FOOT[1] - 1), (FOOT[0] - 2, low))
        + line((FOOT[0] - 2, min(top + 25, low)), (FOOT[0] + 1, top + 16))[1:]
        + line((FOOT[0] + 1, top + 15), neck)[1:]
    )
    straight = dict((y, x) for x, y in line((FOOT[0] - 1, FOOT[1] - 1), neck))
    pts = [(int(round(lerp(straight[y], x, grow))), y) for x, y in bowed]
    s.stem(pts)
    leafy = [p for p in pts if top + 13 <= p[1] <= top + 31][::3]
    leaves = ease_in((t - 0.3) / 0.7) * (len(leafy) + 3)
    for i, (x, y) in enumerate(leafy):
        if i >= leaves:  # the leaflets open from the bottom up
            break
        side = 1 if i % 2 else -1
        folded = y < top + 18 or i + 1.5 > leaves
        big = y > top + 25 and i + 3 <= leaves
        # (dx out from the stem, dy, shade) for a leaflet on the right.
        shape = [(1, 0, 4), (1, -1, 5)] if folded else [(1, 0, 4), (2, 0, 3), (1, -1, 5), (2, -1, 5), (3, -1, 4)]
        if big:
            shape += [(3, -2, 5), (4, -2, 4)]
        for dx, dy, k in shape:
            s.fill(x + 1 + dx if side > 0 else x - dx, y + dy, k)
    beside = FOOT[0] - 13
    side_curl = (t - 0.5) / 0.5
    emerging(s, [row.replace("0", ".") for row in SMALL], beside, side_curl)
    s.outline()
    s.stamp(HEAD, hx, top)
    emerging(s, SMALL, beside, side_curl)
    return s.px


def along(img: np.ndarray) -> np.ndarray:
    """How far each opaque pixel of [img] is from the foot through the
    plant's own pixels (a stem's, then a frond's, length), inf where clear
    or cut off from it."""
    solid = img[..., 3] > 0
    dist = np.full((H, W), np.inf)
    queue: list[tuple[float, int, int]] = []
    for y in range(FOOT[1] - 3, H):
        for x in range(FOOT[0] - 4, FOOT[0] + 5):
            if solid[y, x]:
                dist[y, x] = 0
                queue.append((0.0, x, y))
    heapq.heapify(queue)
    while queue:
        d, x, y = heapq.heappop(queue)
        if d > dist[y, x]:
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            nx, ny = x + dx, y + dy
            step = 1.414 if dx and dy else 1.0
            if 0 <= nx < W and 0 <= ny < H and solid[ny, nx] and dist[ny, nx] > d + step:
                dist[ny, nx] = d + step
                heapq.heappush(queue, (d + step, nx, ny))
    return dist


def spreading(img: np.ndarray, new: np.ndarray, share: dict[str, float]) -> np.ndarray:
    """[img] with only part of its pixels [new] grown, out from the foot
    along the plant ([along]): each owner's (frond's, or the base's) up to
    [share] of the way from the nearest of them to the furthest (by owner,
    0 for none), so
    an owner whose share is never under the one it grows from stays joined
    to it; its growing tip outlined."""
    own = owners(img)
    dist = along(img)
    reached = dist[new & np.isfinite(dist)]
    near, far = reached.min(), reached.max()
    gone = np.zeros((H, W), bool)
    for name in set(own[new]):
        reach = near - 1 + (far - near + 1) * ease(share.get(name, 0.0))
        gone |= new & (own == name) & (dist > reach)
    return cut(img, gone)


def unfurling(crooked: np.ndarray, fronds: np.ndarray, t: float) -> np.ndarray:
    """Between the crook and its first fronds, [t] of the way: the clump
    grows out from the soil round the crook, its fronds reaching out with
    it and its curl rising last, the crook behind them till they've
    mostly covered it."""
    clump = (t - 0.05) / 0.8
    reach = (t - 0.2) / 0.8
    grown = spreading(
        fronds,
        fronds[..., 3] > 0,
        {"base": clump, "curl": (t - 0.45) / 0.55} | {f: reach for f in ("front_left", "front_right", "mid_left")},
    )
    out = grown.copy()
    if t < 0.75:
        behind = (crooked[..., 3] > 0) & (grown[..., 3] == 0)
        out[behind] = crooked[behind]
    return out


NEW_FRONDS = {"back_left", "back_right", "mid_right", "low_left", "low_right"}


def filling(grown: np.ndarray, t: float) -> np.ndarray:
    """Between the first fronds and the grown fern, [t] of the way: the
    rest of its fronds reach out from its middle, the back ones first."""
    own = owners(grown)
    new = np.isin(own, list(NEW_FRONDS))
    order = {"low_left": -0.15, "low_right": -0.1, "mid_right": 0.0, "back_left": 0.1, "back_right": 0.15}
    share = {f: (t - start) / (1 - start) for f, start in order.items()}
    return spreading(grown, new, share)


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


# Each stage but the last part way to the next, `growFrames` a stage
# (`<stage>_g<k>`, k of growFrames of the way), so it's seen growing.
FRAMES = grow_frames(MANIFEST)


# Bites, grown (the manifest's `bites.sites`): each a few circles (x, y,
# radius in the canvas's pixels) on its left side, mirrored for its right,
# eaten in order: notches out of its outer fronds' tips at a grown
# ladybug's mouth height, the low one first, so its middle stays whole.
SITES = [[tuple(c) for c in site] for site in MANIFEST.get("bites", {}).get("sites", [])]
CRUMB = 20


def pieces(solid: np.ndarray) -> list[list[tuple[int, int]]]:
    """The pixels of [solid] in pieces, each joined side to side or corner
    to corner."""
    seen = np.zeros_like(solid)
    out = []
    for y0, x0 in zip(*np.nonzero(solid)):
        if seen[y0, x0]:
            continue
        seen[y0, x0] = True
        stack, piece = [(y0, x0)], []
        while stack:
            y, x = stack.pop()
            piece.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < H and 0 <= nx < W and solid[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
        out.append(piece)
    return out


def carve(img: np.ndarray, circles: list[tuple[float, float, float]]) -> np.ndarray:
    """[img] with [circles] bitten out of its fronds: every pixel whose
    middle is in one goes, then any left hanging by fewer than two sides
    and any crumb cut off from the plant, and the cut's edge is outlined
    (`FERN[0]`), so it reads as a notch."""
    out = img.copy()
    solid = out[..., 3] > 0
    ys, xs = np.mgrid[0:H, 0:W]
    gone = np.zeros_like(solid)
    for cx, cy, r in circles:
        gone |= (xs + 0.5 - cx) ** 2 + (ys + 0.5 - cy) ** 2 <= r * r
    gone &= solid
    solid &= ~gone
    while True:
        n = sum(np.roll(solid, s, a) for s, a in ((1, 0), (-1, 0), (1, 1), (-1, 1)))
        lone = solid & (n < 2)
        if not lone.any():
            break
        solid &= ~lone
        gone |= lone
    whole = pieces(img[..., 3] > 0)
    for piece in pieces(solid):
        if len(piece) < CRUMB and not any(len(p) == len(piece) and set(p) == set(piece) for p in whole):
            for y, x in piece:
                solid[y, x] = False
                gone[y, x] = True
    out[~solid] = 0
    near = np.zeros_like(gone)
    for s, a in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
        near |= np.roll(gone, s, a)
    out[solid & near, :3] = rgb(FERN[0])
    return out


def bitten(grown: np.ndarray, left: int, right: int) -> np.ndarray:
    """The grown fern with its first [left] bites taken from its left
    side and [right] from its right ([SITES])."""
    circles = [c for site in SITES[:left] for c in site]
    circles += [(W - x, y, r) for site in SITES[:right] for x, y, r in site]
    return carve(grown, circles)


def overgrowth(grown: np.ndarray) -> dict[str, np.ndarray]:
    """Its overgrowth (the manifest's `overgrowth`, `art/pipeline/
    overgrowth.py`): each piece, a frond of the grown fern, browned and
    drying in from its tip, `grown_over_<piece>_<k>`, k of its `frames`."""
    over = MANIFEST.get("overgrowth")
    if not over:
        return {}
    own, dist = owners(grown), along(grown)
    keep = safe(grown, [bitten(grown, l, r) for l, r in bitten_looks(MANIFEST)])
    out = {}
    for piece in over["pieces"]:
        name = piece["name"]
        looks = creeping(dried(grown, (own == name) & keep, FERN[0]), dist, over["frames"])
        for k, look in enumerate(looks, 1):
            out[f"grown_over_{name}_{k}"] = look
    return out


def main() -> None:
    big = Path(sys.argv[sys.argv.index("--big") + 1]) if "--big" in sys.argv else None
    grown = snap()
    crooked = crook()
    fronds = place(without(grown, NEW_FRONDS))
    stages = {
        "curl": curl(),
        "fiddlehead": fiddlehead(),
        "crook": crooked,
        "fronds": fronds,
        "grown": place(grown),
        "overgrown": overgrown(grown),
    }
    for l, r in bitten_looks(MANIFEST):
        stages[f"grown_bitten_{l}_{r}"] = bitten(place(grown), l, r)
    stages |= overgrowth(place(grown))
    frames = MANIFEST.get("bites", {}).get("regrowFrames", 0)
    for name, px in regrowing(place(grown), carve, SITES, frames, rgb(FERN[0])).items():
        stages[f"grown_regrow_{name}"] = px
    between = {
        "curl": rising,
        "fiddlehead": crook,
        "crook": lambda t: unfurling(crooked, fronds, t),
        "fronds": lambda t: filling(place(grown), t),
    }
    for name, draw in between.items():
        for k in range(1, FRAMES):
            stages[f"{name}_g{k}"] = draw(k / FRAMES)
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
