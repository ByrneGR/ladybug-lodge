"""The days through the window: the seaside town's view in other light.

The window's view (`build_planter.py`) is the painting's bright midday. Every
other day is the same view, pixel for pixel (the same houses, hills, beach,
island and lighthouse, so it reads as a real window), recolored for its light
with hand-picked colors. Each part of the view (`parts`) is drawn on its own:
the sky by its rows (`sky`, a gradient down to the horizon) with the sun's
disc half set and its glow round it; the sea mirroring it, glowing at the
horizon and deepening toward us, with the sun's road of glitter on it; the
hills, trees, roofs, walls, sand, rocks and tower each to its own ramp by its
midday shading (`ramped`: a pixel's place among its part's lightnesses is
its place along the ramp, so every highlight and outline stays where it
was), far land eased into the haze; the clouds lit from below (`under_share`);
then the day's own touches (at dusk, lit windows). It's locked to its own
colors, so it's drawn as painted like the midday view.

The midday view is the art's own (`terrarium.png`, with its sky run up into
`room.png`); each other day is written to `assets/images/days/`:
`turns.png`, the order the view's coarse pixels turn in as one day changes
into the next (`turns`), and `<day>_view.png`, the view's opening (`VIEW`, its rows up into the room
included) with its sky cleared of clouds, and `<day>_clouds.png`, its clouds
where the midday's are (the art's size, as `terrarium_clouds.png`), so the
game drifts them the same way. The sky, sea and lamp masks are the midday's.

Run it after `build_planter.py --write` (it reads what that wrote):

    .venv/bin/python art/pipeline/build_days.py [--write] [--preview <dir>]
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.cluster.vq import kmeans2

ROOT = Path(__file__).resolve().parents[2]
IMAGES = ROOT / "assets/images"
OUT = IMAGES / "days"

# The view's opening in art pixels (left, top, right, bottom): `VIEW` in
# `build_planter.py`, run up into the room by its `WINDOW_GROW` less its
# frame's top rail (`FRAME_TOP`). Keep in step with `TerrariumArt.view`.
VIEW = (40, -19, 312, 150)
# Where the art sits in `room.png` (`TerrariumArt.roomOrigin`).
ROOM_ORIGIN = (-40, -160)
# The horizon's row in the art (`TerrariumArt.sea.horizon`).
HORIZON = 64
# The lighthouse's tower and lantern (left, top, right, bottom), and the
# island's rocks under it.
LIGHTHOUSE = (254, 46, 268, 71)
# The lantern's middle (`TerrariumArt.lamp.at` plus half a coarse pixel).
LANTERN = (261, 59)
# The lighthouse's top at night, by hand from its top-left (art pixels):
# K the cap, k its moonlit edge, G the gallery, g its lit edge, F the
# lantern's frames, l and L its glass glowing, . the sky.
LANTERN_TOP_AT = (255, 52)
LANTERN_TOP = [
    ".....k.....",
    "....kK.....",
    "...kKKK....",
    "..kKKKKK...",
    "..gGGGGGG..",
    "..FlLLLlF..",
    "..FLLLLLF..",
    "..FlLLLlF..",
    ".gGGGGGGGG.",
    ".gGGGGGGGG.",
]
ISLAND = (236, 64, 296, 82)
# The far hills: foliage above this row, left of the sea.
FAR_HILLS = (40, 40, 210, 80)
# The far village along the beach's back.
FAR_VILLAGE = (60, 62, 180, 80)


def lum(c: np.ndarray) -> np.ndarray:
    c = np.asarray(c, float)
    return c[..., 0] * 0.299 + c[..., 1] * 0.587 + c[..., 2] * 0.114


# --- reading -------------------------------------------------------------------------


def load_view() -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """The midday view (its opening, sky cleared of clouds), its clouds and
    its sky and sea masks, all over the opening."""
    l, t, r, b = VIEW
    art = np.asarray(Image.open(IMAGES / "terrarium.png").convert("RGBA")).astype(int)
    room = np.asarray(Image.open(IMAGES / "room.png").convert("RGBA")).astype(int)
    ox, oy = -ROOM_ORIGIN[0], -ROOM_ORIGIN[1]
    view = room[t + oy : b + oy, l + ox : r + ox, :3].copy()
    view[-t:] = art[0:b, l:r, :3]
    clouds = np.zeros((b - t, r - l, 4), int)
    clouds[-t:] = np.asarray(Image.open(IMAGES / "terrarium_clouds.png").convert("RGBA")).astype(int)[0:b, l:r]
    sky = np.zeros((b - t, r - l), bool)
    sky[:-t] = True
    sky[-t:] = np.asarray(Image.open(IMAGES / "terrarium_sky.png").convert("RGBA"))[0:b, l:r, 3] > 0
    sea = np.zeros((b - t, r - l), bool)
    sea[-t:] = np.asarray(Image.open(IMAGES / "terrarium_sea.png").convert("RGBA"))[0:b, l:r, 3] > 0
    return view, clouds, sky, sea


def ramp_of(colors: np.ndarray, k: int, seed: int) -> list[tuple[int, int, int]]:
    """[k] colors for [colors] (n x 3), darkest first."""
    cent, _ = kmeans2(colors.astype(float), k, minit="++", iter=40, seed=seed)
    cs = {tuple(int(v) for v in c) for c in cent.clip(0, 255).round()}
    return sorted(cs, key=lambda c: lum(np.array(c)))


def lock(img: np.ndarray, palette: np.ndarray) -> np.ndarray:
    """Each pixel the nearest of [palette]'s colors."""
    flat = img.reshape(-1, 3).astype(float)
    w = np.array([0.30, 0.59, 0.41]) ** 0.5
    d = (((flat[:, None, :] - palette[None].astype(float)) * w) ** 2).sum(-1)
    return palette[d.argmin(1)].reshape(img.shape)


# --- the parts -----------------------------------------------------------------------


def parts(view: np.ndarray, sky: np.ndarray, sea: np.ndarray) -> dict[str, np.ndarray]:
    """Each pixel of the midday view by what it is (sky and sea from their
    masks, the rest by its color and place)."""
    h, w = sky.shape
    l, t, _, _ = VIEW
    ys, xs = np.mgrid[t : t + h, l : l + w]
    r, g, b = (view[..., i] for i in range(3))
    # The sky round the lighthouse's tower is left out of the sky mask (so
    # the tower never drifts off with the clouds); it's sky all the same.
    # A pixel there is sky if it's its row's sky color, near enough.
    sky = sky.copy()
    x0, y0, x1, y1 = LIGHTHOUSE
    for y in range(max(0, y0 - VIEW[1]), HORIZON - VIEW[1]):
        known = sky[y] & (np.abs(xs[y] - (x0 + x1) / 2) < 30)
        if not known.any():
            continue
        base = np.median(view[y][known], 0)
        near = (xs[y] >= x0) & (xs[y] < x1)
        sky[y] |= near & (np.abs(view[y] - base).max(-1) < 10)
    land = ~sky & ~sea

    def box(bx):
        x0, y0, x1, y1 = bx
        return (xs >= x0) & (xs < x1) & (ys >= y0) & (ys < y1)

    out: dict[str, np.ndarray] = {}
    out["sky"] = sky
    out["sea"] = sea
    out["tower"] = land & box(LIGHTHOUSE) & (lum(view) > 150) & (r < b + 30)
    out["lantern"] = land & box(LIGHTHOUSE) & ~out["tower"]
    rest = land & ~out["tower"] & ~out["lantern"]
    out["rocks"] = rest & box(ISLAND) & ~((g > r + 8) & (g >= b))
    rest &= ~out["rocks"]
    # Green takes in the hills' teal shade; blue is the roofs' and panes'
    # blue-grays.
    bluish = (b > g + 5) & (b > r + 12)
    green = ~bluish & (g > r + 8)
    far = box(FAR_HILLS) & (ys < 80)
    # The far hills' shade is a teal blue, like the roofs': it's hills all
    # the same (no roof is up there).
    far_shade = far & bluish & (ys < 74)
    out["hills"] = rest & (green & far | far_shade)
    out["trees"] = rest & green & ~far
    rest &= ~green & ~far_shade
    # Windows: little blue panes set in the walls (most of the ring round
    # them is wall or frame); roofs are the big blues.
    lab, n = ndimage.label(rest & bluish)
    windows = np.zeros_like(rest)
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        part = lab[sl] == i
        if part.sum() > 60 or sl[0].stop - sl[0].start > 9:
            continue
        pad = tuple(slice(max(0, q.start - 2), q.stop + 2) for q in sl)
        whole = lab[pad] == i
        ring = ndimage.binary_dilation(whole, iterations=2) & ~whole
        walls = rest[pad] & ~bluish[pad]
        if ring.any() and (walls & ring).sum() >= 0.6 * ring.sum():
            windows[pad] |= whole
    out["windows"] = windows & (ys > 72)
    out["roofs"] = rest & bluish & ~out["windows"]
    rest &= ~bluish
    sandy = rest & (r > b + 40) & (ys < 100) & (xs < 200)
    out["sand"] = sandy
    out["walls"] = rest & ~sandy
    return out


