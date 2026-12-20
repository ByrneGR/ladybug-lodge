"""Draws the jar's tool icons from data, on the palette.

    python art/source/draw_icons.py [--preview <dir>]

Each tool on the jar's button bar (shop, water, paint, feed, rake, shears, mist, move, terrain) is an icon
of `SIZE` art pixels, built from simple shapes (`Icon.fill`), shaded with
the light from the upper left like the jar, and outlined in `OUTLINE` all
round (`Icon.outline`). All four share one canvas, so the bar scales them
by the same whole number of physical pixels and their pixels match.
Writes `art/source/icon_<name>.png`, one art pixel per pixel;
`art/pipeline/build_icons.py` checks them onto the palette and copies them
to `assets/images/icons/`. Rerun both after changing an icon here.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

# Every icon's canvas, in art pixels. Keep in step with `PixelIcon.tool`.
SIZE = (20, 20)
OUTLINE = "chitin1"


class Icon:
    def __init__(self) -> None:
        self.px: dict[tuple[int, int], str] = {}

    def fill(self, inside, color) -> None:
        """Paints every pixel [inside] holds, in [color] (a name, or a function of x, y)."""
        for y in range(SIZE[1]):
            for x in range(SIZE[0]):
                if inside(x + 0.5, y + 0.5):
                    self.px[(x, y)] = color(x, y) if callable(color) else color

    def grid(self, rows: list[str], keys: dict[str, str], at: tuple[int, int] = (0, 0)) -> None:
        for j, row in enumerate(rows):
            for i, k in enumerate(row):
                if k != ".":
                    self.px[(at[0] + i, at[1] + j)] = keys[k]

    def outline(self) -> None:
        """Outlines the icon: every clear pixel beside a painted one."""
        ring = set()
        for (x, y) in self.px:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                p = (x + dx, y + dy)
                if p not in self.px and 0 <= p[0] < SIZE[0] and 0 <= p[1] < SIZE[1]:
                    ring.add(p)
        for p in ring:
            self.px[p] = OUTLINE

    def image(self) -> Image.Image:
        img = Image.new("RGBA", SIZE, (0, 0, 0, 0))
        for (x, y), name in self.px.items():
            h = PAL[name]
            img.putpixel((x, y), (int(h[1:3], 16), int(h[3:5], 16), int(h[5:7], 16), 255))
        return img


def seg_dist(px: float, py: float, a: tuple[float, float], b: tuple[float, float]) -> float:
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def shop() -> Icon:
    """A little market stall, for the shop's plants and items alike: a
    striped rose and cream awning, scalloped, over a wooden counter with a
    potted sprout and a red ball on it."""
    icon = Icon()
    px = icon.px

    def rect(x0: int, y0: int, x1: int, y1: int, color) -> None:
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px[(x, y)] = color(x, y) if callable(color) else color

    # The posts, lit on the left.
    rect(3, 6, 4, 13, lambda x, y: "wood8" if x == 3 else "wood6")
    rect(15, 6, 16, 13, lambda x, y: "wood6" if x == 15 else "wood4")
    # The back wall, in the awning's shade.
    rect(5, 6, 14, 12, lambda x, y: "wood2" if y <= 7 else "wood3")
    # The counter: a lit top, its edge, and its planked front.
    rect(2, 13, 17, 13, lambda x, y: "wood9" if x < 12 else "wood8")
    rect(2, 14, 17, 14, "wood5")
    rect(3, 15, 16, 17, lambda x, y: "wood7" if x < 9 else "wood5")
    rect(3, 16, 16, 16, lambda x, y: "wood4")
    # The awning: stripes 3, 3, 4, 3 and 3 wide, rose and cream, lighter on
    # top and toward the left, its scallops hanging off its bottom edge.
    stripes = [(2, 4), (5, 7), (8, 11), (12, 14), (15, 17)]

    def stripe(x: int) -> int:
        return next(i for i, (a, b) in enumerate(stripes) if a <= x <= b)

    def awning(x: int, y: int) -> str:
        rose = stripe(x) % 2 == 0
        shade = (y - 1) + (1 if x >= 13 else 0)
        if rose:
            return ("shell4", "shell4", "shell3", "shell3", "shell2", "shell1", "shell1")[shade]
        return ("cream3", "cream3", "cream2", "cream2", "cream1", "cream0", "cream0")[shade]

    rect(2, 1, 17, 5, awning)
    rect(2, 6, 17, 6, OUTLINE)
    for a, b in stripes:
        mid = range((a + b) // 2, (a + b + 1) // 2 + 1)
        for x in mid:
            px[(x, 6)] = awning(x, 5)
            px[(x, 7)] = OUTLINE
    # A sprout in a little pot on the counter.
    icon.grid(
        [
            ".OO.OO.",
            "OllsLLO",
            ".OOsOO.",
            ".OcccO.",
            ".OccoO.",
        ],
        {"O": OUTLINE, "l": "moss9", "L": "moss6", "s": "moss5", "c": "coral1", "o": "coral0"},
        at=(4, 8),
    )
    # A ball beside it, gold, with a glint.
    icon.grid(
        [
            ".OOO.",
            "OhGgO",
            "OGggO",
            "OgggO",
            ".OOO.",
        ],
        {"O": OUTLINE, "h": "cream3", "G": "glow3", "g": "glow1"},
        at=(10, 8),
    )
    icon.outline()
    return icon


def water() -> Icon:
    """A watering can facing left: its spout up to the left with a speckled
    cream rose, a handle over the top and one at its back, and a little
    flower on its side. Drawn, not mirrored, so it's still lit from the
    upper left."""
    icon = Icon()

    def body_color(x: int, y: int) -> str:
        if y == 8:
            return "shell4" if x < 12 else "shell3"
        if y == 17:
            return "shell2" if x < 12 else "shell1"
        if x <= 8:
            return "shell4"
        if x <= 12:
            return "shell3"
        if x <= 14:
            return "shell2"
        return "shell1"

    # The top handle, an arch over the body.
    icon.fill(
        lambda x, y: y < 8.5 and 2.4 <= math.hypot(x - 11.5, y - 8.5) <= 4.1,
        lambda x, y: "shell4" if x < 11 else "shell2",
    )
    # The back handle, a loop off the body's right side.
    icon.fill(
        lambda x, y: x > 15.5 and 1.5 <= math.hypot(x - 15.5, y - 12.5) <= 2.9,
        lambda x, y: "shell2" if y < 12.5 else "shell1",
    )
    # The spout, from low on the body's side up to the left.
    icon.fill(
        lambda x, y: seg_dist(x, y, (8.5, 14.5), (4.0, 7.5)) <= 1.0,
        lambda x, y: "shell3" if x + y < 15 else "shell2",
    )
    # The body.
    icon.fill(lambda x, y: 7 <= x < 16 and 8 <= y < 18, body_color)
    # The rose, a small, muted cream oval across the spout's end, with a hole.
    def rose(x: float, y: float) -> bool:
        u, v = x - 4.6, y - 5.6
        along, across = 0.84 * u - 0.54 * v, 0.54 * u + 0.84 * v
        return (along / 2.1) ** 2 + (across / 1.2) ** 2 <= 1

    icon.fill(
        rose,
        lambda x, y: "cream2" if x + y < 9 else ("cream1" if x + y < 11 else "cream0"),
    )
    icon.grid(["h"], {"h": "chitin3"}, at=(4, 5))
    # A little flower on its side, with two leaves.
    icon.grid(
        ["..c..", ".cgc.", ".lcl."],
        {"c": "cream3", "g": "glow3", "l": "moss6"},
        at=(9, 11),
    )
    icon.outline()
    return icon


def paint() -> Icon:
    """A paintbrush, handle down to the left, its tip dipped in pink."""
    icon = Icon()
    a, b = (3.0, 17.0), (16.0, 4.0)  # handle end, tip

    def along(x: float, y: float) -> float:
        dx, dy = b[0] - a[0], b[1] - a[1]
        return ((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy)

    def side(x: float, y: float) -> float:
        # Which side of the brush: below zero is the lit upper left.
        return (x - a[0]) + (y - a[1]) - ((b[0] - a[0]) + (b[1] - a[1])) * along(x, y)

    def color(x: int, y: int) -> str:
        t, s = along(x + 0.5, y + 0.5), side(x + 0.5, y + 0.5)
        if t > 0.8:
            return "rose8" if s < 0 else "rose5"
        if t > 0.62:
            return "moss8" if s < 0 else "cream0"
        if t > 0.5:
            return "cream3" if s < 0 else "stone1"
        return "wood9" if s < -0.5 else ("wood6" if s < 0.6 else "wood3")

    def inside(x: float, y: float) -> bool:
        t = along(x, y)
        d = seg_dist(x, y, a, b)
        if t > 0.62:  # the bristles, fuller then to a point
            return d <= 2.0 - max(0.0, t - 0.85) * 7
        if t > 0.5:  # the ferrule
            return d <= 1.6
        return d <= 1.25

    icon.fill(inside, color)
    icon.outline()
    return icon


def feed() -> Icon:
    """A drop of nectar, amber, with a shine."""
    icon = Icon()
    cx, cy, r, top = 10.0, 12.5, 5.6, 2.0

    def inside(x: float, y: float) -> bool:
        if y >= cy:
            return math.hypot(x - cx, y - cy) <= r
        if y < top:
            return False
        return abs(x - cx) <= r * ((y - top) / (cy - top)) ** 0.8

    def color(x: int, y: int) -> str:
        u, v = (x + 0.5 - cx) / r, (y + 0.5 - cy) / r
        light = -0.7 * u - 0.5 * v
        if light > 0.55:
            return "glow3"
        if light > -0.1:
            return "glow2"
        if light > -0.6:
            return "glow1"
        return "glow0"

    icon.fill(inside, color)
    icon.grid(["c", "cC", "C"], {"c": "cream3", "C": "cream2"}, at=(7, 9))
    icon.outline()
    return icon


def line(a: tuple[int, int], b: tuple[int, int]) -> list[tuple[int, int]]:
    """Every pixel from a to b, a step at a time (Bresenham's)."""
    (x, y), (x1, y1) = a, b
    dx, dy = abs(x1 - x), -abs(y1 - y)
    sx, sy = (1 if x1 > x else -1), (1 if y1 > y else -1)
    err, out = dx + dy, []
    while True:
        out.append((x, y))
        if (x, y) == (x1, y1):
            return out
        e2 = 2 * err
        if e2 >= dy:
            err, x = err + dy, x + sx
        if e2 <= dx:
            err, y = err + dx, y + sy


def rake() -> Icon:
    """A bamboo fan rake, as the jar's (`RakeSprite`), standing up: five
    teeth fanning out from a woven plate lashed across by a brace, a twine
    ferrule and a bamboo cane with a node, lit from the upper left. Drawn
    on its left, a pixel at a time (at this size shapes from math come out
    ragged), and mirrored about its middle column (`MID`), in shade."""
    icon = Icon()
    MID = 9

    def put(x: int, y: int, lit: str, shade: str | None = None, mid: str | None = None) -> None:
        icon.px[(x, y)] = mid if x == MID and mid else lit
        if x != MID:
            icon.px[(2 * MID - x, y)] = shade or lit

    # The teeth, lighter at the tip.
    for a, b in [((MID, 1), (MID, 6)), ((5, 2), (7, 6)), ((2, 5), (5, 7))]:
        path = line(a, b)
        for x, y in path:
            put(x, y, "dirt4")
        put(*path[0], "dirt6")
    # The plate, a wedge in to the ferrule, its ribs a step darker, under
    # the brace lashed across it.
    for y, (x0, rib) in enumerate([(5, None), (6, 7), (7, 8)], start=8):
        for x in range(x0, MID + 1):
            if y == 8:
                put(x, y, "bark7", "bark4", "bark5")
            else:
                put(x, y, "dirt3" if x == rib else "dirt5", "dirt1" if x == rib else "dirt3", "dirt4")
    # The ferrule, twine wound twice.
    for x in range(MID - 2, MID + 1):
        put(x, 11, "bark7", "bark4", "bark5")
        put(x, 12, "bark4", "bark3", "bark3")
    # The cane, three pixels across, a node partway down, its end cut.
    for y in range(13, 19):
        node = y == 15
        put(MID - 1, y, "dirt3" if node else "dirt6", "dirt0" if node else "dirt2")
        put(MID, y, "dirt2" if node else "dirt4", mid="dirt2" if node else "dirt4")
    icon.outline()
    return icon


def shears() -> Icon:
    """Garden snips, after v1's shears: two pale steel blades open in a V
    from a brass pivot, up to the right, and two rosy loop grips down to
    the left."""
    icon = Icon()
    pivot = (9.5, 10.5)
    blades = [(18.0, 1.5), (18.5, 8.0)]  # each blade's tip
    loops = [((3.5, 11.5), (5.8, 11.2)), ((8.0, 16.5), (8.4, 14.0))]  # ring middle, where its shank meets it

    def lit(x: float, y: float, a, b) -> bool:
        # The side of the line a to b toward the upper left.
        return (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) < 0

    for tip in blades:
        def blade(x, y, q=tip):
            t = max(0.0, min(1.0, ((x - pivot[0]) * (q[0] - pivot[0]) + (y - pivot[1]) * (q[1] - pivot[1]))
                             / ((q[0] - pivot[0]) ** 2 + (q[1] - pivot[1]) ** 2)))
            return seg_dist(x, y, pivot, q) <= 1.5 - 1.0 * t
        icon.fill(blade, lambda x, y, q=tip: "cream3" if lit(x + 0.5, y + 0.5, pivot, q) else "cream1")
    for (cx, cy), joint in loops:
        icon.fill(lambda x, y, c=(cx, cy): 1.2 <= math.hypot(x - c[0], y - c[1]) <= 2.5,
                  lambda x, y, c=(cx, cy): "rose8" if (x + 0.5 - c[0]) + (y + 0.5 - c[1]) < 0 else "rose5")
        icon.fill(lambda x, y, q=joint: seg_dist(x, y, pivot, q) <= 0.8,
                  lambda x, y: "rose5")
    icon.grid(["G"], {"G": "glow3"}, at=(9, 10))
    icon.outline()
    return icon


def mist() -> Icon:
    """A spray bottle, its nozzle to the left, puffing a little cloud of
    mist: a red trigger head like the watering can's over a glass bottle of
    water, lit from the upper left, and a few pale specks drifting off the
    nozzle (left without an outline, so they read as mist)."""
    icon = Icon()
    icon.grid(
        [
            ".....HHHHhd.",
            "...HHHhhhhdd",
            "nnnHhhhhhddd",
            "nnnhhhhhhddd",
            "....dhhhhdd.",
            "....TT.ccc..",
            ".....TTccc..",
            "......Tccc..",
            "....gBBBbbw.",
            "....BBBBbbww",
            "....BLLLLbww",
            "....BLLsLbww",
            "....BLLLLbww",
            "....BbbwwwwW",
            "....bwWWWWwW",
            "....bWWWWWwW",
            ".....WWWWWW.",
        ],
        {
            "H": "shell4", "h": "shell3", "d": "shell2", "n": "cream1", "T": "shell2",
            "c": "cream1", "g": "cream3", "B": "dusk4", "b": "dusk3", "w": "dusk2",
            "W": "dusk1", "L": "cream2", "s": "moss6",
        },
        at=(7, 2),
    )
    icon.outline()
    # The mist: specks fanning out from the nozzle, paler further off.
    for (x, y, c) in [
        (5, 4, "cream3"), (4, 5, "cream3"), (4, 3, "cream2"), (3, 6, "dusk4"),
        (2, 4, "cream2"), (2, 8, "dusk4"), (1, 6, "cream2"), (2, 2, "dusk4"),
        (0, 3, "dusk3"), (0, 7, "cream1"), (3, 1, "cream1"),
    ]:
        icon.px[(x, y)] = c
    return icon


def move() -> Icon:
    """Four arrows out from the middle, for moving plants (v1's
    re-arrange): cream, lit from the upper left."""
    icon = Icon()
    # Each arrowhead's rows from its tip, as (start, width) across it.
    head = [(9, 2), (8, 4), (7, 6)]
    cells: set[tuple[int, int]] = set()
    for i, (start, width) in enumerate(head):
        for k in range(start, start + width):
            cells |= {(k, 1 + i), (k, 18 - i), (1 + i, k), (18 - i, k)}
    for k in range(4, 16):
        cells |= {(9, k), (10, k), (k, 9), (k, 10)}
    for x, y in cells:
        icon.px[(x, y)] = "cream3" if x + y < 19 else "cream2"
    icon.outline()
    return icon


def terrain() -> Icon:
    """A round swatch of ground split three ways, as the Terrain tool lays
    it: moss at the top, sand down the right with a ripple, pebbles down
    the left, lit from the upper left."""
    icon = Icon()
    cx, cy, r = 10.0, 10.0, 8.2
    pebbles = [(4.9, 11.2, 1.9), (8.9, 15.4, 1.9), (4.7, 15.4, 1.3), (8.6, 11.3, 1.2)]

    def part(x: float, y: float) -> str:
        a = math.degrees(math.atan2(y - cy, x - cx))  # 0 right, 90 down
        if -150 <= a < -30:
            return "moss"
        return "sand" if -30 <= a < 90 else "pebbles"

    def color(x: int, y: int) -> str:
        px, py = x + 0.5, y + 0.5
        lit = (px - cx) + (py - cy) < -3
        dark = (px - cx) + (py - cy) > 6
        p = part(px, py)
        if p == "moss":
            return "turf8" if lit else ("turf4" if dark else "turf6")
        if p == "sand":
            for off in (0.0, 4.5):
                if abs((py - cy) - 0.4 * (px - cx) - off) < 0.55:
                    return "dirt3"
            return "dirt6" if lit else ("dirt3" if dark else "dirt5")
        for qx, qy, qr in pebbles:
            d = math.hypot(px - qx, py - qy)
            if d < qr:
                t = (px - qx) + (py - qy)
                return "pebble2" if t < -0.6 else ("pebble0" if t < 0.9 else "rock6")
        return "rock4"

    icon.fill(lambda x, y: math.hypot(x - cx, y - cy) <= r, color)
    icon.outline()
    return icon


ICONS = {"shop": shop, "water": water, "paint": paint, "feed": feed, "rake": rake, "shears": shears, "mist": mist, "move": move, "terrain": terrain}


def main() -> None:
    preview = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for name, draw in ICONS.items():
        img = draw().image()
        img.save(ROOT / f"art/source/icon_{name}.png")
        if preview:
            preview.mkdir(parents=True, exist_ok=True)
            img.resize((SIZE[0] * 12, SIZE[1] * 12), Image.NEAREST).save(preview / f"icon_{name}_x12.png")
    if preview:
        sheet = Image.new("RGBA", (SIZE[0] * len(ICONS) * 12 + 12 * (len(ICONS) - 1), SIZE[1] * 12), (106, 52, 42, 255))
        for i, name in enumerate(ICONS):
            big = Image.open(preview / f"icon_{name}_x12.png")
            sheet.paste(big, (i * (SIZE[0] * 12 + 12), 0), big)
        sheet.save(preview / "icons_sheet.png")


if __name__ == "__main__":
    main()
