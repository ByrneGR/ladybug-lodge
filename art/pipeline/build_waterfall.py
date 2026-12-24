"""Builds the waterfall's sheet and parts from its painting.

    .venv/bin/python art/pipeline/build_waterfall.py [--preview <dir>]

The painting (`art/source/waterfall/painting.webp`: a round pool rimmed in
pebbles, mossy boulders behind it, the water coming down between them in two
short steps, on magenta) is keyed off its magenta, box-averaged to `WIDTH`
wide (alpha weighted, so no fringe), its pixels at least half covered kept,
and each snapped to the game's palette, as the planter's painting was
(`docs/waterfall-plan.md`). From its colors it finds its parts: the falls
(the light, bluish water in the middle columns above the pool), the pool
(the saturated blues below them), the foam (the palest of the falls, the
steps' lips) and the rocks (the rest).

Its frames, side by side, are the manifest's
(`assets/content/things/waterfall.json`):
- `rest`: the painting as it is, the water still (Reduce Motion).
- `flow0` to `flow5`: streaks running down the falls `STREAK_STEP` rows a
  frame: every other column's water steps `STREAK_LIFT` up the falls' own
  colors (sorted dark to light) along a pattern that scrolls, so the painted
  steps hold still and the water moves over them; the foam at the falls'
  foot reshuffled. (Scrolling whole columns was tried in the mockup: it
  wobbled the steps' shapes.)
- `build0` to `build2`, the carpenter ants building it: the pool's rim half
  laid, its basin bare earth; the rim all round; the boulders up, the falls
  dry stone. The water's pixels become `dirt` (the basin) and `rock` (the
  falls), each by how light it was, so their shading holds.

Writes `art/source/thing_waterfall.png` and its parts,
`thing_waterfall_parts.png` (`build_things.py`'s gray levels: the pool its
`top`, facing up; the falls and foam its `skirt`, facing us; the rocks its
`pom`, rounded at their edges), which `build_things.py` turns into its maps;
and sets the manifest's `size`, `foot` and `pool` (the pool's middle and
half-widths on the canvas, where bugs can't walk once it's flowing).
Rerun `build_things.py` after it.
"""

from __future__ import annotations

import json
import math
import random
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art/source/waterfall/painting.webp"
SOURCE = ROOT / "art/source"
MANIFEST = ROOT / "assets/content/things/waterfall.json"
PALETTE_JSON = ROOT / "art/palette/palette.json"

# How wide it is in the jar: at 130 its rim stops short of the plots either
# side of its own, so it takes just the one (at 150 it'd take three).
WIDTH = 130

# How far up from its canvas's bottom its plot's foot is: the pool's middle
# row, so it sorts as the pool does and its rocks bed into the wall behind.
FOOT_UP = 13

# The flow: rows the streaks move a frame, how many steps up the falls'
# colors a streak lifts a pixel, and the pattern's period and streak length.
FLOW_FRAMES = 6
STREAK_STEP = 2
STREAK_LIFT = 2
STREAK_PERIOD = 12
STREAK_LENGTH = 4

PARTS = ["none", "top", "rim", "skirt", "leg", "pom", "outline"]