def stops_at(stops, f: np.ndarray) -> np.ndarray:
    """The color [f] (0 to 1) of the way along [stops], (place, color)
    pairs, eased between."""
    f = np.clip(np.asarray(f, float), 0, 1)
    xs = np.array([p for p, _ in stops])
    cs = np.array([c for _, c in stops], float)
    return np.stack([np.interp(f, xs, cs[:, i]) for i in range(3)], -1)


def ramped(px: np.ndarray, ramp, bias: float = 1.0) -> np.ndarray:
    """[px] (n x 3) to [ramp] (darkest first) by their shading: a pixel's
    place among its part's lightnesses is its place along the ramp, so its
    highlights and outlines stay where they were. A [bias] over 1 keeps
    most of it dark, only its highlights reaching the ramp's top."""
    if len(px) == 0:
        return px.astype(float)
    rank = np.argsort(np.argsort(lum(px), kind="stable"), kind="stable")
    q = ((rank + 0.5) / len(px)) ** bias
    return stops_at(list(zip(np.linspace(0, 1, len(ramp)), ramp)), q)


def under_share(mask: np.ndarray) -> np.ndarray:
    """For each pixel of [mask], how near the bottom of its run down its
    column it is (1 at the bottom row, 0 eight or more rows up)."""
    h, w = mask.shape
    out = np.zeros((h, w))
    below = np.zeros(w)
    for y in range(h - 1, -1, -1):
        below = np.where(mask[y], below + 1, 0)
        out[y] = np.clip(1 - (below - 1) / 7, 0, 1)
    return out * mask


# --- the snow day --------------------------------------------------------------------
#
# A crisp winter morning just after a snowfall, the sun out: snow on the
# roofs, the trees' crowns and the hills, a snowy beach with a dark wet line
# at the water, the sea a cold deep blue, a pale clear sky with white clouds,
# icicles under the eaves and a few windows lit warm. The room's light stays
# the midday's sun, which a bright snowy morning fits.

SNOW = dict(
    name="snow",
    # The sky from the view's top to the horizon (0 to 1 down it): a clear
    # winter blue overhead, paling to ice at the horizon.
    sky=[
        (0.00, (62, 122, 200)),
        (0.35, (96, 152, 218)),
        (0.70, (150, 192, 232)),
        (1.00, (206, 226, 244)),
    ],
    # The sea from the horizon (0) to the nearest water (1): cold, deepening.
    sea=[
        (0.00, (110, 156, 196)),
        (0.15, (70, 120, 172)),
        (0.55, (44, 92, 150)),
        (1.00, (30, 70, 124)),
    ],
    # Snow, shade to sunlit: blue in the shade, white in the sun.
    snow=[(132, 158, 196), (172, 194, 224), (208, 222, 242), (234, 242, 252), (252, 253, 255)],
    # What snow leaves showing: the trees' dark winter greens, the roofs'
    # tiles at the eaves, the rocks.
    trees=[(18, 40, 48), (28, 58, 62), (42, 78, 74), (64, 102, 92)],
    hill_trees=[(52, 82, 96), (74, 104, 116)],
    tiles=[(40, 50, 78), (62, 74, 106), (92, 106, 138)],
    walls=[(84, 86, 108), (128, 124, 140), (176, 168, 172), (214, 204, 196), (240, 232, 220)],
    rocks=[(48, 46, 60), (74, 68, 80), (104, 96, 104)],
    wet_sand=[(86, 92, 112), (112, 116, 132)],
    tower=[(150, 170, 200), (200, 214, 236), (240, 246, 254)],
    dim_windows=[(30, 42, 70), (46, 62, 96), (70, 92, 128)],
    lit_windows=[(196, 120, 58), (238, 170, 80), (255, 214, 128)],
    ice=[(150, 196, 236), (206, 232, 250)],
    clouds=[(176, 192, 220), (206, 218, 238), (232, 238, 250), (250, 252, 255)],
    # The air between: far land eases toward the haze, by how far it is.
    haze=(196, 214, 236),
    haze_most=0.4,
    lit_share=0.3,
    icicle_share=0.3,
    colors=72,
    seed=5,
    foam=(236, 244, 252),
    picks={
        "foamEdge": (200, 222, 244),
        "glint": (206, 226, 244),
        "glintDim": (96, 146, 196),
        "glintPeak": (252, 253, 255),
        "sail": (240, 232, 220),
        "sailShade": (150, 160, 190),
        "hull": (40, 50, 78),
        "lamp": (255, 214, 128),
        "lampRay": (238, 170, 80),
        "bird": (40, 50, 78),
        "flake": (252, 253, 255),
        "flakeShade": (208, 222, 242),
        "flakeFar": (234, 242, 252),
        "sparkle": (252, 253, 255),
        "sparkleDim": (234, 242, 252),
        # The robin that lands on the near roofs now and then (`RoofBird`).
        "robin": (128, 92, 64),
        "robinShade": (88, 62, 46),
        "robinLight": (164, 126, 88),
        "robinBreast": (226, 118, 60),
        "robinBreastShade": (186, 82, 48),
        "robinBelly": (240, 232, 220),
        "robinEye": (34, 26, 28),
        "robinBeak": (60, 46, 42),
    },
)


def shifted(mask: np.ndarray, dy: int) -> np.ndarray:
    """[mask] moved [dy] rows down (up if negative), clear where it came from."""
    out = np.zeros_like(mask)
    if dy > 0:
        out[dy:] = mask[:-dy]
    elif dy < 0:
        out[:dy] = mask[-dy:]
    else:
        out[:] = mask
    return out


def tops(mask: np.ndarray, depth: int) -> np.ndarray:
    """The pixels of [mask] within [depth] rows of its top edge: where snow
    settles."""
    out = np.zeros_like(mask)
    for k in range(1, depth + 1):
        out |= mask & ~shifted(mask, k)
    return out


def rank_of(px: np.ndarray) -> np.ndarray:
    """Each pixel's place among [px]'s lightnesses, 0 to 1."""
    if len(px) == 0:
        return np.zeros(0)
    return (np.argsort(np.argsort(lum(px), kind="stable"), kind="stable") + 0.5) / len(px)


