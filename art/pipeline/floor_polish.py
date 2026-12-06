"""Cleans the jar's fine floor up into pixel art (`build_background.py`).

The floor snapped at fine pixels (`fine_floor` in `build_background.py`) has
the painting's scale but not its craft: the moss is fine noise, its edges
fuzzy, its shading a soft gradient, the rocks airbrushed. `polish` redraws
it from the snap with passes that only choose colors already on the palette
and in the art (worked out in `art/studies/background_fine/`):

- orphans: a pixel with no same-colored neighbor up, down or to the side
  takes its neighbors' color; specks under SPECK pixels merge into what's
  around them (not in the soil, whose roots they'd break);
- silhouettes: where moss meets anything else, smoothed, but the fringe
  hanging over the soil (FRINGE) is left ragged;
- bands: each hill shaded in bands, the median of each pixel's step on the
  moss ramp (BAND_MEDIAN, BAND_PASSES; a median keeps the painted creases
  between hills, a blur melts them), in its MOSS_KEEP most used colors and
  its MOSS_DARK darkest; tufts BAND_KEEP or more steps off their band stay;
- scallops: along each edge where a lighter band sits over a darker one,
  bumps of the lighter hang into the darker (SCALLOP_*), clumps of moss
  rather than a contour;
- rims: a hill's top a step lighter, its foot over the dirt a step darker;
  blades: now and then a pixel or two of lighter moss standing up from a
  hill's top (BLADE_GAP);
- rocks: shaded as domes from their outlines, lit from the sun's side, in
  ROCK_BANDS of their own colors, a dark outline on their shadow side and
  foot and a small highlight;
- wall: the jar's back wall's brush streaks combed into clean runs in its
  WALL_KEEP most used colors.

Materials come from the colors' families and the occluder outlines (hills
and rocks, from `terrarium_map.dart`), never drawn by hand, so a rerun after
moving an occluder follows it. Every random choice is seeded.
"""

from __future__ import annotations

import colorsys
from collections import Counter

import numpy as np
from scipy import ndimage

SPECK = 4  # fine pixels: one-color clusters smaller than this merge away
FRINGE = 8  # fine pixels above the soil where the moss's fringe stays ragged
MOSS_KEEP = 6  # the moss's most used colors kept...
MOSS_DARK = 2  # ...and its darkest, the creases' depth
BAND_MEDIAN = 5  # fine pixels: the window a hill's bands are the median of
BAND_PASSES = 2
BAND_MAJORITY = 3  # a mode filter over the bands, so none is a sliver
BAND_KEEP = 2  # ramp steps a tuft may stand off its band and stay (plus one)
SCALLOP_W = (3, 6)  # fine pixels, low and high (each bump's own)
SCALLOP_H = (2, 3)
SCALLOP_GAP = (1, 4)
SCALLOP_SKIP = 0.3  # the share of spots along an edge left plain
SCALLOP_SEED = 5
BLADE_GAP = (3, 7)
BLADE_SEED = 7
ROCK_BANDS = 4
ROCK_LIGHT = np.array([-0.55, -0.6, 0.58])  # toward the sun: up-left, out
ROCK_DEPTH = 0.75  # a rock's half height, as a share of how tall it shows
# Its cast shadow on the dirt: an oval under its foot, as wide as the rock
# times ROCK_SHADOW_W, ROCK_SHADOW_H fine pixels tall, nudged away from the
# sun by ROCK_SHADOW_SHIFT of its width, in the dirt's darkest color there.
ROCK_SHADOW_W, ROCK_SHADOW_H, ROCK_SHADOW_SHIFT = 0.85, 5, 0.2
ROCK_ROUND = 0.9  # under 1 flattens its face toward the viewer
WALL_KEEP = 4
WALL_SMOOTH = (0.6, 5)  # fine pixels: down, across

N8 = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
N4 = [(0, -1), (-1, 0), (1, 0), (0, 1)]


