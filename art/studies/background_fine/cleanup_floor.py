"""Study: cleaning the fine floor up into pixel art.

    .venv/bin/python art/studies/background_fine/cleanup_floor.py

The 2x snap (`build_fine.py`) gets the floor's scale right but not its
craft: the moss is fine noise, its edges are fuzzy, its shading is a soft
gradient and the rock is airbrushed. This tries automatic passes over the
floor (below the window; the window is the shipped art doubled, as in the
middle path), each choosing only colors already on the palette and in the
art, at three strengths:

- light: orphans (a pixel with no same-colored neighbor up, down or to the
  side takes its neighbors' color) and specks (clusters of one color under
  `SPECK` pixels merge into what's around them);
- medium: also smooths the silhouettes (where moss meets dirt, wall or
  another hill), keeps fewer moss colors (`MOSS_KEEP`, the most used) and
  merges bigger specks;
- strong: also shades each hill in bands (its colors from its smoothed
  light, not pixel noise, with the tufts that stand out kept), gives each
  hill a lit rim along its top and a darker foot, and redraws the rocks in
  a few bands with a dark outline and a lit top.

Writes the art, its maps (`build_lighting.py --art --out`) and lit previews
to `cleanup/<level>/`, and comparisons to `cleanup/`.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "art/pipeline"))
sys.path.insert(0, str(HERE))

import build_lighting as bl  # noqa: E402
from build_fine import decode_gray, decode_normal, over, side_by_side, sprite, to_img  # noqa: E402
from light_model import light  # noqa: E402

OUT = HERE / "cleanup"
D = 2
FLOOR_TOP = 126 * D  # below the window (`WINDOW_BOTTOM`)
SOIL_TOP = 214 * D  # the soil seen through the glass (`GROUND_BOTTOM`)
SPECK = {"light": 3, "medium": 5, "strong": 6, "tufted": 4, "polished": 4}
# Tufts stamped over a hill's bands (`tufts`): L one moss step lighter than
# the band under it, M the band, D one darker; '.' leaves the band. Each is
# in fine pixels, its bottom row where it sits.
TUFTS = [
    [".L..", "LML.", "DMMD"],
    ["..L.", ".LML", "DMMD"],
    [".L.L", "LMLM", "DMMD"],
    ["L.", "MD"],
]
TUFT_STEP = (7, 4)  # fine pixels between tufts across and down, jittered
TUFT_SKIP = 0.35  # the share of grid spots left bare, so it isn't a carpet
MOSS_KEEP = 7
BAND_BLUR = 2.2  # fine pixels: how smooth a hill's light is for its bands
BAND_KEEP = 2  # ramp steps a tuft may stand out from its band and stay
ROCK_BANDS = 4

PAL = json.loads((ROOT / "art/palette/palette.json").read_text())["colors"]
NAMES = [c["name"] for c in PAL]
RGB = np.array([[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in PAL])
FAMILY = np.array([re.sub(r"\d+$", "", n) for n in NAMES])
LUM = RGB @ np.array([0.2126, 0.7152, 0.0722]) / 255


def ramp(family: str) -> list[int]:
    """A family's palette indexes, darkest first."""
    return sorted((i for i, f in enumerate(FAMILY) if f == family), key=lambda i: LUM[i])


# The moss ramp for tufts and rims: moss8 (#c19a5d) is a tan the palette's
# hue rule files under moss (the dirt's light speckle), not a green.
MOSS = [i for i in ramp("moss") if NAMES[i] != "moss8"]


def load(path: Path) -> tuple[np.ndarray, np.ndarray]:
    """Palette indexes (-1 where clear) and alpha."""
    a = np.asarray(Image.open(path).convert("RGBA"))
    lut = {tuple(c): i for i, c in enumerate(RGB.tolist())}
    idx = np.full(a.shape[:2], -1)
    for y, x in zip(*np.nonzero(a[..., 3] > 0)):
        idx[y, x] = lut[tuple(int(v) for v in a[y, x, :3])]
    return idx, a[..., 3]


