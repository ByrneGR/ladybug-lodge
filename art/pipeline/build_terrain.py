"""The ground the Terrain tool lays over the moss (`docs/terrain-plan.md`):
sand and pebbles, each drawn over the whole moss as the planter draws the
moss, and the moss split into tiles on one grid, that the tool changes.

It reads the planter as `build_planter.py --write` left it (the art, its
occlusion map and the palette), so rerun it after that. With `--write` it
writes to `assets/images/terrain/`:

- `<terrain>.png`, `<terrain>_normal.png`, `<terrain>_occlusion.png` for
  each terrain but moss (the art's own ground): the art's size, clear off
  the moss, in `lighting.py`'s formats. Its colors are the palette's
  (`SAND`, `PEBBLES`: the `dirt`, `rock` and `pebble` families, so it needs
  no new ones), drawn on the coarse grid, as the planter is.
- `patches.png`: each moss pixel's tile (its place in the list, plus one)
  in its red (`patches`: columns half a plot apart straight down every
  terrace, rows as far apart as the terrace's rows of plots), the next
  nearest tile beside it in its green, and in its blue 255 where it takes that tile's
  terrain instead (a 4 x 4 ordered dither along the border, `BORDER`), so
  where two tiles of different ground meet their edge is dithered.

and `lib/world/terrain_tiles.dart`, the tiles (id, terrace, middle).

`--preview <dir>` writes the tiles tinted and the art with a few
patches swapped.

    .venv/bin/python art/pipeline/build_terrain.py [--write] [--preview <dir>]
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_planter as planter  # noqa: E402
import lighting  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
IMAGES = ROOT / "assets/images"
OUT = IMAGES / "terrain"
C = 2  # the planter's coarse grain: two fine pixels each way

# Distance across a terrace counts this much more for rows than for
# columns: the moss is seen at a slant, so its rows are closer together
# than they'd be from above.
ROW_WEIGHT = 1.6
# A row or column of tiles is added past the outermost while the moss
# reaches more than this share of a tile beyond it.
EDGE_SHARE = 0.4
# How far either side of a border between patches (in fine pixels of the
# distances' difference) its dither reaches.
BORDER = 10.0
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])

# Sand: warm and pale, in soft ripples across the terrace, darker toward
# the walls and the rim, as the moss is.
SAND = ["dirt3", "dirt4", "dirt5", "dirt6"]
SAND_BASE = 2
SAND_RIPPLE = 9.0  # coarse rows between ripples
SAND_EDGE = (2, 3.0)  # steps, falloff (coarse pixels)
SAND_RESPONSE = 0.55
SAND_SEED = 31

# Pebbles: small rounded stones packed close, lit from the upper left, in
# gaps of dark grit.
PEBBLE_TONES = [
    ["rock4", "rock6", "rock8", "rock10"],
    ["rock5", "rock7", "pebble0", "pebble1"],
    ["rock6", "pebble0", "pebble1", "pebble2"],
    ["rock3", "rock4", "rock7", "rock11"],
]
PEBBLE_GAP = "rock3"
PEBBLE_SPACING = (6.0, 4.2)  # coarse pixels between stones, across and down
PEBBLE_SIZE = (2.6, 3.6)  # coarse radius across; down is SQUASH of it
PEBBLE_SQUASH = 0.72
PEBBLE_EDGE = (1, 2.0)
PEBBLE_RESPONSE = 0.8
PEBBLE_HEIGHT = 3.0
PEBBLE_GAP_SHADE = 0.9
PEBBLE_SEED = 37

FLOOR_TILT = planter.FLOOR_TILT


def palette() -> dict[str, tuple[int, int, int]]:
    data = json.loads(lighting.PALETTE.read_text())
    return {c["name"]: tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)) for c in data["colors"]}


def moss_mask(art: np.ndarray, pal: dict) -> np.ndarray:
    turf = {c for n, c in pal.items() if planter.family(n) == "turf"}
    rgb = art[..., :3]
    keys = (rgb[..., 0].astype(int) << 16) | (rgb[..., 1].astype(int) << 8) | rgb[..., 2]
    want = np.array(sorted((r << 16) | (g << 8) | b for r, g, b in turf))
    return np.isin(keys, want) & (art[..., 3] > 0)


def coarse(mask: np.ndarray) -> np.ndarray:
    """A fine mask on the coarse grid: a cell is in if most of it is."""
    h, w = mask.shape
    return mask[: h // C * C, : w // C * C].reshape(h // C, C, w // C, C).mean((1, 3)) > 0.5


def fine(a: np.ndarray, shape) -> np.ndarray:
    """A coarse array doubled onto the fine grid, padded to [shape]."""
    out = np.repeat(np.repeat(a, C, 0), C, 1)
    pad = [(0, shape[0] - out.shape[0]), (0, shape[1] - out.shape[1])] + [(0, 0)] * (a.ndim - 2)
    return np.pad(out, pad, mode="edge")


# --- patches --------------------------------------------------------------------


def patches(moss_c: np.ndarray):
    """The moss split into tiles on one grid: [COLUMNS] straight down every
    terrace, and on each terrace rows as far apart as its rows of plots
    (each plot's foot in the middle of a tile), so a path of tiles runs
    dead straight along a terrace or down it. Gives each coarse moss
    cell's tile, the next nearest tile beside it, whether it takes that
    one's ground (the border's dither), and the tiles: (id, terrace, the
    middle of its moss in fine pixels)."""
    plots = planter.plots()
    h, w = moss_c.shape
    labels, count = ndimage.label(moss_c)
    feet = np.array([foot for _, foot, _, _ in plots], float)
    terrace_of_plot = [t for _, _, _, t in plots]
    yy, xx = (np.mgrid[0:h, 0:w] + 0.5) * C
    # Each moss component's terrace: its plots', or the nearest plot's.
    terrace = np.full((h, w), -1)
    for lab in range(1, count + 1):
        cells = labels == lab
        ids = [i for i, (fx, fy) in enumerate(feet) if labels[min(h - 1, int(fy / C)), min(w - 1, int(fx / C))] == lab]
        if not ids:
            cy, cx = (np.argwhere(cells).mean(0) + 0.5) * C
            ids = [int(np.argmin(np.hypot(feet[:, 0] - cx, feet[:, 1] - cy)))]
        terrace[cells] = terrace_of_plot[ids[0]]
    # The columns: half a plot apart, through every plot's foot.
    xs = sorted({round(fx * 2) / 2 for fx in feet[:, 0]})
    step = float(np.median(np.diff(xs)))
    left = xs[0] - step * np.ceil((xs[0] - xx[moss_c].min()) / step - EDGE_SHARE)
    columns = np.arange(left, xx[moss_c].max() + step * EDGE_SHARE, step)
    col = np.abs(xx[None] - columns[:, None, None])
    corder = np.argsort(col, axis=0)
    c0, c1 = corder[0], corder[1]
    col_gap = (np.take_along_axis(col, corder[1:2], 0)[0] - np.take_along_axis(col, corder[:1], 0)[0])
    row = np.full((h, w), -1)
    r1 = np.full((h, w), -1)
    row_gap = np.full((h, w), np.inf)
    rows_of = {}
    for t in sorted(set(terrace_of_plot)):
        cells = terrace == t
        if not cells.any():
            continue
        ys = sorted({fy for i, (_, fy) in enumerate(feet) if terrace_of_plot[i] == t})
        gap = float(np.median(np.diff(ys))) if len(ys) > 1 else 36.0
        top, bottom = yy[cells].min(), yy[cells].max()
        while ys[0] - gap / 2 - top > gap * EDGE_SHARE:
            ys.insert(0, ys[0] - gap)
        while bottom - (ys[-1] + gap / 2) > gap * EDGE_SHARE:
            ys.append(ys[-1] + gap)
        rows_of[t] = ys
        d = np.abs(yy[None] - np.array(ys)[:, None, None])
        o = np.argsort(d, axis=0)
        row[cells] = o[0][cells]
        if len(ys) > 1:
            r1[cells] = o[1][cells]
            g = (np.take_along_axis(d, o[1:2], 0)[0] - np.take_along_axis(d, o[:1], 0)[0]) * ROW_WEIGHT
            row_gap[cells] = g[cells]
    key = lambda t, r, c: f"t{t}r{r + 1}c{c + 1}"  # noqa: E731
    on = moss_c & (terrace >= 0)
    names = sorted({(int(terrace[y, x]), int(row[y, x]), int(c0[y, x])) for y, x in zip(*np.nonzero(on))})
    index = {n: i for i, n in enumerate(names)}
    near = np.full((h, w), -1)
    next_ = np.full((h, w), -1)
    swap = np.zeros((h, w), bool)
    bayer = (BAYER[(np.arange(h) % 4)[:, None], (np.arange(w) % 4)[None, :]] + 0.5) / 16
    for y, x in zip(*np.nonzero(on)):
        t, r, c = int(terrace[y, x]), int(row[y, x]), int(c0[y, x])
        near[y, x] = index[(t, r, c)]
        by_row = row_gap[y, x] < col_gap[y, x]
        other = (t, int(r1[y, x]), c) if by_row else (t, r, int(c1[y, x]))
        gap = min(row_gap[y, x], col_gap[y, x])
        if other in index:
            next_[y, x] = index[other]
            swap[y, x] = bayer[y, x] < 0.5 * (1 - gap / BORDER)
        else:
            next_[y, x] = near[y, x]
    tiles = []
    for (t, r, c), i in index.items():
        cy, cx = (np.argwhere(near == i).mean(0) + 0.5) * C
        tiles.append((key(t, r, c), t, (round(float(cx), 1), round(float(cy), 1))))
    return near, next_, swap, tiles


def write_tiles(tiles) -> None:
    """The tiles as `lib/world/terrain_tiles.dart`, in the patch map's
    order."""
    lines = [
        "// Generated by art/pipeline/build_terrain.py: the Terrain tool's tiles,",
        "// in the order of the patch map (`terrain/patches.png`). Don't edit it:",
        "// rerun the script.",
        "",
        "import 'dart:ui';",
        "",
        "import 'terrain.dart';",
        "",
        "const terrainTiles = <TerrainTile>[",
    ]
    for tid, t, (x, y) in tiles:
        lines.append(f"  TerrainTile('{tid}', terrace: {t}, middle: Offset({x}, {y})),")
    lines.append("];")
    (ROOT / "lib/world/terrain_tiles.dart").write_text("\n".join(lines) + "\n")


# --- the ground --------------------------------------------------------------------


def edge_steps(moss_c: np.ndarray, steps: float, fall: float, rng) -> np.ndarray:
    d = ndimage.distance_transform_edt(moss_c)
    return np.round(-steps * np.exp(-np.maximum(d - 1, 0) / fall) + rng.uniform(-0.45, 0.45, moss_c.shape))


def normals(height: np.ndarray, grain: float, rng) -> np.ndarray:
    gy, gx = np.gradient(height)
    gx = gx + rng.uniform(-grain, grain, gx.shape)
    gy = gy + rng.uniform(-grain, grain, gy.shape)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    a = FLOOR_TILT * np.pi / 2 * 0.6
    ny = n[..., 1] * np.cos(a) - n[..., 2] * np.sin(a)
    nz = n[..., 1] * np.sin(a) + n[..., 2] * np.cos(a)
    n[..., 1], n[..., 2] = ny, nz
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def sand(moss_c: np.ndarray, pal: dict):
    h, w = moss_c.shape
    rng = np.random.default_rng(SAND_SEED)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    wobble = planter.smooth_noise((h, w), 12, SAND_SEED + 1) * 1.6
    phase = (yy + xx * 0.18 + wobble) / SAND_RIPPLE * 2 * np.pi
    ripple = np.sin(phase)
    # A crest a step lighter, the trough behind it a step darker.
    # A thin trough a step darker behind each ripple's crest.
    step = np.where(ripple < -0.9 + rng.uniform(-0.08, 0.08, (h, w)), -1, 0)
    field = planter.smooth_noise((h, w), 24, SAND_SEED + 2) * 0.45
    step = step + np.round(field + rng.uniform(-0.3, 0.3, (h, w))).clip(-1, 0)
    step = np.where(rng.random((h, w)) < 0.008, 1, step)  # glints of quartz
    step = step + edge_steps(moss_c, *SAND_EDGE, rng)
    ramp = np.array([pal[n] for n in SAND])
    idx = np.clip(SAND_BASE + step, 0, len(ramp) - 1).astype(int)
    rgb = ramp[idx]
    height = ripple * 0.6
    n = normals(height, 0.12, rng)
    occ = np.zeros((h, w))
    return rgb, n, np.full((h, w), SAND_RESPONSE), occ


def pebbles(moss_c: np.ndarray, pal: dict):
    h, w = moss_c.shape
    rng = np.random.default_rng(PEBBLE_SEED)
    sx, sy = PEBBLE_SPACING
    pts = []
    for j in range(-1, int(h / sy) + 2):
        for i in range(-1, int(w / sx) + 2):
            x = (i + 0.5 * (j % 2)) * sx + rng.uniform(-1.2, 1.2)
            y = j * sy + rng.uniform(-0.8, 0.8)
            r = rng.uniform(*PEBBLE_SIZE)
            pts.append((x, y, r, rng.integers(len(PEBBLE_TONES)), rng.uniform(-0.6, 0.6)))
    pts = np.array(pts)
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    best = np.full((h, w), np.inf)
    which = np.full((h, w), -1)
    for k, (x, y, r, _, _) in enumerate(pts):
        d = np.hypot((xx - x) / r, (yy - y) / (r * PEBBLE_SQUASH))
        closer = d < best
        best[closer] = d[closer]
        which[closer] = k
    stone = best < 1.0
    rgb = np.zeros((h, w, 3), int)
    rgb[:] = pal[PEBBLE_GAP]
    edge = edge_steps(moss_c, *PEBBLE_EDGE, rng)
    height = np.where(stone, (1 - best**2) * PEBBLE_HEIGHT, 0)
    for k in np.unique(which[stone]):
        x, y, r, tone, tilt = pts[k]
        cells = stone & (which == k)
        ramp = np.array([pal[n] for n in PEBBLE_TONES[int(tone)]])
        dx, dy = (xx - x) / r, (yy - y) / (r * PEBBLE_SQUASH)
        lit = dx + dy * 1.2 + tilt * 0.3
        step = np.where(lit < -0.7, 3, np.where(lit < 0.45, 2, np.where(lit < 1.0, 1, 0)))
        step = np.clip(step + edge, 0, 3).astype(int)
        rgb[cells] = ramp[step[cells]]
    n = normals(ndimage.gaussian_filter(height, 0.4), 0.05, rng)
    occ = np.where(stone, 0, PEBBLE_GAP_SHADE)
    return rgb, n, np.full((h, w), PEBBLE_RESPONSE), occ


TERRAINS = {"sand": sand, "pebbles": pebbles}


def main() -> None:
    write = "--write" in sys.argv
    art = np.array(Image.open(IMAGES / "terrarium.png").convert("RGBA"))
    base_occ = np.array(Image.open(IMAGES / "terrarium_occlusion.png").convert("RGBA"))[..., 0] / 255 * lighting.SHADE_MAX
    H, W = art.shape[:2]
    pal = palette()
    moss = moss_mask(art, pal)
    moss_c = coarse(moss)
    # The patches go by every cell with any moss in it, not most, so each
    # fine moss pixel at an edge is in a cell of its own patch.
    h, w = H // C * C, W // C * C
    any_c = moss[:h, :w].reshape(h // C, C, w // C, C).any((1, 3))
    near, next_, swap, tiles = patches(any_c)
    on = fine(any_c, (H, W)) & moss
    patch = np.zeros((H, W, 4), np.uint8)
    patch[..., 0] = np.where(on, fine(near + 1, (H, W)), 0)
    patch[..., 1] = np.where(on, fine(next_ + 1, (H, W)), 0)
    patch[..., 2] = np.where(on & fine(swap, (H, W)), 255, 0)
    patch[..., 3] = 255
    # Every fine moss pixel's cell has a patch (`any_c`), so none is left
    # to fill in after and a patch's sides run straight to the rim.
    left = moss & ~on
    assert not left.any()
    print(f"the terrain: {moss.sum()} moss pixels in {len(tiles)} tiles")

    out = {}
    for name, draw in TERRAINS.items():
        rgb, n, response, occ = draw(moss_c, pal)
        color = np.zeros((H, W, 4), np.uint8)
        color[..., :3] = fine(rgb, (H, W))
        color[..., 3] = np.where(moss, 255, 0)
        nf = fine(n, (H, W))
        rf = np.where(moss, fine(response, (H, W)), 0)
        normal = np.array(lighting.encode(nf, rf))
        normal[~moss] = 0
        shade = np.maximum(base_occ, fine(occ, (H, W)))
        occlusion = np.array(lighting.encode_occlusion(shade))
        occlusion[~moss] = 0
        out[name] = (color, normal, occlusion)

    if write:
        OUT.mkdir(parents=True, exist_ok=True)
        Image.fromarray(patch).save(OUT / "patches.png", optimize=True)
        write_tiles(tiles)
        for name, (color, normal, occlusion) in out.items():
            Image.fromarray(color).save(OUT / f"{name}.png", optimize=True)
            Image.fromarray(normal).save(OUT / f"{name}_normal.png", optimize=True)
            Image.fromarray(occlusion).save(OUT / f"{name}_occlusion.png", optimize=True)

    if "--preview" in sys.argv:
        out_dir = Path(sys.argv[sys.argv.index("--preview") + 1])
        out_dir.mkdir(parents=True, exist_ok=True)
        rng = np.random.default_rng(3)
        tint = rng.integers(60, 255, (len(tiles) + 1, 3))
        own = np.where(patch[..., 2] > 0, patch[..., 1], patch[..., 0]).astype(int)
        shown = art.copy()
        shown[moss, :3] = (shown[moss, :3] * 0.4 + tint[own[moss]] * 0.6).astype(np.uint8)
        Image.fromarray(shown).resize((W * 3, H * 3), Image.NEAREST).save(out_dir / "patches.png")
        # A few tiles swapped: a pebble path straight down the front
        # terrace and along it, and a sandy bed.
        ids = {tid: i for i, (tid, _, _) in enumerate(tiles)}
        path = [tid for tid, t, _ in tiles if t == 0 and tid.endswith("c5")]
        path += [tid for tid, t, _ in tiles if tid.startswith("t0r4")]
        bed = [f"t1r{r}c{c}" for r in (2, 3) for c in (2, 3, 4)]
        pick = {ids[tid]: t for t, group in (("pebbles", path), ("sand", bed)) for tid in group if tid in ids}
        swapped = art.copy()
        for i, t in pick.items():
            cells = (own - 1 == i) & moss
            swapped[cells] = out[t][0][cells]
        Image.fromarray(swapped).resize((W * 3, H * 3), Image.NEAREST).save(out_dir / "swapped.png")
        for t in TERRAINS:
            whole = art.copy()
            whole[moss] = out[t][0][moss]
            Image.fromarray(whole[160:620]).resize((W * 3, 460 * 3), Image.NEAREST).save(out_dir / f"{t}.png")


if __name__ == "__main__":
    main()
