"""Draws the ladder the jar's visitors climb in and out by, from data, on
the palette, at fine pixels: carried, swinging up and leaning.

    python art/source/draw_ladder.py

A bamboo ladder that stands on the floor beside the planter's left side
and leans on its side rim just over its front corner, clear of the tool
bar. It faces us (as pixel games draw them, though it leans on the side),
so its rungs read and an ant climbs it with its back to us: two rails
`RAILS` either side of its middle line, `RUNGS` rungs on it `RUNG` rows
apart up from its foot when it stands, the top one at the rim, the rails
running `PAST` on past it. The rails are round and lit from the left, a
node ring on them now and then (`NODE_EVERY`), each rung lashed to them
with cream twine.

The carpenter ants bring it in overhead, pointing away from us, and walk
it up: seen from the front, depth runs up the screen, so a ladder lying
pointing at us runs down the screen from its foot and one standing runs up
it, and as it swings up between the two it shortens to a sliver, then
grows up the screen (`raise_tops`). Every frame (`FRAMES`) is drawn the
same way, its middle line from its foot to where its top rung shows
(`top_of`): its rungs stay level, spaced evenly along it, its rails `RAILS`
either side.

- `raise0` to `raise9`: swinging up on its foot, from lying level
  (`RAISE_FROM` degrees, 0) to upright. Carried, it's `raise0`
  overhead (its foot end held up as high as its foot would show lying on
  the floor there).
- `lean`, `up`: tipping over onto the rim, then leaning on it (`TOP`), as
  it stands while they climb.

Its sheet is its frames side by side, each its foot on `ANCHOR`, then a row
of them mirrored, for the right side. Keep `SIZE`, `ANCHOR`, `FRAMES`,
`RUNG`, `RUNGS`, `RAISE_FROM` and `TOP - FOOT` in step with `Ladder` in
`lib/scene/ladder.dart`, and `RAILS`, `RUNG` and the lean with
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

# Where it stands beside the left side, in the jar: its middle line's foot
# and its top rung, on the rim.
FOOT = (-13, 640)
TOP = (-3, 550)
RUNG = 9
RUNGS = 10
RAILS = 12
PAST = 5
NODE_EVERY = 14
OUTLINE = "bark3"

# Each frame's canvas, its foot on ANCHOR.
SIZE = (56, 200)
ANCHOR = (22, 103)

# Swinging up: from lying level (carried flat, as a ladder is) to upright.
RAISE_FROM = 0
RAISES = 10
LENGTH = RUNG * RUNGS

RAIL = ["bark13", "bark12", "bark9"]
RUNG_ROWS = ["bark12", "bark8"]
NODE = ["bark10", "bark8", "bark7"]
TWINE = ["cream2", "cream1"]


def raise_tops() -> list[tuple[float, float]]:
    """Where its top rung shows from its foot as it swings up, a frame at a
    time: at an angle up from the floor, pointing at us, its depth (down
    the screen) and its height (up it) together."""
    tops = []
    for k in range(RAISES):
        a = math.radians(RAISE_FROM + (90 - RAISE_FROM) * k / (RAISES - 1))
        tops.append((0.0, LENGTH * (math.cos(a) - math.sin(a))))
    return tops


def top_of() -> dict[str, tuple[float, float]]:
    tops = {}
    for k, t in enumerate(raise_tops()):
        tops[f"raise{k}"] = t
    up = (TOP[0] - FOOT[0], TOP[1] - FOOT[1])
    tops["lean"] = (up[0] / 2, up[1])
    tops["up"] = up
    return tops


FRAMES = list(top_of())


def draw(top: tuple[float, float]) -> tuple[list[list[str]], list[list[str]]]:
    """One frame: its middle line from its foot (on ANCHOR) to [top], its
    top rung, its rails on past it."""
    w, h = SIZE
    color = [["" for _ in range(w)] for _ in range(h)]
    part = [["none" for _ in range(w)] for _ in range(h)]

    def put(x: int, y: int, name: str, what: str) -> None:
        if 0 <= x < w and 0 <= y < h:
            color[y][x] = name
            part[y][x] = what

    def what(x: int, y: int) -> str:
        return part[y][x] if 0 <= x < w and 0 <= y < h else "none"

    fx, fy = ANCHOR
    tx, ty = top
    end = (tx * (LENGTH + PAST) / LENGTH, ty * (LENGTH + PAST) / LENGTH)
    # The rails run from the floor (a row under its foot) to their ends.
    y0, y1 = fy + 1, fy + end[1]

    def rail_x(y: int, side: int) -> int:
        t = (y + 0.5 - y0) / (y1 - y0) if abs(y1 - y0) > 0.5 else 0.0
        t = min(1.0, max(0.0, t))
        return round(fx + end[0] * t + side * RAILS - 0.5)

    # The rungs: two rows each, their tops where an ant's feet go, outlined
    # above and below but never over another rung (squeezed together as
    # it swings through end-on).
    for k in range(1, RUNGS + 1):
        y = round(fy + ty * k / RUNGS)
        mx = fx + tx * k / RUNGS
        xs = range(math.floor(mx - RAILS + 2), math.ceil(mx + RAILS - 1))
        for dy in (-1, 2):
            for x in xs:
                if what(x, y + dy) != "hammer":
                    put(x, y + dy, OUTLINE, "outline")
        for dy, name in ((0, RUNG_ROWS[0]), (1, RUNG_ROWS[1])):
            for x in xs:
                put(x, y + dy, name, "hammer")
    # The rails, over the rungs' ends, capped at both ends.
    lo, hi = sorted((y0, y1))
    length = max(1.0, abs(y1 - y0))
    for side in (-1, 1):
        for y in range(math.floor(lo) - 1, math.ceil(hi) + 2):
            cx = rail_x(y, side)
            if y < math.floor(lo) or y > math.ceil(hi):
                for dx in (-1, 0, 1):
                    put(cx + dx, y, OUTLINE, "outline")
                continue
            put(cx - 2, y, OUTLINE, "outline")
            put(cx + 2, y, OUTLINE, "outline")
            along = abs(y + 0.5 - y0)
            ring = int(along) % NODE_EVERY == NODE_EVERY - 1 and along < length - 1
            for i, dx in enumerate((-1, 0, 1)):
                put(cx + dx, y, (NODE if ring else RAIL)[i], "leg")
    # Twine lashing each rung to the rails.
    for k in range(1, RUNGS + 1):
        y = round(fy + ty * k / RUNGS)
        for side in (-1, 1):
            cx = rail_x(y, side)
            put(cx - side * 2, y, TWINE[0], "mark")
            put(cx, y, TWINE[0], "mark")
            put(cx + side, y + 1, TWINE[1], "mark")
    return color, part


def main() -> None:
    w, h = SIZE
    tops = top_of()
    sheet = Image.new("RGBA", (w * len(FRAMES), h * 2), (0, 0, 0, 0))
    parts = Image.new("L", sheet.size, 0)
    for i, name in enumerate(FRAMES):
        color, part = draw(tops[name])
        for y in range(h):
            for x in range(w):
                for row, sx in ((0, x), (1, w - 1 - x)):
                    xy = (i * w + sx, row * h + y)
                    if color[y][x]:
                        hx = PAL[color[y][x]].lstrip("#")
                        sheet.putpixel(xy, tuple(int(hx[k : k + 2], 16) for k in (0, 2, 4)) + (255,))
                    parts.putpixel(xy, PARTS.index(part[y][x]) * 20)
    sheet.save(ROOT / "art/source/ladder.png")
    parts.save(ROOT / "art/source/ladder_parts.png")
    print(f"wrote art/source/ladder.png ({', '.join(FRAMES)}) and its parts")


if __name__ == "__main__":
    main()
