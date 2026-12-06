"""Study: the jar's background at fine pixels (two to an art pixel each way).

    .venv/bin/python art/studies/background_fine/build_fine.py

Runs `art/pipeline/build_background.py`'s steps at 352 x 528 from the same
two paintings, locked to the same 67-color palette (read from
`art/palette/palette.json`, never picked again), then `build_lighting.py`'s
normal, occlusion and depth maps at 2x from the occluders in
`terrarium_map.dart` scaled by 2, and lit previews with `light_model.py`.
Writes only under `art/studies/background_fine/out/`: nothing in `assets/`
or `lib/` changes.

What scales and what doesn't:
- art-pixel constants (WINDOW_SHIFT, PANES, CLOUD_BANDS, HAZE_ROWS, rows,
  glass, the occluders, light reaches) are x2;
- FLOOR_SCALE and FLOOR_OFFSET are in the paintings' own pixels, so they
  stay as they are;
- TOWN_GRID_OFFSET is in source pixels too, but it's the grid's phase, so
  it's fitted again at the fine cell size (`fit_town_offset`);
- the steeple is the 1x hand drawing doubled (a fine redraw would be art
  work), drawn only if the snap loses it (`--steeple` forces it);
- the room is the 1x room doubled (its planks are drawn from random runs in
  art pixels; a fine room would be a redraw too).
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "art/pipeline"))

import build_background as bb  # noqa: E402
import build_lighting as bl  # noqa: E402
from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light  # noqa: E402

S = 2
OUT = HERE / "out"

# --- the background ---------------------------------------------------------

_inside_glass_1x = bb.inside_glass


def inside_glass_fine(x: float, y: float) -> bool:
    return _inside_glass_1x(x / S, y / S)


def scale_background(town_offset: tuple[float, float]) -> None:
    bb.ART_W, bb.ART_H = 176 * S, 264 * S
    bb.ROOM_W, bb.ROOM_H = 216 * S, 480 * S
    bb.ART_X, bb.ART_Y = 20 * S, 108 * S
    bb.SOURCE_WINDOW_LEFT, bb.SOURCE_WINDOW_RIGHT = 18 * S, 172 * S
    bb.WINDOW_SHIFT = 7 * S
    bb.WINDOW_LEFT = bb.SOURCE_WINDOW_LEFT - bb.WINDOW_SHIFT
    bb.WINDOW_RIGHT = bb.SOURCE_WINDOW_RIGHT - bb.WINDOW_SHIFT
    bb.GLASS_EDGE = 3 * S
    bb.STEEPLE_AT = (121 * S, 96 * S)
    bb.STEEPLE = [r.replace(".", "..").replace("d", "dd").replace("s", "ss").replace("L", "LL")
                  .replace("l", "ll").replace("r", "rr").replace("e", "ee").replace("g", "gg")
                  for row in bb.STEEPLE for r in (row, row)]
    bb.LOWER_PANES = [(17 * S, 79 * S), (93 * S, 160 * S)]
    bb.LOWER_PANE_ROWS = (57 * S, 119 * S)
    bb.TOWN_GRID_OFFSET = town_offset
    bb.TOWN_ROWS = (94 * S, 119 * S)
    bb.PANES = [tuple(v * S for v in p) for p in [(17, 0, 79, 42), (93, 0, 160, 42), (17, 57, 79, 119), (93, 57, 160, 119)]]
    # The lower band starts a fine row down: at 2x the crossbar casts a
    # one-pixel rose0 shadow on row 114 (lost in the 1x snap), not sky.
    bb.CLOUD_BANDS = [((0, 1), (0, 42 * S)), ((2, 3), (57 * S + 1, 99 * S))]
    bb.CLOUD_TAPER = 5 * S
    bb.HAZE_ROWS = (99 * S, 107 * S)
    bb.CROSSBAR = (42 * S, 57 * S)
    bb.WINDOW_BOTTOM = 126 * S
    bb.SHELF_TOP = 258 * S
    bb.FLOOR_TOP = bb.WINDOW_BOTTOM
    bb.FLOOR_INSET = 2 * S
    # FLOOR_SCALE and FLOOR_OFFSET are in the paintings' pixels: unchanged.
    bb.inside_glass = inside_glass_fine


def cell_spread(src: np.ndarray, cells_w: int, cells_h: int, dx: float, dy: float, cols, rows) -> float:
    """How much the paint varies inside the middle of each cell (summed
    variance), for the cells at [cols] x [rows] with the grid moved (dx, dy):
    low where the grid's cells line up with the painted pixels."""
    lum = src @ np.array([0.2126, 0.7152, 0.0722])
    sat = np.pad(lum, ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    sq = np.pad(lum**2, ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    px, py = src.shape[1] / cells_w, src.shape[0] / cells_h
    i, j = np.meshgrid(np.asarray(cols), np.asarray(rows))
    x0 = (i * px + dx + 0.2 * px).astype(int)
    x1 = np.ceil((i + 1) * px + dx - 0.2 * px).astype(int)
    y0 = (j * py + dy + 0.2 * py).astype(int)
    y1 = np.ceil((j + 1) * py + dy - 0.2 * py).astype(int)

    def box(t):
        return t[y1, x1] - t[y0, x1] - t[y1, x0] + t[y0, x0]

    n = (x1 - x0) * (y1 - y0)
    s, s2 = box(sat), box(sq)
    return float((s2 - s * s / n).sum())


def fit_town_offset(src: np.ndarray, scale: int) -> tuple[float, float]:
    """The grid phase (source pixels) that best matches the town's painted
    pixels, over both lower panes' town rows, before the window moves."""
    cells_w, cells_h = 176 * scale, 264 * scale
    cols = [c for a, b in [(17, 79), (93, 160)] for c in range((a + 7) * scale, (b + 7) * scale - 1)]
    rows = range(94 * scale, 119 * scale)
    cell = src.shape[1] / cells_w
    best = None
    for dx in np.arange(0, cell, 0.1):
        for dy in np.arange(0, cell, 0.1):
            v = cell_spread(src, cells_w, cells_h, dx, dy, cols, rows)
            if best is None or v < best[0]:
                best = (v, round(float(dx), 2), round(float(dy), 2))
    base = cell_spread(src, cells_w, cells_h, 0, 0, cols, rows)
    print(f"  town grid at {scale}x: best offset {best[1:]} (spread {best[0]:.0f} vs {base:.0f} unmoved)")
    return best[1], best[2]


def palette() -> list[tuple[str, tuple[int, int, int]]]:
    data = json.loads((ROOT / "art/palette/palette.json").read_text())
    return [(c["name"], tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5))) for c in data["colors"]]


