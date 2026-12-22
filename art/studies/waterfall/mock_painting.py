"""The waterfall from its painting (art/source/waterfall/painting.webp), at
game scale, laid into the planter (docs/waterfall-plan.md, phase 1).

    .venv/bin/python art/studies/waterfall/mock_painting.py

Cuts the painting off its magenta, shrinks it to WIDTHS wide (box-averaged,
then each pixel snapped to the game's palette, as the planter's painting
was), and lays it into the planter's art (`assets/images/terrarium.png`,
unlit) against the lower wall and out on the open moss, with ladybugs for
size: a grown one wading (sunk and cut at the water's surface) and a young
one at the edge. The water moves: the falls' pixels scroll down within
their own shapes, the foam reshuffles and rings spread on the pool.
Writes to `out/`.
"""

from __future__ import annotations

import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = Path(__file__).resolve().parent / "out"
IMG = ROOT / "assets/images"
SRC = ROOT / "art/source/waterfall/painting.webp"
PALETTE = np.array(
    [[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]],
    float,
)
WIDTHS = (110, 130, 150)


def cut_out() -> Image.Image:
    """The painting with its magenta cleared, cropped to what's left."""
    a = np.asarray(Image.open(SRC).convert("RGB")).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    key = (r > 150) & (b > 150) & (g < 110) & (abs(r - b) < 90)
    out = np.dstack([a, np.where(key, 0, 255)]).astype(np.uint8)
    im = Image.fromarray(out)
    return im.crop(im.getbbox())


def lock(rgb: np.ndarray) -> np.ndarray:
    flat = rgb.reshape(-1, 3).astype(float)
    nearest = ((flat[:, None, :] - PALETTE[None]) ** 2).sum(-1).argmin(1)
    return PALETTE[nearest].reshape(rgb.shape).astype(np.uint8)


def shrink(im: Image.Image, width: int) -> Image.Image:
    """Box-averages [im] to [width] wide (alpha weighted, so no magenta or
    black fringe), keeps pixels at least half covered, snaps to the palette."""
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
    return Image.fromarray(out)


def masks(sprite: Image.Image) -> tuple[np.ndarray, np.ndarray]:
    """The falls (light, bluish-white pixels in the middle columns, above the
    pool) and the pool (the saturated blues), from the sprite's colors."""
    a = np.asarray(sprite).astype(int)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    h, w = al.shape
    blue = (b > r + 40) & (al > 0)
    light = (g > 170) & (b > 190) & (b >= r)
    ys, xs = np.mgrid[0:h, 0:w]
    middle = (xs > w * 0.3) & (xs < w * 0.65)
    falls = middle & (ys < h * 0.6) & (ys > h * 0.08) & (blue | light) & (al > 0)
    pool = blue & (ys > h * 0.48) & ~falls
    return falls, pool


