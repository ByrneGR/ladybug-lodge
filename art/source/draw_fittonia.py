"""Makes the fittonia's sprite from its painting, on the palette.

    .venv/bin/python art/source/draw_fittonia.py [--big <dir>]

A fittonia (nerve plant): a low mound of round leaves netted with pink
veins, a lime curl of new leaves in its middle. Four stages, every one on
an 82 x 66 canvas with its foot at (41, 56), where its stems leave the soil
(its front leaves spill forward past it onto the moss), so it stays put on
its plot:

- sprout: two small lime seed leaves on a short stem, a pink midrib each;
- pair: those leaves grown and greener, and a second pair across them (one
  up and back, one forward), four in a cross, their first side veins;
- mound: the grown plant's six low leaves round its lime curl (`MOUND`,
  the rest cut away, `without`);
- grown: the painting's clump, shrunk (below); and bitten, its outer
  leaves notched (`carve`, from the manifest's `bites.sites`), each look
  `fittonia_grown_bitten_<left>_<right>.png`; and overgrown, old leaves
  browned (the manifest's `overgrowth`; `art/pipeline/overgrowth.py`), each
  an overlay drying in from its tip, `fittonia_grown_over_<piece>_<k>.png`,
  to saw off with the shears.

The sprout and pair are drawn here leaf by leaf (`Leaf`: a rounded oval
from its stalk, lit on the side toward the sun, its midrib and side veins
pink, outlined), so the frames between them can grow each leaf smoothly.
Between stages it's drawn `growFrames` frames a stage (the manifest's;
`fittonia_<stage>_g<k>.png`, k of growFrames of the way), so it's seen
growing: the seed leaves swell and green on a stem that lifts, and the
second pair pushes out between them (`sprouting`); the mound's leaves grow
out from the foot along the plant's own pixels, the pair behind them till
they've covered it (`mounding`); then the rest of the leaves reach out
from the mound, the low ones first (`filling`), their growing edges
outlined. To cut leaves away, each pixel belongs to the leaf whose outline
holds it (`LEAVES_AT`, polygons in the grown plant's pixels, front leaves
last); anything in none is the base (its dark stems and the shade between
leaves).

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

`--big <dir>` also writes every stage and frame eight times over on moss, to
look at. Rerun it, then `build_plants.py`, after changing the fittonia.
"""

from __future__ import annotations

import heapq
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "art/pipeline"))
from content import bitten_looks, grow_frames  # noqa: E402
from overgrowth import creeping, dried, safe  # noqa: E402
from regrowth import regrowing  # noqa: E402

PALETTE = ROOT / "art/palette/palette.json"
REFERENCE = HERE / "fittonia_reference.webp"
MANIFEST = json.loads((ROOT / "assets/content/plants/fittonia.json").read_text())

# The canvas, where the shrunk painting sits on it, and how wide it's shrunk
# to. Keep in step with the manifest's `size` and `foot`.
CANVAS = (82, 66)
W, H = CANVAS
FOOT = (41, 56)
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


# --- its leaves ----------------------------------------------------------------

# Each leaf of the grown plant, in its pixels (x, y): back leaves first,
# then front, so front ones win where they overlap.
LEAVES_AT: dict[str, list[tuple[float, float]]] = {
    "back_right": [(55, 10), (69, 12), (69, 21), (60, 22), (55, 18)],
    "far_right": [(66, 34), (81, 36), (81, 50), (69, 50), (65, 43)],
    "top": [(30, 0), (56, 0), (56, 23), (44, 23), (36, 21), (30, 12)],
    "upper_left": [(15, 10), (32, 10), (38, 19), (37, 34), (25, 34), (15, 24)],
    "far_left": [(1, 18), (16, 18), (20, 28), (12, 34), (1, 30)],
    "right": [(50, 18), (75, 18), (75, 37), (59, 38), (50, 31)],
    "curl": [(37, 21), (50, 21), (54, 28), (54, 39), (39, 39), (36, 32)],
    "lower_left": [(5, 31), (36, 31), (36, 44), (26, 51), (10, 55), (5, 50)],
    "lower_right": [(40, 36), (67, 36), (68, 60), (52, 61), (40, 48)],
    "front": [(22, 49), (40, 49), (40, 58), (30, 66), (22, 60)],
}
# The mound's leaves: the low ones round the curl.
MOUND = {"curl", "right", "lower_left", "lower_right", "front"}