def save(idx: np.ndarray, alpha: np.ndarray, path: Path) -> None:
    rgb = RGB[np.clip(idx, 0, None)].astype(np.uint8)
    Image.fromarray(np.dstack([rgb, alpha])).save(path)


def materials(idx: np.ndarray, alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Each floor pixel's material (moss, rock, ground, soil, wall; '' off
    the floor) and which hill or rock it's in (the front-most outline, -1
    for none)."""
    h, w = idx.shape
    occ = sorted(((i, [(x * D, y * D) for x, y in p], b * D) for i, p, b in bl.occluders()), key=lambda o: o[2])
    label = np.full((h, w), -1)
    rocks = set()
    for k, (oid, poly, _) in enumerate(occ):
        if oid.endswith("Rock"):
            rocks.add(k)
        xs, ys = [p[0] for p in poly], [p[1] for p in poly]
        for y in range(max(0, int(min(ys))), min(h, int(max(ys)) + 1)):
            for x in range(max(0, int(min(xs))), min(w, int(max(xs)) + 1)):
                if bl.inside(poly, x + 0.5, y + 0.5):
                    label[y, x] = k
    mat = np.full((h, w), "", object)
    floor = (np.arange(h)[:, None] >= FLOOR_TOP) & (alpha > 0)
    moss = floor & (idx >= 0) & (FAMILY[np.clip(idx, 0, None)] == "moss")
    mat[floor] = "ground"
    mat[floor & (np.arange(h)[:, None] >= SOIL_TOP)] = "soil"
    first = np.where(moss.any(0), moss.argmax(0), h)
    mat[floor & (np.arange(h)[:, None] < first[None, :]) & ~moss] = "wall"
    mat[moss] = "moss"
    rock = floor & ~moss & np.isin(label, list(rocks))
    # The painted rock runs a little past its outline (its lit top): take in
    # the pixels near it in the rock's own colors.
    if rock.any():
        colors = np.unique(idx[rock])
        rare = [c for c in colors if (idx[rock] == c).sum() >= 4]
        near = ndimage.binary_dilation(rock, iterations=4)
        for _ in range(4):
            grow = near & floor & ~moss & ~rock & np.isin(idx, rare) & ndimage.binary_dilation(rock)
            if not grow.any():
                break
            rock |= grow
    mat[rock] = "rock"
    return mat, label


N8 = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
N4 = [(0, -1), (-1, 0), (1, 0), (0, 1)]


def neighbors(a: np.ndarray, offsets) -> np.ndarray:
    """(len(offsets), h, w): [a] shifted to each pixel's neighbors (edges
    repeat)."""
    p = np.pad(a, 1, mode="edge")
    h, w = a.shape
    return np.stack([p[1 + dy : 1 + dy + h, 1 + dx : 1 + dx + w] for dx, dy in offsets])


def mode_of(values: np.ndarray, ok: np.ndarray, own: int) -> int:
    """The most common of [values] where [ok]; ties go to the one nearest
    [own] in light."""
    c = Counter(values[ok].tolist())
    if not c:
        return own
    top = max(c.values())
    return min((v for v, n in c.items() if n == top), key=lambda v: abs(LUM[v] - LUM[own]))


def orphans(idx: np.ndarray, mat: np.ndarray, rounds: int = 2) -> np.ndarray:
    """A pixel with no same-colored neighbor up, down or to the side takes
    the most common color of its eight neighbors of the same material."""
    out = idx.copy()
    for _ in range(rounds):
        n4 = neighbors(out, N4)
        lone = (mat != "") & (n4 != out[None]).all(0)
        n8, m8 = neighbors(out, N8), neighbors(mat, N8)
        new = out.copy()
        for y, x in zip(*np.nonzero(lone)):
            new[y, x] = mode_of(n8[:, y, x], m8[:, y, x] == mat[y, x], out[y, x])
        out = new
    return out


def specks(idx: np.ndarray, mat: np.ndarray, size: int, rounds: int = 3) -> np.ndarray:
    """Clusters of one color smaller than [size] pixels (4-connected) take
    the most common color around them, of the same material."""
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
                v = mode_of(n8[:, y, x], ok, c)
                if v != c:
                    new[y, x] = v
                    changed += 1
        out = new
        if not changed:
            break
    return out


def silhouettes(idx: np.ndarray, mat: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Smooths where moss meets anything else: a pixel goes to whichever
    side (moss or not) holds most of its 3 x 3, and takes that side's most
    common color around it."""
    out, m = idx.copy(), mat.copy()
    floor = mat != ""
    moss = (mat == "moss").astype(float)
    share = ndimage.uniform_filter(moss, 3)
    flip = floor & (mat != "rock") & (mat != "soil") & (((mat == "moss") & (share < 4 / 9)) | ((mat != "moss") & (share > 5 / 9)))
    n8, m8 = neighbors(idx, N8), neighbors(mat, N8)
    for y, x in zip(*np.nonzero(flip)):
        to_moss = mat[y, x] != "moss"
        side = (m8[:, y, x] == "moss") if to_moss else ((m8[:, y, x] != "moss") & (m8[:, y, x] != ""))
        v = mode_of(n8[:, y, x], side, idx[y, x])
        out[y, x] = v
        m[y, x] = "moss" if to_moss else next(t for t in m8[:, y, x] if t not in ("moss", ""))
    return out, m


