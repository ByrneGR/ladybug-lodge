"""Draws the adolescent ladybug's sheet, on the palette, at fine pixels.

    ../ladybug-lodge/.venv/bin/python art/source/draw_ladybug_adolescent.py [--big preview.png]

The adolescent is the grown ladybug (`draw_ladybug.py`) not yet finished:
the same hood, face, feet and every pose, so it reads as the same bug, but
younger (the look study, `art/studies/ladybug_adolescent_look/`, look G):

- a shorter shell ([shorter]: every other row of its middle, [DROP], gone,
  its head [LIFT] rows lower on the same feet, so its head is big for its
  body), redrawn as one clean rounded shape a column narrower each side
  ([clean_shell]): still growing into it;
- shaded as two smooth domes with a small glossy shine ([shade]), in a
  soft apricot ([APRICOT]) rather than the grown one's reds, as a fresh
  ladybug is before its shell darkens, with small dark spots coming in
  ([SPOTS]);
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
# The light, as `draw_ladybug.py`'s shading and the stage study's: from the
# upper left, a little toward the viewer.
LIGHT = (-0.55, -0.65, 0.52)
# The shell's apricots, darkest first, and where along the light (-1 to 1)
# the darkest starts and the brightest ends.
RAMP = "rsSR"
DARKEST = -0.3
BRIGHTEST = 0.93
# Its shine: one streak on its upper left, where the grown one's is, in
# the palest pink (one of its manifest's `paintedLight`, so it stays on the
# sun's side facing left), by body row: (first column, last column).
SHINE = {46: (5, 7), 47: (4, 6), 48: (3, 4), 49: (3, 3)}
# The head's lowest row (its outline under the chin): above it the head
# wins over the shell.
HEAD_TO = 46
# The shell, drawn afresh as one clean rounded shape rather than the grown
# one's cut down: a superellipse round [SHELL_MIDDLE], [SHELL_HALF] across
# and down (outline included), [SHELL_ROUND] its fullness, so its sides run
# smooth and even under the hood, a little narrower than it.
SHELL_MIDDLE = (18.0, 51.0)
SHELL_HALF = (17.0, 11.0)
SHELL_ROUND = 2.25
# The seam between its halves, from under the chin down to its bottom,
# slanting as the bug's turned a little to the right.
SHELL_SEAM = ((19.5, 46.0), (15.5, 60.5))
# Its spots coming in, small and dark: (middle x, middle y, radius), a few
# a half, placed by hand so none is cut by the outline or the seam.
SPOTS = [(9.0, 51.0, 1.65), (6.0, 56.0, 1.2), (12.0, 57.0, 1.2),
         (25.0, 51.0, 1.65), (31.0, 55.0, 1.2), (22.0, 57.0, 1.2)]
SPOT_SHARE = 0.6
SPOT_COLOR = "k"


def in_shell(x, y):
    (cx, cy), (rx, ry) = SHELL_MIDDLE, SHELL_HALF
    return (abs(x + 0.5 - cx) / rx) ** SHELL_ROUND + (abs(y + 0.5 - cy) / ry) ** SHELL_ROUND <= 1


def seam_at(y):
    (x0, y0), (x1, y1) = SHELL_SEAM
    return int(x0 + (y + 0.5 - y0) * (x1 - x0) / (y1 - y0))


def head_of(rows):
    """The set of [rows]' head pixels: everything joined to the face that
    isn't the old shell or its outline, down to [HEAD_TO]."""
    shellish = lambda x, y: rows[y][x] in dl.SHELL_COLORS
    def outer(x, y):
        near = [(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                if 0 <= x + dx < len(rows[0]) and 0 <= y + dy < len(rows)]
        return (any(shellish(*n) for n in near if n[1] > SHELL_TOP_ROW)
                and any(rows[n[1]][n[0]] == "." for n in near))
    seen, todo = set(), [(18, 30)]
    while todo:
        x, y = todo.pop()
        if (x, y) in seen or not (0 <= x < len(rows[0]) and 0 <= y <= HEAD_TO):
            continue
        ch = rows[y][x]
        if ch == "." or (y > SHELL_TOP_ROW and (ch in dl.SHELL_COLORS or outer(x, y))):
            continue
        seen.add((x, y))
        todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return seen


# Above this row nothing is the shell (the antennae's tips share its colors).
SHELL_TOP_ROW = 38


def clean_shell(rows):
    """[rows] (already [shorter]) with the shell redrawn: the head kept,
    the old shell cleared, and the new one ([in_shell]) filled in behind
    the head, outlined where it meets the air, split by its seam, shaded
    as two domes and spotted."""
    w, h = len(rows[0]), len(rows)
    head = head_of(rows)
    out = [["." for _ in range(w)] for _ in range(h)]
    for x, y in head:
        out[y][x] = rows[y][x]
    for y in range(h):
        for x in range(w):
            if in_shell(x, y) and out[y][x] == ".":
                out[y][x] = "S"
    for y in range(h):
        for x in range(w):
            if out[y][x] != "S":
                continue
            near = [(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            if any(not (0 <= nx < w and 0 <= ny < h) or (out[ny][nx] == "." and not in_shell(nx, ny))
                   for nx, ny in near):
                out[y][x] = "K"
    for y in range(HEAD_TO - 1, h):
        x = seam_at(y)
        if out[y][x] == "S":
            # a mark, as the grown one's: the shell is one dome, so facing
            # left its shine stays on its upper left
            out[y][x] = "k"
    shade(out)
    for mx, my, r in SPOTS:
        for y in range(int(my - r) - 1, int(my + r) + 2):
            for x in range(int(mx - r) - 1, int(mx + r) + 2):
                if (x + 0.5 - mx) ** 2 + (y + 0.5 - my) ** 2 <= r * r and out[y][x] in dl.SHELL_COLORS:
                    out[y][x] = SPOT_COLOR
    return ["".join(r) for r in out]


def shade(out):
    """The shell's pixels (still "S") shaded as two smooth domes, one a
    half either side of the seam, lit from the upper left like the rest of
    the bug, then its one shine ([SHINE])."""
    halves = {-1: [], 1: []}
    for y, row in enumerate(out):
        for x, ch in enumerate(row):
            if ch == "S":
                halves[-1 if x < seam_at(y) else 1].append((x, y))
    for px in halves.values():
        xs = [x for x, _ in px]
        x0, x1 = min(xs) - 1, max(xs) + 2
        y0, y1 = SHELL_MIDDLE[1] - SHELL_HALF[1] - 2, SHELL_MIDDLE[1] + SHELL_HALF[1]
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        rx, ry = (x1 - x0) / 2, (y1 - y0) / 2
        for x, y in px:
            nx = (x + 0.5 - cx) / rx
            ny = (y + 0.5 - cy) / ry
            nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
            d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
            i = int((d - DARKEST) / (BRIGHTEST - DARKEST) * len(RAMP))
            out[y][x] = RAMP[max(0, min(len(RAMP) - 1, i))]
    for y, (a, b) in SHINE.items():
        for x in range(a, b + 1):
            if out[y][x] in RAMP:
                out[y][x] = "L"


# Its shell is shorter than the grown one's: these rows of its middle go,
# every other one, so it squashes evenly and its seam stays a clean
# slant; everything above them comes down as many rows, so its head sits
# lower on the same feet ([lowered]).
DROP = [44, 46, 48, 50, 52, 54]
LIFT = len(DROP)
# Its shell's soft apricot, before it reddens (by the shell's letters,
# darkest first, then its shine), and the grown one's spots coming in on
# it, dark, at this share of their size ([coming_in]).
APRICOT = {"r": "shell4", "s": "glow1", "S": "glow2", "R": "glow3", "L": "blush2"}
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

dl.BODY = clean_shell(shorter(younger(GROWN)))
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
