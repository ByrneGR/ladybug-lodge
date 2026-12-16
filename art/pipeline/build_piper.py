"""Cuts Piper, the opening's courier, out of her painting.

`art/source/piper/piper_reference.webp` is Piper on her dragonfly,
painted as pixel art blown up about 7.7 times on a green ground. This
samples it back down to its own pixels (`PITCH`, `PHASE`), cuts the ground
away, crops it and writes, under `assets/images/intro/`:

- `piper.png`: her and the dragonfly, wings taken off and the basket
  empty, so the game's own egg can ride in it.
- `piper_basket.png`: the basket's front, drawn over the egg, so it sits
  down inside.
- `piper_wings.png`: the four wings, `FLAPS` frames side by side, each
  folded toward its root by that frame's share (front and hind pairs out
  of step).
- `piper_portrait.png` and `piper_portrait_talk.png`: her face for
  the dialogue box, smiling with her mouth shut, then open.

The sizes and where the egg sits are `IntroArt`'s (`lib/intro/intro_art.dart`):
keep them in step. Run with `--write`; `--preview <dir>` writes big copies.
"""

import argparse
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source/piper/piper_reference.webp"
OUT = ROOT / "assets/images/intro"

# The painting's pixel grid: its pitch and where its first cell starts,
# across and down (fit to the painting's edges).
PITCH = (7.67, 7.845)
PHASE = (3.0, 4.5)
GROUND = np.array([70, 93, 51])

# Where to crop the sampled painting: her and her wings, a pixel spare.
CROP = (11, 13, 161, 135)  # left, top, right, bottom

# In the sampled painting: the painted egg (an oval, emptied to the
# basket's shadowed lining), and the basket's front (from its lip down).
EGG = (68, 80.5, 6.5, 5)  # cx, cy, rx, ry
LINING = (72, 74, 38)
BASKET_FRONT = (53, 84, 80, 99)  # left, top, right, bottom
# Where the game's egg sits in the basket: its middle and its bottom.
EGG_SEAT = (68, 92)

# Her face, for the portrait (a square), and her mouth.
FACE = (77, 14, 123)  # left, top, right (as tall as wide)
MOUTH = (102, 50, 108, 53)  # left, top, right, bottom
SKIN = (240, 212, 172)
LIP = (58, 26, 40)
SMILE = [(103, 50), (104, 51), (105, 51), (106, 50)]

# The wings' fold, frame by frame: front pair, hind pair.
# A pixel inside each wing: front left, front right, hind left, hind right.
WING_SEEDS = [(40, 70), (145, 60), (45, 122), (115, 118)]
# The row the dragonfly's body runs along: wings above it are the front pair.
BODY_ROW = 98
FLAPS = [(1.0, 0.75), (0.85, 0.9), (0.7, 1.0), (0.85, 0.9)]


def sample(im):
    """The painting at one pixel per cell: each cell's middle's median."""
    (px, py), (ox, oy) = PITCH, PHASE
    xs = np.arange(ox - px, im.shape[1], px)
    ys = np.arange(oy - py, im.shape[0], py)
    out = np.zeros((len(ys) - 1, len(xs) - 1, 3), np.uint8)
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            x0, x1 = max(round(xs[i] + 2), 0), round(xs[i + 1] - 2)
            y0, y1 = max(round(ys[j] + 2), 0), round(ys[j + 1] - 2)
            block = im[y0:y1, x0:x1].reshape(-1, 3)
            if len(block):
                out[j, i] = np.median(block, 0)
    return out


def ground(a):
    """The ground: every ground-green pixel reached from the edges."""
    h, w, _ = a.shape
    near = np.abs(a.astype(int) - GROUND).sum(2) < 45
    seen = np.zeros((h, w), bool)
    todo = deque((y, x) for y in range(h) for x in (0, w - 1))
    todo.extend((y, x) for x in range(w) for y in (0, h - 1))
    while todo:
        y, x = todo.popleft()
        if 0 <= y < h and 0 <= x < w and near[y, x] and not seen[y, x]:
            seen[y, x] = True
            todo.extend([(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)])
    return seen


