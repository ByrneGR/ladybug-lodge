"""Builds what the light shader needs: the art's normal map, its occlusion
and depth maps, and the palette's light ramps.

    python art/pipeline/build_lighting.py                    # write them all
    python art/pipeline/build_lighting.py --preview <dir>    # also lit previews

Light ramps (`assets/images/light_ramps.png`): pixel art is lit by stepping
each color up or down a ramp of palette colors, not by scaling it (scaling
pushes saturated colors to neon). For every palette color (a column, in
`palette.json` order) the rows are it after -RAMP_STEPS .. +RAMP_STEPS steps
of light: each step is the nearest palette color a little lighter (or
darker) with the closest hue, so moss stays moss and wood stays wood. Any
sprite snapped to the palette can be lit with it. The sprite-only cream
ramp may step down into the background's colors, but they never step into
it, so the background lights exactly as it did before cream was added.

Normal map: writes `assets/images/terrarium_normal.png`, the same size as
`terrarium.png`, fully opaque (Flutter premultiplies alpha, which would
spoil anything stored there):
- R and G: which way the surface faces, x right and y down, mapped from
  -1..1 to 0..255 (z, toward the viewer, is the rest of the unit length);
- B: how much the light changes it (`RESPONSE`): full on the ground, less
  on the wall and soil, none in the sky, which glows on its own.

The shapes are data, not guesses from the colors:
- each hill is a soft mound inside its outline from
  `lib/world/terrarium_map.dart` (a moss pixel belongs to the front-most hill
  whose outline holds it), rising from its edges;
- the rocks are taller mounds; the pebbles along the bottom are found from
  their lighter color and domed one by one;
- bare ground (the dirt paths) faces up, as a floor seen from above and in
  front does;
- everything else (wall, window frame, soil seen through the glass) faces the
  viewer.
Fine bumps come from the art's own light and dark, so moss tufts and wood
grain catch the light. Rerun after `build_background.py`.

Occlusion map (`assets/images/terrarium_occlusion.png`): contact shadows,
in light-ramp steps darker (`occlusion`).

Depth map (`assets/images/terrarium_depth.png`): how far back each pixel of
the ground is, 0 at the front hills to 1 at the furthest back, from each
hill's and rock's `baseY` and the floor's own row (`depth`). The shader
hazes far pixels by it (aerial perspective): lighter, flatter, softer lit
and tinted toward the air's color, still stepped along the light ramps.

Density: the maps are the art's own size. If the art is in fine pixels (two
to an art pixel each way, `TerrariumArt.densityOf`), every constant here,
which is in art pixels, is scaled by its density (`density`), so the shapes,
slopes and shadows come out the same per art pixel. `--art <png>` and
`--out <dir>` build them for another art image (a study's) instead.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/images/terrarium.png"
OUT = ROOT / "assets/images/terrarium_normal.png"
OUT_RAMPS = ROOT / "assets/images/light_ramps.png"
OUT_OCCLUSION = ROOT / "assets/images/terrarium_occlusion.png"
OUT_DEPTH = ROOT / "assets/images/terrarium_depth.png"
# Steps of light each way. Keep in step with `SceneLight.rampSteps`.
RAMP_STEPS = 4
# How much lighter or darker one step must be (luminance, 0..1).
RAMP_MIN_GAP = 0.025
MAP = ROOT / "lib/world/terrarium_map.dart"
PALETTE = ROOT / "art/palette/palette.json"

# Keep in step with `TerrariumArt.windowPanes` (the sky: unlit).
PANES = [(17, 0, 79, 42), (93, 0, 160, 42), (17, 57, 79, 119), (93, 57, 160, 119)]
# Rows of the ground: the moss and paths (`TerrariumArt.groundBand`).
GROUND_TOP, GROUND_BOTTOM = 124, 214
# The pebble layer seen through the glass, under the soil.
PEBBLES_TOP, PEBBLES_BOTTOM = 236, 258

# How far in from its edge each kind of mound reaches its top (art pixels),
# and how tall it is there. Taller means steeper sides.
HILL_REACH, HILL_HEIGHT = 9.0, 5.5
ROCK_REACH, ROCK_HEIGHT = 5.0, 5.0
PEBBLE_REACH, PEBBLE_HEIGHT = 3.5, 3.0
# How much the art's own light and dark bumps the surface.
DETAIL = {"moss": 1.3, "rock": 0.6, "pebble": 0.5, "ground": 0.5, "flat": 0.35}
# How far a floor tips up toward the back (0 faces the viewer, 1 faces up).
GROUND_TILT = 0.55
# How much the light changes each kind of surface (the normal map's alpha).
RESPONSE = {"moss": 1.0, "rock": 1.0, "ground": 1.0, "pebble": 0.8, "flat": 0.45}

# Contact shadows and ambient occlusion (`occlusion`): how far each reaches
# (rows up, rows down, columns to the side) and how many light-ramp steps
# darker it makes a pixel at most. Soft and shallow: the jar stays cozy.
# The most steps the map can hold. Keep in step with `SceneLight.shadeSteps`.
SHADE_MAX = 3.0
CONTACT_REACH, CONTACT_STEPS, CONTACT_EASE = (4.5, 0.0, 5.0), 2.2, 1.2
ROCK_REACH_AO, ROCK_STEPS = (3.0, 2.5, 4.0), 1.8
FOOT_REACH, FOOT_STEPS = (0.0, 2.5, 2.0), 1.3
PEBBLE_GAP_REACH, PEBBLE_GAP_STEPS = (3.0, 3.0, 3.0), 2.0
PEBBLE_FOOT_REACH, PEBBLE_FOOT_STEPS = (0.0, 2.5, 1.5), 1.0

# Depth for the haze (`depth`): the row a hill's foot is on (its `baseY`)
# at which it's at the front (no haze) and at the back (full haze), and how
# the rows between are eased (above 1 keeps the middle hills clearer).
DEPTH_FRONT, DEPTH_BACK, DEPTH_EASE = 193.0, 153.0, 1.0


def occluders() -> list[tuple[str, list[tuple[float, float]], float]]:
    """The hill fronts and rocks from the Dart map: id, outline, baseY."""
    src = MAP.read_text()
    out = []
    for m in re.finditer(r"Occluder\('(\w+)', \[(.*?)\], baseY: ([\d.]+)\)", src, re.S):
        pts = [(float(x), float(y)) for x, y in re.findall(r"Offset\(([\d.]+), ([\d.]+)\)", m.group(2))]
        out.append((m.group(1), pts, float(m.group(3))))
    if not out:
        sys.exit("found no occluders in terrarium_map.dart")
    return out


def inside(poly, x: float, y: float) -> bool:
    hit = False
    j = len(poly) - 1
    for i in range(len(poly)):
        (ax, ay), (bx, by) = poly[i], poly[j]
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            hit = not hit
        j = i
    return hit


def families() -> dict[tuple[int, int, int], str]:
    import json

    data = json.loads(PALETTE.read_text())
    return {
        tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)): re.sub(r"\d+$", "", c["name"])
        for c in data["colors"]
    }


def palette_colors() -> np.ndarray:
    import json

    data = json.loads(PALETTE.read_text())
    return np.array([[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in data["colors"]], float)


def sprite_only() -> np.ndarray:
    """Which palette colors no other color steps into: the sprite-only cream,
    blush, coral, shell and chitin ramps, and the town's ink, which only `darken_town`
    places."""
    import json

    data = json.loads(PALETTE.read_text())
    return np.array([c["name"].startswith(("cream", "ink", "blush", "coral", "shell", "chitin")) for c in data["colors"]])


def lab(rgb: np.ndarray) -> np.ndarray:
    """sRGB 0..255 to CIELAB."""
    c = rgb / 255
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.9505, 1.0, 1.089])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def light_ramps() -> np.ndarray:
    """(2 * RAMP_STEPS + 1, palette size, 3): each color stepped by light."""
    pal = palette_colors()
    sprite = sprite_only()
    # Colors placed in the art: the background's own and the town's ink.
    # They never step into a sprite-only color.
    import json

    names = [c["name"] for c in json.loads(PALETTE.read_text())["colors"]]
    in_art = ~sprite | np.array([n.startswith("ink") for n in names])
    L = lab(pal)
    lum = (pal @ np.array([0.2126, 0.7152, 0.0722])) / 255

    def step(i: int, up: bool) -> int:
        best, cost = i, np.inf
        for j in range(len(pal)):
            if sprite[j] and in_art[i]:
                continue
            gap = lum[j] - lum[i] if up else lum[i] - lum[j]
            if gap < RAMP_MIN_GAP:
                continue
            # Same hue and chroma first, then the smallest step.
            c = np.hypot(*(L[j, 1:] - L[i, 1:])) + abs(L[j, 0] - L[i, 0]) * 0.35
            if c < cost:
                best, cost = j, c
        return best

    up = [step(i, True) for i in range(len(pal))]
    down = [step(i, False) for i in range(len(pal))]
    rows = np.zeros((2 * RAMP_STEPS + 1, len(pal)), int)
    for i in range(len(pal)):
        rows[RAMP_STEPS, i] = i
        for k in range(1, RAMP_STEPS + 1):
            rows[RAMP_STEPS + k, i] = up[rows[RAMP_STEPS + k - 1, i]]
            rows[RAMP_STEPS - k, i] = down[rows[RAMP_STEPS - k + 1, i]]
    return pal[rows]


def mound(mask: np.ndarray, reach: float, height: float) -> np.ndarray:
    """A soft dome over each region of [mask], rising from its edges."""
    d = ndimage.distance_transform_edt(mask)
    t = np.clip(d / reach, 0, 1)
    return height * np.sin(t * np.pi / 2)


# The art's width in art pixels (`TerrariumArt.size`).
ART_WIDTH = 176


def density(width: int) -> int:
    """How many of the art's pixels make an art pixel each way: 1 or 2."""
    d = width // ART_WIDTH
    if d * ART_WIDTH != width or d not in (1, 2):
        sys.exit(f"the art is {width} wide: not {ART_WIDTH} at 1 or 2x")
    return d