def inside(poly, x: float, y: float) -> bool:
    hit = False
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            hit = not hit
    return hit


def owners(img: np.ndarray, pal: dict[str, np.ndarray]) -> np.ndarray:
    """Each opaque pixel's leaf, or "base"; "" where clear. A leaf's own
    colors just outside every outline go to the nearest leaf, so its rim
    goes with it; only the outline and darkest green in none is base."""
    out = np.full((H, W), "", dtype=object)
    loose = []
    for y, x in zip(*np.nonzero(img[..., 3])):
        out[y, x] = "base"
        for name, poly in LEAVES_AT.items():
            if inside(poly, x + 0.5, y + 0.5):
                out[y, x] = name
        if out[y, x] == "base" and not any((img[y, x, :3] == pal[n]).all() for n in (OUTLINE, "nerve1")):
            loose.append((y, x))
    owned = [(y, x) for y, x in zip(*np.nonzero(img[..., 3])) if out[y, x] not in ("", "base")]
    for y, x in loose:
        ny, nx = min(owned, key=lambda p: (p[0] - y) ** 2 + (p[1] - x) ** 2)
        out[y, x] = out[ny, nx]
    return out


def cut(img: np.ndarray, gone: np.ndarray, pal: dict[str, np.ndarray]) -> np.ndarray:
    """[img] with the pixels [gone] cleared, the new edges outlined, and any
    outline left by the cut touching no leaf cleared (only near the cut:
    the base's own shade is outline too), then any crumb (`CRUMB` pixels or
    fewer) left apart from the rest."""
    img = img.copy()
    img[gone] = 0
    ink = np.append(pal[OUTLINE], 255).astype(np.uint8)
    for y, x in zip(*np.nonzero(img[..., 3])):
        if any(0 <= nx < W and 0 <= ny < H and gone[ny, nx] for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))):
            img[y, x] = ink
    near_cut = np.zeros_like(gone)
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            near_cut |= np.roll(np.roll(gone, dy, 0), dx, 1)
    dark = (img[..., :3] == pal[OUTLINE]).all(-1) & (img[..., 3] > 0) & near_cut
    for _ in range(2):
        for y, x in zip(*np.nonzero(dark)):
            near = img[max(0, y - 1) : y + 2, max(0, x - 1) : x + 2]
            leafy = (near[..., 3] > 0) & ~(near[..., :3] == pal[OUTLINE]).all(-1)
            if not leafy.any():
                img[y, x] = 0
                dark[y, x] = False
    for crumb in pieces(img[..., 3] > 0):
        if len(crumb) <= CRUMB:
            for y, x in crumb:
                img[y, x] = 0
    return img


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


def without(img: np.ndarray, names: set[str], pal: dict[str, np.ndarray]) -> np.ndarray:
    """[img] with the leaves [names] gone."""
    return cut(img, np.isin(owners(img, pal), list(names)), pal)


def along(img: np.ndarray) -> np.ndarray:
    """How far each opaque pixel of [img] is from the foot through the
    plant's own pixels, inf where clear or cut off from it."""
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


def spreading(img: np.ndarray, new: np.ndarray, share: dict[str, float], pal: dict[str, np.ndarray]) -> np.ndarray:
    """[img] with only part of its pixels [new] grown, out from the foot
    along the plant ([along]): each owner's (leaf's, or the base's) up to
    [share] of the way from the nearest of them to the furthest (0 for
    none); its growing edge outlined."""
    own = owners(img, pal)
    dist = along(img)
    reached = dist[new & np.isfinite(dist)]
    near, far = reached.min(), reached.max()
    gone = new & ~np.isfinite(dist)
    for name in set(own[new]):
        reach = near - 1 + (far - near + 1) * ease(share.get(name, 0.0))
        gone |= new & (own == name) & (dist > reach)
    return cut(img, gone, pal)


# --- the young stages, drawn ---------------------------------------------------


def ease(t: float) -> float:
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


