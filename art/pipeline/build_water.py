"""The waterfall's moving water: frames of the water alone, drawn from the
built art (`assets/images/terrarium.png`, `build_lodge.py`), which the game
swaps into the art before it's lit (`TerrariumArt.water`, `WaterFrames`).

Every frame is the painted water with some of its pixels stepped lighter or
darker along `RAMP` (the water's own blues, darkest first, all on the
palette), so it stays the painting, only moving:

- The falls (`FALLS`, one per drop, below its glassy lip): pale streaks
  run down each column (`STREAK`), each with a darker gap behind it, each
  column at its own place, one art pixel a frame, so the water reads as
  falling. The falls are painted pale, so the gaps carry most of it: the
  streaks alone would hardly show. Over each drop's lip (`LIPS`) the same
  streaks run gentler (`LIP`), so the whole drop moves, flowing into the
  fall below.
- The foam (`FOAM`, where the drops land): its pale pixels churn, each
  frame stepping many of them up or down at random.

It's meant to be seen at a glance on a phone, where an art pixel is about
three physical ones: one step of light on one pixel isn't, so the steps
are two or three.
- The pond (`POND`): thin broken rings spread out from where the water
  lands (`RINGS`), flattened like the pond, fainter as they reach the far
  shore; little ripples twinkle all over it, out to its far side
  (`SHIMMER`), and a few glints wink (`GLINTS`), so all of it moves.

Every part loops over `FRAMES` frames, so the last runs into the first.
The game shows them at `FPS` (with Reduce Motion it shows the painting).
It writes `assets/images/water_frames.png`: `FRAMES` cells of `RECT`'s size
side by side, each opaque only on the water's pixels. Keep `RECT`,
`FRAMES` and `FPS` in step with `TerrariumArt.water` (a test checks).

The regions are traced on the waterfall's stand-in (the blueprint's,
`build_lodge.py`'s `PROPS`): when its own sprite comes, retrace them.
Rerun it after `build_lodge.py`.

    .venv/bin/python art/pipeline/build_water.py [--preview <dir>]
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lighting  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/images/terrarium.png"
OUT = ROOT / "assets/images/water_frames.png"

# The water's whole area in the art (left, top, right, bottom): the falls,
# the foam and the pond, inside the waterfall prop.
RECT = (208, 168, 304, 240)
FRAMES = 24
FPS = 12.0

# The water's blues, darkest first: the steps its pixels move along. A
# painted color not on it moves from the ramp's color nearest its brightness.
RAMP = ["#286578", "#317ca2", "#4995b3", "#5ba8cf", "#7ab5da", "#89cefc", "#aadaf7", "#c9e7fc", "#e1f1fe"]

# The falls: each drop's columns and rows (left, top, right, bottom, art
# pixels), below its lip, where the streaks run.
FALLS = [(281, 176, 298, 191), (273, 198, 292, 209)]
# A streak: it repeats every `period` rows down its column (the frames must
# hold a whole number of periods), `length` rows long, `lift` steps lighter
# (one of these, per column), and the `gap` rows above it `trail` steps.
STREAK = {"period": 8, "length": (2, 3), "lift": (2, 3), "trail": -2, "gap": 2, "seed": 4}
# Each drop's lip, over its fall (the same as `FALLS`), where the streaks
# run gentler: `lift` steps lighter and `trail` darker, whatever the column.
LIPS = [(281, 169, 298, 176), (271, 191, 293, 198)]
LIP = {"lift": 1, "trail": -1}

# The foam where the drops land: its pixels from `RAMP[min_step]` up churn,
# each frame `share` of them `steps` up or down.
FOAM = {"rect": (258, 208, 302, 218), "min_step": 5, "share": 0.6, "steps": 2, "seed": 9}

# The pond: its water below `top`, but not the foam.
POND_TOP = 208
# Ripples: rings round `center`, flattened by `squash` (the pond seen from
# above at a slant), from `start` to `end` across (art pixels), `count`
# of them evenly apart in time, `lift` steps lighter, `width` pixels
# thick; `keep` of each ring shows, in dashes (angle noise smoothed over
# `dash` of 64 steps round). Past `fade` of the way out they fade, to
# `far_keep` of their dashes and `far_lift` steps, so they still reach the
# pond's far side, gently.
RINGS = {
    "center": (282.0, 213.5),
    "squash": 0.34,
    "start": 7.0,
    "end": 76.0,
    "count": 2,
    "lift": 2,
    "width": 1.6,
    "keep": 0.7,
    "dash": 5,
    "fade": 0.5,
    "far_keep": 0.4,
    "far_lift": 1,
    "seed": 2,
}
# Ripples twinkling all over the pond: `count` little dashes across it
# (`length` pixels long), each `lift` steps lighter for `on` frames from
# its own start, at places spread over the whole pond.
SHIMMER = {"count": 70, "length": (2, 4), "lift": 1, "on": 7, "seed": 21}
# Glints: how many pond pixels wink, `lift` steps lighter, for `hold`
# frames.
GLINTS = {"count": 14, "lift": 3, "hold": 3, "seed": 13}


def rgb(hexc: str) -> tuple[int, int, int]:
    return tuple(int(hexc[i : i + 2], 16) for i in (1, 3, 5))


def lum(c) -> float:
    c = np.asarray(c, float)
    return float(c @ np.array([0.2126, 0.7152, 0.0722]))


def water_mask(region: np.ndarray) -> np.ndarray:
    """The water's pixels: its blues and the foam's near-whites."""
    r, g, b = (region[..., i].astype(int) for i in range(3))
    blue = (b > r + 30) & (b > g - 10)
    white = (region[..., :3].min(-1) > 190) & (b >= r)
    return blue | white


def steps_of(region: np.ndarray, mask: np.ndarray, ramp: np.ndarray) -> np.ndarray:
    """Each water pixel's place on the ramp (nearest by brightness)."""
    lums = np.array([lum(c) for c in ramp])
    out = np.full(mask.shape, -1)
    for y, x in zip(*np.nonzero(mask)):
        out[y, x] = int(np.argmin(np.abs(lums - lum(region[y, x, :3]))))
    return out