def build_snow(day, view, clouds, sky, sea):
    rng = np.random.default_rng(day["seed"])
    h, w = sky.shape
    l, t, r, b = VIEW
    ys, xs = np.mgrid[t:b, l:r]
    out = view.astype(float).copy()
    where = parts(view, sky, sea)

    def ramp(px, stops):
        return ramped(px, stops)

    # The sky, by its rows. Each pixel keeps a little of how much lighter it
    # was than its row's sky (the faint wisps).
    m = where["sky"]
    base = np.zeros(h)
    for y in range(h):
        if m[y].any():
            base[y] = np.median(lum(view[y][m[y]]))
    lift = (lum(view) - base[:, None])[m]
    f = (ys[m] - t) / (HORIZON - t)
    out[m] = stops_at(day["sky"], f) + 0.25 * lift[:, None]

    # The sea: cold and deep, each pixel keeping its whitecap or shade.
    m = where["sea"]
    bottom = ys[m].max()
    f = (ys[m] - HORIZON) / max(1, bottom - HORIZON)
    sea_base = np.zeros(h)
    for y in range(h):
        if m[y].any():
            sea_base[y] = np.median(lum(view[y][m[y]]))
    lift = (lum(view) - sea_base[:, None])[m]
    out[m] = stops_at(day["sea"], f ** 0.8) + 0.35 * lift[:, None]

    snow = day["snow"]

    # Trees: snow on their crowns (the top few rows of each and their sunlit
    # side), dark winter green under it.
    m = where["trees"]
    rank = np.zeros(m.shape)
    rank[m] = rank_of(view[m])
    capped = m & (tops(m, 2) | (rank > 0.62))
    green = m & ~capped
    out[green] = ramp(view[green], day["trees"])
    out[capped] = ramp(view[capped], snow[1:])

    # The hills: snowed over, their woods showing dark in the shade.
    m = where["hills"]
    rank = np.zeros(m.shape)
    rank[m] = rank_of(view[m])
    woods = m & (rank < 0.22)
    out[woods] = ramp(view[woods], day["hill_trees"])
    out[m & ~woods] = ramp(view[m & ~woods], snow[:4])

    # Roofs: deep snow, its shading kept from the tiles' (darker in the
    # roof's shade), the tiles showing along the eaves (each roof's bottom
    # rows) and in its darkest seams.
    m = where["roofs"]
    edge = m & ~shifted(m, -1)
    eaves = edge | (m & ~shifted(m, -2) & (rng.random(m.shape) < 0.5))
    rank = np.zeros(m.shape)
    rank[m] = rank_of(view[m])
    seams = m & ~eaves & (rank < 0.1)
    snowy = m & ~eaves & ~seams
    out[eaves] = ramp(view[eaves], day["tiles"][:2])
    out[seams] = ramp(view[seams], day["tiles"][1:])
    out[snowy] = ramp(view[snowy], snow)
    where["roof_snow"] = snowy
    where["eaves"] = eaves

    # Walls: the same plaster in cool morning light.
    m = where["walls"]
    out[m] = ramp(view[m], day["walls"])

    # The beach: snowed over, but wet and dark where the water reaches.
    m = where["sand"]
    wet = m & ndimage.binary_dilation(where["sea"], iterations=2)
    out[wet] = ramp(view[wet], day["wet_sand"])
    out[m & ~wet] = ramp(view[m & ~wet], snow[1:])

    # The rocks: dark, snow on their tops.
    m = where["rocks"]
    cap = tops(m, 1)
    out[m & ~cap] = ramp(view[m & ~cap], day["rocks"])
    out[cap] = ramp(view[cap], snow[2:])

    # The lighthouse: white in the cold light, snow on its cap.
    m = where["tower"]
    out[m] = ramp(view[m], day["tower"])
    m = where["lantern"]
    cap = m & ~shifted(m, 1)
    out[m & ~cap] = view[m & ~cap] * np.array([0.96, 0.94, 1.0])
    out[cap] = snow[-1]

    # The windows: a few lit warm, a house at a time, the rest cold.
    m = where["windows"]
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=3))
    lit = np.zeros_like(m)
    for k in range(1, n + 1):
        if rng.random() < day["lit_share"]:
            lit |= (lab == k) & m
    out[lit] = ramp(view[lit], day["lit_windows"])
    out[m & ~lit] = ramp(view[m & ~lit], day["dim_windows"])

    # Icicles under the eaves: here and there along a roof's lower edge, a
    # drip of ice one to three pixels down the wall below (a coarse pixel
    # wide, as the art's grain is).
    walls = where["walls"] | where["windows"]
    under = shifted(eaves, 1) & walls
    ice = np.array(day["ice"], float)
    for y, x in zip(*np.nonzero(under)):
        if (xs[y, x] % 2) or rng.random() > day["icicle_share"]:
            continue
        n = int(rng.integers(1, 4))
        for k in range(n):
            for dx in (0, 1):
                yy, xx = y + k, x + dx
                if yy < h and xx < w and walls[yy, xx]:
                    out[yy, xx] = ice[1] if k < n - 1 else ice[0]

    # The air: far land eases toward the haze the further off it is.
    land = ~where["sky"] & ~where["sea"]
    away = np.clip((b - ys) / (b - HORIZON), 0, 1) ** 2.2
    # The lighthouse stands out of the haze: it's the view's landmark.
    away = np.where(where["tower"] | where["lantern"], away * 0.3, away)
    a = (day["haze_most"] * away)[land][:, None]
    out[land] = out[land] * (1 - a) + np.array(day["haze"], float) * a

    # The clouds: white and soft, their bellies a little blue.
    cm = clouds[..., 3] > 0
    cl = clouds[..., :3].astype(float)
    if cm.any():
        shading = rank_of(clouds[..., :3][cm])
        under = under_share(cm)[cm]
        light = np.clip(0.8 * shading + 0.3 * (1 - under), 0, 1)
        cl[cm] = stops_at(list(zip(np.linspace(0, 1, len(day["clouds"])), day["clouds"])), light)

    both = np.concatenate([out.reshape(-1, 3), cl[cm]])
    pal = np.array(ramp_of(both.clip(0, 255), day["colors"], seed=day["seed"]))
    picks_wanted = dict(day["picks"], foam=day["foam"])
    # The picks are exact colors of the day's own, so what moves in the
    # view is in them.
    extra = np.array([c for c in picks_wanted.values()])
    pal = np.unique(np.concatenate([pal, extra]), axis=0)
    pal = np.array(sorted((tuple(int(v) for v in c) for c in pal), key=lambda c: lum(np.array(c))))
    view_out = np.zeros((h, w, 4), np.uint8)
    view_out[..., :3] = lock(out.clip(0, 255), pal)
    view_out[..., 3] = 255
    clouds_out = np.zeros((h, w, 4), np.uint8)
    clouds_out[..., :3] = np.where(cm[..., None], lock(cl.clip(0, 255), pal), 0)
    clouds_out[..., 3] = np.where(cm, 255, 0)
    picks = {k: tuple(int(v) for v in c) for k, c in picks_wanted.items()}

    # Where the snow sparkles in the sun (whole coarse pixels of the
    # roofs' sunlit snow, in art pixels) and the eaves it slides off
    # (runs of a roof's lower edge over a wall: left, right, row).
    lit_snow = where["roof_snow"] & (lum(view_out[..., :3]) >= lum(np.array(snow[-2])) - 1)
    sparkles = sorted(
        {
            (int(xs[y, x]) // 2 * 2, int(ys[y, x]) // 2 * 2)
            for y, x in zip(*np.nonzero(lit_snow))
        }
    )
    eave_runs = []
    edge = edge & shifted(walls, -1)
    for y in range(h):
        x = 0
        while x < w:
            if edge[y, x]:
                x0 = x
                while x < w and edge[y, x]:
                    x += 1
                if x - x0 >= 4:
                    eave_runs.append((int(xs[y, x0]), int(xs[y, x - 1]) + 1, int(ys[y, x0])))
            x += 1
    spots = {"sparkles": sparkles, "eaves": eave_runs}
    return view_out, clouds_out, where, pal, picks, spots


# --- the rainbow day -----------------------------------------------------------------
#
# Just after a passing shower, the sun back out: the sky washed a clear deep
# blue, the last of the rain's clouds white on top and gray underneath, a
# soft rainbow standing over the sea (opposite the room's sun, so to the
# right), its feet fading into the haze; the roofs dark and wet with the sky
# shining on their tops, the trees and hills a rain-fresh green, the beach
# dark and wet a long way up from the water. Drips fall off the eaves,
# raindrops glint in the trees and a kite rides the breeze (`AfterRain`).

RAINBOW = dict(
    name="rainbow",
    # Washed clear by the shower and full of sun: a deep clean blue up top
    # paling to a warm, bright haze at the horizon.
    sky=[
        (0.00, (46, 120, 216)),
        (0.40, (82, 158, 232)),
        (0.75, (142, 198, 240)),
        (1.00, (214, 232, 240)),
    ],
    sea=[
        (0.00, (150, 204, 222)),
        (0.15, (72, 166, 206)),
        (0.55, (34, 128, 188)),
        (1.00, (22, 96, 162)),
    ],
    # Rain-fresh greens in the sun: deep in the shade, warm limes and a
    # golden glint where the sun's on them.
    trees=[(18, 60, 40), (32, 92, 50), (60, 130, 54), (112, 168, 60), (170, 204, 86), (214, 226, 128)],
    hills=[(38, 100, 82), (60, 134, 82), (104, 168, 84), (156, 198, 104)],
    # Wet tiles: a little darker than dry, the sky shining on their tops.
    roofs=[(40, 54, 86), (62, 80, 118), (96, 118, 156), (140, 164, 198)],
    sheen=[(172, 202, 236), (226, 238, 250)],
    # Sunlit walls: warm cream, glowing on their bright side.
    walls=[(112, 92, 90), (170, 146, 132), (222, 202, 172), (244, 230, 200), (255, 248, 226)],
    sand=[(196, 166, 118), (226, 202, 150), (244, 226, 180)],
    wet_sand=[(128, 112, 94), (160, 140, 112), (186, 166, 130)],
    rocks=[(58, 48, 54), (94, 78, 74), (138, 116, 100), (184, 162, 136)],
    tower=[(186, 194, 210), (234, 238, 246), (255, 254, 250)],
    windows=[(40, 58, 92), (76, 104, 146), (150, 190, 228)],
    # Rain clouds clearing: sunlit white tops, soft gray-blue bellies.
    clouds=[(158, 170, 194), (196, 206, 224), (232, 236, 244), (250, 250, 250), (255, 255, 250)],
    # The rainbow: its bands outside in (red to violet), each laid over the
    # sky, strongest at its crown and fading into the haze at its feet.
    bow=[(240, 84, 84), (248, 152, 64), (252, 226, 96), (102, 200, 96), (72, 146, 236), (150, 102, 220)],
    bow_middle=(190, 150),  # its middle in art pixels, below the horizon
    bow_radius=140,
    bow_band=3,
    bow_most=0.86,
    # The sky inside a rainbow is brighter than outside it; past it, a
    # faint second bow, its colors the other way round.
    bow_inside=0.26,
    bow_inside_reach=46,
    second_gap=12,
    second_band=2,
    second_most=0.16,
    second_colors=8,
    bow_colors=22,
    wet_rows=2,
    haze=(220, 232, 238),
    haze_most=0.28,
    colors=72,
    seed=23,
    foam=(236, 246, 252),
    picks={
        "foamEdge": (190, 222, 242),
        "glint": (206, 232, 248),
        "glintDim": (96, 160, 210),
        "glintPeak": (255, 255, 255),
        "sail": (248, 240, 226),
        "sailShade": (150, 134, 132),
        "hull": (46, 60, 92),
        "lamp": (252, 252, 255),
        "lampRay": (226, 232, 244),
        "bird": (30, 40, 66),
        "drop": (196, 218, 242),
        "dropShade": (110, 132, 170),
        "dropGlint": (255, 255, 255),
        "kite": (236, 104, 96),
        "kiteShade": (176, 70, 72),
        "kiteLight": (244, 222, 112),
        "kiteString": (248, 240, 226),
        "kiteTail": (92, 152, 224),
        # The robin that lands on the near roofs now and then (`RoofBird`).
        "robin": (128, 92, 64),
        "robinShade": (88, 62, 46),
        "robinLight": (156, 120, 84),
        "robinBreast": (230, 130, 58),
        "robinBreastShade": (186, 82, 48),
        "robinBelly": (244, 232, 204),
        "robinEye": (34, 26, 28),
        "robinBeak": (60, 46, 42),
    },
)


def build_rainbow(day, view, clouds, sky, sea):
    rng = np.random.default_rng(day["seed"])
    h, w = sky.shape
    l, t, r, b = VIEW
    ys, xs = np.mgrid[t:b, l:r]
    out = view.astype(float).copy()
    where = parts(view, sky, sea)
    ramp = ramped

    def rows_lift(m):
        base = np.zeros(h)
        for y in range(h):
            if m[y].any():
                base[y] = np.median(lum(view[y][m[y]]))
        return (lum(view) - base[:, None])[m]

    # The sky, washed clear, keeping its faint wisps.
    m = where["sky"]
    lift = rows_lift(m)
    out[m] = stops_at(day["sky"], (ys[m] - t) / (HORIZON - t)) + 0.3 * lift[:, None]

    # The sea, each pixel keeping its whitecap or shade.
    m = where["sea"]
    bottom = ys[m].max()
    lift = rows_lift(m)
    f = (ys[m] - HORIZON) / max(1, bottom - HORIZON)
    out[m] = stops_at(day["sea"], f ** 0.8) + 0.4 * lift[:, None]

    for k in ("trees", "hills", "walls", "windows", "rocks", "tower"):
        m = where[k]
        out[m] = ramp(view[m], day[k])
    m = where["lantern"]
    out[m] = view[m] * np.array([1.0, 0.98, 1.0])

    # Roofs: wet and dark, the sky shining on each one's top row or two.
    m = where["roofs"]
    out[m] = ramp(view[m], day["roofs"])
    top = tops(m, 1)
    rank = np.zeros(m.shape)
    rank[m] = rank_of(view[m])
    sheen = top & (rank > 0.35)
    out[sheen] = ramp(view[sheen], day["sheen"])
    where["eaves"] = m & ~shifted(m, -1)

    # The beach: wet and dark well up from the water.
    m = where["sand"]
    wet = m & ndimage.binary_dilation(where["sea"], iterations=day["wet_rows"])
    out[wet] = ramp(view[wet], day["wet_sand"])
    out[m & ~wet] = ramp(view[m & ~wet], day["sand"])

    # The air: far land eases toward the haze, the lighthouse kept out.
    land = ~where["sky"] & ~where["sea"]
    away = np.clip((b - ys) / (b - HORIZON), 0, 1) ** 2.2
    away = np.where(where["tower"] | where["lantern"], away * 0.3, away)
    a = (day["haze_most"] * away)[land][:, None]
    out[land] = out[land] * (1 - a) + np.array(day["haze"], float) * a

    # The rainbow, on the sky only (so hills, the island and the lighthouse
    # stand in front of it), on whole coarse pixels.
    cx, cy = day["bow_middle"]
    band = day["bow_band"]
    gx = (xs // 2 * 2 + 1).astype(float)
    gy = (ys // 2 * 2 + 1).astype(float)
    d = np.hypot(gx - cx, gy - cy)
    inside = day["bow_radius"] - d
    n = len(day["bow"])
    x0, y0, x1, y1 = LIGHTHOUSE
    tower = (xs >= x0 - 2) & (xs < x1 + 2) & (ys >= y0 - 4) & (ys < y1)
    bow = where["sky"] & ~tower & (inside >= 0) & (inside < n * band)
    which = np.clip((inside / band).astype(int), 0, n - 1)
    # Strongest at its crown, fading out toward the horizon, its edges a
    # band softer.
    up = np.clip((HORIZON - gy) / (HORIZON - (cy - day["bow_radius"])), 0, 1)
    edge = np.where((which == 0) | (which == n - 1), 0.7, 1.0)
    alpha = day["bow_most"] * np.clip(up * 1.8 - 0.12, 0, 1) ** 1.1 * edge
    bow &= alpha > 0.04
    colors = np.array(day["bow"], float)[which]
    blended = out * (1 - alpha[..., None]) + colors * alpha[..., None]

    # Inside the bow the sky is brighter, fading in from its violet edge
    # (in the sky's own colors, so it's locked with them).
    glow_up = np.clip(up * 1.6, 0, 1)
    inner = day["bow_radius"] - n * band
    within = where["sky"] & (d < inner)
    lift = day["bow_inside"] * np.clip(1 - (inner - d) / day["bow_inside_reach"], 0, 1) * glow_up
    lift = np.where(within & ~bow, lift, 0)[..., None]
    out = out * (1 - lift) + np.array(day["haze"], float) * lift
    blended = blended * (1 - lift) + np.array(day["haze"], float) * lift
    # Past it, a faint second bow, its colors the other way round.
    band2 = day["second_band"]
    outside = d - (day["bow_radius"] + day["second_gap"])
    second = where["sky"] & ~tower & (outside >= 0) & (outside < n * band2) & ~bow
    which2 = np.clip(n - 1 - (outside / band2).astype(int), 0, n - 1)
    alpha2 = day["second_most"] * np.clip(up * 1.8 - 0.2, 0, 1) ** 1.2
    second &= alpha2 > 0.03
    colors2 = np.array(day["bow"], float)[which2]
    blended[second] = (out[second] * (1 - alpha2[second][:, None])
                       + colors2[second] * alpha2[second][:, None])

    # The clouds: rain clouds clearing, white tops and gray bellies.
    cm = clouds[..., 3] > 0
    cl = clouds[..., :3].astype(float)
    if cm.any():
        shading = rank_of(clouds[..., :3][cm])
        under = under_share(cm)[cm]
        light = np.clip(0.75 * shading + 0.35 * (1 - under), 0, 1)
        cl[cm] = stops_at(list(zip(np.linspace(0, 1, len(day["clouds"])), day["clouds"])), light)

    view_out, clouds_out, pal, picks = locked(day, out, cl, cm)
    # The rainbow's own colors, so the sky's never muddy it.
    bow_pal = np.array(ramp_of(blended[bow].clip(0, 255), day["bow_colors"], seed=day["seed"]))
    view_out[..., :3][bow] = lock(blended[bow].clip(0, 255)[None], bow_pal)[0]
    pal = np.unique(np.concatenate([pal, bow_pal]), axis=0)
    if second.any():
        second_pal = np.array(ramp_of(blended[second].clip(0, 255), day["second_colors"], seed=day["seed"]))
        view_out[..., :3][second] = lock(blended[second].clip(0, 255)[None], second_pal)[0]
        pal = np.unique(np.concatenate([pal, second_pal]), axis=0)
        bow |= second
    pal = np.array(sorted((tuple(int(v) for v in c) for c in pal), key=lambda c: lum(np.array(c))))

    # Where raindrops glint (whole coarse pixels of the trees' sunlit
    # tops) and the eaves drips fall off (runs of a roof's lower edge over
    # a wall: left, right, row).
    m = where["trees"]
    rank = np.zeros(m.shape)
    rank[m] = rank_of(view[m])
    lit = m & tops(m, 3) & (rank > 0.55)
    glints = sorted({(int(xs[y, x]) // 2 * 2, int(ys[y, x]) // 2 * 2) for y, x in zip(*np.nonzero(lit))})
    glints = glints[:: max(1, len(glints) // 220)]
    walls = where["walls"] | where["windows"]
    edge = where["eaves"] & shifted(walls, -1)
    eave_runs = []
    for y in range(h):
        x = 0
        while x < w:
            if edge[y, x]:
                x0 = x
                while x < w and edge[y, x]:
                    x += 1
                if x - x0 >= 4:
                    eave_runs.append((int(xs[y, x0]), int(xs[y, x - 1]) + 1, int(ys[y, x0])))
            x += 1
    where["bow"] = bow
    return view_out, clouds_out, where, pal, picks, {"glints": glints, "eaves": eave_runs}


def locked(day, out, cl, cm):
    """The day's view and clouds locked to its own colors (with its picks),
    and those colors."""
    h, w = cm.shape
    both = np.concatenate([out.reshape(-1, 3), cl[cm]])
    pal = np.array(ramp_of(both.clip(0, 255), day["colors"], seed=day["seed"]))
    picks_wanted = dict(day["picks"], foam=day["foam"])
    extra = np.array([c for c in picks_wanted.values()])
    pal = np.unique(np.concatenate([pal, extra]), axis=0)
    pal = np.array(sorted((tuple(int(v) for v in c) for c in pal), key=lambda c: lum(np.array(c))))
    view_out = np.zeros((h, w, 4), np.uint8)
    view_out[..., :3] = lock(out.clip(0, 255), pal)
    view_out[..., 3] = 255
    clouds_out = np.zeros((h, w, 4), np.uint8)
    clouds_out[..., :3] = np.where(cm[..., None], lock(cl.clip(0, 255), pal), 0)
    clouds_out[..., 3] = np.where(cm, 255, 0)
    picks = {k: tuple(int(v) for v in c) for k, c in picks_wanted.items()}
    return view_out, clouds_out, pal, picks


# --- the night -----------------------------------------------------------------------
#
# A clear, calm night under a full moon: a deep navy sky full of stars, the
# moon up over the bay with a soft halo, its road of light glittering on the
# dark sea, the town in moonlit blues with most of its windows lit warm, and
# the lighthouse's lamp sweeping. The room's light stays the midday's.

NIGHT = dict(
    name="night",
    # Values kept apart so it reads at a glance: the sky lightest at the
    # horizon, the sea a step under it, the land dark shapes against both,
    # and inside each part only a narrow ramp (night flattens detail).
    sky=[
        (0.00, (8, 12, 32)),
        (0.50, (16, 24, 56)),
        (0.85, (30, 42, 84)),
        (1.00, (48, 62, 108)),
    ],
    sky_wisps=0.04,
    sea=[
        (0.00, (32, 44, 84)),
        (0.20, (20, 30, 62)),
        (0.60, (12, 20, 44)),
        (1.00, (8, 14, 34)),
    ],
    sea_waves=0.10,
    # The moon: its middle (art pixels), radius, face and halo.
    moon=(206, -6),
    moon_r=8,
    moon_face=[(170, 170, 168), (204, 202, 190), (226, 224, 210), (248, 246, 232)],
    halo=(30, 40, 80),
    halo_r=20,
    # Stars: how many, how far apart, and their colors, faintest first.
    stars=55,
    star_apart=10,
    # No star this many rows over the horizon (the air's thick there).
    star_floor=18,
    star_odds=[0.6, 0.32, 0.08],
    star_colors=[(64, 76, 124), (124, 134, 180), (220, 222, 214)],
    # The moon's road: how wide at the horizon and nearest us, how likely
    # a crest and the rows between catch it, and its colors.
    road_width=(3, 16),
    road_odds=(0.4, 0.05, 0.06),
    road=[(50, 64, 112), (100, 112, 160), (200, 204, 210)],
    # The land, each part on its own narrow ramp but the parts kept apart:
    # the walls the moonlit cream-blues the eye finds first, the roofs a
    # step under them, the trees near-black shapes with moonlit tops.
    hills=[(10, 16, 36), (16, 24, 50), (24, 34, 64)],
    # The far hills' ridge, caught by the moon against the sky.
    ridge=(44, 56, 94),
    trees=[(4, 8, 18), (8, 14, 28), (14, 22, 40), (26, 38, 60)],
    tree_bias=1.5,
    # The trees' crowns where they meet the open air, silvered.
    crowns=(36, 50, 80),
    roofs=[(14, 18, 38), (24, 30, 56), (38, 46, 80), (60, 70, 110)],
    # The roofs' ridges and the tops of their tiles, catching the moon.
    roof_ridge=(78, 88, 128),
    walls=[(36, 40, 68), (56, 60, 92), (80, 84, 118), (108, 112, 146)],
    sand=[(42, 46, 72), (58, 62, 90)],
    rocks=[(6, 8, 18), (12, 14, 28), (24, 26, 44)],
    tower=[(60, 68, 104), (106, 112, 150), (150, 154, 186)],
    lantern=(255, 226, 150),
    lantern_rows=(58, 62),
    # The lantern's glow on the sky round it: rings a coarse pixel apart,
    # warmer and brighter nearest it.
    lantern_top={
        "K": (14, 16, 32),
        "k": (66, 72, 108),
        "G": (22, 24, 42),
        "g": (84, 90, 126),
        "F": (60, 40, 40),
        "l": (232, 162, 76),
        "L": (255, 226, 150),
    },
    dim_windows=[(12, 16, 32), (18, 24, 44)],
    lit_windows=[(176, 104, 50), (232, 162, 76), (255, 210, 120)],
    # The lit windows' warmth on the wall round them.
    window_glow=(150, 104, 80),
    # The far village along the bay: its lights, a coarse pixel each, and
    # how many of its houses have one on.
    village_lights=[(190, 120, 64), (250, 196, 110)],
    village_share=0.7,
    # The Milky Way: a faint band of dust and little stars across the sky,
    # from the far hills up past the moon's left (its ends, art pixels),
    # how wide, how much it lifts the sky and its little stars.
    milky=((30, 40), (176, -24)),
    milky_width=16,
    milky_lift=(16, 18, 30),
    milky_dust=[(44, 54, 96), (64, 74, 118)],
    milky_odds=0.035,
    # The clouds: thin and dim, a little lighter than the sky round them,
    # only their tops caught by the moon, silver round it.
    clouds=[(20, 28, 60), (26, 36, 72), (34, 46, 86), (48, 60, 104), (82, 92, 134)],
    silver_reach=34,
    haze=(34, 46, 86),
    haze_most=0.16,
    lit_share=0.7,
    colors=48,
    seed=11,
    foam=(60, 74, 118),
    picks={
        "foamEdge": (40, 52, 94),
        "glint": (100, 112, 160),
        "glintDim": (50, 64, 112),
        "glintPeak": (200, 204, 210),
        "sail": (70, 76, 110),
        "sailShade": (40, 46, 76),
        "hull": (8, 10, 22),
        "lamp": (255, 236, 176),
        "lampRay": (240, 190, 100),
        # The lighthouse's beam sweeping the night: its bright core, its
        # body and its faint edge, each over the navy sky.
        "beam": (196, 168, 120),
        "beamDim": (124, 112, 108),
        "beamFaint": (74, 76, 102),
        "beamSea": (150, 130, 104),
        "bird": (8, 10, 22),
        "star": (220, 222, 214),
        "starDim": (64, 76, 124),
    },
)


def build_night(day, view, clouds, sky, sea):
    rng = np.random.default_rng(day["seed"])
    h, w = sky.shape
    l, t, r, b = VIEW
    ys, xs = np.mgrid[t:b, l:r]
    out = view.astype(float).copy()
    where = parts(view, sky, sea)
    C = 2  # the art's grain: a coarse pixel

    # The sky, by its rows, keeping a hint of its wisps.
    m = where["sky"]
    base = np.zeros(h)
    for y in range(h):
        if m[y].any():
            base[y] = np.median(lum(view[y][m[y]]))
    lift = (lum(view) - base[:, None])[m]
    out[m] = stops_at(day["sky"], (ys[m] - t) / (HORIZON - t)) + day["sky_wisps"] * lift[:, None]

    # The Milky Way: a faint band across the sky, brightest along its
    # middle, stepped in thirds on the coarse grid, sprinkled with dust.
    (ax, ay), (bx, by) = day["milky"]
    ux, uy = bx - ax, by - ay
    span = np.hypot(ux, uy)
    gx, gy = (xs // C) * C + C / 2, (ys // C) * C + C / 2
    along = ((gx - ax) * ux + (gy - ay) * uy) / span**2
    across = np.abs((gx - ax) * uy - (gy - ay) * ux) / span
    # It wavers a little in width, as the real one does.
    wide = day["milky_width"] * (0.75 + 0.25 * np.sin(along * 9.0 + 1.3))
    band = np.clip(1 - across / wide, 0, 1) * np.clip(np.minimum(along, 1 - along) * 5, 0, 1)
    # Thinner toward the horizon, where the air's thick.
    band *= np.clip((HORIZON - day["star_floor"] / 2 - gy) / 30, 0, 1)
    band = np.floor(band * 3) / 3
    milky = m & (band > 0)
    out[milky] = out[milky] + np.array(day["milky_lift"], float) * band[milky][:, None]
    dust_rng = np.random.default_rng(day["seed"] + 7)
    speck = dust_rng.random((h // C + 2, w // C + 2))[ys // C - t // C, (xs - l) // C]
    dusty = milky & (speck < day["milky_odds"] * band * 2)
    out[dusty] = day["milky_dust"][0]
    out[dusty & (speck < day["milky_odds"] * band * 0.6)] = day["milky_dust"][1]

    # The moon's halo: the sky a step or two lighter round it, in rings on
    # the coarse grid (so its edge is a pixel artist's, not a blur).
    mx, my = day["moon"]
    cx, cy = (xs // C) * C + C / 2, (ys // C) * C + C / 2
    d = np.hypot(cx - mx, cy - my)
    halo = np.clip(1 - (d - day["moon_r"]) / (day["halo_r"] - day["moon_r"]), 0, 1)
    halo = np.round(halo * 3) / 3
    a = (0.7 * halo)[m][:, None]
    out[m] = out[m] + np.array(day["halo"], float) * a

    # The stars: on whole coarse pixels of open sky, fewer toward the
    # horizon (the air's thicker there), none in the moon's glare.
    cells = [
        # On the art's coarse grid (its rows from `VIEW`'s top, which is odd).
        (y, x) for y in range(t % C, HORIZON - t - day["star_floor"], C) for x in range(l % C, w - 1, C)
        if m[y : y + C, x : x + C].all() and d[y, x] > day["halo_r"] + 2
    ]
    rng.shuffle(cells)
    stars = []
    for y, x in cells:
        if len(stars) >= day["stars"]:
            break
        up = 1 - y / (HORIZON - t)
        if rng.random() > 0.25 + 0.75 * up:
            continue
        if any(abs(y - sy) < day["star_apart"] and abs(x - sx) < day["star_apart"] for sy, sx, _ in stars):
            continue
        k = int(rng.choice(3, p=day["star_odds"]))
        stars.append((y, x, k))
    for y, x, k in stars:
        out[y : y + C, x : x + C] = day["star_colors"][k]
        if k == 2:
            # The brightest have a faint cross.
            for dy, dx in ((-C, 0), (C, 0), (0, -C), (0, C)):
                yy, xx = y + dy, x + dx
                if 0 <= yy < h - C and 0 <= xx < w - C and m[yy : yy + C, xx : xx + C].all():
                    out[yy : yy + C, xx : xx + C] = day["star_colors"][0]

    # The moon: a disc on the coarse grid, lit full, its seas a little
    # darker, its rim a shade under the face.
    disc = d <= day["moon_r"]
    face = np.array(day["moon_face"], float)
    rim = disc & (d > day["moon_r"] - C)
    out[disc] = face[3]
    out[rim] = face[2]
    # A shade along its lower right limb, so it reads round.
    out[rim & ((cx - mx) + (cy - my) > 2)] = face[1]
    # Its seas: a big dark one up left, smaller ones about it.
    for sx, sy, sr, k in ((-2, -2, 2.8, 0), (3, -1, 1.8, 1), (1, 3, 2.0, 1), (-3, 3, 1.4, 1)):
        out[disc & ~rim & (np.hypot(cx - (mx + sx), cy - (my + sy)) <= sr)] = face[k]
    where["moon"] = disc

    # The sea: dark, keeping its waves' shading, with the moon's road of
    # light glittering down it, widening toward us.
    m = where["sea"]
    bottom = ys[m].max()
    f = (ys[m] - HORIZON) / max(1, bottom - HORIZON)
    sea_base = np.zeros(h)
    for y in range(h):
        if m[y].any():
            sea_base[y] = np.median(lum(view[y][m[y]]))
    wave = lum(view) - sea_base[:, None]
    out[m] = stops_at(day["sea"], f ** 0.8) + day["sea_waves"] * wave[m][:, None]
    near = np.clip((ys - HORIZON) / max(1, bottom - HORIZON), 0, 1)
    w0, w1 = day["road_width"]
    width = w0 + (w1 - w0) * near
    off = np.abs(cx - mx) / width
    # The water under the road a shade lighter, so it reads as one path.
    under = m & (off < 1)
    out[under] = out[under] + 5 * (1 - off[under])[:, None] ** 2
    # The road's glitter: little dashes along the wave crests (every other
    # coarse row), two coarse pixels long, likelier toward its middle; the
    # rows between catch a fainter few.
    row = ys // C
    dash = (xs // C + (row * 7) % 2) // 2
    noise = np.random.default_rng(day["seed"] + 1).random((row.max() + 2, dash.max() + 2))
    jitter = noise[row, dash]
    crest = row % 2 == 0
    on_crest, between, brightest = day["road_odds"]
    chance = np.clip(1 - off**2, 0, 1) ** 1.5 * np.where(crest, on_crest, between)
    road = m & (jitter < chance)
    bright = road & crest & (jitter < chance * brightest)
    road_c = np.array(day["road"], float)
    out[road & ~bright] = road_c[0]
    out[road & ~bright & (jitter < chance * 0.35)] = road_c[1]
    out[bright] = road_c[2]
    where["road"] = road

    # The land: each part to its moonlit ramp by its midday shading.
    for k in ("hills", "trees", "roofs", "walls", "sand", "rocks", "tower"):
        mm = where[k]
        out[mm] = ramped(view[mm], day[k], day.get(k[:-1] + "_bias", 1.0))
    # Moonlit edges, so each shape reads clean against the one behind:
    # the far hills' ridge against the sky, the trees' crowns against the
    # sky, sea and walls, the roofs' ridges against what's behind them.
    open_air = where["sky"] | where["sea"]
    ridge = where["hills"] & shifted(open_air, 1)
    out[ridge] = day["ridge"]
    behind = open_air | where["walls"] | where["roofs"] | where["sand"]
    crown = where["trees"] & shifted(behind, 1)
    # Only where the crown's painted light was (its sunny tops), not its
    # shaded underside.
    crown &= lum(view) > np.median(lum(view[where["trees"]]))
    out[crown] = day["crowns"]
    roof_top = where["roofs"] & shifted(~where["roofs"] & ~where["windows"], 1)
    out[roof_top] = day["roof_ridge"]
    # The lighthouse's cap dark against the sky, its lantern room lit
    # (round the lamp's flash, `TerrariumArt.lamp`), its other dark
    # pixels (doors, windows) the tower's shade.
    m = where["lantern"]
    cap = m & (ys < day["lantern_rows"][0])
    glass = m & (ys >= day["lantern_rows"][0]) & (ys < day["lantern_rows"][1])
    out[cap] = ramped(view[cap], day["rocks"])
    out[glass] = day["lantern"]
    out[m & ~cap & ~glass] = day["tower"][0]
    # The lighthouse's top drawn by hand (the midday's is too fine to
    # recolor cleanly): its cap dark against the sky, its rim and spire
    # caught by the moon on the left, the lantern room glowing between its
    # frames, and the gallery under it. The sky shows round it.
    x0, y0 = LANTERN_TOP_AT
    for dy, line in enumerate(LANTERN_TOP):
        y = y0 + dy - t
        sky_here = out[y, 250 - l].copy()
        for dx, ch in enumerate(line):
            x = x0 + dx - l
            out[y, x] = sky_here if ch == "." else day["lantern_top"][ch]

    # The windows: most lit warm, a house at a time; the rest dark.
    m = where["windows"]
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=3))
    lit = np.zeros_like(m)
    for k in range(1, n + 1):
        if rng.random() < day["lit_share"]:
            lit |= (lab == k) & m
    out[lit] = ramped(view[lit], day["lit_windows"])
    out[m & ~lit] = ramped(view[m & ~lit], day["dim_windows"])
    # Their light spills onto the wall round them, most under them.
    glow = ndimage.binary_dilation(lit, iterations=1) & where["walls"] & ~lit
    out[glow] = out[glow] * 0.6 + np.array(day["window_glow"], float) * 0.4
    spill = shifted(lit, 1) & where["walls"]
    out[spill] = out[spill] * 0.5 + np.array(day["lit_windows"][0], float) * 0.5

    # The far village along the bay: a light on in most of its houses,
    # a coarse pixel each, so the far shore twinkles warm.
    x0, y0, x1, y1 = FAR_VILLAGE
    far_walls = where["walls"] & (xs >= x0) & (xs < x1) & (ys >= y0) & (ys < y1)
    lab, n = ndimage.label(ndimage.binary_dilation(far_walls, iterations=1))
    village = np.zeros_like(far_walls)
    for k, sl in enumerate(ndimage.find_objects(lab), 1):
        if rng.random() > day["village_share"]:
            continue
        yy, xx = np.nonzero((lab[sl] == k) & far_walls[sl])
        if len(yy) == 0:
            continue
        # Its lowest pixel, snapped to the coarse grid.
        i = int(np.argmax(yy))
        y = (sl[0].start + yy[i]) // C * C + (t % C)
        x = (sl[1].start + xx[i]) // C * C
        if y >= h - C or x >= w - C:
            continue
        cell = np.zeros_like(far_walls)
        cell[y : y + C, x : x + C] = True
        cell &= ~where["sky"] & ~where["sea"]
        village |= cell
        out[cell] = day["village_lights"][int(rng.random() < 0.4)]
    lit = lit | village

    # The air: far land sinks into the night's haze.
    land = ~where["sky"] & ~where["sea"]
    away = np.clip((b - ys) / (b - HORIZON), 0, 1) ** 2.2
    away = np.where(where["tower"] | where["lantern"] | lit, away * 0.2, away)
    a = (day["haze_most"] * away)[land][:, None]
    out[land] = out[land] * (1 - a) + np.array(day["haze"], float) * a

    # The clouds: dark, their tops silvered by the moon, their bellies deep.
    cm = clouds[..., 3] > 0
    cl = clouds[..., :3].astype(float)
    if cm.any():
        shading = rank_of(clouds[..., :3][cm])
        under = under_share(cm)[cm]
        light = np.clip(0.75 * shading + 0.2 * (1 - under) - 0.1, 0, 1)
        # Nearer the moon their tops catch more of it: a silver lining.
        near_moon = np.clip(1 - (d[cm] - day["moon_r"]) / day["silver_reach"], 0, 1)
        top = tops(cm, 2)[cm]
        light = np.clip(light * 0.8 + near_moon * (0.35 + 0.9 * top), 0, 1)
        cl[cm] = stops_at(list(zip(np.linspace(0, 1, len(day["clouds"])), day["clouds"])), light)

    both = np.concatenate([out.reshape(-1, 3), cl[cm]])
    pal = np.array(ramp_of(both.clip(0, 255), day["colors"], seed=day["seed"]))
    picks_wanted = dict(day["picks"], foam=day["foam"])
    # Exact colors the art must keep (the moon, stars, lantern, windows'
    # brightest), so the lock never muddies them.
    keep = [
        *day["moon_face"], *day["star_colors"], *day["road"], day["lantern"], *day["lit_windows"],
        *day["village_lights"], *day["lantern_top"].values(), day["ridge"], day["crowns"], day["roof_ridge"],
        *day["milky_dust"],
    ]
    extra = np.array([*picks_wanted.values(), *keep])
    pal = np.unique(np.concatenate([pal, extra]), axis=0)
    pal = np.array(sorted((tuple(int(v) for v in c) for c in pal), key=lambda c: lum(np.array(c))))
    view_out = np.zeros((h, w, 4), np.uint8)
    view_out[..., :3] = lock(out.clip(0, 255), pal)
    view_out[..., 3] = 255
    clouds_out = np.zeros((h, w, 4), np.uint8)
    clouds_out[..., :3] = np.where(cm[..., None], lock(cl.clip(0, 255), pal), 0)
    clouds_out[..., 3] = np.where(cm, 255, 0)
    picks = {k: tuple(int(v) for v in c) for k, c in picks_wanted.items()}
    # Where the stars are (art pixels, a coarse pixel's top-left), the
    # brighter ones first, for the game to twinkle.
    star_spots = [
        (int(xs[y, x]), int(ys[y, x]))
        for y, x, k in sorted(stars, key=lambda s: -s[2])
        if k > 0
    ]
    spots = {"stars": star_spots}
    return view_out, clouds_out, where, pal, picks, spots


DAYS = [SNOW, RAINBOW, NIGHT]
BUILDERS = {"snow": build_snow, "rainbow": build_rainbow, "night": build_night}



# --- the turn order --------------------------------------------------------------
#
# How a day changes into the next (`Dissolve` in `window_days.dart`): each
# coarse pixel of the view turns at its own step, by what it is, so the
# change follows the world's shapes rather than noise: the sky from its top
# down to the horizon, the sea from the horizon toward us, the far hills,
# then the town and beach far to near, each window on its own moment, the
# lantern near the end. The game fades each cell over a share of the
# change about its step (`Dissolve.blend`), so the fronts are soft; soft
# noise makes them uneven.

# Soft blobs of noise moving each cell's step a little (`NOISE` of the
# change either way, `NOISE_BLUR` coarse pixels across), so no front is a
# straight line.
NOISE = 0.10
NOISE_BLUR = 5
# Where each part's sweep runs, as shares of the change (start, end).
SKY_TURN = (0.04, 0.6)
SEA_TURN = (0.22, 0.72)
HILLS_TURN = (0.28, 0.6)
LAND_TURN = (0.34, 0.9)
WINDOW_TURN = (0.5, 0.95)
TOWER_TURN = 0.55
LANTERN_TURN = 0.93
# The town's rows, far to near (art rows).
LAND_ROWS = (60, 150)


def turns(where: dict[str, np.ndarray]) -> np.ndarray:
    """The turn order over the view's coarse cells (rows from the coarse row
    at the view's top, art row `VIEW[1]` rounded down to the grid): each
    cell's step, 0 to 255."""
    l, t, r, b = VIEW
    h, w = where["sky"].shape
    ys = np.mgrid[t : t + h, 0:w][0].astype(float)

    def sweep(mask, span, top, bottom):
        f = np.clip((ys - top) / max(1, bottom - top), 0, 1)
        return np.where(mask, span[0] + (span[1] - span[0]) * f, np.nan)

    fine = np.full((h, w), np.nan)
    sea_rows = np.nonzero(where["sea"].any(1))[0]
    hill_rows = np.nonzero(where["hills"].any(1))[0]
    for mask, span, top, bottom in [
        (where["sky"], SKY_TURN, t, HORIZON),
        (where["sea"], SEA_TURN, HORIZON, t + sea_rows.max()),
        (where["hills"], HILLS_TURN, t + hill_rows.min(), t + hill_rows.max()),
    ]:
        fine = np.where(mask, sweep(mask, span, top, bottom), fine)
    fine = np.where(where["tower"], TOWER_TURN, fine)
    fine = np.where(where["lantern"], LANTERN_TURN, fine)
    land = np.isnan(fine)
    fine = np.where(land, sweep(land, LAND_TURN, *LAND_ROWS), fine)

    c = 2
    y0 = (t // c) * c  # the coarse row at or over the view's top
    rows = -(-(t + h - y0) // c)
    cols = w // c
    cell = np.zeros((rows, cols))
    window_at = np.full((rows, cols), np.nan)
    rng = np.random.default_rng(11)
    lab, n = ndimage.label(where["windows"])
    times = rng.uniform(*WINDOW_TURN, n + 1)
    for cy in range(rows):
        for cx in range(cols):
            fy0, fy1 = max(0, y0 + cy * c - t), min(h, y0 + (cy + 1) * c - t)
            fx0, fx1 = cx * c, cx * c + c
            block = fine[fy0:fy1, fx0:fx1]
            cell[cy, cx] = np.median(block)
            ids = lab[fy0:fy1, fx0:fx1]
            if (ids > 0).any():
                window_at[cy, cx] = times[ids[ids > 0][0]]
    blobs = ndimage.gaussian_filter(rng.normal(size=(rows, cols)), NOISE_BLUR, mode="wrap")
    blobs /= np.abs(blobs).max()
    cell = cell + blobs * NOISE
    cell = np.where(np.isnan(window_at), cell, window_at)
    return np.clip(np.floor(cell * 256), 0, 255).astype(np.uint8)


# --- the trees swaying --------------------------------------------------------------

# How deep the near trees' crowns sway, rows down from their top edge: the
# top rows lean the whole way, the next ones half as far (`TreeSway`).
CROWN_TOP = 4
CROWN_MID = 9

# The smallest clump of tree pixels that sways: smaller ones are specks in
# the houses' windows.
CROWN_LEAST = 40


def crowns(where: dict[str, np.ndarray]) -> np.ndarray:
    """The near trees' crowns, for `TreeSway`, the view's size: red where a
    crown leans the whole way, green where it leans half as far, blue where
    a leaning crown may cover (its own tree, other trees, and what's behind
    them: sky, sea, the far hills and the beach; never a house or rock)."""
    h, w = where["sky"].shape
    l, t, _, _ = VIEW
    ys, xs = np.mgrid[t : t + h, l : l + w]
    x0, y0, x1, y1 = ISLAND
    trees = where["trees"] & ~((xs >= x0) & (xs < x1) & (ys >= y0) & (ys < y1))
    lab, n = ndimage.label(trees)
    sizes = ndimage.sum(trees, lab, range(1, n + 1))
    trees = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s >= CROWN_LEAST])
    top = tops(trees, CROWN_TOP)
    mid = tops(trees, CROWN_MID) & ~top
    cover = trees | where["sky"] | where["sea"] | where["hills"] | where["sand"]
    out = np.zeros((h, w, 4), np.uint8)
    out[..., 0] = np.where(top, 255, 0)
    out[..., 1] = np.where(mid, 255, 0)
    out[..., 2] = np.where(cover, 255, 0)
    out[..., 3] = 255
    return out


def write_turns(steps: np.ndarray) -> None:
    out = np.zeros(steps.shape + (4,), np.uint8)
    out[..., :3] = 255
    out[..., 3] = steps
    Image.fromarray(out).save(OUT / "turns.png", optimize=True)


DART = ROOT / "lib/art/day_palettes.dart"


def write_dart(days: list[tuple[dict, np.ndarray, dict, dict]]) -> None:
    def hexed(c):
        return "Color(0xFF%02X%02X%02X)" % tuple(c)

    lines = [
        "// GENERATED by art/pipeline/build_days.py. Do not edit by hand.",
        "//",
        "// Each day's own colors for the window's view (drawn as painted, so",
        "// outside the light's palette), the colors of what moves in it, and",
        "// where in the view its effects play (art pixels).",
        "",
        "import 'dart:ui';",
        "",
    ]
    for day, pal, picks, spots in days:
        cls = day["name"][0].upper() + day["name"][1:] + "Palette"
        lines.append(f"abstract final class {cls} {{")
        for name, c in picks.items():
            lines.append(f"  static const {name} = {hexed(c)};")
        lines.append("")
        lines.append("  /// Every color in the view and its clouds, darkest first.")
        lines.append("  static const all = [")
        for c in pal:
            lines.append(f"    {hexed(c)},")
        lines.append("  ];")
        if "sparkles" in spots:
            lines.append("")
            lines.append("  /// Sunlit snow on the roofs: where it may sparkle (whole coarse pixels).")
            lines.append("  static const sparkles = [")
            for x, y in spots["sparkles"]:
                lines.append(f"    Offset({x}, {y}),")
            lines.append("  ];")
        if "eaves" in spots:
            lines.append("")
            lines.append("  /// The roofs' lower edges over a wall: where snow slides off")
            lines.append("  /// (left, right, the eave's row).")
            lines.append("  static const eaves = [")
            for x0, x1, y in spots["eaves"]:
                lines.append(f"    (left: {x0}, right: {x1}, row: {y}),")
            lines.append("  ];")
        if "glints" in spots:
            lines.append("")
            lines.append("  /// The trees' sunlit tops: where raindrops glint (whole coarse pixels).")
            lines.append("  static const glints = [")
            for x, y in spots["glints"]:
                lines.append(f"    Offset({x}, {y}),")
            lines.append("  ];")
        if "stars" in spots:
            lines.append("")
            lines.append("  /// The stars in its sky that twinkle (a coarse pixel's top-left),")
            lines.append("  /// brightest first.")
            lines.append("  static const stars = [")
            for x, y in spots["stars"]:
                lines.append(f"    Offset({x}, {y}),")
            lines.append("  ];")
        lines.append("}")
        lines.append("")
    DART.write_text("\n".join(lines))


def main() -> None:
    write = "--write" in sys.argv
    view, clouds, sky, sea = load_view()
    l, t, r, b = VIEW
    built = []
    for day in DAYS:
        name = day["name"]
        v, c, where, pal, picks, spots = BUILDERS[name](day, view, clouds, sky, sea)
        built.append((day, pal, picks, spots))
        if write:
            OUT.mkdir(parents=True, exist_ok=True)
            Image.fromarray(v).save(OUT / f"{name}_view.png", optimize=True)
            art_clouds = np.zeros((734, 352, 4), np.uint8)
            art_clouds[0:b, l:r] = c[-t:]
            Image.fromarray(art_clouds).save(OUT / f"{name}_clouds.png", optimize=True)
        if "--preview" in sys.argv:
            d = Path(sys.argv[sys.argv.index("--preview") + 1])
            d.mkdir(parents=True, exist_ok=True)
            shown = Image.fromarray(v)
            shown.alpha_composite(Image.fromarray(c))
            shown.resize((v.shape[1] * 4, v.shape[0] * 4), Image.NEAREST).save(d / f"{name}.png")
            colors = {
                "sky": (90, 150, 255), "sea": (0, 60, 200), "hills": (0, 90, 40), "trees": (80, 220, 60),
                "roofs": (60, 60, 120), "walls": (240, 220, 180), "windows": (255, 200, 0),
                "sand": (230, 190, 120), "rocks": (140, 90, 50), "tower": (255, 0, 255),
            }
            if "bow" in where:
                colors["bow"] = (255, 120, 180)
            pm = np.zeros(v.shape[:2] + (3,), np.uint8)
            for k, col in colors.items():
                pm[where[k]] = col
            Image.fromarray(pm).resize((v.shape[1] * 4, v.shape[0] * 4), Image.NEAREST).save(d / f"{name}_parts.png")
        print(f"{name}: {len(np.unique(v[..., :3].reshape(-1, 3), axis=0))} colors, "
              f"{len(spots.get('sparkles', []))} sparkles, {len(spots.get('eaves', []))} eaves")
    steps = turns(parts(view, sky, sea))
    if write:
        write_dart(built)
        write_turns(steps)
        Image.fromarray(crowns(parts(view, sky, sea))).save(OUT / "crowns.png", optimize=True)
    if "--preview" in sys.argv:
        d = Path(sys.argv[sys.argv.index("--preview") + 1])
        Image.fromarray(steps).resize((steps.shape[1] * 8, steps.shape[0] * 8), Image.NEAREST).save(d / "turns.png")
    print(f"turns: {steps.shape[1]} x {steps.shape[0]} cells")


if __name__ == "__main__":
    main()