# The sun, from the upper left: a leaf's side facing it is a shade lighter.
SUN = (-0.6, -0.8)


class Leaf:
    """A rounded oval leaf from its stalk at [base], pointing [angle]
    degrees (0 right, 90 up), [length] long and [width] across (fractional,
    so it grows smoothly); [young] (0 to 1) how lime it still is; [veins]
    (0 to 1) how far its side veins have come in."""

    def __init__(self, base, angle, length, width, young=0.0, veins=0.0):
        self.base, self.angle, self.length, self.width = base, angle, length, width
        self.young, self.veins = young, veins

    def pixels(self) -> dict[tuple[int, int], str]:
        if self.length < 1.5:
            return {}
        a = math.radians(self.angle)
        d = (math.cos(a), -math.sin(a))
        n = (math.sin(a), math.cos(a))
        lit = 1 if n[0] * SUN[0] + n[1] * SUN[1] > 0 else -1  # which side faces the sun
        stalk = 0.8
        blade = self.length - stalk
        out: dict[tuple[int, int], str] = {}
        r = int(self.length + 2)
        bx, by = self.base
        for y in range(int(by) - r, int(by) + r + 1):
            for x in range(int(bx) - r, int(bx) + r + 1):
                px, py = x + 0.5 - bx, y + 0.5 - by
                u = px * d[0] + py * d[1]
                v = px * n[0] + py * n[1]
                if u < 0 or u > self.length:
                    continue
                if u < stalk:
                    if abs(v) < 0.6:
                        out[(x, y)] = "nerve3"
                    continue
                s = (u - stalk) / blade
                half = self.width / 2 * (4 * s * (1 - s)) ** 0.55 * (1.08 - 0.16 * s)
                if abs(v) > max(half, 0.5):
                    continue
                side = v * lit  # > 0 on the sunny side
                k = 4 + (1 if side > 0.3 else 0) - (1 if side < -0.4 * half else 0) + (1 if s > 0.75 and side > -0.3 else 0)
                k = min(7, k + round(2 * self.young))
                out[(x, y)] = f"nerve{k}"
                if self.length >= 4.5 and abs(v) < 0.5 and 0.08 < s < 0.85:
                    out[(x, y)] = "rose9" if self.young < 0.5 else "blush0"
                elif self.veins > 0 and abs(v) < half - 0.6 and s < 0.25 + 0.6 * self.veins:
                    step = 3.0
                    t = (u - stalk - abs(v) * 0.9) / step
                    if 0.4 < t and abs(t - round(t)) < 0.17:
                        out[(x, y)] = "coral1" if side > 0 else "coral0"
        return out


class Sprite:
    def __init__(self, pal: dict[str, np.ndarray]) -> None:
        self.pal = pal
        self.px = np.zeros((H, W, 4), np.uint8)

    def put(self, pixels: dict[tuple[int, int], str], ring: bool = True, soil: bool = False) -> None:
        """[pixels] over what's drawn, ringed in the outline (but not along
        the soil if [soil]: rows from the foot down)."""
        if ring:
            edge = set()
            for x, y in pixels:
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if (nx, ny) not in pixels and not (soil and ny >= FOOT[1]):
                        edge.add((nx, ny))
            for x, y in edge:
                self.fill(x, y, OUTLINE)
        for (x, y), name in pixels.items():
            self.fill(x, y, name)

    def fill(self, x: int, y: int, name: str) -> None:
        if 0 <= x < W and 0 <= y < H:
            self.px[y, x, :3] = self.pal[name]
            self.px[y, x, 3] = 255


def stem(height: float) -> dict[tuple[int, int], str]:
    """A stem a pixel wide from the foot up [height] rows, lit at the top."""
    rows = int(round(height))
    return {(FOOT[0], FOOT[1] - 1 - i): ("nerve4" if i >= rows / 2 else "nerve3") for i in range(rows)}


