"""Draws the ladybug's egg sheet, on the palette, at fine pixels.

    ../ladybug-lodge/.venv/bin/python art/source/draw_ladybug_egg.py [--big preview.png]

The egg the courier brings: a cream egg, narrower at the top, with a few
shell-red dots, a glossy highlight on its upper left and the ladybug's dark
outline. It's about half the grown ladybug's body each way ([EGG_W] x
[EGG_H] on a [CW] x [CH] canvas, its foot at the canvas's bottom middle),
sized by the stage study (`art/studies/ladybug_stages/`).

Its frames, in its manifest's `poses` order: `rest`; `wobbleLeft` and
`wobbleRight`, rocked about the point it stands on ([TILT]); `crack`, a
zigzag across its upper half; and `burst`, its cap knocked up off it and
a few crumbs of shell flying. Writes `art/source/ladybug_egg.png` and its
parts sheet (`ladybug_egg_parts.png`, `art/pipeline/parts.py`): the egg a
dome, its outline and the crack's line the outline, the crumbs small domes.
Rerun it, then `art/pipeline/build_critters.py`, after changing it.
"""

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

# The canvas: room round the egg for its rocking and its cap flying off.
CW, CH = 32, 34
EGG_W, EGG_H = 20, 26
# Its middle, sideways, and its bottom row (it stands on the canvas's
# bottom), on the canvas.
MID_X = CW / 2
BOTTOM = CH
# How much fuller it is below its middle than above (an egg, not an oval).
FULL = 0.16
# How far it rocks each way, in degrees.
TILT = 9.0
# The light, from the upper left and in front (as the jar's sun).
LIGHT = (-0.55, -0.65, 0.52)

CREAM = ["cream0", "cream1", "cream2", "cream3"]
OUTLINE = "chitin0"
CRACK = "chitin1"
# Its dots, in its own coordinates: (across, down) from its middle in
# shares of its half width and half height, and a radius in pixels.
DOTS = [(-0.62, -0.02, 1.6), (0.38, -0.22, 1.9), (-0.12, 0.12, 2.1),
        (0.55, 0.42, 1.6), (-0.6, 0.5, 1.7), (0.12, 0.7, 1.4), (0.05, -0.75, 1.2)]
DOT = ["shell1", "shell2", "shell3"]
# Its glossy streak, and the crumbs of shell that fly as it bursts: (x, y)
# on the canvas and a color.
SHINE = "cream3"
CRUMBS = [(7, 14, "cream2"), (8, 12, "cream3"), (24, 11, "cream2"),
          (25, 14, "cream1"), (6, 9, "cream2")]
# Seams across it (none on the ladybug's; the Roly Poly's egg has its
# plates', `draw_roly_poly_egg.py`): each this share of its half height
# below its middle at its sides, bowed [SEAM_BOW] pixels lower in the
# middle, in [SEAM]'s colors.
SEAMS = []
SEAM_BOW = 2.0
SEAM = []
# What its sheets are called, in `art/source/`.
NAME = "ladybug_egg"
# The crack: a zigzag at this share of its half height above its middle,
# its points this many pixels up and down.
CRACK_AT = -0.18
CRACK_ZIG = 1.6
# Bursting, its cap (above the crack) is knocked this far up and over.
CAP_LIFT = 6
CAP_TILT = -14.0


def rgb(name):
    h = PAL[name].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def half_width(v):
    """Its half width at [v] (-1 top to 1 bottom of it), in pixels."""
    if abs(v) >= 1:
        return 0.0
    return EGG_W / 2 * math.sqrt(1 - v * v) * (1 + FULL * v)


def local(x, y, tilt):
    """The canvas point (x, y)'s place on the egg rocked [tilt] degrees
    about its foot: across and down from its middle, in pixels."""
    t = math.radians(-tilt)
    px, py = x - MID_X, y - BOTTOM
    lx = px * math.cos(t) - py * math.sin(t)
    ly = px * math.sin(t) + py * math.cos(t)
    return lx, ly + EGG_H / 2


def crack_y(lx):
    """The crack's row on the egg at [lx] across: a zigzag."""
    base = CRACK_AT * EGG_H / 2
    phase = (lx + EGG_W) / 3.0
    return base + CRACK_ZIG * (1 - 2 * abs((phase % 2) - 1))


def inside(lx, ly):
    v = ly / (EGG_H / 2)
    return abs(lx) <= half_width(v) and abs(v) < 1