def fewer_moss(idx: np.ndarray, mat: np.ndarray, keep: int, darkest: int = 0) -> np.ndarray:
    """Moss in only its [keep] most used colors (and its [darkest] darkest,
    the creases' depth): each other one goes to the nearest kept one in
    light."""
    used = Counter(idx[mat == "moss"].tolist())
    dark = sorted(used, key=lambda i: LUM[i])[:darkest]
    kept = sorted({*(c for c, _ in used.most_common(keep)), *dark}, key=lambda i: LUM[i])
    out = idx.copy()
    for c in used:
        if c not in kept:
            out[(mat == "moss") & (idx == c)] = min(kept, key=lambda k: abs(LUM[k] - LUM[c]))
    return out


def bands(idx: np.ndarray, mat: np.ndarray, label: np.ndarray) -> np.ndarray:
    """Each hill shaded in bands: its light smoothed over BAND_BLUR, then
    quantized to the moss colors it uses; a tuft that stands out BAND_KEEP
    or more ramp steps from its band keeps its color, so the texture shows
    as clusters on the bands, not as noise."""
    out = idx.copy()
    used = sorted(set(idx[mat == "moss"].tolist()), key=lambda i: LUM[i])
    rank = {c: k for k, c in enumerate(used)}
    for k in [*np.unique(label[mat == "moss"])]:
        region = (mat == "moss") & (label == k)
        if region.sum() < 20:
            continue
        lum = np.where(region, LUM[np.clip(idx, 0, None)], 0)
        smooth = ndimage.gaussian_filter(lum, BAND_BLUR) / np.maximum(ndimage.gaussian_filter(region.astype(float), BAND_BLUR), 1e-6)
        levels = LUM[used]
        nearest = np.abs(smooth[..., None] - levels[None, None]).argmin(-1)
        for y, x in zip(*np.nonzero(region)):
            band = nearest[y, x]
            if abs(rank[idx[y, x]] - band) < BAND_KEEP:
                out[y, x] = used[band]
    return out


def rims(idx: np.ndarray, mat: np.ndarray, label: np.ndarray) -> np.ndarray:
    """A lit rim along each hill's top (a moss pixel with something else,
    or another hill behind, right above it) one moss step lighter, and its
    foot (dirt right below) one step darker."""
    out = idx.copy()
    h, w = idx.shape
    step = {c: k for k, c in enumerate(MOSS)}
    for y in range(FLOOR_TOP + 1, h - 1):
        for x in range(w):
            if mat[y, x] != "moss":
                continue
            above, below = (mat[y - 1, x], label[y - 1, x]), (mat[y + 1, x], label[y + 1, x])
            if idx[y, x] not in step:
                continue
            k = step[idx[y, x]]
            if above[0] != "moss" or above[1] != label[y, x] and above[1] < label[y, x]:
                out[y, x] = MOSS[min(k + 1, len(MOSS) - 1)]
            elif below[0] in ("ground", "rock", "soil"):
                out[y, x] = MOSS[max(k - 1, 0)]
    return out