class Palette:
    """The palette as indexes: each color's family and light."""

    def __init__(self, named: list[tuple[str, tuple[int, int, int]]]):
        self.names = [n for n, _ in named]
        self.rgb = np.array([c for _, c in named])
        self.family = np.array([n.rstrip("0123456789") for n in self.names])
        self.lum = self.rgb @ np.array([0.2126, 0.7152, 0.0722]) / 255
        # The moss ramp for rims and blades. moss8 (#c19a5d) is a tan the
        # palette's hue rule files under moss (the dirt's light speckle).
        self.moss = sorted(
            (i for i, f in enumerate(self.family) if f == "moss" and self._green(i)), key=lambda i: self.lum[i]
        )

    def _green(self, i: int) -> bool:
        _, l, s = colorsys.rgb_to_hls(*(self.rgb[i] / 255))
        return not (l > 0.5 and s < 0.5)

    def index(self, rgb: np.ndarray) -> np.ndarray:
        lut = {tuple(c): i for i, c in enumerate(self.rgb.tolist())}
        flat = rgb.reshape(-1, 3).astype(int)
        return np.array([lut[tuple(p)] for p in flat.tolist()]).reshape(rgb.shape[:2])


def inside(poly, x: float, y: float) -> bool:
    hit = False
    j = len(poly) - 1
    for i in range(len(poly)):
        (ax, ay), (bx, by) = poly[i], poly[j]
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            hit = not hit
        j = i
    return hit


def neighbors(a: np.ndarray, offsets) -> np.ndarray:
    """(len(offsets), h, w): [a] shifted to each pixel's neighbors."""
    p = np.pad(a, 1, mode="edge")
    h, w = a.shape
    return np.stack([p[1 + dy : 1 + dy + h, 1 + dx : 1 + dx + w] for dx, dy in offsets])


def mode_of(pal: Palette, values: np.ndarray, ok: np.ndarray, own: int) -> int:
    """The most common of [values] where [ok]; ties go to the one nearest
    [own] in light."""
    c = Counter(values[ok].tolist())
    if not c:
        return own
    top = max(c.values())
    return min((v for v, n in c.items() if n == top), key=lambda v: abs(pal.lum[v] - pal.lum[own]))


def mode_filter(a: np.ndarray, ok: np.ndarray, size: int) -> np.ndarray:
    """Each [ok] pixel takes the most common value of [a] among the [ok]
    pixels in its size x size window."""
    out = a.copy()
    best = np.full(a.shape, -1.0)
    for v in np.unique(a[ok]):
        n = ndimage.uniform_filter(((a == v) & ok).astype(float), size)
        win = ok & (n > best)
        out[win], best[win] = v, n[win]
    return out


def materials(pal, idx, region, occluders, soil_top):
    """Each floor pixel's material (moss, rock, ground, soil, wall; '' off
    the floor) and which outline it's in (-1 for none), outlines sorted back
    to front."""
    h, w = idx.shape
    occ = sorted(occluders, key=lambda o: o[2])
    label = np.full((h, w), -1)
    rocks = set()
    for k, (oid, poly, _) in enumerate(occ):
        if oid.endswith("Rock"):
            rocks.add(k)
        xs, ys = [p[0] for p in poly], [p[1] for p in poly]
        for y in range(max(0, int(min(ys))), min(h, int(max(ys)) + 1)):
            for x in range(max(0, int(min(xs))), min(w, int(max(xs)) + 1)):
                if inside(poly, x + 0.5, y + 0.5):
                    label[y, x] = k
    rows = np.arange(h)[:, None]
    mat = np.full((h, w), "", object)
    moss = region & (pal.family[idx] == "moss")
    mat[region] = "ground"
    mat[region & (rows >= soil_top)] = "soil"
    first = np.where(moss.any(0), moss.argmax(0), h)
    mat[region & (rows < first[None, :]) & ~moss] = "wall"
    mat[moss] = "moss"
    rock = region & ~moss & np.isin(label, list(rocks))
    # The painted rock runs a little past its outline (its lit top): take in
    # the pixels next to it in the rock's own colors.
    if rock.any():
        common = [c for c in np.unique(idx[rock]) if (idx[rock] == c).sum() >= 4]
        near = ndimage.binary_dilation(rock, iterations=4)
        for _ in range(4):
            grow = near & region & ~moss & ~rock & np.isin(idx, common) & ndimage.binary_dilation(rock)
            if not grow.any():
                break
            rock |= grow
    mat[rock] = "rock"
    return mat, label


def orphans(pal, idx, mat, rounds=2):
    out = idx.copy()
    for _ in range(rounds):
        lone = (mat != "") & (neighbors(out, N4) != out[None]).all(0)
        n8, m8 = neighbors(out, N8), neighbors(mat, N8)
        new = out.copy()
        for y, x in zip(*np.nonzero(lone)):
            new[y, x] = mode_of(pal, n8[:, y, x], m8[:, y, x] == mat[y, x], out[y, x])
        out = new
    return out


