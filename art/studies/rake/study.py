"""A study for a bigger, cleaner rake, after `art/source/rake_reference.webp`.

    python art/studies/rake/study.py

Draws the rake from data in all eight ways it pulls (`Rake.direction`:
clockwise from right), in two sizes, over a crop of the lodge's moss, so a
size can be picked before it goes into `art/source/draw_rake.py`. Each is
on whole art pixels relative to its head (the tines' tips' line,
`Rake.head`), like `RakeSprite.drawing`. Rows: today's rake, then the new
one 27 across (hooked tips, then plain), 21 across, and the pick fitted
to the game (27 across, plain, shorter). Writes `study.png`
beside this file, `actual.png` at 2x, about the size it shows on a phone,
and `zoom.png`, the three ways the rest mirror from, close up.
"""

from __future__ import annotations

import json
import math
from dataclasses import dataclass
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
PAL = {
    c["name"]: tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5))
    for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]
}

# How much shorter a length running up and down the ground looks than one
# running sideways: the lodge's floor is seen a little from the front.
FORESHORTEN = 0.8


@dataclass(frozen=True)
class Size:
    name: str
    reach: int  # the outer tines' tips, either side of the middle
    tines: tuple[int, ...]  # where the tips lie across the way
    setback: float  # how far back the outer tips curve
    neck: int  # tips to the ferrule
    ferrule: int  # its length along the way
    lift: int  # tips to the finger
    end: int  # tips to the handle's end


SIZES = [
    Size("27", 13, (-13, -9, -4, 0, 4, 9, 13), 3, 15, 3, 30, 48),
    Size("21", 10, (-10, -7, -3, 0, 3, 7, 10), 2.5, 12, 3, 24, 39),
    # The pick, fitted to the game: the finger stays `Rake.lift` (16) from
    # the tips, or it couldn't reach far enough past the moss's sides to
    # push litter off them, so the head is shorter and fans wider.
    Size("27 fitted", 13, (-13, -9, -4, 0, 4, 9, 13), 3, 12, 3, 16, 38),
]


def way_of(d: int) -> tuple[float, float]:
    a = d * math.pi / 4
    x, y = math.cos(a), math.sin(a)
    return (0.0 if abs(x) < 1e-9 else x, 0.0 if abs(y) < 1e-9 else y)


def line(a: tuple[int, int], b: tuple[int, int]) -> list[tuple[int, int]]:
    """Bresenham from a to b, every pixel."""
    (x0, y0), (x1, y1) = a, b
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x1 > x0 else -1), (1 if y1 > y0 else -1)
    err, out = dx + dy, []
    while True:
        out.append((x0, y0))
        if (x0, y0) == (x1, y1):
            return out
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def draw(size: Size, d: int, outline: str, hooks: bool = True) -> dict[tuple[int, int], str]:
    """The rake pulling way [d], each pixel a palette name, relative to its
    head. [outline]: "all" round the silhouette, or "shade" only on the
    side away from the light (down and right)."""
    wx, wy = way_of(d)
    ax, ay = -wy, wx  # across: a quarter turn clockwise

    # Only straight up and down is foreshortened: corner to corner, the
    # handle stays a clean stair of pixels.
    short = FORESHORTEN if wx == 0 else 1.0

    def at(along: float, side: float) -> tuple[int, int]:
        x = wx * along + ax * side
        y = wy * along * short + ay * side
        return (round(x), round(y))

    part: dict[tuple[int, int], str] = {}

    # The handle, two pixels thick, light on the side toward the light.
    h0, h1 = at(size.neck + size.ferrule, 0), at(size.end, 0)
    spine = line(h0, h1)
    vertical = wx == 0
    second = (1, 0) if vertical else (0, 1)
    for x, y in spine:
        part[(x, y)] = "handle_light"
    for x, y in spine:
        p = (x + second[0], y + second[1])
        part.setdefault(p, "handle_dark")
    # A rounded cap: its last pixel's second row is left off.
    ex, ey = spine[-1]
    part.pop((ex + second[0], ey + second[1]), None)
    part[(ex, ey)] = "handle_dark"

    # The tines, from each tip in to the ferrule, which takes them three
    # pixels wide.
    for s in size.tines:
        back = size.setback * (s / size.reach) ** 2
        tip = at(back, s)
        end = at(size.neck, max(-1, min(1, s)))
        for i, p in enumerate(line(tip, end)):
            part.setdefault(p, "tine")
        part[tip] = "tip"
        # Its little hook: bent back outward at the tip.
        if s and hooks:
            hook = at(back + 1, s + (1 if s > 0 else -1))
            part.setdefault(hook, "tip")

    # The ferrule: a short wrapped band, a pixel wider than the handle
    # either side, its wraps alternating.
    for k in range(size.ferrule):
        for side in (-1.5, -0.5, 0.5, 1.5) if not d % 2 else (-1, 0, 1):
            p = at(size.neck + k + 0.5, side)
            part[p] = "wrap_light" if k % 2 == 0 else "wrap_dark"

    colors = {
        "tine": "dirt5",
        "tip": "dirt3",
        "handle_light": "wood14",
        "handle_dark": "wood10",
        "wrap_light": "bark7",
        "wrap_dark": "bark4",
    }
    px = {p: colors[k] for p, k in part.items()}
    # Light on the tines' upper-left edge where they're thick (near the
    # ferrule), shade where they're tucked under.
    for (x, y), k in part.items():
        if k == "tine" and (x - 1, y - 1) in part and (x + 1, y + 1) in part:
            px[(x, y)] = "dirt2"

    ring = set()
    for x, y in px:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if outline == "shade" and (dx, dy) in ((-1, 0), (0, -1)) and part[(x, y)] in ("tine", "tip"):
                continue
            q = (x + dx, y + dy)
            if q not in px:
                ring.add(q)
    for q in ring:
        px[q] = "wood0"
    return px


