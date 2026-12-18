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

    def __init__(self, name: str, **kw):
        self.name = name
        self.__dict__.update(kw)


DUSK = Day(
    "dusk",
    # The sky from the view's top to the horizon (0 to 1 down it): a deep
    # blue-violet overhead through mauve and rose to peach and gold low down.
    sky=[
        (0.00, (38, 52, 132)),
        (0.30, (62, 72, 160)),
        (0.55, (116, 90, 172)),
        (0.72, (186, 112, 162)),
        (0.84, (230, 140, 138)),
        (0.93, (250, 172, 124)),
        (1.00, (255, 204, 140)),
    ],
    # Where the sun sets, across the view (0 its left, 1 its right): its
    # disc, half under the horizon, and its glow, how far it reaches across
    # and up in art pixels and how strongly it warms the sky toward `sun`.
    sun_x=0.68,
    sun_radius=7,
    sun_disc=(255, 238, 186),
    sun_rim=(255, 214, 140),
    sun_reach=(70, 22),
    sun_strength=0.7,
    sun=(255, 206, 140),
    # The sea from the horizon (0) to the nearest water (1): the glow
    # mirrored, darker than the sky, deepening toward us.
    sea=[
        (0.00, (206, 150, 164)),
        (0.10, (150, 116, 170)),
        (0.30, (94, 90, 162)),
        (0.60, (60, 68, 140)),
        (1.00, (40, 48, 112)),
    ],
    # The sun's road on the sea: glitter in these, `glitter` of its pixels
    # under the sun, its half width `road` at the horizon and the shore.
    glitter=0.3,
    road=(6, 26),
    glints=[(255, 226, 160), (252, 190, 130), (236, 150, 140)],
    # Each part of the land by its midday shading (darkest to lightest),
    # the light side warm from the low sun, the shade cool.
    ramps={
        "trees": [(18, 30, 46), (28, 50, 60), (42, 72, 68), (68, 96, 74), (112, 120, 80), (164, 146, 96)],
        "hills": [(56, 54, 100), (70, 66, 112), (86, 78, 122), (110, 92, 132), (140, 108, 140)],
        "roofs": [(22, 26, 56), (32, 40, 80), (46, 56, 104), (66, 74, 126), (100, 98, 146), (150, 128, 158)],
        "walls": [(58, 44, 70), (92, 70, 92), (130, 98, 112), (168, 126, 128), (204, 154, 140)],
        "sand": [(110, 84, 110), (150, 110, 124), (186, 136, 132), (214, 160, 140)],
        "rocks": [(40, 32, 56), (62, 46, 70), (92, 64, 82), (132, 88, 96), (180, 118, 108)],
        "tower": [(96, 84, 126), (140, 118, 150), (190, 152, 164), (230, 186, 170)],
        "dim_windows": [(26, 26, 54), (40, 40, 76), (60, 56, 96)],
        "lit_windows": [(172, 100, 62), (226, 152, 76), (250, 196, 112), (255, 226, 160)],
    },
    # The air between: far land eases toward `haze`, by how far it is.
    haze=(170, 120, 156),
    haze_most=0.35,
    # The lighthouse's cap, darkened.
    shade=(0.42, 0.36, 0.52),
    # The clouds, lit from below by the sun under the horizon: shade to
    # lit, low clouds lit warmer, high ones duskier.
    clouds_low=[(150, 100, 156), (206, 124, 150), (244, 158, 140), (255, 198, 148), (255, 230, 180)],
    clouds_high=[(96, 80, 152), (138, 96, 164), (190, 116, 162), (230, 142, 156), (248, 180, 160)],
    # The share of windows lit (each house's own, seeded), and of the far
    # village's houses' pixels.
    lit_share=0.75,
    far_lit=0.3,
    colors=80,
    seed=11,
    # The colors of what moves in the view (`SeaColors`) and its birds,
    # each the nearest of the view's own.
    foam=(214, 170, 196),
    picks={
        "foamEdge": (236, 196, 200),
        "glint": (252, 190, 130),
        "glintDim": (160, 116, 158),
        "glintPeak": (255, 238, 186),
        "sail": (240, 196, 170),
        "sailShade": (140, 108, 150),
        "hull": (34, 30, 60),
        "lamp": (255, 214, 120),
        "lampRay": (255, 204, 140),
        "bird": (34, 30, 66),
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


def ramped(px: np.ndarray, ramp) -> np.ndarray:
    """[px] (n x 3) to [ramp] (darkest first) by their shading: a pixel's
    place among its part's lightnesses is its place along the ramp, so its
    highlights and outlines stay where they were."""
    if len(px) == 0:
        return px.astype(float)
    rank = np.argsort(np.argsort(lum(px), kind="stable"), kind="stable")
    q = (rank + 0.5) / len(px)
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


# --- a day ---------------------------------------------------------------------------


def build(day: Day, view, clouds, sky, sea) -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(day.seed)
    h, w = sky.shape
    l, t, r, b = VIEW
    ys, xs = np.mgrid[t:b, l:r]
    out = view.astype(float).copy()
    where = parts(view, sky, sea)
    sun_x = l + day.sun_x * (r - l)
    rx, ry = day.sun_reach

    def sunned(c, y, x):
        d2 = ((x - sun_x) / rx) ** 2 + ((HORIZON - y) / ry) ** 2
        k = (day.sun_strength * np.exp(-d2))[..., None]
        return c * (1 - k) + np.array(day.sun, float) * k

    # The sky, by its rows, warmed round the sun. Each pixel keeps a little
    # of how much lighter it was than its row's sky (the faint wisps).
    m = where["sky"]
    base = np.zeros(h)
    for y in range(h):
        if m[y].any():
            base[y] = np.median(lum(view[y][m[y]]))
    lift = (lum(view) - base[:, None])[m]
    f = (ys[m] - t) / (HORIZON - t)
    out[m] = sunned(stops_at(day.sky, f), ys[m], xs[m]) + 0.15 * lift[:, None]
    # The sun, half set: a pale disc with a warm rim on the horizon.
    d = np.hypot(xs - sun_x, (ys - HORIZON + 0.5) * 1.0)
    disc = m & (d <= day.sun_radius)
    out[disc] = day.sun_rim
    out[disc & (d <= day.sun_radius - 1.5)] = day.sun_disc

    # The sea mirrors the sky: glowing at the horizon, deepening toward us,
    # each pixel keeping a little of its whitecap or shade over its row.
    m = where["sea"]
    bottom = ys[m].max()
    f = (ys[m] - HORIZON) / max(1, bottom - HORIZON)
    sea_base = np.zeros(h)
    for y in range(h):
        if m[y].any():
            sea_base[y] = np.median(lum(view[y][m[y]]))
    lift = (lum(view) - sea_base[:, None])[m]
    col = stops_at(day.sea, f ** 0.8) + 0.3 * lift[:, None]
    # Under the sun the water's warmer, a soft road of light.
    half = day.road[0] + (day.road[1] - day.road[0]) * f
    k = 0.45 * np.exp(-(((xs[m] - sun_x) / half) ** 2)) * (1 - 0.6 * f)
    out[m] = col * (1 - k[:, None]) + np.array(day.sun, float) * k[:, None]

    # The sun's glitter on that road: short dashes, thinning toward us.
    glints = np.array(day.glints, float)
    for y in range(h):
        if not m[y].any():
            continue
        depth = (ys[y, 0] - HORIZON) / max(1, bottom - HORIZON)
        half = day.road[0] + (day.road[1] - day.road[0]) * depth
        x = 0
        while x < w:
            near = np.exp(-(((xs[y, x] - sun_x) / half) ** 2))
            if m[y, x] and rng.random() < day.glitter * near * (1 - 0.5 * depth):
                run = rng.integers(2, 5)
                c = glints[min(len(glints) - 1, int(depth * len(glints) + rng.random()))]
                for k in range(run):
                    if x + k < w and m[y, x + k]:
                        out[y, x + k] = c
                x += run + 2
            else:
                x += 1

    # Everything on land, each part to its own ramp.
    for name in ("hills", "trees", "roofs", "walls", "sand", "rocks", "tower"):
        m = where[name]
        out[m] = ramped(view[m], day.ramps[name])

    # The lighthouse's cap and shading, darkened.
    m = where["lantern"]
    out[m] = view[m] * np.array(day.shade)

    # The windows lit, a house at a time: each lit pane a warm gold by its
    # own shading, the rest dusky like the roofs.
    m = where["windows"]
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=3))
    lit = np.zeros_like(m)
    for k in range(1, n + 1):
        if rng.random() < day.lit_share:
            lit |= (lab == k) & m
    out[lit] = ramped(view[lit], day.ramps["lit_windows"])
    dim = m & ~lit
    out[dim] = ramped(view[dim], day.ramps["dim_windows"])

    # The far village's houses: a few of their pixels lit.
    fx0, fy0, fx1, fy1 = FAR_VILLAGE
    far = where["walls"] & (xs >= fx0) & (xs < fx1) & (ys >= fy0) & (ys < fy1)
    far &= rng.random(far.shape) < day.far_lit
    out[far] = ramped(view[far], day.ramps["lit_windows"][1:])

    # The air: land eases toward the haze the further off it is (the
    # horizon's rows most, the window's foot not at all).
    land = ~where["sky"] & ~where["sea"] & ~far
    away = np.clip((b - ys) / (b - HORIZON), 0, 1) ** 2.2
    a = (day.haze_most * away)[land][:, None]
    out[land] = out[land] * (1 - a) + np.array(day.haze, float) * a

    # The clouds, lit from below: their undersides catch the sun, their
    # tops in shade; low clouds warmer than high ones.
    cm = clouds[..., 3] > 0
    cl = clouds[..., :3].astype(float)
    if cm.any():
        rank = np.argsort(np.argsort(lum(clouds[..., :3][cm]), kind="stable"), kind="stable")
        shading = (rank + 0.5) / cm.sum()
        under = under_share(cm)[cm]
        light = np.clip(0.55 * shading + 0.5 * under, 0, 1)
        low = np.clip((ys[cm] - t) / (HORIZON - t), 0, 1) ** 1.5
        near_sun = np.exp(-(((xs[cm] - sun_x) / 90) ** 2))
        light = np.clip(light + 0.2 * near_sun * low, 0, 1)
        lo = np.linspace(0, 1, len(day.clouds_low))
        hi = np.linspace(0, 1, len(day.clouds_high))
        c_low = stops_at(list(zip(lo, day.clouds_low)), light)
        c_high = stops_at(list(zip(hi, day.clouds_high)), light)
        cl[cm] = c_high * (1 - low[:, None]) + c_low * low[:, None]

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

    picks = {name: nearest(c) for name, c in day.picks.items()}
    picks["foam"] = nearest(day.foam)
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
