"""Draws the jar's tool icons from data, on the palette.

    python art/source/draw_icons.py [--preview <dir>]

Each tool on the jar's button bar (plant, water, paint, feed) is an icon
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


def plant() -> Icon:
    """A sprout: two leaves on a stem, in a mound of turned soil."""
    icon = Icon()
    icon.grid(
        [
            ".OOOO.......OOOO.",
            "OllllOO...OOllllO",
            "OlllLLLO.OLLLlllO",
            "OLllLLLLOLLLLllLO",
            ".OLLLLLdsdLLLLLO.",
            "..OOddddsddddOO..",
            "....OOOOsOOOO....",
            ".......OsO.......",
            ".......OsO.......",
            ".......OsO.......",
            "...OOOOOsOOOOO...",
            "..OcccbbbbbbbbO..",
            ".ObcbbbbbbbbBbbO.",
            "ObbbbbbbBbbbbbbBO",
            "OBBBBBBBBBBBBBBBO",
            ".OOOOOOOOOOOOOOO.",
        ],
        {
            "O": OUTLINE,
            "l": "moss9",
            "L": "moss6",
            "d": "moss3",
            "s": "moss5",
            "b": "wood8",
            "B": "wood4",
            "c": "stone0",
        },
        at=(1, 2),
    )
    return icon


def water() -> Icon:
    """A watering can, spout up to the right."""
    icon = Icon()

    def body_color(x: int, y: int) -> str:
        if y == 8:
            return "shell4" if x < 9 else "shell3"
        if x <= 3:
            return "shell4"
        if x <= 8:
            return "shell3"
        if x <= 10:
            return "shell2"
        return "shell1"

    # The handle, an arch over the body.
    icon.fill(
        lambda x, y: y < 8.5 and 2.6 <= math.hypot(x - 7.5, y - 8.5) <= 4.3,
        lambda x, y: "shell3" if x < 7.5 else "shell2",
    )
    # The spout, from low on the body's side up to the right.
    icon.fill(lambda x, y: seg_dist(x, y, (11, 14.5), (16.5, 7.5)) <= 1.0, "shell2")
    # The body.
    icon.fill(lambda x, y: 2 <= x < 12 and 8 <= y < 18, body_color)
    # A cream band round it, lit on the left.
    icon.fill(
        lambda x, y: 2 <= x < 12 and 12 <= y < 14,
        lambda x, y: "cream3" if x <= 3 else ("cream2" if x <= 9 else "cream1"),
    )
    # The rose, a flared cap on the spout.
    icon.grid(["gG", "gGG", ".GG"], {"g": "glow3", "G": "glow2"}, at=(16, 5))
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


ICONS = {"plant": plant, "water": water, "paint": paint, "feed": feed}


def main() -> None:
    preview = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for name, draw in ICONS.items():
        img = draw().image()
        img.save(ROOT / f"art/source/icon_{name}.png")
        if preview:
            preview.mkdir(parents=True, exist_ok=True)
            img.resize((SIZE[0] * 12, SIZE[1] * 12), Image.NEAREST).save(preview / f"icon_{name}_x12.png")
    if preview:
        sheet = Image.new("RGBA", (SIZE[0] * 4 * 12 + 36, SIZE[1] * 12), (106, 52, 42, 255))
        for i, name in enumerate(ICONS):
            big = Image.open(preview / f"icon_{name}_x12.png")
            sheet.paste(big, (i * (SIZE[0] * 12 + 12), 0), big)
        sheet.save(preview / "icons_sheet.png")


if __name__ == "__main__":
    main()
