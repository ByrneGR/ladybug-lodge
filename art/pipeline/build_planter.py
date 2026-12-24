"""The terraced planter: builds the game's background, a glazed ceramic
planter of moss in three flat terraces, on a walnut floor under a window onto a
seaside town, from one painting at the game's grain
(`art/source/planter/blueprint.png`, see its README and
`docs/terraces-plan.md`), on the game's one pixel grid (352 across).

- The room, the window's view and the planter (its rim and painted front)
  are the painting shrunk to 352 wide (`snap`: about 2.5 of its pixels to
  one) and locked to the room's colors (`ROOM_COLORS` of them, picked from
  the painting).
- The moss is drawn from data: every moss pixel of the painting becomes a
  calm sage fill in the turf's greens (`TURF`), in broad soft patches and
  darker along the walls and the rim (`shade_moss`), so each terrace is
  flat and the moss sits back behind the plants that will grow on it.
- The pebble walls between the terraces (`WALLS`) and their stairs
  (`STAIRS`) are the painting's own, lit as domes, with contact shadows on
  the moss below them.

It writes, with `--write`: `terrarium.png` (352 x 704), the clouds the game
drifts (`terrarium_clouds.png`, split from the window's sky) and the sky
they may cover (`terrarium_sky.png`), the sea and how far each of its
pixels is from the beach (`terrarium_sea.png`), the palette (the game's colors as
they were, but the turf and the room: the planter's), the light ramps, and
the normal, occlusion and depth maps in `lighting.py`'s formats. Without it,
nothing in the game changes. `--preview <dir>` writes the painted and lit
art, and the lit art with real plants and ladybugs on it.

    .venv/bin/python art/pipeline/build_planter.py [--write] [--preview <dir>]
"""

from __future__ import annotations

import colorsys
import json
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.cluster.vq import kmeans2

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lighting  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art/source/planter/blueprint.png"
IMAGES = ROOT / "assets/images"

# The painting's rows, and the front terrace made `GROW_FRONT` rows deeper
# than painted, for a fourth row of plots: rows copied in at `GROW_AT`, a
# seam where the planter's rim rows 30 apart nearly match, so the copy joins
# without a jog (`grow_front`). Every row below it is `GROW_FRONT` lower.
PAINT_H = 704
GROW_FRONT, GROW_AT = 30, 502
W, H = 352, PAINT_H + GROW_FRONT

# The window is taller than painted, so it fills the wall above the planter:
# `WINDOW_GROW` rows taller, its frame's top that much higher, in the room
# above the art (`grow_window`). The side panels' shoji repeat whole cells
# of their lattice (`LATTICE`: one cell's rows) up into it, and the sky
# runs on up, a little deeper blue, from its own rows (`SKY_FIT`, extended
# up). The planter and everything on it stay where they are.
WINDOW_GROW = 30
# The view through the window, painted for its taller shape (see the
# source's README). Without it, the painting's view with the sky run on up.
VIEW_SRC = ROOT / "art/source/planter/window_view.png"
LATTICE = (45, 75)
SKY_FIT = (11, 40)
# The frame's top rail and the shadow under it (their rows in the
# painting), over the view's columns.
FRAME_TOP = 11

# The window's view (sky, hills, sea, town), inside its frame: unlit, as
# painted (its normal map's response is 0). Keep in step with
# `TerrariumArt.windowPanes`.
VIEW = (40, 0, 312, 150)
# Rows of the view the clouds drift in (above the hills and the lighthouse).
# Keep in step with `TerrariumArt.cloudBands`.
CLOUD_ROWS = (0, 64)
# What in the cloud rows is neither cloud nor sky (left, top, right,
# bottom): the lighthouse's white tower, which would drift off with them.
CLOUD_KEEP_OUT = [(255, 53, 266, 64)]
# How much redder than its row's sky a pixel must be to be cloud (the
# sky is deep blue; clouds and their shading are paler).
CLOUD_LIFT = 22
# The sea through the window (`sea_mask`): the open water below the
# horizon, found from a point on it (`SEA_SEED`, x, y) as its connected
# deep blues, with the painted whitecaps (holes up to `SEA_HOLE` pixels)
# filled in. The game twinkles glints on it, sails a boat across it and
# laps foam up the beach (`SeaLayer`).
SEA_SEED = (250, 80)
SEA_HOLE = 24
# The most a sea pixel's distance to the beach is written as (`sea_mask`).
SEA_REACH = 255

# The moss's corners, back left, back right, front right, front left: a
# four-sided outline of the terraces, for raking debris off their sides
# (`MossEdges`). Keep in step with `TerrariumArt.mossInside`.
INSIDE = [(20, 176), (331, 176), (345, 590), (6, 590)]

# The planter's inside, where the moss grows: the rows from the back rim to
# the front rim. Each row's sides are where the painting's moss reaches.
MOSS_ROWS = (172, 606)
# The pebble walls: the rows each is searched for in (its stones are the
# painting's pixels there that aren't moss), front row last.
WALLS = [(262, 302), (384, 431)]
# The stairs (left, top, right, bottom), one in each wall, for the map.
STAIRS = [(282, 268, 328, 302), (20, 393, 67, 428)]

# The moss: lightness steps either side of the painting's moss
# (`turf_ramp`), `TURF_BELOW` darker and `TURF_ABOVE` lighter, each
# `TURF_STEP` apart, hue turning `TURF_HUE_SHIFT` a step (toward
# blue-green as it darkens), at `TURF_SATURATION` of the painting's (a touch
# calmer, so plants stand out on it). Broad soft patches a step or so
# lighter or darker (`MOSS_PATCH_SIZES`), and darker moss along the walls
# and the rim (`MOSS_EDGE`: steps, falloff). Seeded, so it rebuilds the same.
TURF_BELOW, TURF_ABOVE = 6, 4
TURF_STEP = 0.03
# Lighter steps climb faster and turn less toward yellow: lightness alone
# barely brightens a saturated green (it only turns yellow), and the moss
# lights only along its own ramp (`OWN_RAMP` in lighting.py), so its top
# steps must really be lighter for the sun's pool and gusts to show.
TURF_STEP_ABOVE, TURF_HUE_SHIFT_ABOVE = 0.06, 0.004
TURF_HUE_SHIFT = 0.016
TURF_SATURATION = 0.95
TURF_LIGHTNESS = 1.0
MOSS_BASE = 6  # the turf's step most moss sits at: the painting's
MOSS_PATCH_SIZES = ((60, 0.8), (22, 0.35))
MOSS_PATCH_STRENGTH = 0.7
MOSS_PATCH_MAX = 1
MOSS_EDGE = {"rim": (3, 4.0), "wall": (2, 3.0)}
MOSS_DITHER = 0.45
MOSS_SEED = 7

