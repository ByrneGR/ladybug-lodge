"""Draws the adolescent ladybug's sheet, on the palette, at fine pixels.

    ../ladybug-lodge/.venv/bin/python art/source/draw_ladybug_adolescent.py [--big preview.png]

The adolescent is the grown ladybug (`draw_ladybug.py`) not yet finished:
the same hood, face, feet and every pose, so it reads as the same bug, but
younger (the look study, `art/studies/ladybug_adolescent_look/`, look G):

- a shorter shell ([shorter]: every other row of its middle, [DROP], gone,
  its head [LIFT] rows lower on the same feet, so its head is big for its
  body) and a column narrower each side ([narrower]): still growing into
  it;
- repainted as two smooth domes with a glossy shine ([unspotted]), in a
  soft apricot ([APRICOT]) rather than the grown one's reds, as a fresh
  ladybug is before its shell darkens, with the grown one's spots coming
  in, smaller and dark ([coming_in]);
- smaller wings, soft and pale ([WING_SCALE], [WING_TINT]): too young to
  fly on;
- a younger head ([younger], [faces]): the baby's rounder open eye,
  antennae a row shorter and a little curl of hair, so from baby to grown
  the curl shrinks and goes, the antennae grow, the shell reddens and the
  spots fill in.

Everything the grown one's drawing places by its body's rows comes down
with the head ([lowered]: the face, the antennae's bend, the shell's top,
seam and hinge, the wings' roots).

Its wings are still too soft to fly on, so its sheet has no flight but
the liftoff and the beat it buzzes with (`CritterFlight.flutter`), and
two frames for landing badly ([STUMBLE], [STEADY]): pitched forward over
its front foot, eyes wide and wings askew, then catching itself, leaning
back with a sheepish wink. Frames in its manifest's `poses` order
([frames]). Writes `art/source/ladybug_adolescent.png` and its parts sheet
(`ladybug_adolescent_parts.png`). Rerun it, then
`art/pipeline/build_critters.py`, after changing it (or `draw_ladybug.py`).
"""

import importlib.util
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]

spec = importlib.util.spec_from_file_location("draw_ladybug", ROOT / "art/source/draw_ladybug.py")
dl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dl)

GROWN = list(dl.BODY)
# The shell's rows, from where its shoulders show beside the chin; above
# [SPOTS_FROM] only its reds are repainted (the dark pixels there are the
# hood's shadow on it).
SHELL_FROM = 36
SPOTS_FROM = 42
# The light, as `draw_ladybug.py`'s shading and the stage study's: from the
# upper left, a little toward the viewer.
LIGHT = (-0.55, -0.65, 0.52)
# The shell's reds, darkest first, and where along the light (-1 to 1) the
# darkest starts and the shine begins.
RAMP = "rsSR"
DARKEST = -0.35
GLOSS_FROM = 0.9
# The shell's rows that narrow: from its shoulders down.
NARROW_FROM = 39
SPOT = "khH"


def unspotted(rows):
    """[rows] with the shell repainted as two smooth domes, one per half
    of it (either side of its seam), lit from the upper left like the
    rest of the bug: its spots go, and its light runs on unbroken. Each
    half's pixels are shaded by where they sit on an oval the size of the
    half ([RAMP], darkest first), with the shine ([GLOSS_FROM]) where the
    light's strongest. The outline, the seam and the hood's shadow on the
    shell's top ([SPOTS_FROM]) stay."""
    out = [list(r) for r in rows]
    halves = {-1: [], 1: []}
    for y in range(SHELL_FROM, len(rows)):
        seam = dl.seam_x(y)
        for x, ch in enumerate(rows[y]):
            if ch in ".K" or seam is None or x == seam:
                continue
            if y < SPOTS_FROM and ch not in dl.SHELL_COLORS:
                continue
            if abs(x - seam) <= 1 and ch in "k":
                continue
            halves[-1 if x < seam else 1].append((x, y))
    for side, px in halves.items():
        xs = [x for x, _ in px]
        ys = [y for _, y in px]
        x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys) - 3, max(ys) + 1
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        rx, ry = (x1 - x0) / 2 + 0.5, (y1 - y0) / 2 + 0.5
        for x, y in px:
            nx = (x + 0.5 - cx) / rx
            ny = (y + 0.5 - cy) / ry
            nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
            d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
            if d >= GLOSS_FROM:
                out[y][x] = "L"
                continue
            i = int((d - DARKEST) / (GLOSS_FROM - DARKEST) * len(RAMP))
            out[y][x] = RAMP[max(0, min(len(RAMP) - 1, i))]
    return ["".join(r) for r in out]


