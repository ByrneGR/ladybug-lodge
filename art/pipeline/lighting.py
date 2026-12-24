"""The light shader's shared pieces: the palette's light ramps and the
encodings of the normal, occlusion and depth maps (`build_planter.py` writes
the scene's, `build_plants.py` and `build_critters.py` the sprites').

Light ramps (`assets/images/light_ramps.png`): pixel art is lit by stepping
each color up or down a ramp of palette colors, not by scaling it (scaling
pushes saturated colors to neon). For every palette color (a column, in
`palette.json` order) the rows are it after -RAMP_STEPS .. +RAMP_STEPS steps
of light: each step is the nearest palette color a little lighter (or
darker) with the closest hue, so moss stays moss and wood stays wood. Colors
placed in the scene never step into the sprite-only families, and sprite
colors never step into the lodge's own (`SCENE_ONLY`).

Normal maps are opaque (Flutter premultiplies alpha, which would spoil
anything stored there): R and G which way the surface faces, x right and y
down, mapped from -1..1 to 0..255 (z, toward the viewer, is the rest of the
unit length); B how much the light changes it. Occlusion maps hold contact
shadows, in light-ramp steps darker over `SHADE_MAX`; depth maps how far
back each pixel is, 0..1, for the haze.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
PALETTE = ROOT / "art/palette/palette.json"
# Steps of light each way. Keep in step with `SceneLight.rampSteps`.
RAMP_STEPS = 4
# How much lighter or darker one step must be (luminance, 0..1).
RAMP_MIN_GAP = 0.025
# The most steps an occlusion map can hold. Keep in step with
# `SceneLight.shadeSteps`.
SHADE_MAX = 3.0
# The ground rows mapped to depth 0 (the front) and 1 (the furthest back)
# for the haze, and how the rows between are eased. Keep in step with
# `SceneLight.depthFront`, `depthBack` and `depthEase`.
# The planter is close: its front terrace's front (row 590) gets none, its
# top terrace's back row of plots (row 216) about a fifth.
DEPTH_FRONT, DEPTH_BACK, DEPTH_EASE = 590.0, -1160.0, 1.0


def load_palette() -> np.ndarray:
    """The palette's colors (n x 3), in `palette.json` order."""
    data = json.loads(PALETTE.read_text())
    return np.array([[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in data["colors"]])


def inside(poly, x: float, y: float) -> bool:
    hit = False
    j = len(poly) - 1
    for i in range(len(poly)):
        (ax, ay), (bx, by) = poly[i], poly[j]
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            hit = not hit
        j = i
    return hit


def palette_colors() -> np.ndarray:
    import json

    data = json.loads(PALETTE.read_text())
    return np.array([[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in data["colors"]], float)


def sprite_only() -> np.ndarray:
    """Which palette colors no other color steps into: the sprite-only cream,
    blush, coral, shell, chitin, fern, nerve (the fittonia's greens), sage (the carpenter ants' work suits) lacquer (lacquered looks), slate, iris and peach (the Roly Poly's shell, eyes and face) ramps, and the ink outline ramp."""
    import json

    data = json.loads(PALETTE.read_text())
    return np.array([c["name"].startswith(("cream", "ink", "blush", "coral", "shell", "chitin", "fern", "nerve", "sage", "lacquer", "slate", "iris", "peach")) for c in data["colors"]])


def lab(rgb: np.ndarray) -> np.ndarray:
    """sRGB 0..255 to CIELAB."""
    c = rgb / 255
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.9505, 1.0, 1.089])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


# The background's own families (from `build_planter.py` and before it): the
# sprite-only colors never step into them, so a sprite stays in the families
# it was drawn with.
SCENE_ONLY = ("turf", "dirt", "pebble", "rock", "bark", "room")


# Families that light only along their own ramp, holding at its ends: the
# moss is drawn from its own hand-built ramp, and stepping out of it lands on
# whatever else in the palette is near (the room's peach, the town's lime
# trees), which speckles a sunlit patch.
OWN_RAMP = ("turf",)
# Families whose shade stays cool, down through these: the Roly Poly's slate
# would otherwise darken into the town's ink, then wood's brown.
SHADE_INTO = {"slate": ("slate", "iris", "chitin")}
# Colors that hold a step before shading past their family: a contact shadow
# on its darkest slate stays slate, not its eyes' violet.
SHADE_HOLD = ("slate0",)


def light_ramps() -> np.ndarray:
    """(2 * RAMP_STEPS + 1, palette size, 3): each color stepped by light."""
    pal = palette_colors()
    sprite = sprite_only()
    # Colors placed in the art: the background's own and the town's ink.
    # They never step into a sprite-only color.
    import json

    names = [c["name"] for c in json.loads(PALETTE.read_text())["colors"]]
    in_art = ~sprite | np.array([n.startswith("ink") for n in names])
    scene_only = np.array([re.sub(r"\d+$", "", n) in SCENE_ONLY for n in names])
    fam = [re.sub(r"\d+$", "", n) for n in names]
    L = lab(pal)
    lum = (pal @ np.array([0.2126, 0.7152, 0.0722])) / 255

    def step(i: int, up: bool) -> int:
        best, cost = i, np.inf
        for j in range(len(pal)):
            if sprite[j] and in_art[i]:
                continue
            if scene_only[j] and sprite[i]:
                continue
            if (fam[i] in OWN_RAMP or fam[j] in OWN_RAMP) and fam[j] != fam[i]:
                continue
            if not up and fam[j] not in SHADE_INTO.get(fam[i], (fam[j],)):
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
        held = False
        for k in range(1, RAMP_STEPS + 1):
            rows[RAMP_STEPS + k, i] = up[rows[RAMP_STEPS + k - 1, i]]
            j = rows[RAMP_STEPS - k + 1, i]
            if names[j] in SHADE_HOLD and not held:
                held = True
                rows[RAMP_STEPS - k, i] = j
            else:
                rows[RAMP_STEPS - k, i] = down[j]
    return pal[rows]


def mound(mask: np.ndarray, reach: float, height: float) -> np.ndarray:
    """A soft dome over each region of [mask], rising from its edges."""
    d = ndimage.distance_transform_edt(mask)
    t = np.clip(d / reach, 0, 1)
    return height * np.sin(t * np.pi / 2)


def kernel(up: float, down: float, side: float) -> np.ndarray:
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


def cover(mask: np.ndarray, kernel: np.ndarray, full: np.ndarray) -> np.ndarray:
    """How much of [kernel] [mask] fills around each pixel, as a share of
    how much [full] (a straight edge, the reference) fills: 1 right against
    a straight edge, more in a corner."""
    k = kernel / kernel[full].sum()
    return ndimage.correlate(mask.astype(float), k, mode="constant", cval=0)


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
