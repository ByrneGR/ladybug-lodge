"""Bakes Scout's visit for the game: her frames and the track they play to.

Her visit (she flies in with an egg, hands it over and leaves) is acted by
a puppet cut from her painting (`art/studies/scout_visit/puppet.py`,
`flight.py`, `animatic.py`: the study the visit was worked out in). The
game doesn't run the puppet; this plays the visit through once and writes
what the game shows (`ScoutVisit`, `lib/scene/scout_visit.dart`):

- `assets/images/visitors/scout_visit.png`: every different picture of her
  and her dragonfly, one each `STEP` frames of the visit (it plays on
  twos, as drawn animation does), side by side in rows of `COLUMNS`, each
  in a cell `CELL` big with her middle at `ANCHOR`. Where she's her full
  size her tilt is drawn in (turned cleanly as pixel art); smaller, out
  past the window, the game turns and scales her picture itself.

Her painting is too big beside the jar's bugs (her dragonfly three ladybugs
long), so every picture is brought down to `SHRINK` of it (`shrunk`), as
pixel art: each pixel takes the colour most of its patch of the painting
has, the outline's dark ink winning where it has a fair share so lines
don't break, and the wings keep their soft see-through. The track is
brought in with her, about her dragonfly's feet (`by_feet`), so she still
stands on the sill and the moss and the egg still leaves her hand.
- `assets/scout/visit.json`: the track. `fps`; `cell`, `anchor` and
  `columns` of the sheet; `feet` (how far under her middle her dragonfly's
  feet are); `rest` (where the egg comes to rest, which the game moves to
  a free spot, and her with it); `events` (the seconds things happen at);
  and `frames`, one a frame of the visit: the sheet's cell, her middle
  (x, y in the jar's pixels), her size, her tilt in degrees (0 where it's
  drawn in), her stretch along her way, how much of the game's move to
  the free spot she takes (0 on the sill, 1 on the moss), the row her
  shadow falls on, and the egg's foot once it's out of her basket and
  until it rests (else nulls).

Run with `--write`.
"""

import argparse
import hashlib
import json
import sys

import numpy as np
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/studies/scout_visit"))

import animatic as A  # noqa: E402
import flight as F  # noqa: E402
import puppet as U  # noqa: E402

