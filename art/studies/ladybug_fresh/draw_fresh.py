"""A fresh ladybug, traced from the mockup at its own resolution.

    .venv/bin/python art/studies/ladybug_fresh/draw_fresh.py <mockup> <out_dir>

A study, not in the game: the mockup (`art/source/ladybug_cute_reference.webp`,
or the PNG it came from) is drawn on a grid of about 18 px, 36 x 64 cells.
This samples it there, snaps each cell to the sprite palette (chitin,
shell, cream, blush, coral, glow, rose), then cleans it by hand-written
rules: a dark outline all round, smoothed shading, and the features
redrawn crisp ([EYE], [MOUTH], [BLUSH], [BEAD], [STREAK]), since the
sampling blurs them. Writes `fresh.png` (the sprite), `fresh_rest.png`
and `fresh_blink.png` into <out_dir>.
"""

import json
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
FAMILIES = ("chitin", "shell", "cream", "blush", "coral", "glow", "rose")
W, H = 36, 64
KEY = {"K": "chitin0", "k": "chitin1", "h": "chitin2", "H": "chitin3",
       "r": "shell0", "s": "shell1", "S": "shell2", "R": "shell3", "L": "shell4",
       "c": "cream0", "C": "cream1", "f": "cream2", "F": "cream3",
       "b": "blush0", "B": "blush1", "p": "blush2", "m": "coral0", "M": "coral1",
       "g": "glow0", "G": "glow1", "y": "glow2", "o": "rose2", "q": "rose7", "O": "rose9"}
NAME_KEY = {v: k for k, v in KEY.items()}

# The features, drawn crisp over the trace: (rows, top-left (x, y)).
# Big eyes: dark on top with a big sparkle, warming to a rosy glow below
# with a small sparkle, like the mockup's.
EYE = ["..KKK..",
       ".KkkkK.",
       "KkFFkkK",
       "KkFFkkK",
       "KkkkkhK",
       "KhhhhhK",
       "KhooFhK",
       ".KoooK.",
       "..KKK.."]
EYE_SHUT = [".......",
            ".......",
            ".......",
            ".......",
            "K.....K",
            ".KKKKK.",
            ".......",
            ".......",
            "......."]
EYES = [(8, 24), (22, 24)]
MOUTH = (["KKKKK", "KmmmK", ".KMK."], (16, 33))
BLUSH = [(["bOOb", ".bb."], (9, 34)), (["bOOb", ".bb."], (23, 34))]
# The antennae's tips: round, lit from the upper left.
BEAD = [".KKKK.",
        "KyGGOK",
        "KGGOOK",
        "KOOssK",
        ".KssK."]
BEADS = [(3, 0), (27, 0)]
# The hood's gloss: a long streak down its upper left.
STREAK = {(11, 12): "O", (12, 12): "O",
          (9, 13): "O", (10, 13): "G", (11, 13): "G", (12, 13): "O",
          (8, 14): "O", (9, 14): "G", (10, 14): "G", (11, 14): "O",
          (8, 15): "O", (9, 15): "G", (10, 15): "O",
          (7, 16): "O", (8, 16): "G", (9, 16): "O",
          (7, 17): "O", (8, 17): "O"}


def rgb(name):
    h = PAL[name].lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def lab(c):
    c = c / 255.0
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.9505, 1, 1.089])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def sample(path):
    """The mockup, one cell per sprite pixel: the median of each cell's
    middle, clear where it's mostly background."""
    m = np.asarray(Image.open(path).convert("RGBA")).astype(int)
    solid = (m[..., 3] > 128) & (m[..., :3].min(2) < 235)
    ys, xs = np.where(solid)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    pw, ph = (x1 - x0) / W, (y1 - y0) / H
    names = [n for n in KEY.values()]
    lab_pal = lab(np.array([rgb(n) for n in names]))
    g = [[None] * W for _ in range(H)]
    for j in range(H):
        for i in range(W):
            cx, cy = x0 + (i + 0.5) * pw, y0 + (j + 0.5) * ph
            cell = m[int(cy - ph * .25):int(cy + ph * .25) + 1, int(cx - pw * .25):int(cx + pw * .25) + 1].reshape(-1, 4)
            keep = cell[(cell[:, 3] > 128) & (cell[:, :3].min(1) < 235)]
            if len(keep) > len(cell) * 0.5:
                c = lab(np.median(keep[:, :3], 0).astype(float)[None])
                g[j][i] = NAME_KEY[names[int(((lab_pal - c) ** 2).sum(1).argmin())]]
    return g


