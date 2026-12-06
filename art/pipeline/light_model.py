"""The scene's light, in numpy, for previews: the same math as
`shaders/light.frag` with the sunset rig from `lib/scene/scene_light.dart`.
Keep the three in step."""

from __future__ import annotations

import numpy as np

# Keep in step with `SceneLight.sunset`.
SUN_POS = np.array([-34.0, 30.0, 70.0])  # art pixels; z is toward the viewer
SUN_COLOR = np.array([1.0, 0.80, 0.56])
SUN_STRENGTH = 0.8
SUN_REACH = 260.0
AMBIENT = np.array([0.62, 0.56, 0.72])  # the dusk sky's cool fill
RIM_COLOR = np.array([1.0, 0.70, 0.52])  # the bright sky behind the jar
RIM_STRENGTH = 0.7
RIM_POWER = 1.6
TOWN = [
    (28, 115.5), (38, 111.5), (49.5, 113.5), (66, 114), (72.5, 116),
    (109, 111.5), (117, 117), (141.5, 112.5), (143.5, 116), (157, 111.5),
    (124.5, 105),  # the church steeple's
]
TOWN_COLOR = np.array([1.0, 0.72, 0.36])
TOWN_STRENGTH = 0.35
TOWN_REACH = 46.0
TOWN_Z = 10.0
# What a flat pixel (facing the viewer) in the jar's middle gets: the light
# is divided by this, so the painted colors stay as painted there.
NEUTRAL_AT = (88.0, 170.0)


def _norm(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def rig(n: np.ndarray, px: np.ndarray, py: np.ndarray) -> np.ndarray:
    """Light reaching surfaces facing [n] at art pixels (px, py)."""
    p = np.dstack([px, py, np.zeros_like(px)])
    to_sun = SUN_POS - p
    dist = np.linalg.norm(to_sun[..., :2], axis=-1)
    diff = np.clip((n * _norm(to_sun)).sum(-1), 0, None)
    fall = 1 / (1 + (dist / SUN_REACH) ** 2)
    light = AMBIENT + SUN_COLOR * (SUN_STRENGTH * diff * fall)[..., None]

    # Rim: edges turned up toward the bright window behind the jar.
    edge = np.clip(1 - n[..., 2], 0, 1) ** RIM_POWER
    up = np.clip(-n[..., 1], 0, None)
    light = light + RIM_COLOR * (RIM_STRENGTH * edge * up)[..., None]

    for wx, wy in TOWN:
        to = np.dstack([wx - px, wy - py, np.full_like(px, TOWN_Z)])
        d = np.linalg.norm(to[..., :2], axis=-1)
        k = np.clip((n * _norm(to)).sum(-1), 0, None) / (1 + (d / TOWN_REACH) ** 2)
        light = light + TOWN_COLOR * (TOWN_STRENGTH / len(TOWN) * k)[..., None]
    return light


def neutral() -> float:
    n = np.array([[[0.0, 0.0, 1.0]]])
    l = rig(n, np.array([[NEUTRAL_AT[0]]]), np.array([[NEUTRAL_AT[1]]]))[0, 0]
    return float(0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2])


# The light is kept within this range of the painted colors.
LIGHT_MIN, LIGHT_MAX = 0.55, 1.35
# Ramp steps per unit of light, and how much the light's own color tints.
RAMP_SPAN = 5.0
RAMP_STEPS = 4
TINT = 0.35
# The haze over the far hills (aerial perspective), by the depth map: its
# color (hue only), strength, ramp steps up at the back, more steps per unit
# darker than the pivot, the share of the light's steps it takes away and
# how strongly it tints. Keep in step with `SceneLight.sunset`.
HAZE_COLOR = np.array([0.84, 0.94, 1.3])
HAZE_STRENGTH, HAZE_LIFT, HAZE_FLATTEN, HAZE_PIVOT = 1.0, 1.0, 2.5, 0.55
HAZE_SOFTEN, HAZE_TINT = 0.5, 1.0
# The share of the haze's tint sprites take. Keep in step with
# `SceneLight.spriteHazeTint`.
SPRITE_HAZE_TINT = 0.4


def _lum(c):
    return c[..., 0] * 0.2126 + c[..., 1] * 0.7152 + c[..., 2] * 0.0722


def light(art: np.ndarray, n: np.ndarray, response: np.ndarray, ramps: np.ndarray, shade=None, depth=None, offset=(0.0, 0.0), haze_tint=HAZE_TINT, density=1) -> np.ndarray:
    """Steps each palette color along its light ramp, then tints it. [shade]
    is the occlusion map in ramp steps darker (`build_lighting.occlusion`),
    [depth] the depth map, 0..1 (`build_lighting.depth`), or one depth for
    the whole image. [offset] is where the image's top-left sits in the jar
    (the shader's uOffset), for a sprite lit at its own size. [haze_tint]
    is how strongly the haze tints (HAZE_TINT * SPRITE_HAZE_TINT for a
    sprite: `SceneLight.forSprites`). [density] is the image's pixels per
    art pixel each way (a fine-pixel sprite's manifest `density`: the
    shader's uSheet.z)."""
    if shade is None:
        shade = np.zeros(n.shape[:2])
    if depth is None:
        depth = 0.0
    h, w = n.shape[:2]
    depth = np.broadcast_to(np.asarray(depth, float), (h, w))
    py, px = np.mgrid[0:h, 0:w].astype(float) + 0.5
    px, py = px / density + offset[0], py / density + offset[1]
    l = np.clip(rig(n, px, py) / neutral(), LIGHT_MIN, LIGHT_MAX)
    ll = _lum(l)
    haze = depth * HAZE_STRENGTH
    painted = _lum(art[..., :3])
    haze_steps = haze * (HAZE_LIFT + HAZE_FLATTEN * (HAZE_PIVOT - painted))
    steps = ((ll - 1) * RAMP_SPAN * response - shade) * (1 - haze * HAZE_SOFTEN) + haze_steps
    shift = np.clip(np.floor(steps + 0.5), -RAMP_STEPS, RAMP_STEPS).astype(int)
    pal = ramps[RAMP_STEPS]
    rgb = art[..., :3]
    d = np.abs(rgb[..., None, :] - pal[None, None]).sum(-1)
    idx = d.argmin(-1)
    found = d.min(-1) < 2 / 255
    stepped = ramps[RAMP_STEPS + shift, idx]
    tint = 1 + (l / ll[..., None] - 1) * (TINT * response)[..., None]
    full = 1 + (HAZE_COLOR / _lum(HAZE_COLOR) - 1) * haze_tint
    tint = tint + (full - tint) * haze[..., None]
    out = art.copy()
    dim = (1 + (haze_steps - shade) / RAMP_SPAN)[..., None]
    lit = np.where(found[..., None], stepped, rgb * (1 + (l - 1) * response[..., None]) * dim)
    out[..., :3] = np.where((response > 0)[..., None], np.clip(lit * tint, 0, 1), rgb)
    return out