def current(d: int) -> dict[tuple[int, int], str]:
    """Today's rake, `RakeSprite._draw` on main, for comparison."""
    wx, wy = way_of(d)
    ax, ay = -wy, wx

    def at(al: float, si: float) -> tuple[int, int]:
        return (round(wx * al + ax * si), round(wy * al + ay * si))

    straight = d % 2 == 0
    px: dict[tuple[int, int], str] = {}

    def seg(a, b, col):
        x0, y0 = at(*a)
        x1, y1 = at(*b)
        n = abs(round(b[0] - a[0])) if straight and a[0] != b[0] else max(abs(x1 - x0), abs(y1 - y0))
        n = max(1, n)
        for i in range(n + 1):
            t = i / n
            al, si = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            px[at(al, si)] = col(al, si)

    neck, reach = 9, 9
    for dy in (-9, -4, 0, 4, 9):
        tip = (dy * dy) // math.ceil(reach * reach / 2)
        seg((tip, dy), (neck, 0), lambda al, _: "dirt5" if al < neck // 2 else "dirt3")
    seg((3, -reach + 2), (3, reach - 2), lambda _, si: "dirt2" if si < 0 else "dirt1")
    end = neck + 16 + 10
    (hx0, hy0), (hx1, hy1) = at(neck, 0), at(end, 0)
    n = max(abs(hx1 - hx0), abs(hy1 - hy0))
    handle = [at(neck + (end - neck) * i / n, 0) for i in range(n + 1)]
    for q in handle:
        px[q] = "wood9"
    for x, y in handle:
        b = (x + 1, y) if wx == 0 else (x, y + 1)
        if b not in handle:
            px[b] = "wood6"
    ring = {(x + dx, y + dy) for x, y in px for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))} - set(px)
    return {**px, **{q: "wood0" for q in ring}}


def finger(size: Size, d: int) -> tuple[int, int]:
    wx, wy = way_of(d)
    short = FORESHORTEN if wx == 0 else 1.0
    return (round(wx * size.lift), round(wy * size.lift * short))


def main() -> None:
    lodge = Image.open(ROOT / "assets/images/terrarium.png").convert("RGB")
    cell = 104
    big, small, fitted = SIZES
    variants = [
        lambda d: current(d),
        lambda d: draw(big, d, "shade"),
        lambda d: draw(big, d, "shade", hooks=False),
        lambda d: draw(small, d, "shade"),
        lambda d: draw(fitted, d, "shade", hooks=False),
    ]
    sheet = Image.new("RGB", (cell * 8, cell * len(variants)))
    for row, drawing in enumerate(variants):
        for d in range(8):
            moss = lodge.crop((120 + d * 7, 300 + row * 40, 120 + d * 7 + cell, 300 + row * 40 + cell))
            px = drawing(d)
            # Centre the whole rake in its cell.
            xs = [x for x, _ in px]
            ys = [y for _, y in px]
            ox = cell // 2 - (min(xs) + max(xs)) // 2
            oy = cell // 2 - (min(ys) + max(ys)) // 2
            for (x, y), name in px.items():
                moss.putpixel((x + ox, y + oy), PAL[name])
            sheet.paste(moss, (d * cell, row * cell))
    sheet.resize((sheet.width * 4, sheet.height * 4), Image.NEAREST).save(HERE / "study.png")
    sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save(HERE / "actual.png")

    # Close up: the three ways the rest mirror from, each size and outline.
    zc = 64
    zoom = Image.new("RGB", (zc * 3, zc * len(variants)))
    for row, drawing in enumerate(variants):
        for i, d in enumerate((0, 1, 2)):
            moss = lodge.crop((150, 330, 150 + zc, 330 + zc))
            px = drawing(d)
            xs = [x for x, _ in px]
            ys = [y for _, y in px]
            ox = zc // 2 - (min(xs) + max(xs)) // 2
            oy = zc // 2 - (min(ys) + max(ys)) // 2
            for (x, y), name in px.items():
                moss.putpixel((x + ox, y + oy), PAL[name])
            zoom.paste(moss, (i * zc, row * zc))
    zoom.resize((zoom.width * 6, zoom.height * 6), Image.NEAREST).save(HERE / "zoom.png")


if __name__ == "__main__":
    main()
