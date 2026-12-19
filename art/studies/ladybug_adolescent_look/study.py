"""The adolescent ladybug made to look less like the grown one: ways to
try side by side before redrawing it (plan: shorter, paler, faint spots,
a younger head).

    ../ladybug-lodge/.venv/bin/python art/studies/ladybug_adolescent_look/study.py [out_dir]

Each look is today's adolescent rest frame (`draw_ladybug_adolescent.py`)
changed on its canvas:

- now: as it is.
- A, shorter: its shell squashed, every other row of its middle
  ([CUT]) dropped, then shaded afresh as two smooth domes; its feet stay
  put, so it stands [len(CUT)] rows shorter with the same head.
- B, paler: A in a soft apricot ([APRICOT]) instead of the grown reds, as
  a real ladybug is before its shell hardens.
- C, spots coming in: B with the grown one's spots, smaller, in the
  grown one's brightest red, its color showing through first.
- D, younger head: C with its antennae a row shorter and a little curl
  on top (the baby's, smaller).
- E, creamy: A in a fresh ladybug's real color, a creamy yellow
  ([CREAM]), before it turns orange and red.
- F, creamy and young: E with D's head and the spots as faint tan
  shadows.
- G: D with its spots dark, as a real ladybug's come in, and the baby's
  rounder eyes at the grown one's height.

`stages.png` shows the baby, adolescent and grown one as they are, then
with G and the grown one given shoulder marks ([SHOULDER]): a cream patch
each side of its hood's foot, as a real ladybug's white marks behind its
head, so growing up adds something.

Writes `lineup.png` (each look between the baby and the grown one, on the
moss, then on cream) and `looks.png` (the looks in a row, the grown one
last), both at 5x.
"""

import importlib.util
import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).parent
OUT.mkdir(parents=True, exist_ok=True)
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

spec = importlib.util.spec_from_file_location(
    "draw_ladybug_adolescent", ROOT / "art/source/draw_ladybug_adolescent.py")
ad = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ad)
dl = ad.dl  # its BODY is the adolescent's

spec = importlib.util.spec_from_file_location("draw_ladybug", ROOT / "art/source/draw_ladybug.py")
dg = importlib.util.module_from_spec(spec)  # the grown one's, as drawn
spec.loader.exec_module(dg)

spec = importlib.util.spec_from_file_location("draw_ladybug_baby", ROOT / "art/source/draw_ladybug_baby.py")
bb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bb)

SHELL = "rsSRL"
# Body rows dropped from the shell's middle: every other one, so it
# squashes evenly and its seam stays a clean slant.
CUT = [44, 46, 48, 50, 52, 54]
APRICOT = {"r": "shell4", "s": "glow1", "S": "glow2", "R": "glow3", "L": "dirt5",
           "X": "shell3"}
# G's spots come in dark, as a real ladybug's do: the grown one's spot
# color.
APRICOT_DARK = {**APRICOT, "X": "chitin1"}
# The grown one's shoulder marks: a cream patch on each of the hood's
# lower corners, under the outline round its face, where it meets the
# shell, as a real ladybug's white marks behind its head. Body pixels;
# the bug's turned a little right, so the two aren't mirrored.
SHOULDER = [(5, 38, "F"), (6, 38, "f"), (7, 38, "f"), (8, 38, "C"),
            (8, 39, "f"), (9, 39, "C"),
            (23, 37, "f"), (24, 37, "f"), (25, 37, "C"),
            (21, 38, "f"), (22, 38, "f"), (23, 38, "C"), (24, 38, "C")]
# A fresh ladybug's real color: creamy yellow, its spots faint shadows.
CREAM = {"r": "dirt3", "s": "dirt4", "S": "dirt5", "R": "cream2", "L": "cream3",
         "X": "dirt3"}
# The grown one's spots shrink to this share of their size coming in, in
# the grown one's brightest red ("X"): its color showing through first.
SPOT_SHARE = 0.6
CURL = ["..KK.",
        ".KoOK",
        "KoKK.",
        "KoK..",
        ".K..."]
CURL_AT = (16, 5)  # body pixels
SHORTER_ANTENNA_ROW = 6  # body row dropped from each antenna's stalk


def rgb(name):
    h = PAL[name].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def grid():
    """Today's adolescent rest frame: [y][x] -> (ch, part, mark) or None."""
    return dl.frame()


def halves(g):
    """Each shell pixel's half, -1 left of the seam, 1 right."""
    out = {}
    for y in range(len(g)):
        seam = dl.seam_x(y - dl.OY) if 0 <= y - dl.OY < len(dl.BODY) else None
        for x, v in enumerate(g[y]):
            if v and v[0] in SHELL and seam is not None:
                out[(x, y)] = -1 if x - dl.OX < seam else 1
    return out