def cut_outside(art: np.ndarray) -> np.ndarray:
    """`build_background.cut_outside` with its shelf margin scaled."""
    alpha = np.full(art.shape[:2], 255, np.uint8)
    for y in range(bb.ART_H):
        for x in range(bb.ART_W):
            in_window = bb.WINDOW_LEFT <= x < bb.WINDOW_RIGHT and y < bb.WINDOW_BOTTOM
            if y < bb.SHELF_TOP - 4 * S and not in_window and not bb.inside_glass(x + 0.5, y + 0.5):
                alpha[y, x] = 0
    return np.dstack([art, alpha])


def build_background(steeple: str) -> dict:
    src = np.asarray(Image.open(bb.SOURCE).convert("RGB")).astype(float)
    fit_town_offset(src, 1)  # to check the fit against the 1x pipeline's (2.84, 1.59)
    offset = fit_town_offset(src, S)
    scale_background(offset)
    named = palette()
    colors = dict(named)
    pal = np.array([c for n, c in named if not n.startswith(bb.EXTRA_FAMILIES)])
    print("  snapping 352 x 528 ...")
    raw = bb.snap(src)
    raw = bb.with_floor(raw, bb.snap(bb.floor_source((src.shape[1], src.shape[0]))))
    plain = bb.center_window(bb.lock(raw, pal))  # no resnap, no darkening, no steeple
    town = bb.resnap_town(src, raw)
    art = bb.darken_town(bb.center_window(bb.lock(town, pal)), colors)
    if steeple == "draw":
        art = bb.draw_steeple(art, colors)
    stages = {"plain": plain.copy(), "resnapped": bb.center_window(bb.lock(town, pal)), "darkened": art.copy()}
    OUT.mkdir(parents=True, exist_ok=True)
    np.save(OUT / "pre_split.npy", art)
    art, clouds, sky = bb.split_clouds(art, colors)
    haze = bb.cut_haze(art, colors)
    OUT.mkdir(parents=True, exist_ok=True)
    rgba = cut_outside(art)
    Image.fromarray(rgba).save(OUT / "terrarium.png")
    Image.fromarray(clouds).save(OUT / "terrarium_clouds.png")
    Image.fromarray(sky).save(OUT / "terrarium_sky.png")
    Image.fromarray(haze).save(OUT / "terrarium_haze.png")
    for k, v in stages.items():
        Image.fromarray(cut_outside(v)).save(OUT / f"stage_{k}.png")
    # The room: the 1x room doubled (see the docstring).
    room = Image.open(ROOT / "assets/images/room.png").convert("RGB")
    room.resize((room.width * S, room.height * S), Image.NEAREST).save(OUT / "room.png")
    stray = {tuple(p) for p in np.unique(rgba[rgba[..., 3] > 0][:, :3], axis=0).tolist()} - {c for _, c in named}
    print(f"  off-palette colors: {len(stray)}")
    return {"art": rgba, "clouds": clouds, "named": named}