def build() -> tuple[np.ndarray, np.ndarray, dict]:
    rgba = np.asarray(Image.open(ART).convert("RGBA"))
    h, w = rgba.shape[:2]
    d = density(w)
    rgb = rgba[..., :3]
    fam_of = families()
    fam = np.empty((h, w), object)
    for y in range(h):
        for x in range(w):
            fam[y, x] = fam_of.get(tuple(int(v) for v in rgb[y, x]), "wood")
    lum = (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255
    opaque = rgba[..., 3] > 0

    # Which hill or rock each ground pixel belongs to: the front-most outline
    # (largest baseY) holding it.
    label = np.full((h, w), -1)
    occ = sorted(
        ((oid, [(x * d, y * d) for x, y in poly], base * d) for oid, poly, base in occluders()),
        key=lambda o: o[2],
    )
    rocks = set()
    for k, (oid, poly, _) in enumerate(occ):
        if oid.endswith("Rock"):
            rocks.add(k)
        xs = [p[0] for p in poly]
        ys = [p[1] for p in poly]
        for y in range(max(0, int(min(ys))), min(h, int(max(ys)) + 1)):
            for x in range(max(0, int(min(xs))), min(w, int(max(xs)) + 1)):
                if inside(poly, x + 0.5, y + 0.5):
                    label[y, x] = k  # later (further front) wins

    moss = fam == "moss"
    height = np.zeros((h, w))
    kind = np.full((h, w), "flat", object)
    ground = np.zeros((h, w), bool)
    ground[GROUND_TOP * d : GROUND_BOTTOM * d] = True

    # Reaches and heights scale together, so slopes match per art pixel.
    for k in range(len(occ)):
        region = label == k
        if k in rocks:
            m = region & ~moss & opaque
            height = np.where(m, mound(m, ROCK_REACH * d, ROCK_HEIGHT * d), height)
            kind[m] = "rock"
        else:
            m = region & moss
            height = np.where(m, mound(m, HILL_REACH * d, HILL_HEIGHT * d), height)
            kind[m] = "moss"
    # Moss outside every outline (small tufts) is a low mound too.
    loose = moss & (kind == "flat") & ground
    height = np.where(loose, mound(loose, HILL_REACH * d / 2, HILL_HEIGHT * d / 2), height)
    kind[loose] = "moss"
    # Bare ground between the hills is floor: below the first moss in its
    # column (above that it's the wall behind the back hills).
    first_moss = np.where(moss.any(0), moss.argmax(0), h)
    below = np.arange(h)[:, None] > first_moss[None, :]
    floor = ground & below & (kind == "flat") & opaque
    kind[floor] = "ground"

    # Pebbles: the lighter blobs in the bottom layer.
    band = np.zeros((h, w), bool)
    band[PEBBLES_TOP * d : PEBBLES_BOTTOM * d] = True
    peb = band & opaque & (lum > np.percentile(lum[band & opaque], 45))
    peb = ndimage.binary_opening(peb, iterations=d)
    height = np.where(peb, mound(peb, PEBBLE_REACH * d, PEBBLE_HEIGHT * d), height)
    kind[peb] = "pebble"

    # Fine bumps from the art's light and dark (lighter is a little higher),
    # per pixel of it, as tall per art pixel at any density.
    detail = lum - ndimage.uniform_filter(lum, 3)
    gain = np.vectorize(DETAIL.get)(kind).astype(float)
    height = ndimage.gaussian_filter(height, 0.7 * d) + detail * gain * 6 * d

    gy, gx = np.gradient(height)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)

    # Floors tip up toward the back: rotate about the x axis.
    tilt = np.where(kind == "ground", GROUND_TILT, np.where(kind == "moss", GROUND_TILT * 0.5, 0.0))
    a = tilt * np.pi / 2 * 0.6
    ny = n[..., 1] * np.cos(a) - n[..., 2] * np.sin(a)
    nz = n[..., 1] * np.sin(a) + n[..., 2] * np.cos(a)
    n[..., 1], n[..., 2] = ny, nz
    n /= np.linalg.norm(n, axis=2, keepdims=True)

    response = np.vectorize(RESPONSE.get)(kind).astype(float) * opaque
    for l, t, r, b in PANES:
        response[t * d : b * d, l * d : r * d] = 0
    return n, response, {"kind": kind, "pebbles": peb, "opaque": opaque, "label": label, "occluders": occ, "density": d}


