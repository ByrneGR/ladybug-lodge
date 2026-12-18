"""The days through the window: the seaside town's view in other light.

The window's view (`build_planter.py`) is the painting's bright midday. Every
other day is the same view, pixel for pixel (the same houses, hills, beach,
island and lighthouse, so it reads as a real window), recolored for its light
from a painting of the town in that light (a reference for its colors only:
its houses and hills needn't line up). Each part of the view is matched on
its own (`parts`): the sky by its rows to the reference's sky (`sky`), with
the sun's glow low over the sea; the clouds, the sea, the hills and trees,
roofs, walls, sand and rocks each by its own shading to the reference's
(`transfer`: a pixel's place among its part's lightnesses picks the
reference's color at that place), so every highlight and outline stays where
it was; then the day's own touches (at dusk, lit windows and the sun's
glitter on the sea). It's locked to the game's palette, so it's drawn as
painted like the midday view.

The midday view is the art's own (`terrarium.png`, with its sky run up into
`room.png`); each other day is written to `assets/images/days/`:
`<day>_view.png`, the view's opening (`VIEW`, its rows up into the room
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
ISLAND = (236, 64, 296, 82)
# The far hills: foliage above this row, left of the sea.
FAR_HILLS = (40, 40, 210, 80)
# The far village along the beach's back.
FAR_VILLAGE = (60, 62, 180, 80)


def lum(c: np.ndarray) -> np.ndarray:
    c = np.asarray(c, float)
    return c[..., 0] * 0.299 + c[..., 1] * 0.587 + c[..., 2] * 0.114


# --- the days ------------------------------------------------------------------------


class Day:
    """A day's look: its reference painting and where in it each part is.

    Boxes are in the reference's pixels (left, top, right, bottom)."""

    def __init__(self, name: str, ref: str, **kw):
        self.name = name
        self.ref = ROOT / ref
        self.__dict__.update(kw)


DUSK = Day(
    "dusk",
    "art/source/planter/dusk_reference.webp",
    # The reference's sky runs from its top down to its horizon; the
    # window shows it from `sky_top` (its crop, as `view_at` crops the
    # midday's painting) down.
    sky_top=186,
    horizon=522,
    # Its sky is sampled down to `sky_sampled`; below that it eases to
    # `glow` at the horizon.
    sky_sampled=420,
    glow=(250, 150, 125),
    # Where the sun sets, across the view (0 its left, 1 its right), and
    # its glow: how far it reaches across and up, in art pixels, and how
    # strongly it warms the sky toward `sun`.
    sun_x=0.66,
    sun_reach=(80, 18),
    sun_strength=0.75,
    sun=(255, 178, 104),
    sea=(720, 545, 1448, 830),
    sea_keep_out=[(1080, 440, 1400, 620), (900, 600, 1050, 670), (1300, 500, 1380, 545)],
    hills=(0, 430, 860, 560),
    trees=(0, 560, 1448, 1086),
    roofs=(0, 640, 1448, 1086),
    walls=(0, 640, 1448, 1086),
    windows=(0, 640, 1448, 1086),
    sand=(200, 610, 420, 700),
    rocks=(1100, 560, 1385, 610),
    tower=(1230, 480, 1272, 560),
    # The share of windows lit (each house's own, seeded), and the sun's
    # glitter on the sea: dashes under the sun, `glitter` of its pixels.
    shade=(0.78, 0.62, 0.82),
    lit_share=0.75,
    far_lit=0.3,
    colors=80,
    glitter=0.22,
    seed=11,
    # The colors of what moves in the view (`SeaColors`) and its birds,
    # each the nearest of the view's own: foam this pale over the sea (the
    # sun's pinks glinting), the rest as picked.
    foam=(215, 215, 255),
    picks={
        "foamEdge": (230, 225, 255),
        "glint": (250, 165, 150),
        "glintDim": (160, 140, 220),
        "glintPeak": (255, 235, 200),
        "sail": (245, 205, 195),
        "sailShade": (170, 130, 175),
        "hull": (70, 45, 75),
        "lamp": (255, 215, 110),
        "lampRay": (255, 200, 120),
        "bird": (40, 30, 80),
    },
)

DAYS = [DUSK]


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
    out["hills"] = rest & green & far
    out["trees"] = rest & green & ~far
    rest &= ~green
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