# --- the lighting maps -----------------------------------------------------


def scale_lighting() -> None:
    bl.ART = OUT / "terrarium.png"
    bl.PANES = [tuple(v * S for v in p) for p in bl.PANES]
    bl.GROUND_TOP, bl.GROUND_BOTTOM = bl.GROUND_TOP * S, bl.GROUND_BOTTOM * S
    bl.PEBBLES_TOP, bl.PEBBLES_BOTTOM = bl.PEBBLES_TOP * S, bl.PEBBLES_BOTTOM * S
    bl.HILL_REACH, bl.HILL_HEIGHT = bl.HILL_REACH * S, bl.HILL_HEIGHT * S
    bl.ROCK_REACH, bl.ROCK_HEIGHT = bl.ROCK_REACH * S, bl.ROCK_HEIGHT * S
    bl.PEBBLE_REACH, bl.PEBBLE_HEIGHT = bl.PEBBLE_REACH * S, bl.PEBBLE_HEIGHT * S
    sc = lambda t: tuple(v * S for v in t)  # noqa: E731
    bl.CONTACT_REACH = sc(bl.CONTACT_REACH)
    bl.ROCK_REACH_AO = sc(bl.ROCK_REACH_AO)
    bl.FOOT_REACH = sc(bl.FOOT_REACH)
    bl.PEBBLE_GAP_REACH = sc(bl.PEBBLE_GAP_REACH)
    bl.PEBBLE_FOOT_REACH = sc(bl.PEBBLE_FOOT_REACH)
    bl.DEPTH_FRONT, bl.DEPTH_BACK = bl.DEPTH_FRONT * S, bl.DEPTH_BACK * S
    one_x = bl.occluders()
    bl.occluders = lambda: [(i, [(x * S, y * S) for x, y in p], b * S) for i, p, b in one_x]