def _kernel(up: float, down: float, side: float) -> np.ndarray:
    """Weights of the pixels around a receiver, falling off to nothing at
    [up] rows above, [down] rows below and [side] columns to either side
    (its own pixel is 0). Correlated with a mask, it's how much of the
    receiver's surroundings that mask fills: roughly how much of the sky it
    hides."""
    r = int(np.ceil(max(up, down, side)))
    dy, dx = np.mgrid[-r : r + 1, -r : r + 1].astype(float)
    reach = np.where(dy < 0, up, down)
    reach = np.where(reach > 0, reach, 1e-6)
    w = np.clip(1 - np.hypot(dx / side, dy / reach), 0, 1)
    w[r, r] = 0
    return w


def _cover(mask: np.ndarray, kernel: np.ndarray, full: np.ndarray) -> np.ndarray:
    """How much of [kernel] [mask] fills around each pixel, as a share of
    how much [full] (a straight edge, the reference) fills: 1 right against
    a straight edge, more in a corner."""
    k = kernel / kernel[full].sum()
    return ndimage.correlate(mask.astype(float), k, mode="constant", cval=0)


def occlusion(surf: dict) -> np.ndarray:
    """How many light-ramp steps darker each pixel is for the things it sits
    against (0 for most), so the hills, rocks and pebbles sit in the jar:
    - the ground (paths and the soil under the front lip) is shaded where a
      hill or rock stands just above it, most right at the seam, fading
      over a few rows, more in the corners where a hill's end meets it;
    - the foot of each hill and rock, along its seam with the ground, steps
      down a little too;
    - the gaps between the pebbles are shaded by how closed in they are, and
      each pebble's underside a little.
    Built from the hill and rock outlines and the pebbles found in `build`
    (not from the colors), so it moves when they move. The shader adds it
    to the light's own steps, so shaded pixels stay on the palette."""
    kind, peb, opaque, d = surf["kind"], surf["pebbles"], surf["opaque"], surf["density"]
    h, w = kind.shape

    def reach(r):
        return _kernel(*(v * d for v in r))

    rows = np.arange(h)[:, None] * np.ones((1, w), int)
    moss, rock = kind == "moss", kind == "rock"
    stands = moss | rock
    out = np.zeros((h, w))

    def shade(receivers, mask, kernel, side_of, steps, ease=1.0):
        r = kernel.shape[0] // 2
        full = np.zeros_like(kernel, bool)
        full[: r] = side_of == "above"
        full[r + 1 :] = side_of == "below"
        c = np.clip(_cover(mask, kernel, full), 0, 1) ** ease
        return np.where(receivers, steps * c, 0)

    # Ground under the hills and rocks: what stands above it hides the sky.
    # Floor only (the paths, and the soil under the front lip), not the wall
    # behind the back hills.
    soil = (rows >= GROUND_BOTTOM * d) & (rows < PEBBLES_TOP * d) & opaque & ~stands
    ground = (kind == "ground") | soil
    contact = shade(ground, stands, reach(CONTACT_REACH), "above", CONTACT_STEPS, CONTACT_EASE)
    # The rocks are rounder and heavier: shade all round their base too.
    around = shade(ground | moss, rock, reach(ROCK_REACH_AO), "above", ROCK_STEPS, CONTACT_EASE)
    out = np.maximum(out, np.maximum(contact, around))
    # The foot of each hill and rock, where the ground meets it below.
    foot = shade(stands, ground, reach(FOOT_REACH), "below", FOOT_STEPS)
    out = np.maximum(out, foot)
    # Pebbles: the gaps between them, and their undersides.
    bottom = rows >= (PEBBLES_TOP - 2) * d
    gaps = opaque & ~peb & bottom
    out = np.maximum(out, shade(gaps, peb, reach(PEBBLE_GAP_REACH), "above", PEBBLE_GAP_STEPS))
    under = shade(peb, gaps, reach(PEBBLE_FOOT_REACH), "below", PEBBLE_FOOT_STEPS)
    out = np.maximum(out, under)
    return np.clip(out, 0, SHADE_MAX) * opaque