def shade(lx, ly, ramp):
    """[ramp]'s color for a dome's surface at (lx, ly)."""
    v = ly / (EGG_H / 2)
    hw = max(half_width(v), 0.5)
    nx = max(-1.0, min(1.0, lx / hw)) * 0.85
    ny = v * 0.8
    nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
    d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
    i = int(round((d + 0.1) / 1.1 * (len(ramp) - 1)))
    return ramp[max(0, min(len(ramp) - 1, i))]


def egg(tilt=0.0, crack=False, burst=False):
    """One frame: two grids of palette names and part keys."""
    color = [[None] * CW for _ in range(CH)]
    part = [[None] * CW for _ in range(CH)]

    def solid(x, y):
        """What's at canvas pixel (x, y), sampled at its middle: 'egg',
        'cap' (bursting) or None, and where on the egg."""
        sx, sy = x + 0.5, y + 0.5
        lx, ly = local(sx, sy, tilt)
        if burst:
            if inside(lx, ly) and ly > crack_y(lx):
                return "egg", lx, ly
            # The cap, knocked up and over about the crack's middle.
            cx, cy = MID_X, BOTTOM - EGG_H / 2 + CRACK_AT * EGG_H / 2 - CAP_LIFT
            t = math.radians(-CAP_TILT)
            px, py = sx - cx, sy - cy
            qx = px * math.cos(t) - py * math.sin(t)
            qy = px * math.sin(t) + py * math.cos(t) + CRACK_AT * EGG_H / 2
            if inside(qx, qy) and qy < crack_y(qx):
                return "cap", qx, qy
            return None, lx, ly
        return ("egg" if inside(lx, ly) else None), lx, ly

    for y in range(CH):
        for x in range(CW):
            what, lx, ly = solid(x, y)
            if what is None:
                continue
            name = shade(lx, ly, CREAM)
            for dx, dy, r in DOTS:
                if math.hypot(lx - dx * EGG_W / 2, ly - dy * EGG_H / 2) <= r:
                    name = shade(lx, ly, DOT)
            # A glossy streak on its upper left.
            hx, hy = lx / (EGG_W / 2) + 0.42, ly / (EGG_H / 2) + 0.42
            if (hx / 0.17) ** 2 + (hy / 0.24) ** 2 <= 1 and name in CREAM:
                name = SHINE
            hw = max(half_width(ly / (EGG_H / 2)), 0.5)
            for v in SEAMS:
                row = v * EGG_H / 2 + SEAM_BOW * (1 - (lx / hw) ** 2)
                if abs(ly - row) < 0.5:
                    name = shade(lx, ly, SEAM)
            key = "dome"
            if crack and not burst and abs(ly - crack_y(lx)) < 0.55 and abs(lx) < half_width(ly / (EGG_H / 2)) - 0.8:
                name, key = CRACK, "outline"
            color[y][x] = name
            part[y][x] = key
    # The outline: every egg pixel touching the outside.
    filled = {(x, y) for y in range(CH) for x in range(CW) if color[y][x]}
    for x, y in filled:
        if any((x + ox, y + oy) not in filled for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            color[y][x] = OUTLINE
            part[y][x] = "outline"
    if burst:
        # Crumbs of shell flying out either side of the gap.
        for x, y, name in CRUMBS:
            color[y][x] = name
            part[y][x] = "small_dome"
    return color, part


PART_KEY = {"dome": (255, 0, 0, 255), "small_dome": (255, 255, 0, 255),
            "outline": (0, 0, 0, 255)}

FRAMES = [
    ("rest", {}),
    ("wobbleLeft", {"tilt": -TILT}),
    ("wobbleRight", {"tilt": TILT}),
    ("crack", {"crack": True}),
    ("burst", {"burst": True}),
]


def frames():
    """The sheet's frames, in its manifest's `poses` order."""
    return [egg(**kw) for _, kw in FRAMES]


def main():
    out = [f for f in frames()]
    sheet = Image.new("RGBA", (CW * len(out), CH), (0, 0, 0, 0))
    parts = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
    for i, (color, part) in enumerate(out):
        for y in range(CH):
            for x in range(CW):
                if color[y][x]:
                    sheet.putpixel((i * CW + x, y), rgb(color[y][x]))
                    parts.putpixel((i * CW + x, y), PART_KEY[part[y][x]])
    sheet.save(ROOT / f"art/source/{NAME}.png")
    parts.save(ROOT / f"art/source/{NAME}_parts.png")
    if "--big" in sys.argv:
        path = Path(sys.argv[sys.argv.index("--big") + 1])
        bg = Image.new("RGBA", sheet.size, rgb("cream3"))
        bg.alpha_composite(sheet)
        bg.resize((sheet.width * 10, sheet.height * 10), Image.NEAREST).save(path)


if __name__ == "__main__":
    main()