def cut_rows(g, rows, side):
    """[g] with canvas [rows] dropped and as many blank rows added on top,
    and [side] (pixel -> half) moved with it."""
    keep = [y for y in range(len(g)) if y not in rows]
    blank = [[None] * len(g[0]) for _ in rows]
    new = blank + [g[y] for y in keep]
    moved = {}
    for new_y, old_y in enumerate(keep, start=len(rows)):
        for x in range(len(g[0])):
            if (x, old_y) in side:
                moved[(x, new_y)] = side[(x, old_y)]
    return new, moved


def reshade(g, side):
    """The shell's pixels shaded afresh as two smooth domes, as
    `ad.unspotted` does, on their new shape."""
    for s in (-1, 1):
        px = [p for p, h in side.items() if h == s and g[p[1]][p[0]] and g[p[1]][p[0]][0] in SHELL]
        xs = [x for x, _ in px]
        ys = [y for _, y in px]
        x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys) - 3, max(ys) + 1
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        rx, ry = (x1 - x0) / 2 + 0.5, (y1 - y0) / 2 + 0.5
        for x, y in px:
            nx, ny = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
            L = ad.LIGHT
            d = nx * L[0] + ny * L[1] + nz * L[2]
            if d >= ad.GLOSS_FROM:
                ch = "L"
            else:
                i = int((d - ad.DARKEST) / (ad.GLOSS_FROM - ad.DARKEST) * len(ad.RAMP))
                ch = ad.RAMP[max(0, min(len(ad.RAMP) - 1, i))]
            g[y][x] = (ch,) + g[y][x][1:]


def grown_spots():
    """The grown one's spots in body pixels: (middle x, middle y, radius)."""
    body = ad.GROWN
    seen, spots = set(), []
    for y in range(ad.SPOTS_FROM, len(body)):
        for x, ch in enumerate(body[y]):
            if ch not in ad.SPOT or (x, y) in seen:
                continue
            # a spot: dark pixels joined up, inside the shell (not its rim
            # or seam: those touch the outline)
            blob, todo = [], [(x, y)]
            while todo:
                p = todo.pop()
                if p in seen:
                    continue
                px, py = p
                if not (0 <= py < len(body) and 0 <= px < len(body[py])) or body[py][px] not in ad.SPOT:
                    continue
                seen.add(p)
                blob.append(p)
                todo += [(px + 1, py), (px - 1, py), (px, py + 1), (px, py - 1)]
            near_rim = any(body[py + dy][px + dx] == "K"
                           for px, py in blob for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                           if 0 <= py + dy < len(body))
            if 4 <= len(blob) <= 40 and not near_rim:
                mx = sum(p[0] for p in blob) / len(blob) + 0.5
                my = sum(p[1] for p in blob) / len(blob) + 0.5
                spots.append((mx, my, math.sqrt(len(blob) / math.pi)))
    return spots


def body_row_after_cut(y):
    """Where body row [y] ends up on the canvas once [CUT] is dropped."""
    return y + dl.OY + sum(1 for c in CUT if c > y)


def faint_spots(g):
    """The grown one's spots, smaller, in red coming through."""
    for mx, my, r in grown_spots():
        cx, cy, rr = mx + dl.OX, body_row_after_cut(my), r * SPOT_SHARE
        for y in range(int(cy - rr) - 1, int(cy + rr) + 2):
            for x in range(int(cx - rr) - 1, int(cx + rr) + 2):
                if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 > rr * rr:
                    continue
                v = g[y][x]
                if not v or v[0] not in SHELL:
                    continue
                g[y][x] = ("X",) + v[1:]


def younger_head(g):
    """Antennae a row shorter (the tips brought down and in) and a little
    curl on top. On the uncut canvas."""
    oy, ox = dl.OY, dl.OX
    drop = SHORTER_ANTENNA_ROW + oy
    stalks = lambda x: x - ox <= 12 or x - ox >= 24
    old = [row[:] for row in g]
    for y in range(0, drop + 1):
        for x in range(len(g[0])):
            if stalks(x):
                g[y][x] = None
    for y in range(0, drop + 1):
        for x in range(len(g[0])):
            v = old[y][x]
            if not v or not stalks(x) or y == drop:
                continue
            if y < drop:
                side = 1 if x - ox <= 12 else -1
                g[y + 1][x + side] = v
    for dy, row in enumerate(CURL):
        for dx, ch in enumerate(row):
            if ch != ".":
                g[CURL_AT[1] + oy + dy][CURL_AT[0] + ox + dx] = (ch, "round_dome", False)