# The map (`lib/world/planter_map.dart`). Plots in staggered rows, two or
# three a terrace: (row id, foot row, columns, tallest plant, terrace: 0
# the front, which is open from the start, 1 the middle, 2 the back;
# `docs/terrace-unlock-plan.md`). A row's
# columns are 77 apart, so a critter eating from either side of a plant
# (`MossBed.eatReach`, `EAT_REACH`) has room between it and the next; each
# row's plots sit between the next row's. The top terrace's back
# row holds only plants that stay under the window. Plot ids are `r<row>c<column>`,
# saved with their plants, so never renamed.
FOURS = (60, 137, 214, 291)
THREES = (98, 175, 252)
TWOS = (137, 214)
# The middle terrace has a stair at each end: its back row keeps clear of
# the upper stair's foot (on the right), its front row of the lower
# stair's top (on the left). The front terrace's back row keeps clear of
# the lower stair's foot.
BACK_THREES = (60, 137, 214)
PLOT_ROWS = [
    ("r1", 216, TWOS, 65, 2),
    ("r2", 254, THREES, 80, 2),
    ("r3", 336, BACK_THREES, 80, 1),
    ("r4", 376, THREES, 80, 1),
    ("r5", 463, THREES, 80, 0),
    ("r6", 499, FOURS, 80, 0),
    ("r7", 535, THREES, 80, 0),
    ("r8", 571, FOURS, 80, 0),
]
# The spots right under a wall a waterfall may stand on
# (`docs/waterfall-plan.md`): each two plots side by side in a terrace's
# back row (left: right), which one 130 wide fits between clear of the plots
# either side, the stairs and the planter's sides. The left one is written
# with the wall's `baseY` behind it (`Plot.wallBase`) and the right one's id
# (`Plot.wallNext`).
WALL_SPOTS = {"r3c1": "r3c2", "r3c2": "r3c3", "r5c1": "r5c2", "r5c2": "r5c3"}
EAT_REACH, EAT_FRONT = 38, 2
PATCH_HALF = (26, 7)
# Where critters rest and turn, besides each plant's eat spots: along the
# back and sides of each terrace and between its rows. Joins between
# nearby points are found (`build_map`); the stairs are trails of their own.
MEADOW = {
    "back": (176, 194),
    "backLeft": (52, 204),
    "backRight": (300, 204),
    "leftUpper": (44, 236),
    "rightUpper": (306, 236),
    "leftBend": (40, 356),
    "middleWest": (100, 356),
    "middle": (176, 356),
    # Along the open lanes between the rows of plots, so walks run straight
    # along a terrace rather than zigzag between the eating spots.
    "upperLaneWest": (110, 236),
    "upperLane": (176, 236),
    "upperLaneEast": (242, 236),
    "middleLaneEast": (250, 356),
    "lowLaneWest": (105, 481),
    "lowLane": (176, 481),
    "lowLaneEast": (247, 481),
    "frontLaneWest": (105, 517),
    "frontLane": (176, 517),
    "frontLaneEast": (247, 517),
    "frontWest": (34, 553),
    "frontNearWest": (105, 553),
    "frontNearEast": (247, 553),
    "frontEast": (318, 553),
    "middleEast": (310, 356),
    "rightEdge": (312, 334),
    "leftLow": (34, 481),
    "east": (318, 481),
    "westLow": (34, 517),
    "eastLow": (318, 517),
    "front": (176, 553),
}
# How far in from the moss's side every node is at least, so a critter
# standing on it (half its shell's width, about 21) stays over the moss. An
# eat spot nearer the side is left out: the plant is eaten from its other
# side.
EDGE_MARGIN = 24
TRAILS = {
    "upperStairs": [((306, 262), "upperStairsTop"), ((306, 284), "upperStairs"), ((306, 312), "upperStairsFoot")],
    "lowerStairs": [((44, 388), "lowerStairsTop"), ((44, 410), "lowerStairs"), ((44, 440), "lowerStairsFoot")],
}
# Wall pieces smaller than this (pixels) aren't occluders: a stone or two
# beside a stair.
MIN_OCCLUDER = 40

# How many colors the room, the view and the planter get (the shader reads
# up to 256 in all).
ROOM_COLORS = 106

# The sprite families every critter and plant is drawn in, and the older
# families the game's code still names: kept as they were, in order, so
# their palette indexes stay put. Only the turf and the room are the
# planter's.
REPLACED = ("turf", "room")


# --- helpers -----------------------------------------------------------------


def relative_luminance(rgb) -> float:
    c = np.asarray(rgb, float) / 255
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    return float(c @ np.array([0.2126, 0.7152, 0.0722]))


def family(name: str) -> str:
    return name.rstrip("0123456789")


def ramp_of(colors: np.ndarray, k: int, seed: int = 1) -> list[tuple[int, int, int]]:
    """[k] colors for [colors] (n x 3), darkest first."""
    colors = colors.reshape(-1, 3).astype(float)
    uniq = np.unique(colors, axis=0)
    if len(uniq) <= k:
        cent = uniq
    else:
        cent, _ = kmeans2(colors, k, minit="++", iter=40, seed=seed)
    cs = {tuple(int(v) for v in c) for c in cent.clip(0, 255).round()}
    return sorted(cs, key=relative_luminance)


def headroom(ramp: list, up: int = 2, down: int = 1) -> list:
    """[ramp] with [up] lighter and [down] darker colors of its own hue at
    its ends, so the light steps it within its family."""

    def shade(c, f):
        h, l, s = colorsys.rgb_to_hls(*(np.array(c) / 255))
        l = min(0.95, max(0.04, l * f if f < 1 else l + (1 - l) * (f - 1)))
        return tuple(int(round(v * 255)) for v in colorsys.hls_to_rgb(h, l, s))

    lo, hi = ramp[0], ramp[-1]
    darker = [shade(lo, 0.82 ** (k + 1)) for k in range(down)][::-1]
    lighter = [shade(hi, 1 + 0.16 * (k + 1)) for k in range(up)]
    return darker + list(ramp) + lighter


def lock(img: np.ndarray, palette: np.ndarray) -> np.ndarray:
    flat = img[..., :3].reshape(-1, 3).astype(float)
    out = np.empty((len(flat), 3), np.uint8)
    pal = palette.astype(float)
    for i in range(0, len(flat), 65536):
        d = ((flat[i : i + 65536, None, :] - pal[None]) ** 2).sum(-1)
        out[i : i + 65536] = palette[d.argmin(1)]
    return out.reshape(img.shape[:-1] + (3,))