def build_normals() -> tuple[np.ndarray, np.ndarray, dict]:
    """`build_lighting.build` at 2x: its hard-coded blur, bump gain and
    pebble opening scaled too, so slopes and bumps match per art pixel."""
    rgba = np.asarray(Image.open(bl.ART).convert("RGBA"))
    h, w = rgba.shape[:2]
    rgb = rgba[..., :3]
    fam_of = bl.families()
    fam = np.array([[fam_of.get(tuple(int(v) for v in p), "wood") for p in row] for row in rgb], object)
    lum = (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255
    opaque = rgba[..., 3] > 0
    label = np.full((h, w), -1)
    occ = sorted(bl.occluders(), key=lambda o: o[2])
    rocks = set()
    for k, (oid, poly, _) in enumerate(occ):
        if oid.endswith("Rock"):
            rocks.add(k)
        xs, ys = [p[0] for p in poly], [p[1] for p in poly]
        for y in range(max(0, int(min(ys))), min(h, int(max(ys)) + 1)):
            for x in range(max(0, int(min(xs))), min(w, int(max(xs)) + 1)):
                if bl.inside(poly, x + 0.5, y + 0.5):
                    label[y, x] = k
    moss = fam == "moss"
    height = np.zeros((h, w))
    kind = np.full((h, w), "flat", object)
    ground = np.zeros((h, w), bool)
    ground[bl.GROUND_TOP : bl.GROUND_BOTTOM] = True
    for k in range(len(occ)):
        region = label == k
        if k in rocks:
            m = region & ~moss & opaque
            height = np.where(m, bl.mound(m, bl.ROCK_REACH, bl.ROCK_HEIGHT), height)
            kind[m] = "rock"
        else:
            m = region & moss
            height = np.where(m, bl.mound(m, bl.HILL_REACH, bl.HILL_HEIGHT), height)
            kind[m] = "moss"
    loose = moss & (kind == "flat") & ground
    height = np.where(loose, bl.mound(loose, bl.HILL_REACH / 2, bl.HILL_HEIGHT / 2), height)
    kind[loose] = "moss"
    first_moss = np.where(moss.any(0), moss.argmax(0), h)
    below = np.arange(h)[:, None] > first_moss[None, :]
    kind[ground & below & (kind == "flat") & opaque] = "ground"
    band = np.zeros((h, w), bool)
    band[bl.PEBBLES_TOP : bl.PEBBLES_BOTTOM] = True
    peb = band & opaque & (lum > np.percentile(lum[band & opaque], 45))
    peb = ndimage.binary_opening(peb, iterations=S)
    height = np.where(peb, bl.mound(peb, bl.PEBBLE_REACH, bl.PEBBLE_HEIGHT), height)
    kind[peb] = "pebble"
    # Bumps: the same filter, per fine pixel (the fine art's own detail),
    # at the 1x gain per art pixel of height.
    detail = lum - ndimage.uniform_filter(lum, 3)
    gain = np.vectorize(bl.DETAIL.get)(kind).astype(float)
    height = ndimage.gaussian_filter(height, 0.7 * S) + detail * gain * 6 * S
    gy, gx = np.gradient(height)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    tilt = np.where(kind == "ground", bl.GROUND_TILT, np.where(kind == "moss", bl.GROUND_TILT * 0.5, 0.0))
    a = tilt * np.pi / 2 * 0.6
    ny = n[..., 1] * np.cos(a) - n[..., 2] * np.sin(a)
    nz = n[..., 1] * np.sin(a) + n[..., 2] * np.cos(a)
    n[..., 1], n[..., 2] = ny, nz
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    response = np.vectorize(bl.RESPONSE.get)(kind).astype(float) * opaque
    for l, t, r, b in bl.PANES:
        response[t:b, l:r] = 0
    return n, response, {"kind": kind, "pebbles": peb, "opaque": opaque, "label": label, "occluders": occ}


def build_lighting() -> dict:
    scale_lighting()
    n, response, surf = build_normals()
    shade = bl.occlusion(surf)
    far = bl.depth(surf)
    bl.encode(n, response).save(OUT / "terrarium_normal.png")
    bl.encode_occlusion(shade).save(OUT / "terrarium_occlusion.png")
    bl.encode_gray(far).save(OUT / "terrarium_depth.png")
    return {"n": n, "response": response, "shade": shade, "far": far}


# --- 1x, as shipped --------------------------------------------------------


def decode_normal(path: Path) -> tuple[np.ndarray, np.ndarray]:
    a = np.asarray(Image.open(path).convert("RGBA")).astype(float) / 255
    xy = a[..., :2] * 2 - 1
    z = np.sqrt(np.clip(1 - (xy**2).sum(-1), 0, 1))
    return np.dstack([xy, z]), a[..., 2]


def decode_gray(path: Path, scale: float = 1.0) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGBA")).astype(float)[..., 0] / 255 * scale


def shipped() -> dict:
    img = ROOT / "assets/images"
    n, response = decode_normal(img / "terrarium_normal.png")
    return {
        "art": np.asarray(Image.open(img / "terrarium.png").convert("RGBA")),
        "clouds": np.asarray(Image.open(img / "terrarium_clouds.png").convert("RGBA")),
        "n": n,
        "response": response,
        "shade": decode_gray(img / "terrarium_occlusion.png", bl.SHADE_MAX),
        "far": decode_gray(img / "terrarium_depth.png"),
    }


# --- lit previews and comparisons ------------------------------------------


def lit(bg: dict, density: int) -> np.ndarray:
    """The art lit at sunset, its clouds laid back over the sky (they're
    unlit, as in the game)."""
    art = bg["art"].astype(float) / 255
    ramps = bl.light_ramps() / 255
    out = light(art, bg["n"], bg["response"], ramps, bg["shade"], bg["far"], density=density)
    c = bg["clouds"].astype(float) / 255
    out[..., :3] = np.where(c[..., 3:] > 0, c[..., :3], out[..., :3])
    return out


def sprite(path: Path, cell: tuple[int, int], foot_art: tuple[float, float], foot: tuple[float, float], size_art, depth_far: float, name: str):
    """A density-2 sprite's first cell lit where it stands, as RGBA 0..1, and
    its top-left in art pixels."""
    w, h = cell
    stem = path.with_suffix("")
    rgba = np.asarray(Image.open(path).convert("RGBA")).astype(float)[:h, :w] / 255
    n, response = decode_normal(Path(f"{stem}_normal.png"))
    n, response = n[:h, :w], response[:h, :w]
    shade = decode_gray(Path(f"{stem}_occlusion.png"), bl.SHADE_MAX)[:h, :w]
    haze = decode_gray(Path(f"{stem}_haze.png"))[:h, :w]
    from build_plants import sprite_ramps

    offset = (foot[0] - foot_art[0], foot[1] - foot_art[1])
    out = light(rgba, n, response * (rgba[..., 3] > 0), sprite_ramps() / 255, shade, haze * depth_far,
                offset=offset, haze_tint=HAZE_TINT * SPRITE_HAZE_TINT, density=2)
    return out, offset


def over(base: np.ndarray, top: np.ndarray, at: tuple[int, int]) -> None:
    """Pastes [top] (RGBA 0..1) onto [base] at fine pixel [at], where opaque."""
    x, y = at
    h, w = top.shape[:2]
    region = base[y : y + h, x : x + w]
    a = top[..., 3:] > 0.5
    region[..., :3] = np.where(a, top[..., :3], region[..., :3])


def with_room(art: np.ndarray, room: Path, scale: int) -> Image.Image:
    """[art] (RGBA 0..1) in its room, [scale] room pixels to an art pixel."""
    r = Image.open(room).convert("RGBA")
    im = Image.fromarray((np.clip(art, 0, 1) * 255).astype(np.uint8))
    r.alpha_composite(im, (20 * scale, 108 * scale))
    return r


def to_img(a: np.ndarray) -> Image.Image:
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)) if a.dtype != np.uint8 else Image.fromarray(a)
    bg = Image.new("RGBA", im.size, (40, 30, 26, 255))
    bg.alpha_composite(im.convert("RGBA"))
    return bg


