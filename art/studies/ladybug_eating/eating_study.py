"""The ladybug eating the mushroom: a sketch, to settle how it looks before
building it.

    .venv/bin/python art/studies/ladybug_eating/eating_study.py [out_dir]

- Bites: the grown mushroom (`draw_mushroom.grown`) with bites carved out
  of its cap, from data (`BITES`: circles in art pixels, a few per bite so
  its edge is scalloped like tooth marks). The cut is outlined in the cap's
  outline (`rose2`) with the cap's cream flesh showing just inside it, as a
  bitten mushroom shows white. Each side has two bite sites, eaten in
  order: the cap's lower corner (where a ladybug's mouth reaches), then its
  shoulder. Written with the game's tones (the cap a step darker).
- Eating frames: the fresh ladybug (`draw_ladybug_fresh`) leaning toward
  the plant: its head shifted toward it over its shell (`lean`), on tiptoe
  (`stretch`), mouth open wide (reach), shut (chomp), then tugging back
  (tug) as the bite comes away; then the nectar's chewing and lick frames.
- The jar: the two on bed2, the ladybug standing beside the mushroom on the
  hilltop, as a strip of key frames and an animated GIF at 8x (an iPhone's
  scale), plus the crowding case with bed1 planted too. Unlit: the sprites
  are drawn as painted over the painted art.
"""

import importlib.util
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).parent / "out"
OUT.mkdir(parents=True, exist_ok=True)
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


dm = load("draw_mushroom", "art/source/draw_mushroom.py")
dl = load("draw_ladybug_fresh", "art/source/draw_ladybug_fresh.py")
MANIFEST = json.loads((ROOT / "assets/content/plants/mushroom.json").read_text())
TONES = MANIFEST["stages"][-1]["tones"]
D = dm.D  # fine pixels per art pixel (2)


def rgba(name):
    h = PAL[name].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


# --- Bites ---------------------------------------------------------------

# Each bite: circles (x, y, radius) in art pixels on the 26 x 32 canvas,
# drawn for the left side; the right side's are mirrored. Centers sit just
# outside the cap's edge so each takes a rounded chunk, and their meeting
# points leave little teeth between them.
BITES = [
    # 1: a round notch out of the lower corner, at the ladybug's mouth,
    # with a little scallop toward the gills
    [(0.9, 12.8, 3.1), (3.0, 14.8, 1.6)],
    # 2: a smaller notch in the side above it, a tooth of cap left between
    # them, below the crown, so the dome's round top stays whole
    [(0.1, 7.0, 2.5)],
]
FLESH = ["cream2", "cream3"]  # the cut face: shaded, lit


def mirrored(bite):
    return [(26 - x, y, r) for x, y, r in bite]