def specks(pal, idx, mat, size, rounds=3):
    out = idx.copy()
    for _ in range(rounds):
        changed = 0
        n8, m8 = neighbors(out, N8), neighbors(mat, N8)
        new = out.copy()
        for c in np.unique(out[mat != ""]):
            labels, count = ndimage.label((out == c) & (mat != ""))
            if count == 0:
                continue
            sizes = ndimage.sum(np.ones_like(labels), labels, range(1, count + 1))
            small = np.isin(labels, np.nonzero(sizes < size)[0] + 1)
            for y, x in zip(*np.nonzero(small)):
                ok = (m8[:, y, x] == mat[y, x]) & (n8[:, y, x] != c)
                v = mode_of(pal, n8[:, y, x], ok, c)
                if v != c:
                    new[y, x] = v
                    changed += 1
        out = new
        if not changed:
            break
    return out


def near_soil(mat, reach):
    soil = mat == "soil"
    out = np.zeros_like(soil)
    for k in range(1, reach + 1):
        out[:-k] |= soil[k:]
    return out


def silhouettes(pal, idx, mat):
    """Where moss meets anything else, a pixel goes to whichever side holds
    most of its 3 x 3; not the rocks or soil, nor the fringe over the soil."""
    out, m = idx.copy(), mat.copy()
    share = ndimage.uniform_filter((mat == "moss").astype(float), 3)
    flip = (
        (mat != "")
        & (mat != "rock")
        & (mat != "soil")
        & ~near_soil(mat, FRINGE)
        & (((mat == "moss") & (share < 4 / 9)) | ((mat != "moss") & (share > 5 / 9)))
    )
    n8, m8 = neighbors(idx, N8), neighbors(mat, N8)
    for y, x in zip(*np.nonzero(flip)):
        to_moss = mat[y, x] != "moss"
        side = (m8[:, y, x] == "moss") if to_moss else ((m8[:, y, x] != "moss") & (m8[:, y, x] != ""))
        out[y, x] = mode_of(pal, n8[:, y, x], side, idx[y, x])
        m[y, x] = "moss" if to_moss else next(t for t in m8[:, y, x] if t not in ("moss", ""))
    return out, m


def fewer_moss(pal, idx, mat):
    used = Counter(idx[mat == "moss"].tolist())
    dark = sorted(used, key=lambda i: pal.lum[i])[:MOSS_DARK]
    kept = sorted({*(c for c, _ in used.most_common(MOSS_KEEP)), *dark}, key=lambda i: pal.lum[i])
    out = idx.copy()
    for c in used:
        if c not in kept:
            out[(mat == "moss") & (idx == c)] = min(kept, key=lambda k: abs(pal.lum[k] - pal.lum[c]))
    return out


def bands(pal, idx, mat):
    out = idx.copy()
    moss = mat == "moss"
    used = sorted(set(idx[moss].tolist()), key=lambda i: pal.lum[i])
    rank = {c: k for k, c in enumerate(used)}
    r0 = np.zeros(idx.shape, int)
    r0[moss] = [rank[c] for c in idx[moss]]
    # Off the moss, each pixel takes its nearest moss pixel's step first.
    _, (iy, ix) = ndimage.distance_transform_edt(~moss, return_indices=True)
    filled = r0[iy, ix]
    for _ in range(BAND_PASSES):
        filled = ndimage.median_filter(filled, BAND_MEDIAN)
    band = mode_filter(np.where(moss, filled, -1), moss, BAND_MAJORITY)
    edge = moss & (neighbors(band, N8) != band[None]).any(0)
    edge = ndimage.binary_dilation(edge) & moss
    keep = moss & ~edge & (np.abs(r0 - band) >= BAND_KEEP + 1)
    out[moss] = np.array(used)[band[moss]]
    out[keep] = idx[keep]
    return out, band, used