def young_plant(pal, t: float) -> np.ndarray:
    """The sprout (t 0) to the pair (t 1): its seed leaves swell and green
    on a stem that lifts, and the second pair pushes out between them, the
    one standing up first, then the one coming forward."""
    s = Sprite(pal)
    tall = lerp(4, 8, ease(t))
    top = (FOOT[0] + 0.5, FOOT[1] - tall)
    s.put(stem(tall), soil=True)
    first = ease(t)
    young = 1 - ease((t - 0.2) / 0.6)
    veins = ease((t - 0.5) / 0.5)
    back = ease((t - 0.3) / 0.55)
    front = ease((t - 0.5) / 0.5)
    leaves = [Leaf((top[0] + 0.3, top[1]), 94, lerp(0, 11, back), lerp(0, 8, back), young=1 - back * 0.8, veins=veins)]
    for angle, nudge in ((158, -0.3), (22, 0.6)):
        leaves.append(Leaf((top[0] + nudge, top[1] + 0.5), lerp(angle + (-25 if angle > 90 else 25), angle, first),
                           lerp(6.5, 13, first), lerp(4.5, 8.5, first), young=young, veins=veins))
    leaves.append(Leaf((top[0] + 0.2, top[1] + 0.5), -72, lerp(0, 8, front), lerp(0, 7.5, front), young=1 - front * 0.8, veins=veins))
    for leaf in leaves:
        s.put(leaf.pixels())
    return s.px


def mounding(pair: np.ndarray, mound: np.ndarray, t: float, pal) -> np.ndarray:
    """Between the pair and the mound, [t] of the way: the mound's leaves
    grow out from the foot round the pair, its curl rising last, the pair
    behind them till they've mostly covered it."""
    # Each part's done only as it reaches the mound (t of 1), so it never
    # sits finished for its last frames.
    reach = (t - 0.05) / 0.95
    grown = spreading(
        mound,
        mound[..., 3] > 0,
        {"base": (t + 0.1) / 1.1, "curl": (t - 0.35) / 0.65} | {f: reach for f in MOUND - {"curl"}},
        pal,
    )
    out = grown.copy()
    if t < 0.8:
        behind = (pair[..., 3] > 0) & (grown[..., 3] == 0)
        out[behind] = pair[behind]
    return out


def filling(mound: np.ndarray, grown: np.ndarray, t: float, pal) -> np.ndarray:
    """Between the mound and the grown plant, [t] of the way: the rest of
    its leaves reach out from the mound, the low ones first. Nothing of the
    mound is taken away."""
    new = (grown[..., 3] > 0) & (mound[..., 3] == 0)
    order = {"base": -0.4, "far_left": -0.3, "far_right": -0.25, "upper_left": -0.15, "back_right": -0.1, "top": 0.0}
    # The mound's own leaves' rims, cut with the leaves round them, come
    # back at once.
    share = {f: 1.0 for f in MOUND} | {f: (t - start) / (1 - start) for f, start in order.items()}
    return spreading(grown, new, share, pal)


# Each stage but the last part way to the next, `growFrames` a stage
# (`<stage>_g<k>`, k of growFrames of the way), so it's seen growing.
FRAMES = grow_frames(MANIFEST)


def painted(pal: dict[str, np.ndarray]) -> np.ndarray:
    """The grown plant: the painting shrunk, on the canvas."""
    names = shrink(np.asarray(Image.open(REFERENCE).convert("RGBA")), WIDTH, pal)
    h, w = names.shape
    canvas = np.zeros((H, W, 4), np.uint8)
    if w + AT[0] > W or h + AT[1] > H:
        sys.exit(f"{w}x{h} at {AT} doesn't fit the {CANVAS} canvas")
    for y in range(h):
        for x in range(w):
            if names[y, x]:
                canvas[AT[1] + y, AT[0] + x, :3] = pal[names[y, x]]
                canvas[AT[1] + y, AT[0] + x, 3] = 255
    return canvas


# Bites, grown (the manifest's `bites.sites`): each a few circles (x, y,
# radius in the canvas's pixels) on its left side, mirrored for its right,
# eaten in order: notches out of its outer leaves, low ones first, so its
# curl stays whole.
SITES = [[tuple(c) for c in site] for site in MANIFEST.get("bites", {}).get("sites", [])]