def depth(surf: dict) -> np.ndarray:
    """How far back each pixel of the ground is, for the haze (aerial
    perspective): 0 at the front hills (and everywhere off the ground), 1 at
    the furthest-back hill.
    - every moss pixel of a hill, and every pixel of a rock, is as far back
      as its outline's `baseY` (the row its foot is on, like `Depth.of`), so
      each hill reads as one distance and stands apart from the one behind;
    - the bare floor between them (the paths) and loose moss are as far back
      as their own row;
    - the wall, window, soil and pebbles get none: they're the jar's front
      and the room, not the far side of the moss.
    Rows are mapped from DEPTH_FRONT (0) to DEPTH_BACK (1), then eased with
    DEPTH_EASE so the middle hills keep most of their color."""
    kind, label, occ, d = surf["kind"], surf["label"], surf["occluders"], surf["density"]
    h, w = kind.shape
    # Rows in art pixels, like the occluders' `baseY` (scaled in `build`).
    rows = (np.arange(h)[:, None] + 0.5 * np.ones((1, w))) / d
    foot = np.full((h, w), np.inf)
    for k, (_, _, base) in enumerate(occ):
        foot[(label == k) & ((kind == "moss") | (kind == "rock"))] = base / d
    loose = np.isinf(foot) & ((kind == "moss") | (kind == "ground"))
    foot[loose] = rows[loose]
    t = np.clip((DEPTH_FRONT - foot) / (DEPTH_FRONT - DEPTH_BACK), 0, 1)
    return np.where(np.isinf(foot), 0, t ** DEPTH_EASE) * surf["opaque"]