def flow(sprite: Image.Image, falls: np.ndarray, pool: np.ndarray, frame: int) -> Image.Image:
    """[sprite] at [frame] of the flow: each fall column's pixels scrolled
    down 2 rows a frame within the falls; the foam under them reshuffled;
    rings spreading on the pool from the foot of the lower fall."""
    a = np.asarray(sprite).copy()
    h, w = falls.shape
    # Streaks running down the falls, 2 rows a frame: each pixel of the
    # sheet steps up or down the falls' own colors (sorted light to dark) by
    # a pattern that scrolls, so the painted shapes hold still and the
    # water moves over them. The palest (foam, the lips) stays put.
    base = np.asarray(sprite)
    ys, xs = np.nonzero(falls)
    ramp = sorted({tuple(base[y, x, :3]) for y, x in zip(ys, xs)}, key=lambda c: 0.3 * c[0] + 0.6 * c[1] + 0.1 * c[2])
    rank = {c: i for i, c in enumerate(ramp)}
    top = len(ramp) - 1
    for y, x in zip(ys, xs):
        i = rank[tuple(base[y, x, :3])]
        if i >= top - 1:
            continue
        if x % 2:
            continue
        phase = (y - frame * 2 + (x * 5 % 12)) % 12
        if phase < 4:
            a[y, x, :3] = ramp[min(top - 1, i + 2)]
    rnd = random.Random(frame)
    fys, fxs = np.nonzero(falls)
    foot = fys.max() if len(fys) else h // 2
    fx0, fx1 = (fxs.min(), fxs.max()) if len(fxs) else (w // 3, 2 * w // 3)
    whites = [a[y, x].copy() for y, x in zip(*np.nonzero(falls)) if a[y, x, 0] > 220][:40]
    for y in range(foot - 1, foot + 4):
        for x in range(fx0 - 2, fx1 + 3):
            if 0 <= y < h and 0 <= x < w and pool[y, x] and whites and rnd.random() < (0.6 if y < foot + 2 else 0.25):
                a[y, x] = whites[rnd.randrange(len(whites))]
    cx = (fx0 + fx1) / 2
    pale = np.array([*PALETTE[np.argmin(((PALETTE - [170, 220, 251]) ** 2).sum(1))], 255], np.uint8)
    for k in range(2):
        t = ((frame / 12) + k / 2) % 1
        rr = 6 + t * w * 0.32
        for ang in range(0, 180, 4):
            x = int(cx + math.cos(math.radians(ang)) * rr)
            y = int(foot + 3 + math.sin(math.radians(ang)) * rr * 0.36)
            if 0 <= y < h and 0 <= x < w and pool[y, x] and (ang // 4 + k) % 3:
                a[y, x] = pale
    return Image.fromarray(a)


def sprite_frame(path: Path, stage: int, pose: str) -> Image.Image:
    m = json.load(open(ROOT / "assets/content/critters/ladybug.json"))
    i = m["stages"][stage]["poses"].index(pose)
    return Image.open(path).convert("RGBA").crop((i * 76, 0, i * 76 + 76, 68))


def paste_foot(canvas: Image.Image, im: Image.Image, foot, at, cut_from: int | None = None) -> None:
    if cut_from is not None:
        a = np.array(im)
        a[cut_from:, :, 3] = 0
        im = Image.fromarray(a)
    canvas.alpha_composite(im, (int(at[0] - foot[0]), int(at[1] - foot[1])))


def shadow_under(canvas: Image.Image, sprite: Image.Image, at) -> None:
    """A soft contact shadow round the sprite's base: its bottom rows,
    spread a pixel and darkened onto the moss."""
    a = np.asarray(sprite)[..., 3] > 0
    h, w = a.shape
    base = np.asarray(canvas).copy()
    for y in range(h):
        for x in range(w):
            if not a[y, x]:
                near = a[max(0, y - 2) : y + 1, max(0, x - 2) : x + 3].any()
                if near and y > h * 0.4:
                    py, px = at[1] + y, at[0] + x
                    if 0 <= py < base.shape[0] and 0 <= px < base.shape[1] and (x + y) % 2 == 0:
                        base[py, px, :3] = (base[py, px, :3] * 0.78).astype(np.uint8)
    canvas.paste(Image.fromarray(base))


def place(sprite_img: Image.Image, falls, pool, frame: int, center_x: int, bottom_y: int, bugs: bool, props=()) -> Image.Image:
    """The planter with the waterfall's bottom middle at (center_x, bottom_y)."""
    canvas = Image.open(IMG / "terrarium.png").convert("RGBA")
    w, h = sprite_img.size
    at = (center_x - w // 2, bottom_y - h)
    for p in props:
        if p["y"] < bottom_y - h * 0.5:
            paste_foot(canvas, p["im"], p["foot"], (p["x"], p["y"]))
    shadow_under(canvas, sprite_img, at)
    canvas.alpha_composite(flow(sprite_img, falls, pool, frame), at)
    if bugs:
        pys, pxs = np.nonzero(pool)
        mid_y = int(np.median(pys)) + at[1]
        bx, sink = center_x + w // 6, 13
        bug = sprite_frame(IMG / "critters/ladybug_left.png", 3, "giggle0")
        paste_foot(canvas, bug, (38, 68 - sink), (bx, mid_y + 4), cut_from=68 - sink)
        young = sprite_frame(IMG / "critters/ladybug_adolescent.png", 2, "curious")
        paste_foot(canvas, young, (38, 68), (center_x - w // 2 - 8, bottom_y - 4))
    for p in props:
        if p["y"] >= bottom_y - h * 0.5:
            paste_foot(canvas, p["im"], p["foot"], (p["x"], p["y"]))
    return canvas


def big(im: Image.Image, k: int) -> Image.Image:
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    cut = cut_out()
    fern = Image.open(IMG / "plants/fern_grown.png").convert("RGBA")
    tramp = Image.open(IMG / "things/trampoline.png").convert("RGBA").crop((0, 0, 52, 24))
    props = [
        {"im": fern, "foot": (50, 61), "x": 291, "y": 376},
        {"im": tramp, "foot": (26, 23), "x": 291, "y": 535},
    ]
    sizes = []
    for width in WIDTHS:
        s = shrink(cut, width)
        s.save(OUT / f"waterfall_{width}.png")
        falls, pool = masks(s)
        sizes.append((width, s, falls, pool))
        # Against the lower wall: its back rocks bedded at the wall's foot.
        wall = place(s, falls, pool, 0, 175, 429 + int(s.height * 0.62), True, props)
        big(wall, 2).save(OUT / f"wall_{width}.png")
        box = (175 - 95, 429 - 80, 175 + 95, 429 + int(s.height * 0.62) + 20)
        big(wall.crop(box), 4).save(OUT / f"wall_{width}_close.png")
        # Out on the open moss of the front terrace.
        free = place(s, falls, pool, 0, 160, 560, True, props)
        big(free, 2).save(OUT / f"open_{width}.png")
    # The flow loop at the middle size.
    width, s, falls, pool = sizes[1]
    bottom = 429 + int(s.height * 0.62)
    box = (175 - 85, 429 - 70, 175 + 85, bottom + 20)
    frames = [big(place(s, falls, pool, f, 175, bottom, True, props).crop(box), 4).convert("P", palette=Image.ADAPTIVE) for f in range(12)]
    frames[0].save(OUT / "flow.gif", save_all=True, append_images=frames[1:], duration=110, loop=0)
    m = np.zeros(s.size[::-1] + (4,), np.uint8)
    m[falls] = (255, 40, 40, 255)
    m[pool] = (0, 120, 255, 255)
    big(Image.fromarray(m), 4).save(OUT / "masks.png")
    print("wrote", sorted(p.name for p in OUT.iterdir()), [(wd, sp.size) for wd, sp, _, _ in sizes])


if __name__ == "__main__":
    main()