def palette() -> tuple[np.ndarray, list[str]]:
    # the Roly Poly's colors stay out of the water
    colors = [c for c in json.load(open(PALETTE_JSON))["colors"] if not c["name"].startswith(("slate", "iris", "peach"))]
    rgb = np.array([[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in colors], float)
    return rgb, [c["name"] for c in colors]


PAL, NAMES = palette()


def family(name: str) -> str:
    return re.sub(r"\d+$", "", name)


def lock(rgb: np.ndarray, allowed: np.ndarray | None = None) -> np.ndarray:
    """Each color to its nearest in the palette (or in [allowed])."""
    pal = PAL if allowed is None else allowed
    flat = rgb.reshape(-1, 3).astype(float)
    nearest = ((flat[:, None, :] - pal[None]) ** 2).sum(-1).argmin(1)
    return pal[nearest].reshape(rgb.shape).astype(np.uint8)


def ramp(name: str) -> np.ndarray:
    """A palette family's colors, dark to light."""
    cs = np.array([PAL[i] for i, n in enumerate(NAMES) if family(n) == name])
    lum = cs @ [0.3, 0.59, 0.11]
    return cs[np.argsort(lum)]


def cut_out() -> Image.Image:
    a = np.asarray(Image.open(SRC).convert("RGB")).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    key = (r > 150) & (b > 150) & (g < 110) & (abs(r - b) < 90)
    im = Image.fromarray(np.dstack([a, np.where(key, 0, 255)]).astype(np.uint8))
    return im.crop(im.getbbox())


def shrink(im: Image.Image, width: int) -> np.ndarray:
    h = round(im.height * width / im.width)
    a = np.asarray(im).astype(float)
    pre = a.copy()
    pre[..., :3] *= a[..., 3:4] / 255
    small = np.asarray(Image.fromarray(pre.astype(np.uint8)).resize((width, h), Image.BOX)).astype(float)
    alpha = small[..., 3]
    rgb = small[..., :3] / np.maximum(alpha[..., None], 1) * 255
    out = np.zeros((h, width, 4), np.uint8)
    out[..., :3] = lock(rgb.clip(0, 255))
    out[..., 3] = np.where(alpha >= 128, 255, 0)
    out[out[..., 3] == 0] = 0
    return out


def lum(rgb: np.ndarray) -> np.ndarray:
    return rgb[..., :3].astype(float) @ [0.3, 0.59, 0.11]


def masks(a: np.ndarray) -> dict[str, np.ndarray]:
    """The falls, the foam (their palest), the pool and the rocks, from the
    sprite's colors, and the rim: the rocks round the pool, below its top."""
    r, g, b, al = (a[..., i].astype(int) for i in range(4))
    h, w = al.shape
    solid = al > 0
    blue = (b > r + 40) & solid
    light = (g > 170) & (b > 190) & (b >= r) & solid
    ys, xs = np.mgrid[0:h, 0:w]
    middle = (xs > w * 0.3) & (xs < w * 0.65)
    falls = middle & (ys < h * 0.6) & (ys > h * 0.08) & (blue | light)
    pool = blue & (ys > h * 0.48) & ~falls
    water = falls | pool
    foam = water & (lum(a) > 225)
    rocks = solid & ~water
    pool_top = np.nonzero(pool.any(1))[0].min()
    return {
        "falls": falls,
        "pool": pool,
        "foam": foam,
        "rocks": rocks,
        "rim": rocks & (ys >= pool_top) & _near(pool, 8) & ~_near(falls, 3),
    }


def _near(mask: np.ndarray, reach: int) -> np.ndarray:
    out = mask.copy()
    for _ in range(reach):
        grown = out.copy()
        grown[1:] |= out[:-1]
        grown[:-1] |= out[1:]
        grown[:, 1:] |= out[:, :-1]
        grown[:, :-1] |= out[:, 1:]
        out = grown
    return out


def flow(a: np.ndarray, m: dict[str, np.ndarray], frame: int) -> np.ndarray:
    out = a.copy()
    falls = m["falls"]
    ys, xs = np.nonzero(falls & ~m["foam"])
    colors = sorted({tuple(a[y, x, :3]) for y, x in zip(*np.nonzero(falls))}, key=lambda c: lum(np.array(c)))
    rank = {c: i for i, c in enumerate(colors)}
    top = len(colors) - 1
    for y, x in zip(ys, xs):
        if x % 2:
            continue
        phase = (y - frame * STREAK_STEP + (x * 5 % STREAK_PERIOD)) % STREAK_PERIOD
        if phase < STREAK_LENGTH:
            i = rank[tuple(a[y, x, :3])]
            out[y, x, :3] = colors[min(top, i + STREAK_LIFT)]
    # The foam at the falls' foot, reshuffled: its pixels swap among
    # themselves, so the churn moves but stays where it is.
    rnd = random.Random(frame)
    fys, fxs = np.nonzero(falls)
    foot = fys.max()
    x0, x1 = fxs.min(), fxs.max()
    churn = [
        (y, x)
        for y, x in zip(*np.nonzero(m["foam"] | m["pool"]))
        if foot - 3 <= y <= foot + 2 and x0 - 2 <= x <= x1 + 2
    ]
    picks = [tuple(a[y, x, :3]) for y, x in churn]
    rnd.shuffle(picks)
    for (y, x), c in zip(churn, picks):
        out[y, x, :3] = c
    return out


def dried(a: np.ndarray, m: dict[str, np.ndarray]) -> np.ndarray:
    """The water's pixels as bare earth (the basin) and dry stone (the
    falls), each by how light it was."""
    out = a.copy()
    for name, fam in (("pool", "dirt"), ("falls", "rock")):
        mask = m[name]
        r = ramp(fam)
        if fam == "rock":
            r = r[[i for i, c in enumerate(r) if abs(c[0] - c[2]) < 30]]  # the grays
        lv = lum(a)[mask]
        lo, hi = lv.min(), lv.max()
        k = ((lv - lo) / max(1, hi - lo) * (len(r) - 1) * 0.75 + 0.5).astype(int)
        out[mask, :3] = r[np.clip(k, 0, len(r) - 1)].astype(np.uint8)
    return out


def keep(a: np.ndarray, mask: np.ndarray) -> np.ndarray:
    out = a.copy()
    out[~mask] = 0
    return out


def part_map(m: dict[str, np.ndarray], frame: str) -> np.ndarray:
    p = np.zeros(m["pool"].shape, np.uint8)
    p[m["rocks"]] = PARTS.index("pom")
    p[m["pool"]] = PARTS.index("top")
    p[m["falls"]] = PARTS.index("skirt")
    return p


# The stones waiting to be laid, by themselves, on the foot row: a heap of
# them and of boulders, the heap once the rim's done and once a boulder's
# gone, one of the rim's stones and a boulder.
STONES = ("heap", "heap1", "heap2", "stone", "boulder")
# Each of them: (which, across, down) from the foot, back to front. A stone
# is an oval cut from the painting's own (its middle and half-widths there).
CUTS = {"boulder": (43.5, 14.5, 9.0, 6.0), "round": (98.5, 31.5, 8.0, 5.5), "small": (34.5, 69.0, 5.5, 3.0)}
LAID = {
    "stone": [("small", 0, 0)],
    "boulder": [("boulder", 0, 0)],
    "heap2": [("round", 9, 0)],
    "heap1": [("boulder", -10, -1), ("round", 9, 0)],
    "heap": [("boulder", -10, -1), ("round", 9, 0), ("small", -15, 3), ("small", -2, 4), ("small", 10, 4)],
}


def stones(a: np.ndarray, fx: int, fy: int) -> dict[str, np.ndarray]:
    out = {}
    line = ramp("bark")[2]
    for name in STONES:
        f = np.zeros_like(a)
        for which, dx, dy in LAID[name]:
            cx, cy, rx, ry = CUTS[which]
            for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
                for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                    d = math.hypot((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry)
                    edge = math.hypot((x + 0.5 - cx) / (rx + 1), (y + 0.5 - cy) / (ry + 1))
                    q = (int(fy + dy + y - cy - ry), int(fx + dx + x - cx))
                    if d <= 1 and a[y, x, 3]:
                        f[q] = a[y, x]
                    elif edge <= 1:
                        f[q] = (*line[:3], 255)
        out[name] = f
    return out


def main() -> None:
    a = shrink(cut_out(), WIDTH)
    h, w = a.shape[:2]
    m = masks(a)
    dry = dried(a, m)
    ys = np.mgrid[0:h, 0:w][0]
    xs = np.mgrid[0:h, 0:w][1]
    half = xs < w * 0.45
    # The basin: the pool and the falls' foot in it, bare.
    basin = m["pool"] | m["falls"] & (ys >= np.nonzero(m["pool"].any(1))[0].min())
    frames = {
        "rest": a,
        **{f"flow{i}": flow(a, m, i) for i in range(FLOW_FRAMES)},
        "build0": keep(dry, m["rim"] & half | basin),
        "build1": keep(dry, m["rim"] | basin),
        "build2": dry,
        # Partway between, and the stones by themselves, as the ants lay
        # them (`art/pipeline/build_story.py`).
        "rim1": keep(dry, m["rim"] & (half | (xs > w * 0.82)) | basin),
        "rim2": keep(dry, m["rim"] & (half | (xs > w * 0.64)) | basin),
        "rocks1": keep(dry, m["rim"] | basin | m["rocks"] & (xs < w * 0.42)),
        **stones(a, w // 2, h - FOOT_UP),
    }
    manifest = json.load(open(MANIFEST))
    if list(frames) != manifest["frames"]:
        sys.exit(f"the manifest's frames must be {list(frames)}")
    sheet = np.concatenate(list(frames.values()), axis=1)
    parts = np.concatenate(
        [
            np.where(f[..., 3] > 0, PARTS.index("pom") if n in STONES else part_map(m, n), 0)
            for n, f in frames.items()
        ],
        axis=1,
    )
    Image.fromarray(sheet).save(SOURCE / "thing_waterfall.png", optimize=True)
    Image.fromarray((parts * 40).astype(np.uint8)).save(SOURCE / "thing_waterfall_parts.png", optimize=True)
    ys, xs = (v.astype(float) for v in np.nonzero(m["pool"]))
    manifest["size"] = [w, h]
    manifest["foot"] = [w // 2, h - FOOT_UP]
    manifest["pool"] = {
        "middle": [float(xs.min() + xs.max() + 1) / 2, float(ys.min() + ys.max() + 1) / 2],
        "half": [float(xs.max() - xs.min() + 1) / 2, float(ys.max() - ys.min() + 1) / 2],
    }
    # Left as it's laid out if nothing's new, so its story (build_story.py)
    # keeps a line for each key.
    if manifest != json.load(open(MANIFEST)):
        MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"wrote art/source/thing_waterfall.png: {len(frames)} frames of {w} x {h}; pool {manifest['pool']}")
    if "--preview" in sys.argv:
        out_dir = Path(sys.argv[sys.argv.index("--preview") + 1])
        out_dir.mkdir(parents=True, exist_ok=True)
        im = Image.fromarray(sheet)
        im.resize((im.width * 4, im.height * 4), Image.NEAREST).save(out_dir / "waterfall_sheet.png")


if __name__ == "__main__":
    main()