def frames(region: np.ndarray, mask: np.ndarray) -> list[np.ndarray]:
    """[FRAMES] RGBA frames of [region]'s water, clear elsewhere."""
    ramp = np.array([rgb(c) for c in RAMP])
    top = len(ramp) - 1
    base = steps_of(region, mask, ramp)
    l0, t0 = RECT[0], RECT[1]
    h, w = mask.shape
    ys, xs = np.mgrid[0:h, 0:w]
    ax, ay = xs + l0, ys + t0

    falls = np.zeros_like(mask)
    for l, t, r, b in FALLS:
        falls |= (ax >= l) & (ax < r) & (ay >= t) & (ay < b)
    falls &= mask
    # Not a fall's outline: the darkest pixels at its sides.
    falls &= base >= 1
    lips = np.zeros_like(mask)
    for l, t, r, b in LIPS:
        lips |= (ax >= l) & (ax < r) & (ay >= t) & (ay < b)
    lips &= mask & (base >= 1) & ~falls
    fl, ft, fr, fb = FOAM["rect"]
    foam = mask & (ax >= fl) & (ax < fr) & (ay >= ft) & (ay < fb) & (base >= FOAM["min_step"])
    pond = mask & (ay >= POND_TOP) & ~foam & ~falls & ~lips & (base >= 1)

    rng = np.random.default_rng(STREAK["seed"])
    period = STREAK["period"]
    assert FRAMES % period == 0, "the streaks must loop"
    phase = rng.integers(0, period, w)
    length = rng.integers(STREAK["length"][0], STREAK["length"][1] + 1, w)
    lift = rng.integers(STREAK["lift"][0], STREAK["lift"][1] + 1, w)

    # Rings: angle noise, one per ring, so each keeps its dashes as it
    # spreads.
    cx, cy = RINGS["center"]
    dx = ax + 0.5 - cx
    dy = (ay + 0.5 - cy) / RINGS["squash"]
    dist = np.hypot(dx, dy)
    angle = np.arctan2(dy, dx)
    # How far `dist` moves per pixel here, so a ring is one pixel thick.
    grad = np.hypot(dx / np.maximum(dist, 1e-6), dy / np.maximum(dist, 1e-6) / RINGS["squash"])
    ring_rng = np.random.default_rng(RINGS["seed"])
    dashes = []
    for _ in range(RINGS["count"]):
        n = 64
        noise = ring_rng.random(n)
        # Smoothed round the circle, so it breaks into dashes, not specks.
        k = RINGS["dash"] // 2
        noise = np.convolve(np.concatenate([noise[-k:], noise, noise[:k]]), np.ones(2 * k + 1) / (2 * k + 1), "valid")
        dashes.append(noise)

    glint_rng = np.random.default_rng(GLINTS["seed"])
    pond_px = np.argwhere(pond)
    glints = [
        (tuple(pond_px[i]), int(glint_rng.integers(0, FRAMES)))
        for i in glint_rng.choice(len(pond_px), GLINTS["count"], replace=False)
    ]

    # Ripples: spread over the pond by its columns first, so its narrow
    # far side gets its share.
    sh_rng = np.random.default_rng(SHIMMER["seed"])
    ripples = []
    cols = np.unique(pond_px[:, 1])
    for _ in range(SHIMMER["count"]):
        c = sh_rng.choice(cols)
        rows = pond_px[pond_px[:, 1] == c][:, 0]
        y = int(sh_rng.choice(rows))
        n = int(sh_rng.integers(SHIMMER["length"][0], SHIMMER["length"][1] + 1))
        start = int(sh_rng.integers(0, FRAMES))
        ripples.append((y, int(c) - n // 2, n, start))

    foam_rng = np.random.default_rng(FOAM["seed"])
    out = []
    for f in range(FRAMES):
        step = base.copy()
        # Falls: a streak where (row - frame + phase) comes round.
        s = (ys - f + phase[xs]) % period
        lit = falls & (s < length[xs])
        trail = falls & (s >= period - STREAK["gap"])
        step = np.where(lit, step + lift[xs], step)
        step = np.where(trail, step + STREAK["trail"], step)
        lit = lips & (s < length[xs])
        trail = lips & (s >= period - STREAK["gap"])
        step = np.where(lit, step + LIP["lift"], step)
        step = np.where(trail, step + LIP["trail"], step)
        # Foam: churning.
        roll = foam_rng.random(mask.shape)
        k = FOAM["steps"]
        churn = np.where(roll < FOAM["share"] / 2, -k, np.where(roll < FOAM["share"], k, 0))
        step = np.where(foam, step + churn, step)
        # Rings.
        for i in range(RINGS["count"]):
            t = ((f / FRAMES) + i / RINGS["count"]) % 1.0
            radius = RINGS["start"] + t * (RINGS["end"] - RINGS["start"])
            on = pond & (np.abs(dist - radius) <= 0.5 * RINGS["width"] * grad)
            past = max(0.0, (t - RINGS["fade"]) / (1 - RINGS["fade"]))
            keep = RINGS["keep"] * (1 - past * (1 - RINGS["far_keep"]))
            ring_lift = RINGS["lift"] if t < RINGS["fade"] else RINGS["far_lift"]
            n = len(dashes[i])
            a = ((angle / (2 * np.pi)) % 1.0 * n).astype(int) % n
            on &= dashes[i][a] < np.quantile(dashes[i], keep)
            step = np.where(on, step + ring_lift, step)
        for y, x0, n, start in ripples:
            if (f - start) % FRAMES < SHIMMER["on"]:
                for x in range(max(0, x0), min(w, x0 + n)):
                    if pond[y, x]:
                        step[y, x] += SHIMMER["lift"]
        for (gy, gx), at in glints:
            if (f - at) % FRAMES < GLINTS["hold"]:
                step[gy, gx] += GLINTS["lift"]
        step = np.clip(step, 0, top)
        changed = mask & (step != base)
        frame = np.zeros((h, w, 4), np.uint8)
        frame[mask, :3] = region[mask, :3]
        frame[changed, :3] = ramp[step[changed]]
        frame[mask, 3] = 255
        out.append(frame)
    return out


def main() -> None:
    art = np.asarray(Image.open(ART).convert("RGBA"))
    l, t, r, b = RECT
    region = art[t:b, l:r]
    mask = water_mask(region)
    # The water must sit inside `RECT`: none of it on its edges.
    wide = art[t - 1 : b + 1, l - 1 : r + 1]
    around = water_mask(wide)
    around[1:-1, 1:-1] = False
    if around.any():
        sys.exit("the water runs past RECT: widen it")
    pal = {tuple(int(v) for v in c) for c in lighting.palette_colors()}
    for c in RAMP:
        if rgb(c) not in pal:
            sys.exit(f"{c} isn't on the palette")
    fs = frames(region, mask)
    sheet = np.concatenate(fs, axis=1)
    Image.fromarray(sheet).save(OUT, optimize=True)
    print(f"wrote {FRAMES} water frames, {r - l}x{b - t}, {int(mask.sum())} water pixels")

    if "--preview" in sys.argv:
        out_dir = Path(sys.argv[sys.argv.index("--preview") + 1])
        out_dir.mkdir(parents=True, exist_ok=True)
        pad = 12
        crop = art[t - pad : b + pad, l - pad : r + pad, :3]
        shots = []
        for f in fs:
            img = crop.copy()
            m = f[..., 3] > 0
            img[pad : pad + (b - t), pad : pad + (r - l)][m] = f[m, :3]
            shots.append(Image.fromarray(img).resize((img.shape[1] * 5, img.shape[0] * 5), Image.NEAREST))
        shots[0].save(out_dir / "water.gif", save_all=True, append_images=shots[1:], duration=int(1000 / FPS), loop=0)
        print(f"preview in {out_dir / 'water.gif'}")


if __name__ == "__main__":
    main()