def wing_mask(rgba):
    """The wings: each one's membrane (every light pixel reached from its
    seed without crossing a dark one) and the outline round it. Returns
    the wings whole, each on its own, and what to take off the body (the
    outline it shares with the body stays there too)."""
    c = rgba[..., :3].astype(int)
    opaque = rgba[..., 3] > 0
    light = opaque & (c.sum(2) > 330)
    dark = opaque & ~light
    h, w = light.shape

    def grow(m):
        out = m.copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                out |= np.roll(np.roll(m, dy, 0), dx, 1)
        return out

    wings = []
    for sx, sy in WING_SEEDS:
        m = np.zeros((h, w), bool)
        todo = deque([(sy, sx)])
        while todo:
            y, x = todo.popleft()
            if 0 <= y < h and 0 <= x < w and light[y, x] and not m[y, x]:
                m[y, x] = True
                todo.extend([(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)])
        wings.append(m)
    membrane = np.any(wings, 0)
    outline = dark & grow(membrane)
    body = opaque & ~membrane & ~outline
    shared = outline & grow(body)
    each = [m | (outline & grow(m)) for m in wings]
    return each, membrane | (outline & ~shared)


def folded(layer, wing, share):
    """[layer]'s [wing] pixels squeezed toward its root row by [share]."""
    ys = np.where(wing.any(1))[0]
    top, bottom = ys.min(), ys.max()
    body_row = BODY_ROW  # wings above it fold down to their bottom; below, up
    up = (top + bottom) / 2 < body_row
    root = bottom if up else top
    out = np.zeros_like(layer)
    for y in range(layer.shape[0]):
        src = round(root + (y - root) / share)
        if top <= src <= bottom:
            row = np.where(wing[src, :, None], layer[src], 0)
            out[y] = np.where(row[:, 3:] > 0, row, out[y])
    return out


def build():
    im = np.array(Image.open(SOURCE).convert("RGB"))
    a = sample(im)
    rgba = np.dstack([a, np.where(ground(a), 0, 255)]).astype(np.uint8)

    # The portrait, from the full painting (the egg doesn't show in it).
    left, top, right = FACE
    side = right - left
    face = rgba[top : top + side, left:right].copy()
    shut = face.copy()
    l, t, r, b = MOUTH
    shut[t - top : b - top, l - left : r - left, :3] = SKIN
    for x, y in SMILE:
        shut[y - top, x - left, :3] = LIP

    # The basket emptied.
    cx, cy, rx, ry = EGG
    for y in range(rgba.shape[0]):
        for x in range(rgba.shape[1]):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1:
                rr, gg, _ = rgba[y, x, :3].astype(int)
                if not gg > rr + 10:
                    rgba[y, x, :3] = LINING

    basket = np.zeros_like(rgba)
    l, t, r, b = BASKET_FRONT
    basket[t:b, l:r] = rgba[t:b, l:r]

    # The wings off the body, folded frame by frame.
    parts, only = wing_mask(rgba)
    wings = np.where(np.any(parts, 0)[..., None], rgba, 0).astype(np.uint8)
    body = np.where(only[..., None], 0, rgba).astype(np.uint8)
    solid = body[..., 3] > 0
    company = sum(
        np.roll(np.roll(solid, dy, 0), dx, 1)
        for dy in (-1, 0, 1)
        for dx in (-1, 0, 1)
        if dy or dx
    )
    body[solid & (company == 0)] = 0
    frames = []
    for front, hind in FLAPS:
        frame = np.zeros_like(rgba)
        for wing in parts:
            xs = np.where(wing.any(0))[0]
            rear = xs.mean() < 85
            ys = np.where(wing.any(1))[0]
            is_front = ys.mean() < BODY_ROW
            share = front if is_front else hind
            if rear:
                share = min(1.0, share + 0.1)
            f = folded(wings, wing, share)
            frame = np.where(f[..., 3:] > 0, f, frame)
        frames.append(frame)

    l, t, r, b = CROP

    def crop(x):
        return x[t:b, l:r]

    return {
        "piper.png": crop(body),
        "piper_basket.png": crop(basket),
        "piper_wings.png": np.concatenate([crop(f) for f in frames], 1),
        "piper_portrait.png": shut,
        "piper_portrait_talk.png": face,
    }, (EGG_SEAT[0] - l, EGG_SEAT[1] - t)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--preview")
    args = ap.parse_args()
    if not args.write and not args.preview:
        ap.print_help()
        return 1
    images, seat = build()
    for name, a in images.items():
        img = Image.fromarray(a)
        if args.write:
            img.save(OUT / name)
        if args.preview:
            Path(args.preview).mkdir(parents=True, exist_ok=True)
            img.resize((img.width * 6, img.height * 6), Image.NEAREST).save(
                Path(args.preview) / name
            )
        print(name, img.size)
    print("egg seat", seat)
    return 0


if __name__ == "__main__":
    sys.exit(main())