def scallops(idx, mat, band, used):
    rng = np.random.default_rng(SCALLOP_SEED)
    out = idx.copy()
    h, w = idx.shape
    moss = mat == "moss"
    ys, xs = np.nonzero(moss[1:] & moss[:-1] & (band[:-1] > band[1:]))
    edges: dict[int, list[int]] = {}
    for y, x in zip(ys + 1, xs):
        edges.setdefault(int(x), []).append(int(y))
    x = 0
    while x < w:
        if x not in edges:
            x += 1
            continue
        bw = int(rng.integers(SCALLOP_W[0], SCALLOP_W[1] + 1))
        bh = int(rng.integers(SCALLOP_H[0], SCALLOP_H[1] + 1))
        skip = rng.random() < SCALLOP_SKIP
        for y0 in [] if skip else edges[x]:
            top = band[y0 - 1, x]
            for dx in range(min(bw, w - x)):
                xx = x + dx
                mid = 1 - abs((dx + 0.5) / bw * 2 - 1)
                hh = max(1, round(bh * (0.4 + 0.6 * mid))) if 0 < dx < bw - 1 else max(0, bh - 1)
                col = [yy for yy in edges.get(xx, []) if abs(yy - y0) <= 2]
                yy0 = col[0] if col else y0
                for dy in range(hh):
                    yy = yy0 + dy
                    if yy < h and moss[yy, xx] and band[yy, xx] < top:
                        out[yy, xx] = used[top]
        x += bw + int(rng.integers(SCALLOP_GAP[0], SCALLOP_GAP[1] + 1))
    return out


def rims(pal, idx, mat, label, top_row):
    out = idx.copy()
    h, w = idx.shape
    step = {c: k for k, c in enumerate(pal.moss)}
    for y in range(top_row + 1, h - 1):
        for x in range(w):
            if mat[y, x] != "moss" or idx[y, x] not in step:
                continue
            k = step[idx[y, x]]
            above = (mat[y - 1, x], label[y - 1, x])
            if above[0] != "moss" or above[1] != label[y, x] and above[1] < label[y, x]:
                out[y, x] = pal.moss[min(k + 1, len(pal.moss) - 1)]
            elif mat[y + 1, x] in ("ground", "rock", "soil"):
                out[y, x] = pal.moss[max(k - 1, 0)]
    return out


def blades(pal, idx, mat, label, top_row):
    rng = np.random.default_rng(BLADE_SEED)
    out = idx.copy()
    h, w = idx.shape
    step = {c: k for k, c in enumerate(pal.moss)}
    moss = mat == "moss"
    behind = np.vstack([np.ones((1, w), bool), ~moss[:-1] | ((label[:-1] != label[1:]) & (label[:-1] < label[1:]))])
    rim = moss & behind
    rim[: top_row + 2] = False
    x = 0
    while x < w:
        for y in np.nonzero(rim[:, x])[0]:
            if out[y, x] not in step or y < 3:
                continue
            k = min(step[out[y, x]] + 1, len(pal.moss) - 1)
            for dy in range(1, int(rng.integers(1, 3)) + 1):
                if mat[y - dy, x] in ("", "soil", "rock"):
                    break
                out[y - dy, x] = pal.moss[k]
        x += int(rng.integers(BLADE_GAP[0], BLADE_GAP[1] + 1))
    return out