def carve(c, circles):
    """Carves [circles] (art pixels) out of canvas [c]'s cap and gills,
    then outlines the cut and shows the flesh just inside it."""
    W, H = dm.W, dm.H
    cut = set()
    for (x, y) in list(c.px):
        if y >= 18 * D:  # the stem and skirt stay whole
            continue
        for cx, cy, r in circles:
            dx, dy = (x + 0.5) / D - cx, (y + 0.5) / D - cy
            if dx * dx + dy * dy <= r * r:
                cut.add((x, y))
                break
    if not cut:
        return
    for p in cut:
        del c.px[p]
    # No slivers: a pixel left with fewer than two neighbors goes too.
    while True:
        lone = [p for p in c.px if p[1] < 18 * D and sum(
            (p[0] + ox, p[1] + oy) in c.px for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1))) < 2]
        if not lone:
            break
        for p in lone:
            del c.px[p]
            cut.add(p)
    near = lambda p, s: any((p[0] + ox, p[1] + oy) in s for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
    rim = {p for p in c.px if near(p, cut)}
    for p in rim:
        c.px[p] = dm.OUTLINE
    flesh = {p for p in c.px if p not in rim and near(p, rim) and c.px[p] != dm.OUTLINE}
    for p in flesh:
        c.px[p] = FLESH[1]
    # A second row of flesh where the cut is deep in the cap, so it reads
    # as the cap's thickness rather than a line.
    for p in [p for p in c.px if p not in rim and p not in flesh and near(p, flesh)
              and c.px[p].startswith("rose") and p[1] < 15 * D]:
        c.px[p] = FLESH[0]


def bitten(left, right):
    """The grown mushroom with [left] and [right] bites (0-2 each) taken."""
    c = dm.grown()
    circles = []
    for i in range(left):
        circles += BITES[i]
    for i in range(right):
        circles += mirrored(BITES[i])
    carve(c, circles)
    return toned(c.image())


def toned(im):
    """[im] recolored by the stage's tones, as the game shows it."""
    swap = {rgba(a): rgba(b) for a, b in TONES.items()}
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            if px[x, y] in swap:
                px[x, y] = swap[px[x, y]]
    return out


LEVELS = {"whole": (0, 0), "nibbled": (1, 0), "eaten": (2, 0), "both sides": (1, 1), "well eaten": (2, 2)}


# --- Eating frames -------------------------------------------------------

def frame(face="rest", lean=(0, 0), stretch=0, settle=0, sway=(0, 0), tilt=0):
    """A ladybug frame (fine pixels) with its head moved [lean] (right,
    down) over its shell, the whole body [stretch] rows taller and its
    shell's top [tilt] pixels toward the lean."""
    g = [[None] * dl.CW for _ in range(dl.CH)]
    for side, left in dl.FEET.items():
        dl.foot(g, left, dl.GROUND)
    cells = dl.face(dl.antennae(dl.body(), sway), face)
    shell = {p: v for p, v in cells.items() if p[1] > 38}
    head = {p: v for p, v in cells.items() if p not in shell}
    top = min(y for _, y in shell)
    sheared = {}
    for (x, y), v in shell.items():
        # the shell's top leans with the head, its bottom stays on its feet
        dx = round(tilt * max(0, (top + 10 - y)) / 10)
        sheared[(x + dx, y)] = v
    layers = [shell, {(x, y - stretch): v for (x, y), v in sheared.items()},
              {(x + lean[0], y + lean[1] - stretch): v for (x, y), v in head.items()}]
    for layer in layers:
        for (x, y), v in layer.items():
            dl.put(g, dl.OX + x, dl.OY + y + settle, *v)
    # The neck: where the head moved off the shell's top it leaves a gap,
    # filled with the shell's shade under the chin (its outline at the
    # row's ends), as if the shell's top had been there under the hood.
    for y in range(dl.OY + 32, dl.OY + 46):
        row = [x for x in range(dl.CW) if g[y][x]]
        if not row:
            continue
        for x in range(row[0], row[-1] + 1):
            if g[y][x] is None:
                below = next((g[yy][x] for yy in range(y + 1, min(dl.CH, y + 6)) if g[yy][x]), None)
                if below:
                    edge = g[y][x - 1] is None or g[y][x + 1] is None
                    g[y][x] = ("K" if edge else "r", "dome", False)
    im = Image.new("RGBA", (dl.CW, dl.CH), (0, 0, 0, 0))
    for y in range(dl.CH):
        for x in range(dl.CW):
            if g[y][x]:
                im.putpixel((x, y), dl.rgba(g[y][x][0]))
    return im


POSES = {
    "rest": frame(),
    "curious": frame("curious", sway=(-2, 2)),
    # reach: on tiptoe, head toward the cap, mouth wide, antennae perked
    "reach": frame("gulp", lean=(3, 0), stretch=1, sway=(-1, 3)),
    # chomp: head pushed in, mouth shut on the cap's edge
    "chomp": frame("munch", lean=(4, 1), stretch=1, sway=(0, 2)),
    # tug: pulling back with the bite, settling off its toes
    "tug": frame("munch", lean=(1, 1), tilt=0, sway=(1, 0)),
    "munch": frame("munch"),
    "munchDown": frame("munch", settle=1),
    "yum": frame("yum"),
    "happy": frame("happy"),
}
WALK = [Image.open(ROOT / "art/source/ladybug_fresh.png").crop(((8 + i) * dl.CW, 0, (9 + i) * dl.CW, dl.CH))
        for i in range(8)]


# --- The jar -------------------------------------------------------------

ART = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA")
PATCH = Image.open(ROOT / "assets/images/plants/soil_patch.png").convert("RGBA")
CROP = (58, 116, 150, 186)  # art pixels around the center bed
SCALE = 4  # fine pixels to screen pixels: 8x an art pixel
PLANT = (104, 166)  # bed2's foot
NEIGHBOR = (78, 166)  # bed1's
SPOT = (PLANT[0] - 19, PLANT[1] + 1)  # where the ladybug stands to eat, facing right
CRUMBS = ["coral1", "cream3", "coral0"]


def place(canvas, im, foot_art, foot_px):
    """Pastes [im] (fine pixels) with its foot [foot_px] at art point [foot_art]."""
    x = round((foot_art[0] - CROP[0]) * D) - foot_px[0]
    y = round((foot_art[1] - CROP[1]) * D) - foot_px[1]
    canvas.alpha_composite(im, (x, y))


def scene(bug, bug_at, plant, crumbs=(), neighbor=False):
    w, h = (CROP[2] - CROP[0]) * D, (CROP[3] - CROP[1]) * D
    canvas = ART.crop(CROP).resize((w, h), Image.NEAREST)
    plants = [(NEIGHBOR, toned(dm.grown().image()))] if neighbor else []
    plants.append((PLANT, plant))
    for foot, im in plants:
        place(canvas, PATCH, foot, (13 * D, 3 * D))
    for foot, im in plants:
        place(canvas, im, foot, (13 * D, 32 * D))
    place(canvas, bug, bug_at, (19 * D, 34 * D))
    # crumbs over everything, like the nectar drop (`Depth.guide`)
    for (x, y), name in crumbs:
        # each a whole art pixel, so it reads
        canvas.paste(rgba(name), (round(x - CROP[0]) * D, round(y - CROP[1]) * D, (round(x - CROP[0]) + 1) * D, (round(y - CROP[1]) + 1) * D))
    return canvas.resize((w * SCALE, h * SCALE), Image.NEAREST)


def crumb_fall(t):
    """Crumbs from the bite (the cap's lower-left corner) falling to the
    moss over [t] frames since the tug: (art point, color)."""
    start = [(PLANT[0] - 12.0, PLANT[1] - 17.0), (PLANT[0] - 11.0, PLANT[1] - 16.5), (PLANT[0] - 12.5, PLANT[1] - 16.0)]
    out = []
    for i, (x, y) in enumerate(start):
        fall = min(PLANT[1] + 1 - y - i * 0.5, 0.35 * (t + 1) ** 2 * (0.9 + 0.3 * i))
        # tumbling off toward the stem, out from behind the ladybug's cheek
        out.append(((x + min(t, 5) * (0.7 + 0.35 * i), y + fall), CRUMBS[i]))
    return out


def sequence():
    """The meal: (pose, ground point, plant, crumbs, ms)."""
    whole, one = bitten(0, 0), bitten(1, 0)
    seq = []
    # walks in from the left, an art pixel a frame
    for i in range(10):
        seq.append((WALK[i % 8], (SPOT[0] - 10 + i, SPOT[1]), whole, (), 110))
    seq.append((POSES["rest"], SPOT, whole, (), 400))
    seq.append((POSES["curious"], SPOT, whole, (), 700))
    seq.append((POSES["reach"], SPOT, whole, (), 320))
    seq.append((POSES["chomp"], SPOT, whole, (), 220))
    seq.append((POSES["chomp"], SPOT, whole, (), 160))
    for t in range(4):
        seq.append((POSES["tug"], SPOT, one, crumb_fall(t), 90))
    for t, pose in enumerate(["munch", "munchDown"] * 3):
        seq.append((POSES[pose], SPOT, one, crumb_fall(4 + t) if t < 2 else crumb_fall(9), 170))
    seq.append((POSES["yum"], SPOT, one, crumb_fall(9), 600))
    seq.append((POSES["happy"], SPOT, one, crumb_fall(9), 900))
    return seq


def main():
    # Bite levels, 8x, on the moss's green.
    levels = list(LEVELS.items())
    sheet = Image.new("RGBA", (dm.W * len(levels) + 8 * (len(levels) - 1), dm.H), (0, 0, 0, 0))
    for i, (name, (l, r)) in enumerate(levels):
        sheet.alpha_composite(bitten(l, r), (i * (dm.W + 8), 0))
    bg = Image.new("RGBA", sheet.size, (70, 95, 50, 255))
    bg.alpha_composite(sheet)
    bg.resize((sheet.width * 6, sheet.height * 6), Image.NEAREST).save(OUT / "bites.png")
    # The poses side by side.
    names = ["rest", "curious", "reach", "chomp", "tug", "munch", "munchDown", "yum"]
    strip = Image.new("RGBA", (dl.CW * len(names), dl.CH), (70, 95, 50, 255))
    for i, n in enumerate(names):
        strip.alpha_composite(POSES[n], (i * dl.CW, 0))
    strip.resize((strip.width * 4, strip.height * 4), Image.NEAREST).save(OUT / "poses.png")
    # The meal in the jar.
    frames = [scene(*s[:4]) for s in sequence()]
    durations = [s[4] for s in sequence()]
    frames[0].save(OUT / "meal.gif", save_all=True, append_images=frames[1:], duration=durations, loop=0, disposal=2)
    keys = [11, 12, 13, 15, 18, 25]
    w, h = frames[0].size
    half = [f.resize((w // 2, h // 2), Image.NEAREST) for f in frames]
    strip = Image.new("RGBA", (w // 2 * 3, h // 2 * 2))
    for i, k in enumerate(keys):
        strip.alpha_composite(half[k], ((i % 3) * w // 2, (i // 3) * h // 2))
    strip.save(OUT / "meal_keys.png")
    # Crowded: bed1 planted too, so the spot is on its patch.
    scene(POSES["chomp"], SPOT, bitten(0, 0), neighbor=True).save(OUT / "crowded.png")
    print(OUT)


if __name__ == "__main__":
    main()