def narrower(rows):
    """[rows] with the shell a column narrower each side, from its
    shoulders down: the column two in from each side's edge goes (the
    outline and its rim pixel stay), and the sides close in."""
    out = list(rows)
    for y in range(NARROW_FROM, len(rows)):
        row = rows[y]
        filled = [x for x, ch in enumerate(row) if ch != "."]
        if len(filled) < 8:
            continue
        a, b = filled[0] + 2, filled[-1] - 2
        row = row[:b] + row[b + 1:] + "."
        row = "." + row[:a] + row[a + 1:]
        out[y] = row
    return out


# Its shell is shorter than the grown one's: these rows of its middle go,
# every other one, so it squashes evenly and its seam stays a clean
# slant; everything above them comes down as many rows, so its head sits
# lower on the same feet ([lowered]).
DROP = [44, 46, 48, 50, 52, 54]
LIFT = len(DROP)
# Its shell's soft apricot, before it reddens (by the shell's letters,
# darkest first, then its shine), and the grown one's spots coming in on
# it, dark, at this share of their size ([coming_in]).
APRICOT = {"r": "shell4", "s": "glow1", "S": "glow2", "R": "glow3", "L": "dirt5"}
SPOT_SHARE = 0.6
SPOT_COLOR = "k"
# A younger head: each antenna's stalk a row shorter (this row of it
# goes, the tip above coming down and in to meet it), and a little curl
# of hair on top (the baby's, smaller), its top-left at [CURL_AT].
STALK_ROW = 6
CURL = ["..KK.",
        ".KoOK",
        "KoKK.",
        "KoK..",
        ".K..."]
CURL_AT = (16, 5)


def shell(rows):
    return unspotted(narrower(rows))


def lowered(y):
    """Where the grown one's body row [y] is on the adolescent's (one of
    [DROP] is where the row under it went)."""
    return y + LIFT - sum(1 for d in DROP if d < y)


def shorter(rows):
    """[rows] with [DROP] taken out and as many blank rows put on top."""
    blank = "." * len(rows[0])
    return [blank] * LIFT + [r for y, r in enumerate(rows) if y not in DROP]


def younger(rows):
    """[rows] with the antennae a row shorter and the curl on top."""
    out = [list(r) for r in rows]
    stalk = lambda x: x <= 12 or x >= 24
    for y in range(STALK_ROW + 1):
        for x in range(len(out[y])):
            if stalk(x):
                out[y][x] = "."
    for y in range(STALK_ROW):
        for x, ch in enumerate(rows[y]):
            if stalk(x) and ch != ".":
                out[y + 1][x + (1 if x <= 12 else -1)] = ch
    for dy, row in enumerate(CURL):
        for dx, ch in enumerate(row):
            if ch != ".":
                out[CURL_AT[1] + dy][CURL_AT[0] + dx] = ch
    return ["".join(r) for r in out]


def grown_spots():
    """The grown one's spots, each (middle x, middle y, radius), body
    pixels: the dark blobs on its shell that don't touch its outline."""
    seen, spots = set(), []
    for y in range(SPOTS_FROM, len(GROWN)):
        for x, ch in enumerate(GROWN[y]):
            if ch not in SPOT or (x, y) in seen:
                continue
            blob, todo = [], [(x, y)]
            while todo:
                px, py = todo.pop()
                if (px, py) in seen or not (0 <= py < len(GROWN) and 0 <= px < len(GROWN[py])):
                    continue
                if GROWN[py][px] not in SPOT:
                    continue
                seen.add((px, py))
                blob.append((px, py))
                todo += [(px + 1, py), (px - 1, py), (px, py + 1), (px, py - 1)]
            rim = any(GROWN[py + dy][px + dx] == "K" for px, py in blob
                      for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if 0 <= py + dy < len(GROWN))
            if 4 <= len(blob) <= 40 and not rim:
                spots.append((sum(p[0] for p in blob) / len(blob) + 0.5,
                              sum(p[1] for p in blob) / len(blob) + 0.5,
                              math.sqrt(len(blob) / math.pi)))
    return spots


def coming_in(rows):
    """[rows] (already [shorter]) with the grown one's spots, smaller, where
    they'd be, dark on the shell."""
    out = [list(r) for r in rows]
    for mx, my, r in grown_spots():
        below = [d for d in DROP if d < my]
        cy, rr = my + LIFT - len(below), r * SPOT_SHARE
        for y in range(int(cy - rr) - 1, int(cy + rr) + 2):
            for x in range(int(mx - rr) - 1, int(mx + rr) + 2):
                if (x + 0.5 - mx) ** 2 + (y + 0.5 - cy) ** 2 <= rr * rr and out[y][x] in dl.SHELL_COLORS:
                    out[y][x] = SPOT_COLOR
    return ["".join(r) for r in out]


def shifted(at):
    """A (rows, (x, y)) feature moved down to the adolescent's head."""
    rows, (x, y) = at
    return rows, (x, lowered(y))