def family(ch):
    return KEY[ch].rstrip("0123456789")


def clean(g):
    out = [row[:] for row in g]

    def at(x, y):
        return g[y][x] if 0 <= x < W and 0 <= y < H else None

    # Shading: a lone pixel among one other color of its own family takes it.
    for y in range(H):
        for x in range(W):
            ch = g[y][x]
            if not ch or ch == "K":
                continue
            near = Counter(at(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if (dx or dy))
            near.pop(None, None)
            near.pop("K", None)
            if near[ch] <= 1 and near:
                top, n = near.most_common(1)[0]
                if n >= 4 and family(top) == family(ch):
                    out[y][x] = top
    # The hood's lit side in one rosy brown (the streak goes over it), the
    # shell's shine its own brightest red.
    for y in range(H):
        for x in range(W):
            ch = out[y][x]
            if not ch:
                continue
            if 9 <= y <= 38 and ch in "OmgGy":
                out[y][x] = "o"
            elif y >= 37 and ch in "gGyMO":
                out[y][x] = "R"
    # A dark outline all round.
    for y in range(H):
        for x in range(W):
            if out[y][x] and any(not (0 <= x + dx < W and 0 <= y + dy < H) or not out[y + dy][x + dx]
                                 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                if out[y][x] not in "Kk":
                    out[y][x] = "K"
    # The face: every pixel between a row's first and last cream (so the
    # trace's blur round the eyes goes too), soft cream, paler across its
    # upper right, warmer at its rim.
    face = set()
    for y in range(20, 38):
        xs = [x for x in range(W) if out[y][x] and family(out[y][x]) == "cream"]
        if len(xs) > 2:
            face |= {(x, y) for x in range(xs[0], xs[-1] + 1)}
    for x, y in face:
        rim = any((x + dx, y + dy) not in face for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        out[y][x] = "C" if rim else ("F" if x - (y - 20) * 0.9 > 12 and y < 28 else "f")
    for (x, y), ch in STREAK.items():
        out[y][x] = ch
    for bx, by in BEADS:
        stamp(out, BEAD, (bx, by))
    return out


def eye_cells():
    return {(x + dx, y + dy) for x, y in EYES for dy, row in enumerate(EYE) for dx, ch in enumerate(row) if ch != "."}


def stamp(g, rows, at):
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch != ".":
                g[at[1] + dy][at[0] + dx] = ch


def face(g, eyes=EYE):
    g = [row[:] for row in g]
    for x, y in EYES:
        if eyes is not EYE:
            for dy, row in enumerate(EYE):
                for dx, ch in enumerate(row):
                    if ch != ".":
                        g[y + dy][x + dx] = "f"
        stamp(g, eyes, (x, y))
    stamp(g, *MOUTH)
    for rows, at in BLUSH:
        stamp(g, rows, at)
    return g


def render(g):
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for y in range(H):
        for x in range(W):
            if g[y][x]:
                im.putpixel((x, y), tuple(int(v) for v in rgb(KEY[g[y][x]])) + (255,))
    return im


if __name__ == "__main__":
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    base = clean(sample(src))
    rest, blink = render(face(base)), render(face(base, EYE_SHUT))
    sheet = Image.new("RGBA", (W * 2, H))
    sheet.paste(rest, (0, 0))
    sheet.paste(blink, (W, 0))
    sheet.save(out / "fresh.png")
    rest.save(out / "fresh_rest.png")
    blink.save(out / "fresh_blink.png")
    print(out / "fresh.png", sheet.size)