def carve(img: np.ndarray, circles: list[tuple[float, float, float]], pal) -> np.ndarray:
    """[img] with [circles] bitten out of its leaves: every pixel whose
    middle is in one goes, then any left hanging by fewer than two sides,
    and the cut's edge is outlined (`OUTLINE`), so it reads as a notch."""
    out = img.copy()
    solid = out[..., 3] > 0
    ys, xs = np.mgrid[0:H, 0:W]
    cut = np.zeros_like(solid)
    for cx, cy, r in circles:
        cut |= (xs + 0.5 - cx) ** 2 + (ys + 0.5 - cy) ** 2 <= r * r
    cut &= solid
    solid &= ~cut
    while True:
        n = sum(np.roll(solid, s, a) for s, a in ((1, 0), (-1, 0), (1, 1), (-1, 1)))
        lone = solid & (n < 2)
        if not lone.any():
            break
        solid &= ~lone
        cut |= lone
    # A crumb cut off from the plant goes too.
    whole = pieces(img[..., 3] > 0)
    for piece in pieces(solid):
        if len(piece) < CRUMB and not any(len(p) == len(piece) and set(p) == set(piece) for p in whole):
            for y, x in piece:
                solid[y, x] = False
                cut[y, x] = True
    out[~solid] = 0
    near = np.zeros_like(cut)
    for s, a in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
        near |= np.roll(cut, s, a)
    rim = solid & near
    out[rim, :3] = pal[OUTLINE]
    return out


def bitten(grown: np.ndarray, left: int, right: int, pal) -> np.ndarray:
    """The grown plant with its first [left] bites taken from its left
    side and [right] from its right ([SITES])."""
    circles = [c for site in SITES[:left] for c in site]
    circles += [(W - x, y, r) for site in SITES[:right] for x, y, r in site]
    return carve(grown, circles, pal)


def overgrowth(grown: np.ndarray, pal) -> dict[str, np.ndarray]:
    """Its overgrowth (the manifest's `overgrowth`; `art/pipeline/
    overgrowth.py`): each piece, an old leaf of the grown plant, browned
    and drying in from its tip, `grown_over_<piece>_<k>`, k of its
    `frames`."""
    over = MANIFEST.get("overgrowth")
    if not over:
        return {}
    own, dist = owners(grown, pal), along(grown)
    keep = safe(grown, [bitten(grown, l, r, pal) for l, r in bitten_looks(MANIFEST)])
    out = {}
    for piece in over["pieces"]:
        name = piece["name"]
        looks = creeping(dried(grown, (own == name) & keep, OUTLINE), dist, over["frames"])
        for k, look in enumerate(looks, 1):
            out[f"grown_over_{name}_{k}"] = look
    return out


def main() -> None:
    pal = palette()
    big = Path(sys.argv[sys.argv.index("--big") + 1]) if "--big" in sys.argv else None
    grown = painted(pal)
    pair = young_plant(pal, 1.0)
    mound = without(grown, set(LEAVES_AT) - MOUND, pal)
    stages = {"sprout": young_plant(pal, 0.0), "pair": pair, "mound": mound, "grown": grown}
    for l, r in bitten_looks(MANIFEST):
        stages[f"grown_bitten_{l}_{r}"] = bitten(grown, l, r, pal)
    stages |= overgrowth(grown, pal)
    frames = MANIFEST.get("bites", {}).get("regrowFrames", 0)
    for name, px in regrowing(grown, lambda img, c: carve(img, c, pal), SITES, frames, pal[OUTLINE]).items():
        stages[f"grown_regrow_{name}"] = px
    between = {
        "sprout": lambda t: young_plant(pal, t),
        "pair": lambda t: mounding(pair, mound, t, pal),
        "mound": lambda t: filling(mound, grown, t, pal),
    }
    for name, draw in between.items():
        for k in range(1, FRAMES):
            stages[f"{name}_g{k}"] = draw(k / FRAMES)
    for name, px in stages.items():
        im = Image.fromarray(px)
        im.save(HERE / f"fittonia_{name}.png")
        if big:
            big.mkdir(parents=True, exist_ok=True)
            bg = Image.new("RGBA", im.size, (120, 160, 60, 255))
            bg.alpha_composite(im)
            bg.resize((W * 8, H * 8), Image.NEAREST).save(big / f"fittonia_{name}.png")
    print(f"{len(stages)} looks on {W}x{H}")


if __name__ == "__main__":
    main()