def rocks(pal, idx, mat, label):
    """Each rock shaded as a round boulder: an ellipsoid as wide as the rock
    and as tall as its top is above its foot (the moss in front hides its
    bottom, so it isn't fitted to what shows), lit from the sun's side, in
    ROCK_BANDS of its own colors, so its bands are crescents; outlined in
    its darkest where it meets the dirt on its shadow side and foot (not
    where moss stands in front), its rim toward the sun its lightest band,
    and a small highlight."""
    out = idx.copy()
    light = ROCK_LIGHT / np.linalg.norm(ROCK_LIGHT)
    h, w = idx.shape
    for k in np.unique(label[mat == "rock"]):
        region = (mat == "rock") & (label == k)
        if region.sum() < 12:
            continue
        counts = Counter(idx[region].tolist())
        common = sorted((c for c, _ in counts.most_common(ROCK_BANDS + 3)), key=lambda i: pal.lum[i])
        pick = [common[round(t * (len(common) - 1) / (ROCK_BANDS - 1))] for t in range(ROCK_BANDS)]
        ys, xs = np.nonzero(region)
        cx, rx = (xs.min() + xs.max() + 1) / 2, (xs.max() - xs.min() + 1) / 2
        ry = (ys.max() - ys.min() + 1) * ROCK_DEPTH
        cy = ys.min() + ry
        yy, xx = np.mgrid[0:h, 0:w]
        u, v = (xx + 0.5 - cx) / rx, (yy + 0.5 - cy) / ry
        # Its outline's corners past the ellipse (its painted shadow under
        # it) go back to the dirt, in the dirt's darkest color around it.
        past = region & (u * u + v * v > 1)
        ring = ndimage.binary_dilation(region, iterations=3) & (mat == "ground")
        if past.any() and ring.any():
            dirt = sorted(Counter(idx[ring].tolist()).most_common(3), key=lambda c: pal.lum[c[0]])[0][0]
            out[past] = dirt
            mat[past] = "ground"
            region &= ~past
            ys, xs = np.nonzero(region)
        # Its cast shadow: the streaky dirt under it, one clean oval.
        ring = ndimage.binary_dilation(region, iterations=ROCK_SHADOW_H + 2) & (mat == "ground")
        if ring.any():
            dirt = sorted(Counter(idx[ring].tolist()).most_common(3), key=lambda c: pal.lum[c[0]])[0][0]
            foot = ys.max() + 0.5
            su = (xx + 0.5 - cx - ROCK_SHADOW_SHIFT * 2 * rx) / (rx * ROCK_SHADOW_W)
            sv = (yy + 0.5 - foot) / ROCK_SHADOW_H
            out[(su * su + sv * sv <= 1) & (mat == "ground")] = dirt
        z = np.sqrt(np.clip(1 - u * u - v * v, 0.02, 1))
        n = np.dstack([u / rx, v / ry, z / (rx * ROCK_ROUND)])
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        lit = (n * light).sum(-1)
        lo, hi = np.percentile(lit[region], [4, 97])
        t = np.clip((lit - lo) / max(hi - lo, 1e-6), 0, 0.999)
        b = mode_filter(np.where(region, (t * ROCK_BANDS).astype(int), -1), region, 3)
        out[region] = np.array(pick)[b[region]]
        darkest = min(counts, key=lambda i: pal.lum[i])
        lightest = max(counts, key=lambda i: pal.lum[i])
        shadow = np.percentile(lit[region], 50)
        for y, x in zip(ys, xs):
            outside = [
                (y + dy, x + dx)
                for dx, dy in N4
                if 0 <= y + dy < h and 0 <= x + dx < w and not region[y + dy, x + dx]
            ]
            if not outside:
                continue
            on_dirt = any(mat[p] in ("ground", "wall", "") for p in outside)
            below = not region[min(y + 1, h - 1), x] and mat[min(y + 1, h - 1), x] != "moss"
            if on_dirt and (lit[y, x] < shadow or below):
                out[y, x] = darkest
        inner = region & ~(region & ~ndimage.binary_erosion(region))
        if inner.any():
            out[inner & (lit >= np.percentile(lit[inner], 96))] = lightest
    return out


def comb_wall(pal, idx, mat):
    out = idx.copy()
    wall = mat == "wall"
    if not wall.any():
        return out
    kept = sorted((c for c, _ in Counter(idx[wall].tolist()).most_common(WALL_KEEP)), key=lambda i: pal.lum[i])
    lum = np.where(wall, pal.lum[idx], 0)
    s = ndimage.gaussian_filter(lum, WALL_SMOOTH) / np.maximum(ndimage.gaussian_filter(wall.astype(float), WALL_SMOOTH), 1e-6)
    q = np.abs(s[..., None] - pal.lum[kept][None, None]).argmin(-1)
    out[wall] = np.array(kept)[q[wall]]
    return out


def polish(art: np.ndarray, region: np.ndarray, named, occluders, floor_top: int, soil_top: int) -> np.ndarray:
    """[art] (RGB, on the palette) with its floor, the pixels in [region],
    redrawn. [occluders] are (id, outline, baseY) in [art]'s pixels;
    [floor_top] and [soil_top] are rows of it."""
    pal = Palette(named)
    region = region.copy()
    region[:floor_top] = False
    idx = pal.index(art)
    mat, label = materials(pal, idx, region, occluders, soil_top)
    out = orphans(pal, idx, mat)
    out, mat = silhouettes(pal, out, mat)
    out = fewer_moss(pal, out, mat)
    out, band, used = bands(pal, out, mat)
    out = rocks(pal, out, mat, label)
    out = comb_wall(pal, out, mat)
    out = np.where(mat == "soil", out, specks(pal, out, mat, SPECK))
    out = orphans(pal, out, mat, 1)
    out = scallops(out, mat, band, used)
    out = rims(pal, out, mat, label, floor_top)
    out = blades(pal, out, mat, label, floor_top)
    return pal.rgb[out].astype(np.uint8)