def faces():
    """The grown faces on its lower head, with the baby's rounder open eye
    (`draw_ladybug_baby.py`'s [BABY_EYE])."""
    out = {}
    for name, f in dl.FACES.items():
        f = dict(f)
        for k in ("eyes", "right"):
            if f.get(k) is dl.EYE:
                f[k] = BABY_EYE
        f["mouth"] = shifted(f["mouth"])
        f["blush"] = [shifted(b) for b in f["blush"]]
        out[name] = f
    return out


# The baby's rounder open eye.
spec = importlib.util.spec_from_file_location("draw_ladybug_baby", ROOT / "art/source/draw_ladybug_baby.py")
baby = importlib.util.module_from_spec(spec)
spec.loader.exec_module(baby)
BABY_EYE = baby.BABY_EYE

dl.BODY = coming_in(shorter(younger(shell(GROWN))))
dl.KEY = {**dl.KEY, **APRICOT}
dl.FACES = faces()
dl.EYES = [(x, lowered(y)) for x, y in dl.EYES]
# Its antennae's tips are a row lower for being shorter.
dl.TIP_ROWS = lowered(dl.TIP_ROWS) + 1
dl.ANTENNA_ROWS = lowered(dl.ANTENNA_ROWS)
dl.BEND_ROOT = lowered(dl.BEND_ROOT)
dl.SHELL_TOP = lowered(dl.SHELL_TOP)
dl.SHOULDERS = lowered(dl.SHOULDERS)
dl.NECK = tuple(lowered(y) for y in dl.NECK)
dl.SEAM = tuple((x, lowered(y)) for x, y in dl.SEAM)
dl.HINGE = lowered(dl.HINGE)
dl.JOINTS = [(x, lowered(y), side) for x, y, side in dl.JOINTS]
dl.MID = lowered(dl.MID + 1)
# Its wings: smaller, and soft and pale, not yet dried: the leading vein a
# soft tan, the smoky tips and the veins from the root pale cream.
WING_SCALE = 0.75
WING_TINT = {"k": "C", "C": "f"}
dl.WING_SCALE = WING_SCALE
dl.WING_TINT = WING_TINT
# Its arms: the grown one's, out and up the same, but slimmer and shorter,
# a younger bug's: a thinner shin and a smaller hand, reaching about
# three quarters as far, from shoulders a column in (its shell is
# narrower) and lowered with the rest of its shell. Any thinner and a
# slanting arm breaks up into bits of outline.
dl.ARM_HIP = {side: (x + (1 if side == "left" else -1), lowered(y))
              for side, (x, y) in dl.ARM_HIP.items()}
dl.ARM_SHIN = 0.8
dl.ARM_HAND = (1.4, 1.2)
dl.ARMS_OUT = (-4, -1)
dl.ARMS_UP = (-3, -5)

# Landing badly: pitched forward over its front foot, its back foot off
# the ground, eyes wide, wings drooping askew; then caught, leaning back,
# feet planted wide, with a sheepish wink.
STUMBLE = dict(face_name="surprised", lean=(3, 1), settle=2, sway=(3, 3),
               wings=(22, -24, 2.0), open_=2,
               feet={"left": (-3, 2, 0), "right": (3, 0, 0)})
STEADY = dict(face_name="wink", lean=(-1, 0), settle=1, sway=(-3, -2),
              feet={"left": (-2, 0, 0), "right": (2, 0, 0)})


def frames():
    """Every frame, in the manifest's `poses` order: the grown one's, but
    for its flight (the liftoff and the plain beat only), then its
    hop-flutter's landing and the stumble."""
    grown = dl.frames()
    # rest .. walk7 (16), liftoff0..3 (4), pushOff, touchdown, fly0..5
    stand, liftoff, beat = grown[:16], grown[16:20], grown[22:28]
    seek = dl.seek_frames()
    # happy .. kickFollow (it can't fly), then hide and seek's
    faces = grown[46:-len(dl.AIR_KICK) - len(seek) - 1]
    land = dl.frame(wings=dl.TOUCHDOWN, open_=dl.OPEN, settle=1, sway=(1, -1))
    # lying in bed: its narrower shell, lower down, its spots coming in
    lie = dl.lying(top=dl.LYING_TOP + LIFT, half=dl.LYING_HALF - 1,
                   spot_share=SPOT_SHARE, spot_color=SPOT_COLOR)
    return [*stand, *liftoff, *beat, land,
            dl.frame(**STUMBLE), dl.frame(**STEADY), *faces, *seek, lie]


if __name__ == "__main__":
    fs = frames()
    im, parts = dl.render(fs)
    out = ROOT / "art/source/ladybug_adolescent.png"
    im.save(out)
    parts.save(out.with_name("ladybug_adolescent_parts.png"))
    print(out, im.size, len(fs))
    if "--big" in sys.argv:
        bg = Image.new("RGBA", im.size, (110, 135, 80, 255))
        bg.alpha_composite(im)
        bg.resize((im.width * 6, im.height * 6), Image.NEAREST).save(
            sys.argv[sys.argv.index("--big") + 1])
