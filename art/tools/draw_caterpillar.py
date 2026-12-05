"""Draws the placeholder caterpillar sheet and its parts sheet, on the
palette: a plump dusk-purple caterpillar with a cream face, five segments,
crawling in a wave from tail to head. Placeholder art for the foundation
spike (docs/spike-plan.md, step 3): replace it with hand-drawn art.

    .venv/bin/python art/tools/draw_caterpillar.py

Writes art/source/caterpillar.png and art/source/caterpillar_parts.png,
one frame per pose in its manifest (assets/content/critters/caterpillar.json).
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PALETTE = {c["name"]: tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)) for c in json.loads((ROOT / "art/palette/palette.json").read_text())["colors"]}
W, H = 30, 14
# Parts sheet keys (art/pipeline/parts.py).
KEY = {"dome": (255, 0, 0), "round_dome": (255, 128, 0), "small_dome": (255, 255, 0), "flat": (0, 255, 0), "outline": (0, 0, 0)}
# A mark (the eye) is its part's key at half brightness.
MARK_OF = {"round_dome": (128, 64, 0)}

POSES = ["rest", "breathe", "blink", "twitch", "walk0", "walk1", "walk2", "walk3"]


def frame(pose: str):
    names = np.full((H, W), "", object)
    part = np.full((H, W), "", object)
    # Segments tail (left) to head (right): x middle, radius, lift.
    xs = [5, 9, 13, 17]
    lifts = [0, 0, 0, 0]
    sink = 1 if pose == "breathe" else 0
    if pose.startswith("walk"):
        k = int(pose[-1])
        # A hump travels tail to head.
        lifts = [[2, 1, 0, 0], [1, 2, 1, 0], [0, 1, 2, 1], [0, 0, 1, 2]][k]
        xs = [x + [0, 0, 1, 1][k] for x in xs]
    head = (xs[-1] + 6, 6 + sink)
    yy, xx = np.mgrid[0:H, 0:W]
    for i, (cx, lift) in enumerate(zip(xs, lifts)):
        cy = 8 - lift + sink
        r = 3.2
        m = (xx + 0.5 - cx) ** 2 + ((yy + 0.5 - cy) * 1.1) ** 2 <= r * r
        m &= names == ""
        d = ((xx + 0.5 - (cx - 1.2)) ** 2 + (yy + 0.5 - (cy - 1.4)) ** 2) ** 0.5
        shade = np.select([d < 1.3, d < 2.6, d < 3.6], ["dusk4", "dusk3", "dusk2"], "dusk1")
        names[m] = shade[m]
        part[m] = "dome" if i % 2 == 0 else "small_dome"
        # Little feet under each segment.
        fy = min(H - 2, int(cy + 3))
        for fx in (cx - 1, cx + 1):
            if 0 <= fx < W and names[fy + 1, int(fx)] == "" and lift == 0:
                names[fy + 1, int(fx)] = "chitin1"
                part[fy + 1, int(fx)] = "flat"
    hx, hy = head
    r = 4.2
    m = (xx + 0.5 - hx) ** 2 + (yy + 0.5 - hy) ** 2 <= r * r
    names[m] = "dusk3"
    d = ((xx + 0.5 - (hx - 1.5)) ** 2 + (yy + 0.5 - (hy - 1.8)) ** 2) ** 0.5
    names[m & (d < 1.6)] = "dusk4"
    # Cream face toward the front.
    face = m & (xx + 0.5 > hx - 0.5) & (yy + 0.5 > hy - 2.5)
    names[face] = "cream2"
    part[m] = "round_dome"
    # Eye and cheek.
    if pose != "blink":
        names[hy - 1, hx + 1] = "chitin0"
        part[hy - 1, hx + 1] = "round_dome:mark"
    else:
        names[hy - 1, hx + 1] = "cream1"
    names[hy + 1, hx + 2] = "blush0"
    # Antennae.
    tip = 1 if pose == "twitch" else 0
    for ax, ay in ((hx - 1, hy - 5), (hx + 1, hy - 5 - tip)):
        names[ay + 1 : hy - 3, ax] = "chitin1"
        part[ay + 1 : hy - 3, ax] = "flat"
        names[ay, ax] = "dusk4"
        part[ay, ax] = "small_dome"
    # Outline round everything.
    filled = names != ""
    padded = np.pad(filled, 1)
    edge = padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
    edge &= ~filled
    names[edge] = "chitin0"
    part[edge] = "outline"
    return names, part


def main() -> None:
    sheet = np.zeros((H, W * len(POSES), 4), np.uint8)
    parts = np.zeros_like(sheet)
    for i, pose in enumerate(POSES):
        names, part = frame(pose)
        for (y, x), n in np.ndenumerate(names):
            if n:
                sheet[y, i * W + x] = (*PALETTE[n], 255)
                key = part[y, x]
                rgb = MARK_OF[key.split(":")[0]] if key.endswith(":mark") else KEY[key]
                parts[y, i * W + x] = (*rgb, 255)
    Image.fromarray(sheet).save(ROOT / "art/source/caterpillar.png")
    Image.fromarray(parts).save(ROOT / "art/source/caterpillar_parts.png")
    print("wrote art/source/caterpillar.png and caterpillar_parts.png")


if __name__ == "__main__":
    main()
