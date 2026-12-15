"""Draws the ladder the jar's visitors climb in and out by, from data, on
the palette, at fine pixels.

    python art/source/draw_ladder.py

A bamboo ladder standing on the floor beside the planter's left side and
leaning on its side rim just over its front corner, clear of the tool bar.
It faces us (as pixel games draw them, though it leans on the side), so
its rungs read and an ant climbs it with its back to us: two rails `RAILS`
either side of its middle line, which runs from its foot (`FOOT`) up to its
top (`TOP`), leaning `SLANT` across a row; `RUNGS` rungs `RUNG` rows apart
up that line, the top one at the rim, where a climbing ant's feet stop.
The rails are round and lit from the left, a node ring on them now and then
(`NODE_EVERY`), each rung lashed to them with cream twine.

Its sheet is two frames side by side: beside the left side, then the same
mirrored, for the right (its canvas mirrored across the art's middle). In
its own pixels, its canvas at `ORIGIN` in the jar. Keep `SIZE`, `ORIGIN`,
`FOOT`, `TOP`, `RUNG` and `RUNGS` in step with `Ladder` in
`lib/scene/ladder.dart`, and `RAILS`, `RUNG` and `SLANT` with
`draw_carpenter_ants.py`'s (a test checks the rungs).

Writes `art/source/ladder.png` and its parts (`ladder_parts.png`, the
visitors' `PARTS` as gray levels); `art/pipeline/build_visitors.py` makes
its maps.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
PARTS = ["none", "gaster", "thorax", "head", "hat", "leg", "hammer", "mark", "outline", "pants"]

SIZE = (50, 106)
ORIGIN = (-25, 536)
FOOT = (-6, 638)
TOP = (4, 548)
RUNG = 9
RUNGS = 10
SLANT = (TOP[0] - FOOT[0]) / (FOOT[1] - TOP[1])
RAILS = 17
# How far its rails run on past its top rung, rows.
PAST = 9
NODE_EVERY = 14
OUTLINE = "bark3"

RAIL = ["bark13", "bark12", "bark9"]
RUNG_ROWS = ["bark12", "bark8"]
NODE = ["bark10", "bark8", "bark7"]
TWINE = ["cream2", "cream1"]


def draw() -> tuple[list[list[str]], list[list[str]]]:
    w, h = SIZE
    color = [["" for _ in range(w)] for _ in range(h)]
    part = [["none" for _ in range(w)] for _ in range(h)]

    def put(x: int, y: int, name: str, what: str) -> None:
        if 0 <= x < w and 0 <= y < h:
            color[y][x] = name
            part[y][x] = what

    fx, fy = FOOT[0] - ORIGIN[0], FOOT[1] - ORIGIN[1]

    def middle(y: float) -> float:
        """Its middle line's x on row [y], on its canvas."""
        return fx + (fy - y) * SLANT

    top = fy - RUNGS * RUNG - PAST
    # The rungs: two rows each, their tops where an ant's feet go.
    for k in range(1, RUNGS + 1):
        y = fy - k * RUNG
        for dy, name in ((-1, OUTLINE), (0, RUNG_ROWS[0]), (1, RUNG_ROWS[1]), (2, OUTLINE)):
            m = middle(y + dy)
            for x in range(math.floor(m - RAILS + 2), math.ceil(m + RAILS - 1)):
                put(x, y + dy, name, "outline" if name == OUTLINE else "hammer")
    # The rails, over the rungs' ends, outlined, rounded at the top.
    for side in (-1, 1):
        for y in range(top - 1, fy + 2):
            cx = round(middle(y + 0.5) + side * RAILS - 0.5)
            if y == top - 1:
                put(cx, y, OUTLINE, "outline")
                continue
            put(cx - 2, y, OUTLINE, "outline")
            put(cx + 2, y, OUTLINE, "outline")
            ring = (y - top) % NODE_EVERY == NODE_EVERY - 1
            for i, dx in enumerate((-1, 0, 1)):
                name = (NODE if ring else RAIL)[i]
                if y == top and dx != 0:
                    name = OUTLINE
                put(cx + dx, y, name, "outline" if name == OUTLINE else "leg")
    # Twine lashing each rung to the rails.
    for k in range(1, RUNGS + 1):
        y = fy - k * RUNG
        for side in (-1, 1):
            cx = round(middle(y + 0.5) + side * RAILS - 0.5)
            put(cx - side * 2, y, TWINE[0], "mark")
            put(cx - side * 2, y + 1, TWINE[1], "mark")
            put(cx, y, TWINE[0], "mark")
            put(cx + side, y + 1, TWINE[1], "mark")
    return color, part


def main() -> None:
    color, part = draw()
    w, h = SIZE
    sheet = Image.new("RGBA", (w * 2, h), (0, 0, 0, 0))
    parts = Image.new("L", (w * 2, h), 0)
    for y in range(h):
        for x in range(w):
            name = color[y][x]
            for cell, sx in ((0, x), (1, w - 1 - x)):
                if name:
                    hx = PAL[name].lstrip("#")
                    rgba = tuple(int(hx[k : k + 2], 16) for k in (0, 2, 4)) + (255,)
                    sheet.putpixel((cell * w + sx, y), rgba)
                parts.putpixel((cell * w + sx, y), PARTS.index(part[y][x]) * 20)
    sheet.save(ROOT / "art/source/ladder.png")
    parts.save(ROOT / "art/source/ladder_parts.png")
    print("wrote art/source/ladder.png and its parts")


if __name__ == "__main__":
    main()