def ref_parts(ref: np.ndarray, day: Day) -> dict[str, np.ndarray]:
    """The reference's pixels for each part, from its boxes and colors."""
    h, w = ref.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w]
    r, g, b = (ref[..., i].astype(int) for i in range(3))

    def box(bx):
        x0, y0, x1, y1 = bx
        return (xs >= x0) & (xs < x1) & (ys >= y0) & (ys < y1)

    green = (g > r + 8) & (g >= b - 10)
    bluish = (b > r + 25) & ~green
    gold = (r > 190) & (g > 130) & (b < 140) & (r > b + 80)
    out = {}
    sea = box(day.sea)
    for k in day.sea_keep_out:
        sea &= ~box(k)
    out["sea"] = sea & bluish
    out["hills"] = box(day.hills) & green
    out["trees"] = box(day.trees) & green & ~box(day.hills)
    out["roofs"] = box(day.roofs) & bluish & (lum(ref) < 110) & ~sea
    out["windows"] = box(day.windows) & gold
    out["walls"] = box(day.walls) & ~green & ~bluish & ~gold & (r > 110) & (r >= b - 10) & ~sea
    out["sand"] = box(day.sand) & (r > b + 15) & (r > 110) & ~green
    out["rocks"] = box(day.rocks) & ~green & ~bluish
    out["tower"] = box(day.tower) & (lum(ref) > 150) & ~bluish
    return out