STEP = 2
COLUMNS = 16
# The part of the puppet's canvas she's ever in, with room to spare: ten
# pixels of it make seven of hers, so its sides are tens, and her
# dragonfly's feet are on a line between two patches.
BOX = (39, 30, 199, 180)
# Her size beside the jar's bugs, in tenths of her painting's.
TENTHS = 7
SHRINK = TENTHS / 10
CELL = ((BOX[2] - BOX[0]) * TENTHS // 10, (BOX[3] - BOX[1]) * TENTHS // 10)
# How far under her middle her feet are, and her middle in a cell.
FEET = 34
ANCHOR = (
    (F.ANCHOR[0] - BOX[0]) * TENTHS // 10,
    (F.ANCHOR[1] + F.FEET_UNDER - BOX[1]) * TENTHS // 10 - FEET,
)
# Ink: colours this dark are outline, and win a pixel with this share of
# its patch.
INK_BELOW = 70
INK_SHARE = 0.35


def shrunk(img):
    """`img` at `SHRINK` of its size, as pixel art."""
    a = np.asarray(img).astype(np.int64)
    h, w = a.shape[:2]
    rows, cols = h * TENTHS // 10, w * TENTHS // 10
    patches = (
        a.repeat(TENTHS, 0)
        .repeat(TENTHS, 1)
        .reshape(rows, 10, cols, 10, 4)
        .transpose(0, 2, 1, 3, 4)
        .reshape(rows, cols, 100, 4)
    )
    out = np.zeros((rows, cols, 4), np.uint8)
    solid = patches[..., 3] >= 250
    cover = solid.mean(-1)
    alpha = patches[..., 3].mean(-1)
    for y, x in zip(*np.nonzero(alpha >= 20)):
        px = patches[y, x]
        if cover[y, x] >= 0.5:
            rgb = px[solid[y, x]][:, :3]
            keys, counts = np.unique(
                rgb[:, 0] << 16 | rgb[:, 1] << 8 | rgb[:, 2], return_counts=True
            )
            colours = np.stack([keys >> 16, keys >> 8 & 255, keys & 255], -1)
            dark = colours @ np.array([0.3, 0.59, 0.11]) < INK_BELOW
            if counts[dark].sum() >= INK_SHARE * 100 or dark.all():
                pick = np.argmax(np.where(dark, counts, 0))
            else:
                pick = np.argmax(np.where(dark, 0, counts))
            out[y, x] = (*colours[pick], 255)
        else:
            weight = px[:, 3].astype(float)
            rgb = (px[:, :3] * weight[:, None]).sum(0) / weight.sum()
            out[y, x] = (*rgb.round(), round(alpha[y, x]))
    return Image.fromarray(out)


def by_feet(placing, point):
    """A point of the study's by her, brought in toward her feet as she's
    shrunk."""
    x, y = placing["at"]
    feet = y + F.FEET_UNDER * placing["size"]
    return (x + (point[0] - x) * SHRINK, feet + (point[1] - feet) * SHRINK)


def picture(pose, placing):
    img = U.draw(pose)
    if placing["size"] >= 0.995 and round(placing["pitch"]):
        img = U.turned(img, round(placing["pitch"]), F.ANCHOR)
    box = img.getbbox()
    if box[0] < BOX[0] or box[1] < BOX[1] or box[2] > BOX[2] or box[3] > BOX[3]:
        raise SystemExit(f"she's outside her cell: {box}")
    return shrunk(img.crop(BOX))


def weight(show, t):
    """How much of the game's move to the egg's free spot she takes: none
    on the sill, all of it on the moss, eased across her flutter down and
    her way out."""
    if show is F.FLY_IN:
        return 0.0
    if show is F.HOP:
        return F.smooth((t - F.HOP_LIFT) / (F.HOP_LAND - F.HOP_LIFT))
    if show is A.OUT:
        return 1 - F.smooth((t - (F.LIFT + 3.0)) / 0.7)
    return 1.0


def build():
    cells, order, frames = {}, [], []
    held = rest = None
    for i, (show, t, pose, placing) in enumerate(A.SCOUT):
        if i % STEP == 0:
            img = picture(pose, placing)
            key = hashlib.md5(img.tobytes()).hexdigest()
            if key not in cells:
                cells[key] = len(order)
                order.append(img)
            held = cells[key]
        baked = placing["size"] >= 0.995
        ground = show.ground(t) if callable(show.ground) else show.ground
        egg = A.egg(i / A.FPS, (show, t, pose, placing))
        resting = i / A.FPS - A.H0 >= A.DOWN
        if egg is not None:
            egg = by_feet(placing, egg)
        if rest is None and resting:
            rest = by_feet(placing, A.EGG_REST)
        lift = (F.FEET_UNDER - FEET) * placing["size"]
        frames.append(
            [
                held,
                round(placing["at"][0], 2),
                round(placing["at"][1] + lift, 2),
                round(placing["size"], 4),
                0 if baked else round(placing["pitch"], 2),
                round(placing["stretch"], 4),
                round(weight(show, t), 3),
                ground,
                None if egg is None or resting else round(egg[0], 2),
                None if egg is None or resting else round(egg[1], 2),
            ]
        )
    rows = -(-len(order) // COLUMNS)
    sheet = Image.new("RGBA", (COLUMNS * CELL[0], rows * CELL[1]))
    for n, img in enumerate(order):
        sheet.paste(img, ((n % COLUMNS) * CELL[0], (n // COLUMNS) * CELL[1]))
    out = F.LIFT + A.O0
    track = {
        "fps": A.FPS,
        "cell": list(CELL),
        "anchor": list(ANCHOR),
        "columns": COLUMNS,
        "feet": FEET,
        "rest": [round(rest[0], 2), round(rest[1], 2)],
        "events": {
            # She's near enough to make out; her feet touch the sill; she
            # springs off it; touches the moss; the egg hops from the
            # basket; she catches it; it rests on the moss; she springs
            # up; she waves; she's gone.
            "seen": round(A.TOUCH - 2.6, 2),
            "sill": round(A.TOUCH, 2),
            "hop": round(A.STARTS[1] + F.HOP_LIFT - 0.4, 2),
            "moss": round(A.MOSSED, 2),
            "pop": round(A.H0 + A.POP, 2),
            "catch": round(A.H0 + A.CATCH, 2),
            "rest": round(A.H0 + A.DOWN, 2),
            "lift": round(out, 2),
            "wave": round(out + 1.05, 2),
            "gone": round(A.GONE, 2),
        },
        "frames": frames,
    }
    return sheet, track


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    sheet, track = build()
    print(f"{sheet.size[0]}x{sheet.size[1]} sheet, {len(track['frames'])} frames")
    if not args.write:
        return
    image = ROOT / "assets/images/visitors/scout_visit.png"
    sheet.save(image, optimize=True)
    out = ROOT / "assets/scout/visit.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps(track, separators=(",", ":")) + "\n")
    print(f"wrote {image.relative_to(ROOT)} and {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
