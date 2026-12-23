"""A study: the game's ladybug polished after `mockup.webp`.

    .venv/bin/python -B art/studies/ladybug_polish/draw_polish.py

Builds a cleaner body map for `art/source/draw_ladybug.py`, at the same size
and with the same places for its face, seam and feet, so that script's poses
all still work on it: an even hood, curved over the brow, a clear shine, clean round spots, a closed smile. Writes `polish.png` (standing) and
`polish_sheet.png` (every frame). Its map is now that script's `BODY`.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "source"))
import draw_ladybug as d  # noqa: E402

HEAD_MIDDLE = 18  # as the game's: an odd width, the face's features either side
HEAD = {y: round(16.4 * max(0, 1 - ((y - 24.6) / 15.9) ** 2) ** 0.5) for y in range(9, 41)}
FACE = {20: 4, 21: 7, 22: 9, 23: 11, 24: 11, 25: 11, 26: 12, 27: 12, 28: 12, 29: 12, 30: 12,
        31: 12, 32: 11, 33: 11, 34: 10, 35: 9, 36: 7, 37: 5}
# The shell, by half width either side of 17.5.
SHELL = dict(zip(range(36, 61), [12, 13, 14, 15, 16, 16, 17, 17, 18, 18, 18, 18, 18, 18, 18, 17, 17, 16, 16, 15,
                                 14, 13, 12, 10, 8]))
# The seam's column, a row, from under the chin.
SEAM = dict(zip(range(40, 60), [19, 19, 18, 18, 18, 18, 17, 17, 17, 16, 16, 16, 15, 15, 15, 15, 15, 15, 15, 16]))
# (middle x, middle y, radius)
SPOTS = [(x, y, 2.95) for x, y in ((9.5, 44.5), (25.5, 44.5), (8.5, 53.5), (23.5, 53.5), (0.5, 48.5), (34.5, 48.5))]
# The antennae, the game's own: thin, leaning out in one line; the right one
# mirrors the left.
BALL = [".KKKK.", "KyGGOK", "KGGOOK", "KOOmmK", ".KmmK.", "..KKK."]
STALK = [(4, 8, "Hk"), (5, 8, "HoK"), (6, 8, "Kok"), (7, 8, "KHoK"), (8, 9, "kHk"), (9, 9, "KHHK"), (10, 10, "KHKK")]


def edge(cells):
    return {(x, y) for x, y in cells
            if any((x + a, y + b) not in cells for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))}


def shell(g):
    cells = {(x, y) for y, n in SHELL.items() for x in range(18 - n, 18 + n)}
    for x, y in cells:
        # rounded shade, falling away to the lower right
        t = (x - 14) * 0.55 + (y - 46) * 0.75
        ch = "R" if t < -6.5 else "S" if t < 6 else "s" if t < 11.5 else "r"
        g[x, y] = ch
    for x, y in ((5, 40), (6, 40), (7, 40), (4, 41), (5, 41), (6, 41), (3, 42), (4, 42), (5, 42), (3, 43), (4, 43), (8, 40), (7, 41), (3, 44)):
        g[x, y] = "O" if (x, y) in ((5, 41), (4, 42), (5, 40), (6, 40), (4, 41)) else "L"
    for mx, my, r in SPOTS:
        for x, y in cells:
            if (x - mx) ** 2 + (y - my) ** 2 <= r * r:
                g[x, y] = "k"
    for y, x in SEAM.items():
        g[x, y] = "k"  # not the outline's: the shell stays one dome, lit as one
    for p in edge(cells):
        g[p] = "K"


def head(g):
    m = HEAD_MIDDLE
    cells = {(x, y) for y, n in HEAD.items() for x in range(m - n, m + n + 1)}
    for x, y in cells:
        t = (x - m) + (y - 21) * 0.5
        g[x, y] = "o" if t < -2 else "H" if t < 6 else "h" if t < 11 else "k"
        # it turns under toward the lower left cheek and the chin, as the game's
        turn = (y - 27) * 1.0 - (x - (m - 16)) * 0.25
        if x < m and turn > 0:
            g[x, y] = "H" if turn < 3 else "h"
        if y > 35:
            g[x, y] = "h" if x < m + 5 else "k"
    for y, a, row in ((13, 11, "OOO"), (14, 9, "OGGO"), (15, 8, "OGO"), (16, 7, "OGO"), (17, 7, "OO"), (18, 6, "O")):
        for i, ch in enumerate(row):
            g[a + i, y] = ch
    face = {(x, y) for y, n in FACE.items() for x in range(m - n, m + n + 1)}
    for x, y in face:
        g[x, y] = "F" if y < 28 and 13 + (y - 22) * 1.2 <= x < 28 else "f"  # light, slanting in
    for x, y in edge(face):
        if x < m and 20 < y < 28 and (x - 1, y) not in face:
            g[x - 1, y] = "h"  # the hood's rim, shading the brow's left
        g[x, y] = "C"
    for p in edge(cells):
        g[p] = "K"


def antennae(g):
    for side in (-1, 1):
        for y, row in enumerate(BALL):
            for i, ch in enumerate(row):
                if ch != ".":
                    # its light isn't mirrored; its underside's outline is
                    g[(3 + i if side < 0 else 33 - i if y == 5 else 28 + i), y] = ch
        for y, a, row in STALK:
            for i, ch in enumerate(row):
                x = a + i
                if side > 0:
                    x, ch = 36 - x, {"o": "H", "H": "h"}.get(ch, ch)
                g[x, y] = ch


def body_map():
    g = {}
    shell(g)
    head(g)
    antennae(g)
    return ["".join(g.get((x, y), ".") for x in range(d.W)) for y in range(d.H)]


def apply():
    d.BODY = body_map()
    d.TIP_ROWS = 4
    d.BELLY = (11, 24, 61)
    d.MOUTH = (["KKKKK", "KmMmK", ".KKK."], (16, 33))
    d.BLUSH = [(["OOO", "bbb"], (9, 34)), (["OOO", "bbb"], (25, 34))]
    for f in d.FACES.values():
        if f["mouth"][0] == ["KKKKK", "KmmmK", ".KMK."]:
            f["mouth"] = d.MOUTH
        if len(f["blush"][0][0]) == 2:
            f["blush"] = d.BLUSH
    return d


if __name__ == "__main__":
    apply()
    one, _ = d.render([d.frame()])
    one.save(HERE / "polish.png")
    sheet, _ = d.render(d.frames())
    sheet.save(HERE / "polish_sheet.png")
    print(one.getbbox(), sheet.size)