def transfer(day_px: np.ndarray, ref_px: np.ndarray, spread: float = 1.0) -> np.ndarray:
    """[day_px] (n x 3) recolored to [ref_px] (m x 3) by lightness: a
    pixel's place among its part's lightnesses picks the color the
    reference has at that place (the average round it), so its shading
    keeps its order. [spread] < 1 keeps the reference's middle."""
    if len(day_px) == 0:
        return day_px
    rank = np.argsort(np.argsort(lum(day_px), kind="stable"), kind="stable")
    q = (rank + 0.5) / len(day_px)
    q = 0.5 + (q - 0.5) * spread
    srt = ref_px[np.argsort(lum(ref_px), kind="stable")].astype(float)
    m = len(srt)
    win = max(1, m // 60)
    cum = np.concatenate([[[0, 0, 0]], np.cumsum(srt, 0)])
    i = np.clip((q * m).astype(int), 0, m - 1)
    lo = np.clip(i - win, 0, m - 1)
    hi = np.clip(i + win + 1, 1, m)
    return (cum[hi] - cum[lo]) / (hi - lo)[:, None]


def sky_rows(ref: np.ndarray, day: Day, clouds_ref: np.ndarray) -> np.ndarray:
    """The reference's sky color per row, from its top to its horizon:
    each row's clear sky (its clouds left out), smoothed."""
    rows = []
    for y in range(day.horizon):
        row = ref[y].astype(float)
        # Not the hills or the far mountains along the horizon.
        rr, gg, bb = row[:, 0], row[:, 1], row[:, 2]
        open_sky = ~((gg > rr + 8) & (gg >= bb - 25)) & (lum(row) > 95)
        clear = row[~clouds_ref[y] & open_sky]
        if len(clear) < 40:
            clear = row[open_sky] if open_sky.sum() >= 40 else row
        rows.append(np.median(clear, 0))
    return ndimage.uniform_filter1d(np.array(rows), 9, axis=0)


def ref_clouds(ref: np.ndarray, day: Day) -> np.ndarray:
    """The reference's clouds: sky pixels a good deal redder or lighter
    than their row's clear sky."""
    out = np.zeros(ref.shape[:2], bool)
    for y in range(day.horizon):
        row = ref[y].astype(float)
        base = np.median(row[lum(row) <= np.percentile(lum(row), 35)], 0)
        out[y] = (row[:, 0] > base[0] + 35) | (lum(row) > lum(base) + 30)
    return out


# --- a day ---------------------------------------------------------------------------


def build(day: Day, view, clouds, sky, sea) -> tuple[np.ndarray, np.ndarray]:
    ref = np.asarray(Image.open(day.ref).convert("RGB"))
    rng = np.random.default_rng(day.seed)
    h, w = sky.shape
    l, t, r, b = VIEW
    ys, xs = np.mgrid[t:b, l:r]
    out = view.astype(float).copy()
    where = parts(view, sky, sea)
    rp = ref_parts(ref, day)

    # The sky, by its rows: the view's top row to the horizon is the
    # reference's `sky_top` to its horizon. Each pixel keeps how much lighter
    # it was than its row's sky (the faint wisps), and the sun warms it.
    cref = ref_clouds(ref, day)
    rows = sky_rows(ref, day, cref)

    def sky_at(y):
        f = (np.asarray(y, float) - t) / (HORIZON - t)
        i = day.sky_top + f * (day.horizon - day.sky_top)
        # Low down, the reference's sky is behind its hills: its glow
        # there is the day's own, eased into from the last row sampled.
        j = np.clip(i, 0, day.sky_sampled - 1)
        lo = np.floor(j).astype(int)
        hi = np.minimum(lo + 1, day.sky_sampled - 1)
        k = (j - lo)[..., None]
        c = rows[lo] * (1 - k) + rows[hi] * k
        g = np.clip((i - day.sky_sampled) / (day.horizon - day.sky_sampled), 0, 1)[..., None]
        g = g ** 0.8
        return c * (1 - g) + np.array(day.glow, float) * g

    sun_x = l + day.sun_x * (r - l)
    rx, ry = day.sun_reach

    def sunned(c, y, x):
        d2 = ((x - sun_x) / rx) ** 2 + ((HORIZON - y) / ry) ** 2
        k = (day.sun_strength * np.exp(-d2))[..., None]
        return c * (1 - k) + np.array(day.sun, float) * k

    m = where["sky"]
    base = np.zeros(h)
    for y in range(h):
        row = m[y]
        if row.any():
            base[y] = np.median(lum(view[y][row]))
    lift = (lum(view) - base[:, None])[m]
    out[m] = sunned(sky_at(ys[m]), ys[m], xs[m]) + 0.6 * lift[:, None]

    # The sea: its rows to the reference sea's rows, keeping each pixel's
    # whitecap or shade over its row.
    sx0, sy0, sx1, sy1 = day.sea
    seas = rp["sea"]
    srows = []
    for y in range(sy0, sy1):
        px = ref[y][seas[y]]
        srows.append(np.median(px, 0) if len(px) else srows[-1])
    srows = ndimage.uniform_filter1d(np.array(srows, float), 15, axis=0)
    m = where["sea"]
    sea_ys = ys[m]
    top, bottom = HORIZON, sea_ys.max()
    i = ((sea_ys - top) / max(1, bottom - top) * (len(srows) - 1)).astype(int)
    sea_base = np.zeros(h)
    for y in range(h):
        if m[y].any():
            sea_base[y] = np.median(lum(view[y][m[y]]))
    lift = (lum(view) - sea_base[:, None])[m]
    out[m] = srows[i] + 0.45 * lift[:, None]

    # The sun's glitter on the sea: short dashes in the reference sea's
    # brightest colors, under the sun, thinning out toward the shore.
    bright = ref[seas]
    bright = bright[lum(bright) > np.percentile(lum(bright), 96)]
    for y in range(h):
        row = np.nonzero(m[y])[0]
        if not len(row):
            continue
        depth = (ys[y, 0] - HORIZON) / max(1, bottom - HORIZON)
        half = 10 + 30 * depth
        x = 0
        while x < w:
            ax = xs[y, x]
            near = abs(ax - sun_x) < half
            if m[y, x] and near and rng.random() < day.glitter * (1 - 0.7 * depth):
                run = rng.integers(2, 6)
                c = bright[rng.integers(len(bright))]
                for k in range(run):
                    if x + k < w and m[y, x + k]:
                        out[y, x + k] = c
                x += run + 2
            else:
                x += 1

    # Everything on land, each part to its own.
    for name in ("hills", "trees", "roofs", "walls", "sand", "rocks", "tower"):
        m = where[name]
        if m.any() and rp[name].any():
            out[m] = transfer(view[m], ref[rp[name]])

    # The lighthouse's cap and shading, darkened toward dusk's mauve.
    m = where["lantern"]
    out[m] = view[m] * np.array(day.shade)

    # The windows lit, a house at a time: each lit pane a warm gold by its
    # own shading, the rest dusky like the walls.
    m = where["windows"]
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=3))
    lit = np.zeros_like(m)
    for k in range(1, n + 1):
        if rng.random() < day.lit_share:
            lit |= (lab == k) & m
    out[lit] = transfer(view[lit], ref[rp["windows"]], spread=0.6)
    dim = m & ~lit
    out[dim] = transfer(view[dim], ref[rp["roofs"]])

    # The clouds: by their shading, to the reference's.
    cm = clouds[..., 3] > 0
    cl = clouds[..., :3].astype(float)
    cref_px = ref[: day.horizon][cref[: day.horizon]]
    cl[cm] = transfer(clouds[..., :3][cm], cref_px)

    # The far village's houses: a few of their pixels lit.
    fx0, fy0, fx1, fy1 = FAR_VILLAGE
    far = where["walls"] & (xs >= fx0) & (xs < fx1) & (ys >= fy0) & (ys < fy1)
    far &= rng.random(far.shape) < day.far_lit
    out[far] = transfer(view[far], ref[rp["windows"]], spread=0.4)

    # Its own colors (the view is drawn as painted, outside the light's
    # palette): the view's and its clouds' together.
    both = np.concatenate([out.reshape(-1, 3), cl[cm]])
    pal = np.array(ramp_of(both.clip(0, 255), day.colors, seed=day.seed))
    view_out = np.zeros((h, w, 4), np.uint8)
    view_out[..., :3] = lock(out.clip(0, 255), pal)
    view_out[..., 3] = 255
    clouds_out = np.zeros((h, w, 4), np.uint8)
    clouds_out[..., :3] = np.where(cm[..., None], lock(cl.clip(0, 255), pal), 0)
    clouds_out[..., 3] = np.where(cm, 255, 0)
    # What moves in the view, in its own colors: the nearest of them to
    # each of the day's picks.
    def nearest(c):
        return tuple(int(v) for v in pal[((pal - np.array(c)) ** 2).sum(1).argmin()])

    sea_mid = np.median(out[where["sea"]], 0)
    picks = {name: nearest(c) for name, c in day.picks.items()}
    picks["foam"] = nearest(sea_mid * 0.45 + np.array(day.foam) * 0.55)
    return view_out, clouds_out, where, pal, picks