def smooth_noise(shape: tuple[int, int], size: int, seed: int) -> np.ndarray:
    """Smooth noise about [size] pixels across, scaled to a std of 1."""
    h, w = shape
    r = np.random.default_rng(seed).standard_normal((h // size + 3, w // size + 3))
    big = ndimage.zoom(r, size, order=3)[:h, :w]
    big = ndimage.gaussian_filter(big, size / 3)
    return big / big.std()


# --- the painting --------------------------------------------------------------


def snap() -> np.ndarray:
    """The painting at the game's grain: each game pixel the average of the
    painting's pixels under it."""
    im = Image.open(SRC).convert("RGB")
    return grow_front(np.asarray(im.resize((W, PAINT_H), Image.BOX)).astype(int))


def grow_front(bp: np.ndarray) -> np.ndarray:
    """The painting with its front terrace [GROW_FRONT] rows deeper: the
    rows just above [GROW_AT] copied in again before it."""
    copy = bp[GROW_AT - GROW_FRONT : GROW_AT]
    return np.concatenate([bp[:GROW_AT], copy, bp[GROW_AT:]])


def view_at(w: int, h: int) -> np.ndarray:
    """[VIEW_SRC] at the window's opening, [w] x [h]: cropped from its top
    to the opening's shape (its town stays whole), then shrunk."""
    im = Image.open(VIEW_SRC).convert("RGB")
    keep = round(im.width * h / w)
    if keep > im.height:
        sys.exit(f"{VIEW_SRC.name} is too wide for the window's opening")
    im = im.crop((0, im.height - keep, im.width, im.height))
    return np.asarray(im.resize((w, h), Image.BOX)).astype(int)


def grow_window(bp: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """The painting with its window [WINDOW_GROW] rows taller: the rows it
    grew into above the art (to draw in the room), and the painting with its
    top rows redrawn to match (the view's top rows sky now, the shoji's the
    lattice running on)."""
    n = WINDOW_GROW
    l, _, r, b = VIEW
    a0, a1 = LATTICE
    if n % (a1 - a0):
        sys.exit("WINDOW_GROW must be whole cells of the lattice")
    tall = np.zeros((b + n, W, 3), int)
    # Beside the view: the frame's sides and the shoji, a lattice cell
    # repeated in at its row.
    side = np.ones(W, bool)
    side[l:r] = False
    rows = list(range(a0)) + [a0 + k % (a1 - a0) for k in range(n)] + list(range(a0, b))
    tall[:, side] = bp[rows][:, side]
    # Over the view: the frame's top rail, then the sky run on up, then the
    # view as painted.
    sky = bp[SKY_FIT[0] : SKY_FIT[1], l:r]
    blue = (sky[..., 2] > sky[..., 0] + 60) & (sky[..., 2] > 200)
    ys = np.arange(*SKY_FIT)
    med = np.array([np.median(sky[i][blue[i]], axis=0) for i in range(len(ys))])
    fits = [np.polyfit(ys, med[:, c], 1) for c in range(3)]
    up = np.arange(FRAME_TOP - n, FRAME_TOP)
    run_on = np.stack([np.polyval(f, up) for f in fits], -1).clip(0, 255)
    tall[:FRAME_TOP, l:r] = bp[:FRAME_TOP, l:r]
    tall[FRAME_TOP : FRAME_TOP + n, l:r] = run_on[:, None, :].round().astype(int)
    tall[FRAME_TOP + n :, l:r] = bp[FRAME_TOP:b, l:r]
    # The view itself, painted for the taller window: cropped from its top
    # (sky) to the opening's shape, and shrunk onto the grid like the rest.
    if VIEW_SRC.exists():
        tall[FRAME_TOP : b + n, l:r] = view_at(r - l, b + n - FRAME_TOP)
    out = bp.copy()
    out[:b] = tall[n:]
    return tall[:n], out


def is_moss(bp: np.ndarray) -> np.ndarray:
    r, g, b = bp[..., 0], bp[..., 1], bp[..., 2]
    return (g > r + 15) & (g > b + 50)


def inside_mask(bp: np.ndarray) -> np.ndarray:
    """The planter's inside: each row from the left to the right of the
    painting's moss; across a wall's rows, its sides are the rows' above and
    below, eased between."""
    moss = is_moss(bp)
    t, b = MOSS_ROWS
    sides = {}
    for y in range(t, b):
        xs = np.nonzero(moss[y])[0]
        if len(xs) and (xs.max() - xs.min()) > W * 0.85 and moss[y, xs.min() : xs.max()].mean() > 0.9:
            sides[y] = (xs.min(), xs.max())
    known = np.array(sorted(sides))
    lefts = np.array([sides[y][0] for y in known])
    rights = np.array([sides[y][1] for y in known])
    m = np.zeros((H, W), bool)
    for y in range(t, b):
        if y < known[0] or y > known[-1]:
            continue
        l = int(round(np.interp(y, known, lefts)))
        r = int(round(np.interp(y, known, rights)))
        m[y, l : r + 1] = True
    # The front rim's scallops: only the moss below the last full row.
    for y in range(known[-1] + 1, b):
        m[y] = moss[y] & m[known[-1]]
    # The back rim's curve: the first rows are narrower, only their moss.
    for y in range(t, known[0]):
        m[y] = moss[y]
    return m


def wall_masks(bp: np.ndarray, inside: np.ndarray) -> list[np.ndarray]:
    """Each wall's stones (and stairs): the painting's pixels in its rows
    that aren't moss, inside the planter."""
    moss = is_moss(bp)
    out = []
    for t, b in WALLS:
        m = np.zeros((H, W), bool)
        m[t:b] = inside[t:b] & ~moss[t:b]
        # Only the stones' bodies, not stray dark specks in the moss: keep
        # the big pieces, and fill their holes.
        lab, n = ndimage.label(m)
        sizes = ndimage.sum(m, lab, range(1, n + 1))
        m = np.isin(lab, 1 + np.nonzero(sizes >= 12)[0])
        out.append(ndimage.binary_fill_holes(m))
    return out


# --- the palette -----------------------------------------------------------------


def old_palette() -> list[tuple[str, tuple[int, int, int]]]:
    data = json.loads(lighting.PALETTE.read_text())
    return [(c["name"], tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5))) for c in data["colors"]]


def turf_ramp(bp: np.ndarray, moss: np.ndarray) -> list[tuple[int, int, int]]:
    """The moss's greens, darkest first: steps of lightness either side of
    the painting's typical moss (its median), each darker step's hue turned a
    little toward blue-green and each lighter one's toward yellow, as pixel
    art shades, at `TURF_SATURATION` of the painting's saturation. Its step
    `TURF_BELOW` is the painting's moss."""
    h0, l0, s0 = colorsys.rgb_to_hls(*(np.median(bp[moss], axis=0) / 255))
    out = []
    for k in range(-TURF_BELOW, TURF_ABOVE + 1):
        h = h0 - k * (TURF_HUE_SHIFT if k <= 0 else TURF_HUE_SHIFT_ABOVE)
        l = l0 * TURF_LIGHTNESS + k * (TURF_STEP if k <= 0 else TURF_STEP_ABOVE)
        s = s0 * TURF_SATURATION * (1 - 0.06 * abs(k))
        out.append(tuple(int(round(v * 255)) for v in colorsys.hls_to_rgb(h, min(0.95, max(0.05, l)), min(1, s))))
    return out


def write_palette(named, families: list[str], path: Path) -> None:
    path.write_text(
        json.dumps(
            {"source": "art/source/planter", "colors": [{"name": n, "hex": "#%02x%02x%02x" % c} for n, c in named]},
            indent=2,
        )
        + "\n"
    )


# --- the moss --------------------------------------------------------------------


def draw_moss(art: np.ndarray, moss: np.ndarray, walls: np.ndarray, inside: np.ndarray, turf: list) -> None:
    """Fills [moss] with the turf's greens: one calm shade in broad soft
    patches, darker along the walls and the rim."""
    ramp = np.array(turf)
    rng = np.random.default_rng(MOSS_SEED)
    base = MOSS_BASE
    field = sum(wt * smooth_noise((H, W), size, MOSS_SEED + k + 1) for k, (size, wt) in enumerate(MOSS_PATCH_SIZES))
    patch = np.clip(np.round(field * MOSS_PATCH_STRENGTH + rng.uniform(-MOSS_DITHER, MOSS_DITHER, (H, W))), -MOSS_PATCH_MAX, MOSS_PATCH_MAX)
    steps, fall = MOSS_EDGE["rim"]
    d = ndimage.distance_transform_edt(inside)
    edge = -steps * np.exp(-np.maximum(d - 1, 0) / fall)
    steps, fall = MOSS_EDGE["wall"]
    # Only below each wall (in its shade) and, less, just above it.
    d = ndimage.distance_transform_edt(~walls)
    edge -= steps * np.exp(-np.maximum(d - 1, 0) / fall)
    edge = np.round(edge + rng.uniform(-MOSS_DITHER, MOSS_DITHER, (H, W)))
    idx = np.clip(base + patch + edge, 1, len(ramp) - 3).astype(int)
    art[moss, :3] = ramp[idx[moss]]


# --- light maps ------------------------------------------------------------------


def cast_shadow(floor: np.ndarray) -> np.ndarray:
    """Steps of shade cast onto [floor] by everything that isn't floor (the
    walls, the stairs, the rim): `CAST_STEPS` in a hard-edged shadow down
    and to the right, `CONTACT_STEPS` where it touches. Drawn on the coarse
    grid and doubled."""
    moss = floor[::2, ::2]
    h, w = moss.shape
    blocker = ~moss
    dist = np.full((h, w), np.inf)
    rows = int(np.ceil(max(CAST_REACH + sum(a for a, _ in CAST_WAVES), CONTACT_REACH)))
    for dy in range(rows + 1):
        for dx in range(int(np.ceil(rows / CAST_SIDEWAYS)) + 1):
            if dy == 0 and dx == 0:
                continue
            src = np.zeros_like(blocker)
            src[dy:, dx:] = blocker[: h - dy, : w - dx]
            dist = np.where(src, np.minimum(dist, np.hypot(dy, dx * CAST_SIDEWAYS)), dist)
    x = np.arange(w)
    reach = CAST_REACH + sum(a * np.sin(x * 2 * np.pi / k + i * 1.7) for i, (a, k) in enumerate(CAST_WAVES))
    steps = np.where(dist <= reach[None, :], CAST_STEPS, 0.0)
    steps = np.where(dist <= CONTACT_REACH, CONTACT_STEPS, steps)
    steps = np.where(moss, steps, 0.0)
    return steps.repeat(2, 0).repeat(2, 1)[: floor.shape[0], : floor.shape[1]] * floor

FLOOR_TILT = 0.55
DETAIL = {"turf": 0.1, "prop": 0.6, "room": 0.3}
RESPONSE = {"turf": 0.5, "prop": 1.0, "room": 0.45}
STONE_REACH, STONE_HEIGHT = 4.0, 6.0
# A fine random grain in the moss's facing, so where the sun's falloff
# crosses a light-ramp step the moss dithers rather than showing a line.
MOSS_GRAIN = 0.18
RIM_REACH, RIM_STEPS = (6.0, 0.0, 6.0), 1.4
WALL_REACH, WALL_STEPS = (7.0, 0.0, 6.0), 1.8
# Cast shadows, drawn the way an anime background paints them: the walls,
# the stairs and the rim throw a hard-edged shadow down and to the right
# (the sun is at the upper left) onto the moss, `CAST_STEPS` darker, with a
# gently waving edge (`CAST_REACH` coarse pixels out, `CAST_WAVES`: each a
# swing in coarse pixels and its wavelength in columns), and a band
# `CONTACT_STEPS` darker where it touches (`CONTACT_REACH`). Sideways
# distance counts `CAST_SIDEWAYS` times a row's, so the shadow leans right
# without reaching far. On the coarse grid, as the planter is drawn.
CAST_STEPS, CONTACT_STEPS = 2.0, 3.0
CAST_REACH, CONTACT_REACH = 5.0, 1.2
CAST_WAVES = ((0.6, 13.0), (0.35, 5.3))
CAST_SIDEWAYS = 1.6


def light_maps(art: np.ndarray, kinds: np.ndarray, wall_list: list, inside: np.ndarray):
    rgb = art[..., :3].astype(float)
    lum = (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255
    walls = np.zeros((H, W), bool)
    for m in wall_list:
        walls |= m
    # Each stone a dome: the stones' outlines (their darkest pixels) part them.
    stones = walls & (lum > np.percentile(lum[walls], 18))
    height = lighting.mound(stones, STONE_REACH, STONE_HEIGHT)
    gain = np.vectorize(DETAIL.get)(kinds).astype(float)
    detail = lum - ndimage.uniform_filter(lum, 3)
    height = ndimage.gaussian_filter(height, 0.8) + detail * gain * 12
    gy, gx = np.gradient(height)
    grain = np.random.default_rng(MOSS_SEED + 9).uniform(-MOSS_GRAIN, MOSS_GRAIN, (2, H, W))
    gx = np.where(kinds == "turf", gx + grain[0], gx)
    gy = np.where(kinds == "turf", gy + grain[1], gy)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    tilt = np.where(kinds == "turf", FLOOR_TILT, 0.0)
    a = tilt * np.pi / 2 * 0.6
    ny = n[..., 1] * np.cos(a) - n[..., 2] * np.sin(a)
    nz = n[..., 1] * np.sin(a) + n[..., 2] * np.cos(a)
    n[..., 1], n[..., 2] = ny, nz
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    response = np.vectorize(RESPONSE.get)(kinds).astype(float)
    l, t, r, b = VIEW
    response[t:b, l:r] = 0

    floor = inside & ~walls

    def shade(receivers, mask, reach, steps):
        k = lighting.kernel(*reach)
        rr = k.shape[0] // 2
        full = np.zeros_like(k, bool)
        full[:rr] = True
        c = np.clip(lighting.cover(mask, k, full), 0, 1)
        return np.where(receivers, steps * c, 0)

    out = shade(floor, ~inside, RIM_REACH, RIM_STEPS)
    out = np.maximum(out, shade(floor, walls, WALL_REACH, WALL_STEPS))
    out = np.maximum(out, cast_shadow(floor))
    shade_steps = np.clip(out, 0, lighting.SHADE_MAX)

    # Depth: the moss by its row, each wall by its front row (where it
    # sorts), as `SceneLight.depthOfRow` hazes what stands there.
    rows = np.arange(H)[:, None] + 0.5 * np.ones((1, W))
    foot = np.where(inside, rows, np.inf)
    for m in wall_list:
        foot[m] = np.nonzero(m.any(1))[0].max()
    t = np.clip((lighting.DEPTH_FRONT - foot) / (lighting.DEPTH_FRONT - lighting.DEPTH_BACK), 0, 1)
    far = np.where(np.isinf(foot), 0, t ** lighting.DEPTH_EASE)
    return n, response, shade_steps, far


# --- clouds ------------------------------------------------------------------------


def split_clouds(art: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """The view's sky: which pixels are sky (the clouds may cover them),
    the clouds lifted off it, and the sky behind them filled with its own
    row's nearest blue."""
    sky = np.zeros((H, W), bool)
    clouds = np.zeros((H, W, 4), np.uint8)
    out = art.copy()
    l, _, r, _ = VIEW
    t, b = CLOUD_ROWS
    for y in range(t, b):
        row = art[y, l:r, :3].astype(int)
        # The row's own sky: the sky is a gradient, lighter toward the sea.
        bluish = (row[:, 2] > row[:, 0] + 60) & (row[:, 2] > 200)
        if not bluish.any():
            continue
        ref = np.median(row[bluish], axis=0)
        near_white = (row[:, 2] > 200) & (row[:, 1] > 180)
        white = near_white & (row[:, 0] > ref[0] + CLOUD_LIFT)
        blue = bluish & ~white
        for kl, kt, kr, kb in CLOUD_KEEP_OUT:
            if kt <= y < kb:
                white[kl - l : kr - l] = False
                blue[kl - l : kr - l] = False
        sky[y, l:r] = blue | white
        clouds[y, l:r][white] = np.c_[row[white], np.full(white.sum(), 255)]
        blues = np.nonzero(blue)[0]
        if len(blues):
            for i in np.nonzero(white)[0]:
                j = blues[np.argmin(np.abs(blues - i))]
                out[y, l + i, :3] = row[j]
    sky_img = np.zeros((H, W, 4), np.uint8)
    sky_img[sky] = (255, 255, 255, 255)
    return out, clouds, sky_img



# --- the map -------------------------------------------------------------------

import math  # noqa: E402
import shutil  # noqa: E402
import subprocess  # noqa: E402

MAP_DART = ROOT / "lib/world/planter_map.dart"
PALETTE_DART = ROOT / "lib/art/palette.dart"
PALETTE_PNG = ROOT / "art/palette/palette.png"


def plots() -> list[tuple[str, tuple[int, int], int, int]]:
    return [
        (f"{rid}c{i + 1}", (x, y), tall, terrace)
        for rid, y, xs, tall, terrace in PLOT_ROWS
        for i, x in enumerate(xs)
    ]


def outline_of(alpha: np.ndarray, at: tuple[int, int], step: int = 3) -> list[tuple[float, float]]:
    """A piece's silhouette as a polygon: along its top left to right, then
    along its bottom back, sampled every [step] columns."""
    h, w = alpha.shape
    cols = list(range(0, w, step))
    if cols[-1] != w - 1:
        cols.append(w - 1)
    top, bottom = [], []
    for c in cols:
        ys = np.nonzero(alpha[:, c])[0]
        if len(ys) == 0:
            continue
        top.append((at[0] + c, at[1] + ys.min()))
        bottom.append((at[0] + c + 1, at[1] + ys.max() + 1))
    left = at[0] + cols[0]
    right = at[0] + cols[-1] + 1
    pts = [(left, top[0][1])] + top + [(right, top[-1][1]), (right, bottom[-1][1])] + bottom[::-1] + [(left, bottom[0][1])]
    out = []
    for q in pts:
        if not out or out[-1] != q:
            out.append(q)
    return [(float(x), float(y)) for x, y in out]


def occluders(wall_list: list) -> list[tuple[str, list, float, np.ndarray]]:
    """Each wall's stones as hill fronts, the stairs left out (critters walk
    down them): (id, outline, baseY, mask)."""
    out = []
    for wi, m in enumerate(wall_list):
        m = m.copy()
        l, t, r, b = STAIRS[wi]
        m[t - 2 : b + 2, l - 1 : r + 2] = False
        lab, n = ndimage.label(m)
        pieces = sorted(
            (np.nonzero((lab == k).any(0))[0].min(), k) for k in range(1, n + 1) if (lab == k).sum() >= MIN_OCCLUDER
        )
        name = ("upperWall", "lowerWall")[wi]
        for j, (_, k) in enumerate(pieces):
            piece = lab == k
            ys, xs = np.nonzero(piece)
            crop = piece[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
            poly = outline_of(crop, (int(xs.min()), int(ys.min())), step=2)
            oid = name if j == 0 else f"{name}{j + 1}"
            out.append((oid, poly, float(ys.max()), piece))
    return out


def inside_poly(poly, x: float, y: float) -> bool:
    hit = False
    j = len(poly) - 1
    for i in range(len(poly)):
        (ax, ay), (bx, by) = poly[i], poly[j]
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            hit = not hit
        j = i
    return hit


def seg_hits_rect(a, b, rect) -> bool:
    l, t, r, bt = rect
    for i in range(21):
        u = i / 20
        x, y = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
        if l <= x <= r and t <= y <= bt:
            return True
    return False


def seg_hits_poly(a, b, poly, pad: float = 3) -> bool:
    for i in range(41):
        u = i / 40
        x, y = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
        for dx, dy in ((0, 0), (pad, 0), (-pad, 0), (0, pad), (0, -pad)):
            if inside_poly(poly, x + dx, y + dy):
                return True
    return False


def reach(names, edges, start) -> set:
    links = {n: set() for n in names}
    for a, b, _ in edges:
        links[a].add(b)
        links[b].add(a)
    seen, todo = {start}, [start]
    while todo:
        for m in links[todo.pop()]:
            if m not in seen:
                seen.add(m)
                todo.append(m)
    return seen


def build_map(occ, moss: np.ndarray):
    """Walk nodes and edges: the stairs, the resting points, each plot's eat
    spots, and joins across the moss between them (never across a wall or
    a plant's patch)."""
    nodes: dict[str, tuple[float, float]] = {}
    edges: list[tuple[str, str, list]] = []
    for stops in TRAILS.values():
        last = None
        for pt, name in stops:
            nodes[name] = pt
            if last:
                edges.append((last, name, []))
            last = name
    nodes.update(MEADOW)
    the_plots = plots()
    def margin(q) -> float:
        row = np.nonzero(moss[int(q[1])])[0]
        return min(q[0] - row.min(), row.max() - q[0])

    for pid, (fx, fy), _, _ in the_plots:
        for side, dx in (("Left", -EAT_REACH), ("Right", EAT_REACH)):
            spot = (fx + dx, fy + EAT_FRONT)
            if margin(spot) >= EDGE_MARGIN:
                nodes[f"{pid}{side}"] = spot
    blocks = [(fx - PATCH_HALF[0], fy - PATCH_HALF[1], fx + PATCH_HALF[0], fy + PATCH_HALF[1]) for _, (fx, fy), _, _ in the_plots]
    # Only the stairs' own trails go up and down them.
    blocks += [(l - 2, t, r + 2, b) for l, t, r, b in STAIRS]
    for n, (x, y) in nodes.items():
        if not moss[int(y), int(x)]:
            sys.exit(f"node {n} at {(x, y)} isn't on the moss")
        if margin((x, y)) < EDGE_MARGIN and not any(n in [m for _, m in t] for t in TRAILS.values()):
            sys.exit(f"node {n} at {(x, y)} is too near the moss's side")
    names = list(nodes)
    linked = {(a, b) for a, b, _ in edges} | {(b, a) for a, b, _ in edges}
    cand = []
    for i, a in enumerate(names):
        for b in names[i + 1 :]:
            if (a, b) in linked:
                continue
            pa, pb = nodes[a], nodes[b]
            d = math.dist(pa, pb)
            if d > 80:
                continue
            if any(seg_hits_rect(pa, pb, r) for r in blocks):
                continue
            if any(seg_hits_poly(pa, pb, poly) for _, poly, _, _ in occ):
                continue
            # On the moss all the way (not down a wall's face).
            ok = all(
                moss[int(pa[1] + (pb[1] - pa[1]) * u / 20), int(pa[0] + (pb[0] - pa[0]) * u / 20)] for u in range(21)
            )
            if ok:
                cand.append((d, a, b))
    cand.sort()
    degree = {n: 0 for n in names}
    for a, b, _ in edges:
        degree[a] += 1
        degree[b] += 1
    for d, a, b in cand:
        pa, pb = nodes[a], nodes[b]
        redundant = False
        for x, y, _ in edges:
            for p, q in ((x, y), (y, x)):
                if p in (a, b):
                    end = p
                    far = b if end == a else a
                    v1 = np.subtract(nodes[far], nodes[end])
                    v2 = np.subtract(nodes[q], nodes[end])
                    cos = np.dot(v1, v2) / (np.linalg.norm(v1) * np.linalg.norm(v2) + 1e-9)
                    if cos > 0.93:
                        redundant = True
        if redundant or degree[a] >= 5 or degree[b] >= 5:
            continue
        edges.append((a, b, []))
        degree[a] += 1
        degree[b] += 1
    while True:
        part = reach(names, edges, names[0])
        if len(part) == len(names):
            break
        best = min(((d, a, b) for d, a, b in cand if (a in part) != (b in part)), default=None)
        if best is None:
            sys.exit(f"the walk graph can't join {sorted(set(names) - part)}")
        edges.append((best[1], best[2], []))
    return nodes, edges


def dart_format(path: Path) -> None:
    if shutil.which("dart"):
        subprocess.run(["dart", "format", str(path)], check=True, capture_output=True)


def write_map(nodes, edges, occ) -> None:
    def off(q):
        return f"Offset({q[0]:g}, {q[1]:g})"

    lines = [
        "// GENERATED by art/pipeline/build_planter.py. Do not edit by hand:",
        "// change its PLOT_ROWS, WALL_SPOTS, MEADOW, TRAILS or WALLS and rerun it.",
        "",
        "import 'dart:ui';",
        "",
        "import 'moss_bed.dart';",
        "import 'terrarium_map.dart';",
        "",
        "/// The terraced planter's layout: walk routes across each terrace and",
        "/// down its stairs (not drawn), each plot's eat spots, the plots, and",
        "/// the pebble walls between the terraces as occluders, so critters",
        "/// walk behind them. Each terrace is flat.",
        "const planterMap = TerrariumMap(",
        "  nodes: [",
    ]
    for n, q in nodes.items():
        lines.append(f"    PathNode('{n}', {off(q)}),")
    lines += ["  ],", "  edges: ["]
    for a, b, via in edges:
        lines.append(f"    PathEdge('{a}', '{b}'),")
    lines += ["  ],", "  plots: ["]
    for pid, foot, tall, terrace in plots():
        wall = ""
        if pid in WALL_SPOTS:
            behind = [
                base
                for _, poly, base, _ in occ
                if base < foot[1] and min(q[0] for q in poly) <= foot[0] <= max(q[0] for q in poly)
            ]
            wall = f", wallBase: {max(behind):g}, wallNext: '{WALL_SPOTS[pid]}'"
        lines.append(f"    Plot('{pid}', foot: {off(foot)}, maxHeight: {tall}, terrace: {terrace}{wall}),")
    lines += ["  ],", "  occluders: ["]
    for oid, poly, base, _ in occ:
        lines.append(f"    Occluder('{oid}', [{', '.join(off(q) for q in poly)}], baseY: {base:g}),")
    lines += ["  ],", ");"]
    MAP_DART.write_text("\n".join(lines) + "\n")
    dart_format(MAP_DART)


def write_palette_dart(named, families: list[str]) -> None:
    rows = [[c for n, c in named if family(n) == f] for f in families]
    cols = max(len(r) for r in rows)
    sw = np.zeros((len(rows) * 12, cols * 12, 3), np.uint8)
    for j, r in enumerate(rows):
        for i, c in enumerate(r):
            sw[j * 12 : j * 12 + 12, i * 12 : i * 12 + 12] = c
    Image.fromarray(sw).resize((sw.shape[1] * 4, sw.shape[0] * 4), Image.NEAREST).save(PALETTE_PNG)
    lines = [
        "// GENERATED by art/pipeline/build_planter.py. Do not edit by hand.",
        "//",
        "// The game's palette: the sprite families (cream, blush, coral,",
        "// shell, chitin, fern, nerve, sage, lacquer, slate, iris, peach, and the older background families the sprites",
        "// still use), then the planter's own (turf, the moss; room, the room,",
        "// window view and planter). Plants, critters and effects use these",
        "// colors (see art/pipeline/lock_palette.py to snap a sprite to them).",
        "",
        "import 'dart:ui';",
        "",
        "abstract final class Palette {",
    ]
    for n, c in named:
        lines.append(f"  static const {n} = Color(0xFF{'%02X%02X%02X' % c});")
    lines += ["", "  /// Every color, in family order, darkest first within a family.", "  static const all = <Color>["]
    lines += [f"    {n}," for n, _ in named]
    lines += ["  ];", "", "  /// Each family's ramp, darkest first.", "  static const ramps = <String, List<Color>>{"]
    for f in families:
        members = [n for n, _ in named if family(n) == f]
        lines.append(f"    '{f}': [")
        lines += [f"      {m}," for m in members]
        lines.append("    ],")
    lines += ["  };", "}"]
    PALETTE_DART.write_text("\n".join(lines) + "\n")
    dart_format(PALETTE_DART)


# --- the room ----------------------------------------------------------------------

# The room drawn round the art: `ROOM_ORIGIN` is the art's top-left in it.
# Keep in step with `TerrariumArt.roomSize` and `roomOrigin`.
ROOM_ORIGIN = (-40, -160)
ROOM_W, ROOM_H = 432, 1060
# Above the art, and beside it down to the baseboard, the room is the
# painting's plain wall (`WALL_AT`: a pixel of it). Beside the art the
# baseboard's rows (`BASEBOARD`) run on as the art's edge has them, and below
# them is the floor (`refloor`), from the band of it under the planter
# (`TATAMI_ROWS`), so the room runs on with no seam.
WALL_AT = (0, 180)
BASEBOARD = (200, 209)
TATAMI_ROWS = (694, 734)


# The floor is walnut, not the painting's straw tatami, which was the wall's
# tan a little lighter: a dark floor under the light wall sets the planter
# off. `refloor` finds the floor (the straw, its contact shadow under the
# planter and the mats' olive cloth borders, reached from the painting's
# bottom row without crossing the planter) and lays it afresh: the band of
# it under the planter (`TATAMI_ROWS`) turned walnut (each pixel keeps its
# lightness, times `WALNUT_LIGHT`, at the walnut's hue and saturation), the
# mats' borders in it (and `SEAM_EDGE` pixels either side, their pale
# edges) painted out with the floor beside them, since they slanted like
# mat edges, not boards. That band is the whole room's floor (`floor_of`):
# tiled down, and mirrored at the art's sides, so it runs on with no seam
# into the room round the art. Over it the planter casts one soft shadow
# (`SHADOW_*`), drawn across the room and the art alike, so it never stops
# at the art's edge.
WALNUT_HUE = 22 / 360
WALNUT_SATURATION = 0.42
WALNUT_LIGHT = 0.62
SEAM_EDGE = 2
# The planter's shadow: its outline moved down and right (the sun's from
# the upper left), darkening the floor up to `SHADOW_DEPTH` of its
# lightness, fading out over `SHADOW_REACH` pixels.
SHADOW_OFFSET = (3, 2)
SHADOW_DEPTH = 0.4
SHADOW_REACH = 7


def floor_mask(bp: np.ndarray) -> np.ndarray:
    """The painting's floor: straw, its shadows and the mats' borders,
    reached from its bottom row without crossing the planter."""
    f = bp.astype(float) / 255
    r, g, b = f[..., 0], f[..., 1], f[..., 2]
    hi, lo = f.max(-1), f.min(-1)
    warm = (r > b + 0.12) & ((hi - lo) / np.maximum(hi, 1e-6) > 0.3)
    olive = (g >= r) & (b < 0.8 * g) & (hi > 0.3)
    may = (warm | olive) & (np.arange(H)[:, None] >= BASEBOARD[1])
    floor = np.zeros((H, W), bool)
    todo = [(H - 1, x) for x in range(W) if may[H - 1, x]]
    for y, x in todo:
        floor[y, x] = True
    while todo:
        y, x = todo.pop()
        for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
            if 0 <= ny < H and 0 <= nx < W and may[ny, nx] and not floor[ny, nx]:
                floor[ny, nx] = True
                todo.append((ny, nx))
    return floor


def walnut_band(bp: np.ndarray) -> np.ndarray:
    """The band of floor under the planter (`TATAMI_ROWS`), walnut, its
    mats' borders painted out."""
    t0, t1 = TATAMI_ROWS
    band = bp[t0:t1].astype(float) / 255
    r, g, b = band[..., 0], band[..., 1], band[..., 2]
    olive = (g >= r) & (b < 0.8 * g) & (band.max(-1) > 0.3)
    seams = ndimage.binary_dilation(olive, np.ones((1, 2 * SEAM_EDGE + 1), bool))
    out = np.zeros(band.shape)
    for y in range(t1 - t0):
        for x in range(W):
            _, light, _ = colorsys.rgb_to_hls(*band[y, x])
            out[y, x] = colorsys.hls_to_rgb(WALNUT_HUE, light * WALNUT_LIGHT, WALNUT_SATURATION)
        # Each run of border is the floor beside it mirrored in, so the
        # wood's grain runs on across it.
        xs = np.nonzero(seams[y])[0]
        for run in np.split(xs, np.nonzero(np.diff(xs) > 1)[0] + 1) if len(xs) else []:
            a, b = int(run[0]), int(run[-1]) + 1
            for k in range(b - a):
                left, right = a - 1 - k, b + k
                if left >= 0 and not seams[y, left]:
                    out[y, a + k] = out[y, left]
                elif right < W and not seams[y, right]:
                    out[y, a + k] = out[y, right]
    return out


def floor_of(bp: np.ndarray, floor: np.ndarray) -> np.ndarray:
    """The room's floor, as an image the room's size (black where there's
    none): the walnut band tiled down and mirrored at the art's sides,
    under the planter's shadow."""
    t0, t1 = TATAMI_ROWS
    if not floor[t0:t1].all():
        sys.exit("the planter reaches into TATAMI_ROWS: they must be all floor")
    band = walnut_band(bp)
    ox, oy = -ROOM_ORIGIN[0], -ROOM_ORIGIN[1]
    ay = np.arange(ROOM_H) - oy
    ax = np.arange(ROOM_W) - ox
    sy = t0 + (ay - t0) % (t1 - t0) - t0
    sx = np.where(ax < 0, -ax - 1, np.where(ax >= W, 2 * W - 1 - ax, ax))
    out = band[sy][:, sx]
    # Where there's floor: below the baseboard, but not the planter.
    planter = np.zeros((ROOM_H, ROOM_W), bool)
    planter[oy : oy + H, ox : ox + W] = ~floor & (np.arange(H)[:, None] >= BASEBOARD[1])
    is_floor = (ay[:, None] >= BASEBOARD[1]) & ~planter
    dy, dx = SHADOW_OFFSET
    cast = np.zeros_like(planter)
    cast[dy:, dx:] = planter[:-dy, :-dx]
    reach = ndimage.distance_transform_edt(~cast)
    shade = 1 - SHADOW_DEPTH * np.clip(1 - reach / SHADOW_REACH, 0, 1) ** 1.5
    for y, x in zip(*np.nonzero(is_floor & (shade < 1))):
        h, light, sat = colorsys.rgb_to_hls(*out[y, x])
        out[y, x] = colorsys.hls_to_rgb(h, light * shade[y, x], sat)
    out[~is_floor] = 0
    return (out * 255).round().astype(int)


def refloor(bp: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """The painting with its floor walnut, and the room's floor (see
    `floor_of`)."""
    floor = floor_mask(bp)
    room = floor_of(bp, floor)
    ox, oy = -ROOM_ORIGIN[0], -ROOM_ORIGIN[1]
    out = bp.copy()
    out[floor] = room[oy : oy + H, ox : ox + W][floor]
    return out, room


def room_around(art: np.ndarray, above: np.ndarray, floor: np.ndarray) -> np.ndarray:
    """The room round the art: the wall above it and beside it down to the
    baseboard, the baseboard run on from the art's edge, and [floor] (the
    room's floor, locked to the palette) below that."""
    out = np.zeros((ROOM_H, ROOM_W, 4), np.uint8)
    ox, oy = -ROOM_ORIGIN[0], -ROOM_ORIGIN[1]
    wall = art[WALL_AT[1], WALL_AT[0]]
    for y in range(ROOM_H):
        ay = y - oy
        for x in range(ROOM_W):
            ax = x - ox
            inside_x = 0 <= ax < W
            if inside_x and 0 <= ay < H:
                out[y, x] = art[ay, ax]
            elif inside_x and -len(above) <= ay < 0:
                out[y, x, :3] = above[ay, ax]
                out[y, x, 3] = 255
            elif ay < BASEBOARD[0]:
                out[y, x] = wall
            elif ay < BASEBOARD[1]:
                out[y, x] = art[ay, 0 if ax < 0 else W - 1]
            else:
                out[y, x, :3] = floor[y, x]
                out[y, x, 3] = 255
    return out


# --- the sea ------------------------------------------------------------------------


def sea_mask(art: np.ndarray) -> np.ndarray:
    """The view's open water: opaque on each sea pixel, its red how many
    pixels it is from the beach's sand or the island's rocks (up to `SEA_REACH`), so the game can
    lap foam up the shore. Clear elsewhere."""
    rgb = art[..., :3].astype(int)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    l, _, rt, bt = VIEW
    view = np.zeros((H, W), bool)
    view[CLOUD_ROWS[1] : bt, l:rt] = True
    deep = (b > r + 90) & (b > 180) & (g < b - 20) & view
    lab, _ = ndimage.label(deep)
    sea = lab == lab[SEA_SEED[1], SEA_SEED[0]]
    holes = ndimage.binary_fill_holes(sea) & ~sea
    hl, n = ndimage.label(holes)
    sizes = ndimage.sum(holes, hl, range(1, n + 1))
    for i, size in enumerate(sizes, 1):
        if size <= SEA_HOLE:
            sea |= hl == i
    # Sand and the island's rocks: warm, never the trees' greens.
    sand = (r >= g) & (r > 150) & (r > b + 25) & view
    far = ndimage.distance_transform_edt(~sand)
    out = np.zeros((H, W, 4), np.uint8)
    out[sea, 0] = np.clip(np.round(far[sea]), 0, SEA_REACH).astype(np.uint8)
    out[sea, 3] = 255
    return out


# --- previews ------------------------------------------------------------------------


def preview(out_dir: Path, art, n, response, shade, far, ramps, clouds) -> None:
    from light_model import light

    out_dir.mkdir(parents=True, exist_ok=True)
    a = art.astype(float) / 255
    lit = light(a, n, response, ramps / 255, shade, far)
    for name, img in (("painted", a), ("lit", lit)):
        im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
        im.resize((W * 2, H * 2), Image.NEAREST).save(out_dir / f"{name}.png")
    # Real plants and ladybugs on it: two staggered rows a terrace, a ladybug
    # on each terrace and one on a stair.
    lit_img = Image.fromarray((np.clip(lit, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    lit_img.alpha_composite(Image.fromarray(clouds))
    lit_img.resize((W * 2, H * 2), Image.NEAREST).save(out_dir / "lit_with_clouds.png")
    full = lit_img.copy()
    load = lambda p: Image.open(IMAGES / p).convert("RGBA")  # noqa: E731
    mush = {k: load(f"plants/mushroom_{k}.png") for k in ("grown", "pin", "button")}
    fern = load("plants/fern_grown.png")
    patch = load("plants/soil_patch.png")
    bug = load("critters/ladybug.png").crop((0, 0, 76, 68))
    happy = load("critters/ladybug.png").crop((46 * 76, 0, 47 * 76, 68))
    rows = [(212, (55, 120, 185, 250)), (252, (88, 153, 218, 283)),
            (340, (55, 120, 185, 250, 300)), (380, (88, 153, 218, 283)),
            (465, (60, 125, 190, 255, 310)), (510, (92, 157, 222, 287)), (550, (60, 125, 190))]
    kinds = ["grown", "fern", "pin", "grown", "button", "grown", "pin"]
    items, i = [], 0
    for y, xs in rows:
        for x in xs:
            k = kinds[i % len(kinds)]
            items.append((y - 0.5, patch, x - 26, y - 6))
            items.append((y, fern, x - 51, y - 68) if k == "fern" else (y, mush[k], x - 26, y - 58))
            i += 1
    for img, x, y in ((bug, 320, 232), (happy, 30, 300), (bug, 300, 445)):
        items.append((y, img, x - 38, y - 68))
    for _, sp, x, y in sorted(items, key=lambda t: t[0]):
        full.alpha_composite(sp, (int(x), int(y)))
    first = lit_img.copy()
    first.alpha_composite(bug, (176 - 38, 470 - 68))
    gap = 16
    both = Image.new("RGBA", (W * 2 + gap, H), (28, 24, 22, 255))
    both.alpha_composite(first, (0, 0))
    both.alpha_composite(full, (W + gap, 0))
    both.resize((both.width * 2, H * 2), Image.NEAREST).save(out_dir / "first_and_full.png")
    print(f"previews in {out_dir}")


# --- main ----------------------------------------------------------------------------


def main() -> None:
    write = "--write" in sys.argv
    above, bp = grow_window(snap())
    bp, room_floor = refloor(bp)
    inside = inside_mask(bp)
    walls_list = wall_masks(bp, inside)
    walls = np.zeros((H, W), bool)
    for m in walls_list:
        walls |= m
    moss = inside & ~walls

    # The palette: the game's colors as they were, then the planter's turf
    # and room.
    old = old_palette()
    keep = [(n, c) for n, c in old if family(n) not in REPLACED]
    families = list(dict.fromkeys(family(n) for n, _ in old))
    turf = turf_ramp(bp, moss & is_moss(bp))
    room = ramp_of(np.concatenate([bp[~moss], above.reshape(-1, 3)]).astype(float), ROOM_COLORS, seed=4)
    named = list(keep)
    taken = {c for _, c in named}
    for f, cs in (("turf", turf), ("room", room)):
        i = 0
        for c in cs:
            if c in taken:
                continue
            taken.add(c)
            named.append((f"{f}{i}", c))
            i += 1
    if len(named) > 256:
        sys.exit(f"{len(named)} colors: the shader reads up to 256")
    named.sort(key=lambda nc: families.index(family(nc[0])))
    for f in ("turf",):
        count = sum(1 for n, _ in named if family(n) == f)
        if count < 11:
            sys.exit(f"the game names turf8..turf10: {count} turf colors")

    # The art: the painting locked to the room's colors, then the moss.
    art = np.zeros((H, W, 4), np.uint8)
    art[..., :3] = lock(bp.astype(np.uint8), np.array(room))
    art[..., 3] = 255
    draw_moss(art, moss, walls, inside, turf)
    kinds = np.full((H, W), "room", object)
    kinds[moss] = "turf"
    kinds[walls] = "prop"

    art_rgb, clouds, sky = split_clouds(art)
    art[..., :3] = art_rgb[..., :3]
    clouds[..., :3] = np.where(clouds[..., 3:] > 0, lock(clouds, np.array(room)), 0)

    n, response, shade, far = light_maps(art, kinds, walls_list, inside)

    # The map: walls as occluders; critters walk the moss and the stairs.
    occ = occluders(walls_list)
    walkable = moss.copy()
    for l, t, r, b in STAIRS:
        walkable[t:b, l:r] = True
    nodes, edges = build_map(occ, walkable)

    # The light ramps read the palette file: the new one, written to a
    # scratch file unless the art is being written.
    palette_path = lighting.PALETTE if write else Path(tempfile.mkdtemp()) / "palette.json"
    write_palette(named, families, palette_path)
    lighting.PALETTE = palette_path
    ramps = lighting.light_ramps()
    print(f"the planter: {W}x{H}, {len(named)} colors ({len(turf)} turf, {len(room)} room), "
          f"{len(plots())} plots, {len(nodes)} nodes, {len(edges)} edges, {len(occ)} occluders")

    if write:
        IMAGES.mkdir(parents=True, exist_ok=True)
        Image.fromarray(art).save(IMAGES / "terrarium.png", optimize=True)
        Image.fromarray(room_around(art, lock(above.astype(np.uint8), np.array(room)), lock(room_floor.astype(np.uint8), np.array(room)))).save(IMAGES / "room.png", optimize=True)
        write_palette_dart(named, families)
        write_map(nodes, edges, occ)
        Image.fromarray(clouds).save(IMAGES / "terrarium_clouds.png", optimize=True)
        Image.fromarray(sky).save(IMAGES / "terrarium_sky.png", optimize=True)
        Image.fromarray(sea_mask(art)).save(IMAGES / "terrarium_sea.png", optimize=True)
        lighting.encode(n, response).save(IMAGES / "terrarium_normal.png", optimize=True)
        lighting.encode_occlusion(shade).save(IMAGES / "terrarium_occlusion.png", optimize=True)
        lighting.encode_gray(far).save(IMAGES / "terrarium_depth.png", optimize=True)
        r8 = ramps.astype(np.uint8)
        Image.fromarray(np.dstack([r8, np.full(r8.shape[:2], 255, np.uint8)])).save(IMAGES / "light_ramps.png", optimize=True)

    if "--preview" in sys.argv:
        out_dir = Path(sys.argv[sys.argv.index("--preview") + 1])
        out_dir.mkdir(parents=True, exist_ok=True)
        overlay = Image.fromarray(art).convert("RGBA").resize((W * 2, H * 2), Image.NEAREST)
        from PIL import ImageDraw

        d = ImageDraw.Draw(overlay)
        for a, b, _ in edges:
            d.line([tuple(2 * v for v in nodes[a]), tuple(2 * v for v in nodes[b])], fill=(255, 255, 255, 255), width=1)
        for q in nodes.values():
            d.ellipse([2 * q[0] - 3, 2 * q[1] - 3, 2 * q[0] + 3, 2 * q[1] + 3], fill=(255, 60, 60, 255))
        for _, (fx, fy), _, _ in plots():
            d.rectangle([2 * (fx - 26), 2 * (fy - 6), 2 * (fx + 26), 2 * (fy + 8)], outline=(120, 60, 20, 255))
        for _, poly, base, _ in occ:
            d.polygon([(2 * x, 2 * y) for x, y in poly], outline=(60, 160, 255, 255))
        overlay.save(out_dir / "map.png")
        preview(Path(sys.argv[sys.argv.index("--preview") + 1]), art, n, response, shade, far, ramps, clouds)


if __name__ == "__main__":
    main()