def round_eyed():
    """Today's adolescent rest frame with the baby's rounder eyes, at the
    grown one's height."""
    saved = dl.FACES
    faces = {}
    for name, f in saved.items():
        f = dict(f)
        if f["eyes"] is dl.EYE:
            f["eyes"] = bb.BABY_EYE
        if f.get("right") is dl.EYE:
            f["right"] = bb.BABY_EYE
        faces[name] = f
    dl.FACES = faces
    try:
        return dl.frame()
    finally:
        dl.FACES = saved


def grown_marked():
    """The grown one's rest frame with its shoulder marks, on the hood
    only."""
    g = dg.frame()
    for x, y, ch in SHOULDER:
        v = g[y + dg.OY][x + dg.OX]
        if v and v[0] in "hHkoO":
            g[y + dg.OY][x + dg.OX] = (ch,) + v[1:]
    return g


def look(name):
    g = round_eyed() if name == "G" else grid()
    if name == "now":
        return g, None
    if name in ("D", "F", "G"):
        younger_head(g)
    side = halves(g)
    g, side = cut_rows(g, [c + dl.OY for c in CUT], side)
    reshade(g, side)
    if name in ("C", "D", "F", "G"):
        faint_spots(g)
    if name == "G":
        return g, APRICOT_DARK
    if name in ("E", "F"):
        return g, CREAM
    return g, (APRICOT if name in ("B", "C", "D") else None)


def image(g, colors=None):
    im = Image.new("RGBA", (len(g[0]), len(g)), (0, 0, 0, 0))
    for y, row in enumerate(g):
        for x, v in enumerate(row):
            if v:
                ch = v[0]
                name = (colors or {}).get(ch) or dl.KEY[ch]
                im.putpixel((x, y), rgb(name))
    return im


def first_frame(source, size):
    im = Image.open(ROOT / "art/source" / source).convert("RGBA")
    return im.crop((0, 0, size[0], size[1]))


def main():
    m = json.load(open(ROOT / "assets/content/critters/ladybug.json"))
    st = {s["name"]: s for s in m["stages"]}
    baby = first_frame(st["baby"]["source"], st["baby"]["size"])
    grown = first_frame(st["grown"]["source"], st["grown"]["size"])
    names = ["now", "A", "B", "C", "D", "E", "F", "G"]
    looks = {n: image(*look(n)) for n in names}

    gap, pad = 6, 4
    w = pad * 2 + baby.width + grown.width + 76 + gap * 2
    h = 68 + pad
    for bg, file in (((110, 135, 80, 255), "moss"), ((251, 234, 205, 255), "cream")):
        sheet = Image.new("RGBA", (w * 2, h * 4 + 4), bg)
        for i, n in enumerate(names + ["grown"]):
            if n == "grown":
                continue
            x0, y0 = (i % 2) * w, (i // 2) * h
            x = x0 + pad
            sheet.alpha_composite(baby, (x, y0 + h - baby.height))
            x += baby.width + gap
            sheet.alpha_composite(looks[n], (x, y0 + h - 68))
            x += 76 + gap
            sheet.alpha_composite(grown, (x, y0 + h - 68))
        sheet.resize((sheet.width * 5, sheet.height * 5), Image.NEAREST).save(OUT / f"lineup_{file}.png")

    row = Image.new("RGBA", (76 * (len(names) + 1) + pad * 2, 68 + pad * 2), (110, 135, 80, 255))
    for i, n in enumerate(names):
        row.alpha_composite(looks[n], (pad + i * 76, pad))
    row.alpha_composite(grown, (pad + len(names) * 76, pad))
    row.resize((row.width * 5, row.height * 5), Image.NEAREST).save(OUT / "looks.png")

    # the three stages as they are, then with G and the marked grown one
    marked = image(grown_marked())
    stages = Image.new("RGBA", (baby.width + 76 * 2 + gap * 2 + pad * 2, (68 + pad) * 2 + pad),
                       (110, 135, 80, 255))
    for i, (adol, gr) in enumerate(((looks["now"], grown), (looks["G"], marked))):
        y = pad + i * (68 + pad)
        stages.alpha_composite(baby, (pad, y + 68 - baby.height))
        stages.alpha_composite(adol, (pad + baby.width + gap, y))
        stages.alpha_composite(gr, (pad + baby.width + 76 + gap * 2, y))
    stages.resize((stages.width * 6, stages.height * 6), Image.NEAREST).save(OUT / "stages.png")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