DART = ROOT / "lib/art/day_palettes.dart"


def write_dart(days: list[tuple[Day, np.ndarray, dict]]) -> None:
    def hexed(c):
        return "Color(0xFF%02X%02X%02X)" % tuple(c)

    lines = [
        "// GENERATED by art/pipeline/build_days.py. Do not edit by hand.",
        "//",
        "// Each day's own colors for the window's view (drawn as painted, so",
        "// outside the light's palette), and the colors of what moves in it.",
        "",
        "import 'dart:ui';",
        "",
    ]
    for day, pal, picks in days:
        cls = day.name[0].upper() + day.name[1:] + "Palette"
        lines.append(f"abstract final class {cls} {{")
        for name, c in picks.items():
            lines.append(f"  static const {name} = {hexed(c)};")
        lines.append("")
        lines.append("  /// Every color in the view and its clouds, darkest first.")
        lines.append("  static const all = [")
        for c in pal:
            lines.append(f"    {hexed(c)},")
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
        v, c, where, pal, picks = build(day, view, clouds, sky, sea)
        built.append((day, pal, picks))
        if write:
            OUT.mkdir(parents=True, exist_ok=True)
            Image.fromarray(v).save(OUT / f"{day.name}_view.png", optimize=True)
            art_clouds = np.zeros((734, 352, 4), np.uint8)
            art_clouds[0:b, l:r] = c[-t:]
            Image.fromarray(art_clouds).save(OUT / f"{day.name}_clouds.png", optimize=True)
        if "--preview" in sys.argv:
            d = Path(sys.argv[sys.argv.index("--preview") + 1])
            d.mkdir(parents=True, exist_ok=True)
            shown = Image.fromarray(v)
            shown.alpha_composite(Image.fromarray(c))
            shown.resize((v.shape[1] * 4, v.shape[0] * 4), Image.NEAREST).save(d / f"{day.name}.png")
            colors = {
                "sky": (90, 150, 255), "sea": (0, 60, 200), "hills": (0, 90, 40), "trees": (80, 220, 60),
                "roofs": (60, 60, 120), "walls": (240, 220, 180), "windows": (255, 200, 0),
                "sand": (230, 190, 120), "rocks": (140, 90, 50), "tower": (255, 0, 255),
            }
            pm = np.zeros(v.shape[:2] + (3,), np.uint8)
            for k, col in colors.items():
                pm[where[k]] = col
            Image.fromarray(pm).resize((v.shape[1] * 4, v.shape[0] * 4), Image.NEAREST).save(d / f"{day.name}_parts.png")
        print(f"{day.name}: {len(np.unique(v[..., :3].reshape(-1, 3), axis=0))} colors")
    if write:
        write_dart(built)


if __name__ == "__main__":
    main()