def side_by_side(a: Image.Image, b: Image.Image, label_a="current (art pixels)", label_b="fine (2x)") -> Image.Image:
    from PIL import ImageDraw

    gap, top = 16, 28
    out = Image.new("RGBA", (a.width + b.width + gap, max(a.height, b.height) + top), (24, 20, 22, 255))
    out.alpha_composite(a, (0, top))
    out.alpha_composite(b, (a.width + gap, top))
    d = ImageDraw.Draw(out)
    d.text((6, 8), label_a, fill=(240, 230, 220, 255))
    d.text((a.width + gap + 6, 8), label_b, fill=(240, 230, 220, 255))
    return out


def compare(one: np.ndarray, fine: np.ndarray, box: tuple[int, int, int, int], zoom: int, name: str) -> None:
    """Crops art-pixel [box] (l, t, r, b) from both and shows them the same
    size: [zoom] screen pixels per art pixel."""
    l, t, r, b = box
    a = to_img(one[t:b, l:r])
    f = to_img(fine[t * S : b * S, l * S : r * S])
    a = a.resize((a.width * zoom, a.height * zoom), Image.NEAREST)
    f = f.resize((f.width * zoom // S, f.height * zoom // S), Image.NEAREST)
    side_by_side(a, f).save(OUT / f"compare_{name}.png")


def main() -> None:
    steeple = "draw" if "--steeple" in sys.argv else "none"
    print("background ...")
    fine = build_background(steeple)
    print("lighting maps ...")
    fine.update(build_lighting())
    one = shipped()
    print("lit previews ...")
    lit1, lit2 = lit(one, 1), lit(fine, S)
    to_img(lit2).save(OUT / "lit_fine.png")

    # Unlit and lit, side by side and close up.
    a1, a2 = one["art"].astype(float) / 255, fine["art"].astype(float) / 255
    for tag, x1, x2 in [("painted", a1, a2), ("lit", lit1, lit2)]:
        compare(x1, x2, (0, 0, 176, 264), 4, f"{tag}_jar")
        compare(x1, x2, (10, 52, 166, 126), 8, f"{tag}_town")
        compare(x1, x2, (0, 120, 176, 220), 6, f"{tag}_moss")
        compare(x1, x2, (0, 0, 100, 70), 8, f"{tag}_frame")
        compare(x1, x2, (0, 190, 90, 264), 8, f"{tag}_glass_soil")
        compare(x1, x2, (10, 0, 166, 46), 6, f"{tag}_clouds")

    # The whole jar in its room.
    j1 = with_room(lit1, ROOT / "assets/images/room.png", 1)
    j2 = with_room(lit2, OUT / "room.png", S)
    side_by_side(j1.resize((j1.width * 3, j1.height * 3), Image.NEAREST),
                 j2.resize((j2.width * 3 // S, j2.height * 3 // S), Image.NEAREST)).save(OUT / "compare_lit_room.png")

    # The center bed with the fresh ladybug and a grown mushroom on its
    # soil patch, at their real fine size, lit where they stand.
    bed2 = (104, 166)
    bug_foot = (84, 168)
    import re

    m = re.search(r"Occluder\('centerHill', \[.*?\], baseY: ([\d.]+)\)", (ROOT / "lib/world/terrarium_map.dart").read_text(), re.S)
    base = float(m.group(1))
    far_bed = float(np.clip((193 - base) / 40, 0, 1))
    img = ROOT / "assets/images"
    patch, pat_at = sprite(img / "plants/soil_patch.png", (52, 14), (13, 3), bed2, (26, 7), far_bed, "patch")
    mush, mush_at = sprite(img / "plants/mushroom_grown.png", (52, 64), (13, 32), bed2, (26, 32), far_bed, "mushroom")
    bug, bug_at = sprite(img / "critters/ladybug_fresh.png", (36, 64), (9, 32), bug_foot, (18, 32), far_bed, "bug")
    scenes = []
    for bg, dens in [(lit1, 1), (lit2, S)]:
        canvas = np.repeat(np.repeat(bg, S // dens, 0), S // dens, 1).copy()
        for spr, at in [(patch, pat_at), (mush, mush_at), (bug, bug_at)]:
            over(canvas, spr, (round(at[0] * S), round(at[1] * S)))
        scenes.append(canvas)
    l, t, r, b = 60, 126, 140, 186
    crops = [to_img(c[t * S : b * S, l * S : r * S]) for c in scenes]
    crops = [c.resize((c.width * 5, c.height * 5), Image.NEAREST) for c in crops]
    side_by_side(*crops).save(OUT / "compare_bed_with_critters.png")
    print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__" and "--hybrid" not in sys.argv:
    main()


def hybrid() -> None:
    """The middle path, roughly: the window (everything above WINDOW_BOTTOM)
    as the shipped art doubled, the floor and glass below it fine. From the
    lit previews, so no rebuild: run after main()."""
    one = shipped()
    lit1 = lit(one, 1)
    lit2 = np.asarray(Image.open(OUT / "lit_fine.png").convert("RGBA")).astype(float) / 255
    fine_lit = lit2.copy()
    doubled = np.repeat(np.repeat(lit1, S, 0), S, 1)
    cut = 126 * S
    mix = fine_lit.copy()
    mix[:cut] = doubled[:cut]
    # lit_fine.png was saved over the dark backdrop; take alpha from the art.
    alpha = np.asarray(Image.open(OUT / "terrarium.png").convert("RGBA"))[..., 3:] / 255
    mix[cut:, :, 3:] = alpha[cut:]
    mix[:cut, :, 3:] = doubled[:cut, :, 3:]
    a = to_img(lit1).resize((176 * 4, 264 * 4), Image.NEAREST)
    b = to_img(mix).resize((176 * 4, 264 * 4), Image.NEAREST)
    side_by_side(a, b, "current (art pixels)", "middle path: window as is, floor fine").save(OUT / "compare_lit_jar_middle_path.png")


if __name__ == "__main__" and "--hybrid" in sys.argv:
    hybrid()