def encode_gray(v: np.ndarray) -> Image.Image:
    """Opaque gray: v (0..1) in every channel (Flutter premultiplies alpha,
    so nothing is stored there)."""
    g = np.round(np.clip(v, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(np.dstack([g, g, g, np.full(g.shape, 255, np.uint8)]))


def encode_occlusion(steps: np.ndarray) -> Image.Image:
    """Opaque gray: steps / SHADE_MAX in every channel."""
    return encode_gray(steps / SHADE_MAX)


def encode(n: np.ndarray, response: np.ndarray) -> Image.Image:
    xy = np.clip(np.round((n[..., :2] * 0.5 + 0.5) * 255), 0, 255).astype(np.uint8)
    xy[response == 0] = 128
    b = np.round(response * 255).astype(np.uint8)
    a = np.full(b.shape, 255, np.uint8)
    return Image.fromarray(np.dstack([xy, b, a]))


def preview(n: np.ndarray, response: np.ndarray, shade: np.ndarray, far: np.ndarray, out_dir: Path) -> None:
    """Lit previews with the shader's sunset math (`shaders/light.frag`):
    before.png without the newest layer (the haze), after.png with it."""
    sys.path.insert(0, str(Path(__file__).parent))
    from light_model import light

    art = np.asarray(Image.open(ART).convert("RGBA")).astype(float) / 255
    ramps = light_ramps() / 255
    d = density(art.shape[1])
    plain = light(art, n, response, ramps, shade, density=d)
    out = light(art, n, response, ramps, shade, far, density=d)
    out_dir.mkdir(parents=True, exist_ok=True)
    s = 4
    def save(a, name):
        im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
        bg = Image.new("RGBA", im.size, (40, 30, 26, 255))
        bg.alpha_composite(im.convert("RGBA"))
        bg.resize((im.width * s, im.height * s), Image.NEAREST).save(out_dir / name)
    save(art, "painted.png")
    save(plain, "before.png")
    save(out, "after.png")
    save(np.dstack([np.repeat(1 - shade[..., None] / SHADE_MAX, 3, 2), art[..., 3:]]), "occlusion.png")
    save(np.dstack([n * 0.5 + 0.5, art[..., 3:]]), "normals.png")
    save(np.dstack([np.repeat(far[..., None], 3, 2), art[..., 3:]]), "depth.png")
    ramps = light_ramps().astype(np.uint8)
    Image.fromarray(ramps).resize((ramps.shape[1] * 12, ramps.shape[0] * 12), Image.NEAREST).save(out_dir / "ramps.png")


def main() -> None:
    global ART, OUT, OUT_OCCLUSION, OUT_DEPTH, OUT_RAMPS
    if "--art" in sys.argv:
        ART = Path(sys.argv[sys.argv.index("--art") + 1]).resolve()
    if "--out" in sys.argv:
        out = Path(sys.argv[sys.argv.index("--out") + 1]).resolve()
        OUT, OUT_OCCLUSION, OUT_DEPTH, OUT_RAMPS = (out / p.name for p in (OUT, OUT_OCCLUSION, OUT_DEPTH, OUT_RAMPS))
    n, response, surf = build()
    shade = occlusion(surf)
    far = depth(surf)
    encode(n, response).save(OUT, optimize=True)
    encode_occlusion(shade).save(OUT_OCCLUSION, optimize=True)
    encode_gray(far).save(OUT_DEPTH, optimize=True)
    ramps = light_ramps().astype(np.uint8)
    Image.fromarray(np.dstack([ramps, np.full(ramps.shape[:2], 255, np.uint8)])).save(OUT_RAMPS, optimize=True)
    outs = [OUT, OUT_OCCLUSION, OUT_DEPTH, OUT_RAMPS]
    print("wrote " + ", ".join(str(o.relative_to(ROOT)) if o.is_relative_to(ROOT) else str(o) for o in outs))
    if "--preview" in sys.argv:
        out_dir = Path(sys.argv[sys.argv.index("--preview") + 1])
        preview(n, response, shade, far, out_dir)
        print(f"previews in {out_dir}")


if __name__ == "__main__":
    main()