def tufts(idx: np.ndarray, mat: np.ndarray, label: np.ndarray, seed: int = 3) -> np.ndarray:
    """Moss tufts stamped over each hill's bands (TUFTS, on a jittered grid
    of TUFT_STEP, every other row offset), each wholly on one hill, colored
    from the band it sits on: the texture as deliberate clusters."""
    rng = np.random.default_rng(seed)
    out = idx.copy()
    h, w = idx.shape
    step = {c: k for k, c in enumerate(MOSS)}
    sx, sy = TUFT_STEP
    for row, y0 in enumerate(range(FLOOR_TOP, h, sy)):
        for x0 in range(-sx + (row % 2) * (sx // 2 + 1), w, sx):
            t = TUFTS[rng.integers(len(TUFTS))]
            if rng.random() < TUFT_SKIP:
                continue
            th, tw = len(t), len(t[0])
            x = x0 + int(rng.integers(-1, 2))
            y = y0 + int(rng.integers(0, 2))
            if x < 0 or y < 0 or x + tw > w or y + th > h:
                continue
            under = label[y : y + th, x : x + tw]
            if not (mat[y : y + th, x : x + tw] == "moss").all() or (under != under[0, 0]).any():
                continue
            common = Counter(idx[y : y + th, x : x + tw].ravel().tolist()).most_common(1)[0][0]
            if common not in step:
                continue
            band = step[common]
            for dy, line in enumerate(t):
                for dx, key in enumerate(line):
                    if key == ".":
                        continue
                    k = band + {"L": 1, "M": 0, "D": -1}[key]
                    out[y + dy, x + dx] = MOSS[min(max(k, 0), len(MOSS) - 1)]
    return out


def redraw_rocks(idx: np.ndarray, mat: np.ndarray, label: np.ndarray) -> np.ndarray:
    """Each rock in ROCK_BANDS bands of its own colors from its smoothed
    light, outlined in its darkest along its sides and bottom, and its top
    row its lightest."""
    out = idx.copy()
    for k in np.unique(label[mat == "rock"]):
        region = (mat == "rock") & (label == k)
        colors = sorted(set(idx[region].tolist()), key=lambda i: LUM[i])
        counts = Counter(idx[region].tolist())
        common = sorted((c for c, _ in counts.most_common(ROCK_BANDS + 2)), key=lambda i: LUM[i])
        pick = [common[round(t * (len(common) - 1) / (ROCK_BANDS - 1))] for t in range(ROCK_BANDS)]
        lum = np.where(region, LUM[np.clip(idx, 0, None)], 0)
        smooth = ndimage.gaussian_filter(lum, 3) / np.maximum(ndimage.gaussian_filter(region.astype(float), 3), 1e-6)
        lo, hi = np.percentile(smooth[region], [8, 92])
        t = np.clip((smooth - lo) / max(hi - lo, 1e-6), 0, 0.999)
        out[region] = np.array(pick)[(t[region] * ROCK_BANDS).astype(int)]
        darkest = min(colors, key=lambda i: LUM[i])
        lightest = max(colors, key=lambda i: LUM[i])
        inner = ndimage.binary_erosion(region)
        edge = region & ~inner
        ys, xs = np.nonzero(edge)
        top = ys.min() + (ys.max() - ys.min()) * 0.35
        for y, x in zip(ys, xs):
            above_out = not region[y - 1, x]
            if above_out and y < top:
                out[y, x] = lightest
            else:
                out[y, x] = darkest
    return out


# --- polish: the tufted floor, drawn more deliberately --------------------

POLISH_MEDIAN = 5  # fine pixels: the window a hill's bands are the median of
POLISH_PASSES = 2
POLISH_MAJORITY = 3  # band map mode filter size, so no band is a sliver
FRINGE = 8  # fine pixels above the soil where the moss's hanging fringe is kept
# Scallops along a band edge (`edge_tufts`): bumps of the lighter band
# hanging into the darker one, each W wide and H tall, every STEP or so.
SCALLOP_W = (3, 6)
SCALLOP_H = (2, 3)
SCALLOP_GAP = (1, 4)
# Blades on a hill's lit top (`top_blades`): a pixel or two of the next
# lighter moss poking up above the rim, every BLADE_GAP or so.
BLADE_GAP = (3, 7)
ROCK_LIGHT = np.array([-0.55, -0.6, 0.58])  # toward the sun: up-left, out


def near_soil(mat: np.ndarray, reach: int) -> np.ndarray:
    """Pixels with soil within [reach] rows below them."""
    soil = mat == "soil"
    out = np.zeros_like(soil)
    for k in range(1, reach + 1):
        out[:-k] |= soil[k:]
    return out


def polish_silhouettes(idx, mat):
    """`silhouettes`, but leaving the moss's fringe over the soil ragged."""
    out, m = silhouettes(idx, mat)
    keep = near_soil(mat, FRINGE) | (mat == "soil")
    out[keep], m[keep] = idx[keep], mat[keep]
    return out, m


def mode_filter(a: np.ndarray, ok: np.ndarray, size: int) -> np.ndarray:
    """Each [ok] pixel takes the most common value of [a] among the [ok]
    pixels in its size x size window."""
    out = a.copy()
    r = size // 2
    vals = np.unique(a[ok])
    best = np.full(a.shape, -1.0)
    for v in vals:
        n = ndimage.uniform_filter(((a == v) & ok).astype(float), size)
        win = ok & (n > best)
        out[win], best[win] = v, n[win]
    return out


def polish_bands(idx, mat, label):
    """Bands over all the moss at once (no seams where an outline cuts a
    painted hill), from the median of its steps, with the band map mode-filtered
    so every band is at least a few pixels across; tufts BAND_KEEP or more
    steps off their band stay, away from the band's edges."""
    out = idx.copy()
    moss = mat == "moss"
    used = sorted(set(idx[moss].tolist()), key=lambda i: LUM[i])
    rank = {c: k for k, c in enumerate(used)}
    # A median of each pixel's step on the ramp, not a blur: it takes out
    # the noise but keeps the painted creases between hills sharp. Off the
    # moss, each pixel takes its nearest moss pixel's step first.
    r0 = np.zeros(idx.shape, int)
    r0[moss] = [rank[c] for c in idx[moss]]
    _, (iy, ix) = ndimage.distance_transform_edt(~moss, return_indices=True)
    filled = r0[iy, ix]
    for _ in range(POLISH_PASSES):
        filled = ndimage.median_filter(filled, POLISH_MEDIAN)
    band = np.where(moss, filled, -1)
    band = mode_filter(band, moss, POLISH_MAJORITY)
    edge = moss & (neighbors(band, N8) != band[None]).any(0)
    edge = ndimage.binary_dilation(edge, iterations=1) & moss
    r = np.vectorize(lambda c: rank.get(c, 0))(np.where(moss, idx, used[0]))
    keep = moss & ~edge & (np.abs(r - band) >= BAND_KEEP + 1)
    out[moss] = np.array(used)[band[moss]]
    out[keep] = idx[keep]
    return out, band, used


def edge_tufts(idx, mat, band, used, seed=5):
    """Scallops along every band edge: where a lighter band sits above a
    darker one, bumps of the lighter hang down into the darker, so the edge
    reads as clumps of moss, not a contour."""
    rng = np.random.default_rng(seed)
    out = idx.copy()
    h, w = idx.shape
    moss = mat == "moss"
    lighter_above = moss[1:] & moss[:-1] & (band[:-1] > band[1:])
    # One edge row per column run: the darker pixel just under the edge.
    ys, xs = np.nonzero(lighter_above)
    edges = {}
    for y, x in zip(ys + 1, xs):
        edges.setdefault(x, []).append(y)
    x = 0
    while x < w:
        if x not in edges:
            x += 1
            continue
        bw = int(rng.integers(*SCALLOP_W, endpoint=True))
        bh = int(rng.integers(*SCALLOP_H, endpoint=True))
        for y0 in edges[x]:
            top = band[y0 - 1, x]
            for dx in range(bw):
                xx = x + dx
                if xx >= w:
                    break
                # A rounded bump: full height in its middle, shorter at its ends.
                mid = 1 - abs((dx + 0.5) / bw * 2 - 1)
                hh = max(1, round(bh * (0.4 + 0.6 * mid))) if 0 < dx < bw - 1 else max(0, bh - 1)
                # Follow the edge across the bump: find this column's edge near y0.
                col = [yy for yy in edges.get(xx, []) if abs(yy - y0) <= 2]
                yy0 = col[0] if col else y0
                for dy in range(hh):
                    yy = yy0 + dy
                    if yy < h and moss[yy, xx] and band[yy, xx] < top:
                        out[yy, xx] = used[top]
        x += bw + int(rng.integers(*SCALLOP_GAP, endpoint=True))
    return out


def top_blades(idx, mat, label, seed=7):
    """Blades on each hill's top: now and then a pixel or two of the next
    lighter moss over the rim, poking into what's behind (dirt, wall or a
    hill further back), as grass stands up against the sky."""
    rng = np.random.default_rng(seed)
    out = idx.copy()
    h, w = idx.shape
    step = {c: k for k, c in enumerate(MOSS)}
    x = 0
    rim = (mat == "moss") & np.vstack([np.ones((1, w), bool), (mat[:-1] != "moss") | ((label[:-1] != label[1:]) & (label[:-1] < label[1:]))])
    rim[:FLOOR_TOP + 2] = False
    while x < w:
        ys = np.nonzero(rim[:, x])[0]
        for y in ys:
            if out[y, x] not in step or y < 3:
                continue
            k = min(step[out[y, x]] + 1, len(MOSS) - 1)
            tall = int(rng.integers(1, 3))
            for dy in range(1, tall + 1):
                if mat[y - dy, x] in ("", "soil", "rock"):
                    break
                out[y - dy, x] = MOSS[k]
                mat_note = None
        x += int(rng.integers(*BLADE_GAP, endpoint=True))
    return out


def polish_rocks(idx, mat, label):
    """Each rock shaded as a dome from its outline (its height the distance
    from its edge), lit from the sun's side, in ROCK_BANDS of its own
    colors; a dark outline on its shadow side and along its foot, a lit
    edge toward the sun and a small highlight."""
    out = idx.copy()
    for k in np.unique(label[mat == "rock"]):
        region = (mat == "rock") & (label == k)
        if region.sum() < 12:
            continue
        counts = Counter(idx[region].tolist())
        common = sorted((c for c, _ in counts.most_common(ROCK_BANDS + 3)), key=lambda i: LUM[i])
        pick = [common[round(t * (len(common) - 1) / (ROCK_BANDS - 1))] for t in range(ROCK_BANDS)]
        dist = ndimage.distance_transform_edt(np.pad(region, 1))[1:-1, 1:-1]
        ys, xs = np.nonzero(region)
        hgt = np.sqrt(np.clip(dist / max(dist.max(), 1), 0, 1))
        hgt = ndimage.gaussian_filter(hgt, 1.2)
        gy, gx = np.gradient(hgt * max(dist.max(), 1) * 0.5)
        n = np.dstack([-gx, -gy, np.ones_like(gx)])
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        lit_ = (n * ROCK_LIGHT / np.linalg.norm(ROCK_LIGHT)).sum(-1)
        lo, hi = np.percentile(lit_[region], [6, 96])
        t = np.clip((lit_ - lo) / max(hi - lo, 1e-6), 0, 0.999)
        b = np.where(region, (t * ROCK_BANDS).astype(int), -1)
        b = mode_filter(b, region, 3)
        out[region] = np.array(pick)[b[region]]
        darkest = min(counts, key=lambda i: LUM[i])
        lightest = max(counts, key=lambda i: LUM[i])
        edge = region & ~ndimage.binary_erosion(region)
        for y, x in zip(*np.nonzero(edge)):
            nl = lit_[y, x]
            if nl < np.percentile(lit_[region], 45) or not region[min(y + 1, region.shape[0] - 1), x]:
                out[y, x] = darkest
            elif nl > np.percentile(lit_[region], 75):
                out[y, x] = pick[-1]
        # A highlight: the few most lit pixels, one step past the top band.
        top = region & ~edge & (lit_ >= np.percentile(lit_[region & ~edge], 97))
        out[top] = lightest
    return out


def comb_wall(idx, mat):
    """The wall's brushed streaks combed into clean runs: its colors
    smoothed along each row more than across, then snapped back to the
    wall's own most used colors."""
    out = idx.copy()
    wall = mat == "wall"
    if wall.sum() == 0:
        return out
    counts = Counter(idx[wall].tolist())
    kept = sorted((c for c, _ in counts.most_common(4)), key=lambda i: LUM[i])
    lum = np.where(wall, LUM[np.clip(idx, 0, None)], 0)
    s = ndimage.gaussian_filter(lum, (0.6, 5)) / np.maximum(ndimage.gaussian_filter(wall.astype(float), (0.6, 5)), 1e-6)
    lv = LUM[kept]
    q = np.abs(s[..., None] - lv[None, None]).argmin(-1)
    out[wall] = np.array(kept)[q[wall]]
    return out


def polish(idx, alpha):
    mat, label = materials(idx, alpha)
    out = orphans(idx, mat)
    out, mat = polish_silhouettes(out, mat)
    out = fewer_moss(out, mat, MOSS_KEEP - 1, darkest=2)
    out, band, used = polish_bands(out, mat, label)
    out = polish_rocks(out, mat, label)
    out = comb_wall(out, mat)
    soil = mat == "soil"
    sp = specks(out, mat, SPECK["tufted"])
    out = np.where(soil, out, sp)  # the roots and pebbles were already drawn
    out = orphans(out, mat, 1)
    out = edge_tufts(out, mat, band, used)
    out = rims(out, mat, label)
    out = top_blades(out, mat, label)
    return out


def clean(idx: np.ndarray, alpha: np.ndarray, level: str) -> np.ndarray:
    if level == "polished":
        return polish(idx, alpha)
    mat, label = materials(idx, alpha)
    out = orphans(idx, mat)
    if level in ("medium", "strong", "tufted"):
        out, mat = silhouettes(out, mat)
        out = fewer_moss(out, mat, MOSS_KEEP)
    if level in ("strong", "tufted"):
        out = bands(out, mat, label)
        out = redraw_rocks(out, mat, label)
    out = specks(out, mat, SPECK[level])
    out = orphans(out, mat, 1)
    if level == "tufted":
        out = tufts(out, mat, label)
    if level in ("strong", "tufted"):
        out = rims(out, mat, label)
    return out


def orphan_share(idx: np.ndarray, alpha: np.ndarray) -> float:
    mat, _ = materials(idx, alpha)
    n4 = neighbors(idx, N4)
    lone = (mat != "") & (n4 != idx[None]).all(0)
    return lone.sum() / (mat != "").sum()


def lit(dir: Path) -> np.ndarray:
    art = np.asarray(Image.open(dir / "terrarium.png").convert("RGBA")).astype(float) / 255
    n, response = decode_normal(dir / "terrarium_normal.png")
    shade = decode_gray(dir / "terrarium_occlusion.png", bl.SHADE_MAX)
    far = decode_gray(dir / "terrarium_depth.png")
    out = light(art, n, response, bl.light_ramps() / 255, shade, far, density=D)
    clouds = np.asarray(Image.open(ROOT / "assets/images/terrarium_clouds.png").convert("RGBA")).astype(float) / 255
    clouds = np.repeat(np.repeat(clouds, D, 0), D, 1)
    out[..., :3] = np.where(clouds[..., 3:] > 0, clouds[..., :3], out[..., :3])
    return out


def with_critters(bg: np.ndarray) -> np.ndarray:
    import re as _re

    img = ROOT / "assets/images"
    m = _re.search(r"Occluder\('centerHill', \[.*?\], baseY: ([\d.]+)\)", (ROOT / "lib/world/terrarium_map.dart").read_text(), _re.S)
    far = float(np.clip((193 - float(m.group(1))) / 40, 0, 1))
    canvas = bg.copy()
    for path, cell, foot_art, foot in [
        (img / "plants/soil_patch.png", (52, 14), (13, 3), (104, 166)),
        (img / "plants/mushroom_grown.png", (52, 64), (13, 32), (104, 166)),
        (img / "critters/ladybug_fresh.png", (36, 64), (9, 32), (84, 168)),
    ]:
        spr, at = sprite(path, cell, foot_art, foot, None, far, "")
        over(canvas, spr, (round(at[0] * D), round(at[1] * D)))
    return canvas


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    one = np.asarray(Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA"))
    fine = np.asarray(Image.open(HERE / "out/terrarium.png").convert("RGBA")).copy()
    fine[:FLOOR_TOP] = np.repeat(np.repeat(one, D, 0), D, 1)[:FLOOR_TOP]
    start = OUT / "start.png"
    Image.fromarray(fine).save(start)
    idx, alpha = load(start)
    # Levels named on the command line are redone; the rest are reused from
    # the last run if they're there.
    redo = set(sys.argv[1:]) or None
    levels = {"snapped": idx}
    shots = {}
    for level in ("light", "medium", "strong", "tufted", "polished"):
        d = OUT / level
        if redo is not None and level not in redo and (d / "terrarium_normal.png").exists():
            levels[level] = load(d / "terrarium.png")[0]
            shots[level] = lit(d)
            continue
        print(f"{level} ...")
        levels[level] = clean(idx, alpha, level)
    for level, art in levels.items():
        if level in shots:
            continue
        d = OUT / level
        d.mkdir(exist_ok=True)
        save(art, alpha, d / "terrarium.png")
        subprocess.run([sys.executable, str(ROOT / "art/pipeline/build_lighting.py"), "--art", str(d / "terrarium.png"), "--out", str(d)], check=True, capture_output=True)
        shots[level] = lit(d)
        print(f"  {level}: orphans {orphan_share(art, alpha):.1%}, moss colors {len(set(art[(FAMILY[np.clip(art, 0, None)] == 'moss') & (alpha > 0)].tolist()))}")

    def crop(a, box, zoom):
        l, t, r, b = box
        im = to_img(a[t * D : b * D, l * D : r * D])
        return im.resize((im.width * zoom // D, im.height * zoom // D), Image.NEAREST)

    def grid(box, zoom, name, src=shots):
        ims = [crop(src[k], box, zoom) for k in ("snapped", "light", "tufted", "polished")]
        a = side_by_side(ims[0], ims[1], "snapped 2x", "light")
        b = side_by_side(ims[2], ims[3], "tufted", "polished")
        out = Image.new("RGBA", (max(a.width, b.width), a.height + b.height + 8), (24, 20, 22, 255))
        out.alpha_composite(a, (0, 0))
        out.alpha_composite(b, (0, a.height + 8))
        out.save(OUT / f"compare_{name}.png")

    grid((0, 126, 176, 264), 4, "floor")
    grid((0, 140, 100, 200), 8, "moss_left")
    grid((90, 165, 176, 214), 8, "rock_and_front")
    grid((0, 200, 90, 264), 8, "soil")
    grid((60, 126, 140, 186), 6, "bed_with_critters", {k: with_critters(v) for k, v in shots.items()})
    print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
