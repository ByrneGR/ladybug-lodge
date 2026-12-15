"""Draws the mister, the spray bottle held under the finger while the Mist
tool is out, from data, on the palette.

    python art/source/draw_mister.py [--preview <dir>]

A trigger sprayer facing left, its red head like the watering can's (the
`shell` reds) with a cream nozzle and a curved trigger, a cream collar, and
under it a glass bottle half full of water (the `dusk` lavenders, as the
watering splash's water), a dip tube showing through, a glint down its lit
side and a little cream label with a leaf on it. Lit from the upper left,
outlined in `OUTLINE`. `SIZE` fine pixels; the nozzle's tip is at `NOZZLE`
(keep in step with `Mister.nozzleAt`). Writes `art/source/mister.png`;
`art/pipeline/build_icons.py` copies it to `assets/images/icons/`.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

SIZE = (26, 38)
NOZZLE = (1, 6)
OUTLINE = "chitin1"


def seg_dist(px: float, py: float, a, b) -> float:
    (ax, ay), (bx, by) = a, b
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def rounded(x: float, y: float, l: float, t: float, r: float, b: float, rt: float, rb: float) -> bool:
    """Whether (x, y) is inside the box l..r, t..b with corners rounded
    [rt] at the top and [rb] at the bottom."""
    if not (l <= x <= r and t <= y <= b):
        return False
    for cx, cy, rad in ((l + rt, t + rt, rt), (r - rt, t + rt, rt), (l + rb, b - rb, rb), (r - rb, b - rb, rb)):
        if rad <= 0:
            continue
        if (x < l + rad if cx == l + rad else x > r - rad) and (y < t + rad if cy == t + rad else y > b - rad):
            if math.hypot(x - cx, y - cy) > rad:
                return False
    return True


def draw() -> dict[tuple[int, int], str]:
    px: dict[tuple[int, int], str] = {}

    def fill(inside, color) -> None:
        for y in range(SIZE[1]):
            for x in range(SIZE[0]):
                if inside(x + 0.5, y + 0.5):
                    px[(x, y)] = color(x, y) if callable(color) else color

    # The bottle: glass over water, lighter to the upper left.
    water_at = 21

    def glass(x: int, y: int) -> str:
        side = (x - 9) / 15
        if y < water_at:
            return "dusk4" if side < 0.35 else ("dusk3" if side < 0.75 else "dusk2")
        if y == water_at:
            return "cream2" if side < 0.5 else "dusk3"
        deep = (y - water_at) / 15
        if side < 0.3:
            return "dusk3" if deep < 0.6 else "dusk2"
        if side < 0.75:
            return "dusk2"
        return "dusk1"

    fill(lambda x, y: rounded(x, y, 9, 14, 24, 37, 4, 3), glass)
    # The dip tube, through the glass.
    fill(lambda x, y: 16.5 <= x < 17.5 and 15 <= y < 35, lambda x, y: "dusk1" if y > water_at else "dusk2")
    # A glint down its lit side.
    fill(lambda x, y: 10.5 <= x < 11.5 and 17 <= y < 33 and y not in (25, 26), "cream3")
    fill(lambda x, y: 11.5 <= x < 12.5 and 16 <= y < 19, "cream2")
    # The label, with a leaf.
    fill(lambda x, y: 13 <= x < 22 and 24 <= y < 31, lambda x, y: "cream1" if y == 30 or x == 21 else "cream2")
    fill(lambda x, y: seg_dist(x, y, (15.5, 29.0), (19.5, 25.0)) <= 1.1, lambda x, y: "moss6" if x + y < 44 else "moss3")
    fill(lambda x, y: seg_dist(x, y, (15.0, 29.5), (17.0, 27.5)) <= 0.4, "moss3")
    # The collar, a cream ring under the head.
    fill(lambda x, y: 12 <= x < 22 and 11 <= y < 14, lambda x, y: "cream2" if x < 15 else ("cream1" if x < 19 else "cream0"))
    # The trigger, curving down from under the head toward the grip.
    fill(lambda x, y: seg_dist(x, y, (11.5, 10.0), (8.5, 17.0)) <= 1.2, lambda x, y: "shell2" if x < 10 else "shell1")
    # The head.

    def head(x: int, y: int) -> str:
        if y >= 9:
            return "shell1"
        side = (x - 6) / 17
        if y <= 2:
            return "shell4" if side < 0.7 else "shell3"
        return "shell4" if side < 0.3 else ("shell3" if side < 0.75 else "shell2")

    fill(lambda x, y: rounded(x, y, 6, 1, 23, 11, 3, 1), head)
    # The nozzle, out to the left.
    fill(lambda x, y: 1 <= x < 7 and 4 <= y < 8, lambda x, y: "cream2" if y < 6 else "cream1")
    px[(1, 5)] = px[(1, 6)] = "chitin3"
    # Outline.
    ring = set()
    for (x, y) in list(px):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (x + dx, y + dy)
            if p not in px:
                ring.add(p)
    for p in ring:
        px[p] = OUTLINE
    return px


def main() -> None:
    px = draw()
    xs = [x for x, _ in px]
    ys = [y for _, y in px]
    # The outline may go a pixel past the canvas: shift so it fits.
    ox, oy = -min(xs), -min(ys)
    w, h = max(xs) + ox + 1, max(ys) + oy + 1
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for (x, y), name in px.items():
        c = PAL[name]
        img.putpixel((x + ox, y + oy), (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255))
    img.save(ROOT / "art/source/mister.png")
    print(f"mister.png: {w} x {h}, nozzle at {(NOZZLE[0] + ox, NOZZLE[1] + oy)}")
    if "--preview" in sys.argv:
        out = Path(sys.argv[sys.argv.index("--preview") + 1])
        out.mkdir(parents=True, exist_ok=True)
        img.resize((w * 12, h * 12), Image.NEAREST).save(out / "mister_x12.png")


if __name__ == "__main__":
    main()
