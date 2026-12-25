"""Draws the bugs' close-up sheets: the many frames it moves through on
its card (`BugPortrait`, `lib/bug_portrait.dart`).

    .venv/bin/python art/source/draw_ladybug_closeup.py [--gif <dir>]

On its card a bug is shown three times the jar's size, where the jar's few
poses would jerk. So here each stage's own drawing (`draw_ladybug.py`,
`draw_ladybug_adolescent.py`, `draw_ladybug_baby.py`,
`draw_roly_poly.py`) is posed by curves instead of picked poses, [FPS] times a second:

- [idle], a loop: it breathes (its head up a row and then another, its
  body a pixel wider between, its antennae trailing behind), blinks,
  flicks an antenna, beams;
- [cheer], a joy hop: down, up, over, down and a wobble, ending on the
  idle's first frame. How high it is comes from the game, between
  [AIR]'s seconds;
- [nap], a loop: slow deep breaths, its eyes shut.

Every pixel stays whole and on the palette, and a breath moves in whole
pixels too ([breathing], [whole]): posed by a fraction, its rows and
columns would shift one by one between the steps, a shimmer on a still
bug. Only different frames are kept,
in rows of [COLUMNS], in `assets/images/critters/<sheet>_closeup.png` (no
light maps: a card isn't lit), and which one shows when is written to
`lib/art/bug_closeups.dart`. `--gif` also writes each one moving. Rerun it
after changing it or any of the drawings.
"""

import importlib.util
import math
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
FPS = 30
COLUMNS = 16
BREATH, LOOP = 2.4, 14.4
NAP = 4.8
CHEER = 1.3
AIR = (0.22, 0.60)
TAU = math.tau


def module(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / f"art/source/{name}.py")
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


grown = module("draw_ladybug")
adolescent = module("draw_ladybug_adolescent")
baby = module("draw_ladybug_baby")
roly = module("draw_roly_poly")

# --- The eyes, from open to shut to a happy curve: a lid's way down.
SHUT, HAPPY = 4, 6
BLANK = "......."
LOW = [BLANK] * 4 + ["..KKK..", "KKkkkKK", ".KoooK.", "..KKK..", BLANK]
FLAT = [BLANK] * 4 + ["KKKKKKK"] + [BLANK] * 4


def add_faces(dl, eye):
    """Puts the lid's steps, `lid0` to `lid6`, among [dl]'s faces, for its
    open [eye]."""
    rest, happy = dl.FACES["rest"], dl.FACES["happy"]
    narrow = [BLANK, "..KKK..", ".K" + eye[2][2:5] + "K.", *eye[3:]]
    for i, eyes in enumerate([None, narrow, dl.EYE_HALF, LOW, dl.EYE_SHUT, FLAT, None]):
        face = dict(happy if i > SHUT else rest)
        if eyes:
            face["eyes"] = eyes
        dl.FACES[f"lid{i}"] = face


add_faces(grown, grown.EYE)
add_faces(adolescent.dl, adolescent.BABY_EYE)
add_faces(baby.dl, baby.BABY_EYE)
baby.PACIFIED |= {f"lid{i}" for i in range(7)}


# --- Curves.
def keyed(t, *keys):
    """The value at [t] along [keys] ((time, value), in order), easing in
    and out of each."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t < t1:
            u = (t - t0) / (t1 - t0)
            return a + (b - a) * u * u * (3 - 2 * u)
    return keys[-1][1]


def breath_at(t, period):
    """How full its breath is, 0 to 1: in a little quicker than out."""
    u = (t / period) % 1
    return keyed(u, (0, 0), (0.42, 1), (0.5, 1), (0.96, 0), (1, 0))


def ring(t, length, cycles):
    """A flick [t] seconds in: swinging back and forth, dying away."""
    if not 0 <= t < length:
        return 0
    u = t / length
    return math.sin(u * cycles * TAU) * (1 - u) ** 1.3 * 1.35


def pose(**k):
    """A pose: [lid] (0 open, 4 shut, 6 happy); [top], how many rows its
    head is up, and [low], its shell's bottom; [wide], columns its shell
    swells each side; [splay], its antennae's tips out, and [lean], both to
    the right, [flick] the right one alone; [arms], 0 tucked, 1 out, 2 up;
    [hang], 0 standing to 1, its legs dangling; [breath], 0 to 1, and
    [ripple], the same behind it by a share down its body, for a larva;
    [tail], how far a larva's is curled up."""
    return {**dict(lid=0, top=0.0, low=0.0, wide=0.0, splay=0.0, lean=0.0,
                   flick=0.0, arms=0.0, hang=0.0, ripple=lambda s: 0.0, tail=0.0), **k}


def breathing(t, period, deep=1.0):
    """A breath's pose, in whole pixels: each part steps when its curve is
    halfway to the next one, and holds still between."""
    b = breath_at(t, period)
    return dict(
        top=float(round(2.2 * b * deep - 0.1)),
        # wider halfway, between its head's two steps
        wide=float(round(1.2 * b * deep - 0.1)),
        # the tips trail the head: down as it rises, up as it falls
        splay=float(round(1.1 * (breath_at(t - 0.05, period) - breath_at(t - 0.35, period)) * 2)),
        ripple=lambda s: float(round(breath_at(t - 0.5 * s, period) * deep)),
    )


def whole(p):
    """[p] with its antennae on whole pixels, as its breath is."""
    return {**p, **{k: float(round(p[k])) for k in ("splay", "lean", "flick")}}


def idle(t):
    lid = 0
    for at in (3.0, 8.2, 8.62):
        lid = max(lid, keyed(t - at, (0, 0), (0.12, SHUT), (0.17, SHUT), (0.36, 0)))
    beam = keyed(t, (10.8, 0), (11.15, 1), (12.4, 1), (12.75, 0))
    if beam:
        lid = beam * HAPPY
    p = breathing(t, BREATH)
    p["splay"] += beam * 1.4
    # a little wiggle as it beams, there and gone with it
    wiggle = math.sin((t - 11.0) * TAU / 0.7) * beam
    return whole(pose(**p, lid=lid, arms=beam + 0.0, tail=beam * (0.22 + 0.1 * wiggle),
                      lean=0.8 * math.sin(t * TAU / (2 * BREATH)) + 0.9 * wiggle,
                      flick=3.2 * ring(t - 5.4, 1.1, 2.5)))


def cheer(t):
    up, down = AIR
    # it starts and ends just as the idle begins, its breath mid-roll
    start = breathing(0, BREATH)
    near = keyed(t, (0, 1), (0.15, 0), (1.0, 0), (CHEER - 1 / FPS, 1))
    top = keyed(t, (0, 0), (0.15, -3), (up + 0.02, 2), ((up + down) / 2, 1), (down - 0.03, 2),
                (down + 0.08, -3.2), (0.84, 1.4), (0.99, -0.8), (1.12, 0.4), (1.24, 0))
    low = keyed(t, (0, 0), (0.15, -2), (up, 0), (down, 0), (down + 0.08, -2.2), (0.82, 0))
    wide = keyed(t, (0, 0), (0.15, 1.6), (up + 0.02, -0.8), ((up + down) / 2, 0), (down - 0.03, -0.8),
                 (down + 0.08, 2), (0.84, -0.5), (1.0, 0.4), (1.14, 0))
    # the antennae follow the head a beat late
    splay = keyed(t, (0, 0), (0.1, 1), (0.19, -2), (0.30, 2.6), (0.44, 1), (down, -1.5),
                  (0.72, 3), (0.88, -1.8), (1.02, 1), (1.16, 0))
    arms = keyed(t, (0.02, 0), (0.15, 1), (0.27, 2), (0.5, 2), (0.7, 1), (1.0, 1), (1.22, 0))
    lid = keyed(t, (0, 0), (0.15, HAPPY), (1.04, HAPPY), (1.27, 0))
    hang = keyed(t, (up - 0.01, 0), (up + 0.08, 1), (down - 0.08, 1), (down, 0))
    return pose(top=top + near * start["top"], low=low, wide=wide + near * start["wide"],
                splay=splay + near * start["splay"], arms=arms, lid=lid, hang=hang,
                ripple=lambda s: near * start["ripple"](s) + keyed(t - 0.09 * s, (0.15, 0), (0.3, 1), (0.5, 1), (0.66, -0.4),
                                       (0.86, 0.7), (1.05, 0)),
                tail=keyed(t, (0, 0), (0.16, -0.05), (0.36, 0.5), (0.62, 0.3), (0.72, 0.05),
                           (0.9, 0.25), (1.2, 0)))


def nap(t):
    return whole(pose(**breathing(t, NAP), lid=SHUT, lean=0.5 * math.sin(t * TAU / NAP)))


# --- Drawing a pose.
def antennae_of(p):
    return (p["lean"] - p["splay"], p["lean"] + p["splay"] + p["flick"])


def upright(dl):
    """Draws a pose of [dl]'s ladybug, grown or adolescent."""
    y0, y1 = dl.SHELL_TOP + 1, dl.BELLY[2]
    middle, half = 18, 17.5

    def shell_of(cells, top, low, wide):
        """The shell swelled or squashed between its bottom, up [low], and
        its top, up [top]: each row and column taken from the nearest of
        the drawing's, so rows join in one by one up its body and its
        outline stays a line."""
        rows = {}
        for (x, y), v in cells.items():
            if y >= y0:
                rows.setdefault(y, {})[x] = v
        out = {}
        bottom, height = y1 - round(low), y1 - low - (y0 - top)
        for y in range(y0 - round(top) - 1, bottom + 1):
            src = y1 - round((bottom - y) * (y1 - y0) / height)
            row = rows[max(y0, min(y1, src))]
            a, b = min(row), max(row)
            grow = round(wide * (b - a) / (2 * half))
            na, nb = a - grow, b + grow
            for x in range(na, nb + 1):
                v = row.get(a + round((x - na) * (b - a) / (nb - na)))
                if v:
                    out[(x, y)] = v
        return out

    def draw(p):
        g = [[None] * dl.CW for _ in range(dl.CH)]
        for side, left in dl.FEET.items():
            if p["hang"] > 0:
                out = -1 if side == "left" else 1
                dl.limb(g, side, (out * p["hang"], 2 + p["hang"]), "point", -p["low"])
            else:
                dl.foot(g, side, left, dl.GROUND)
        if p["arms"] > 0.05:
            a = p["arms"]
            ins, out, up = (3, 0), dl.ARMS_OUT, dl.ARMS_UP
            frm, to, u = (ins, out, a) if a <= 1 else (out, up, a - 1)
            hand = tuple(f + (e - f) * u for f, e in zip(frm, to))
            for side in dl.ARM_HIP:
                dl.arm(g, side, hand, -round(p["top"]))
        cells = dl.face(dl.antennae(dl.belly(dl.body()), antennae_of(p)), f"lid{round(p['lid'])}")
        layers = [(shell_of(cells, p["top"], p["low"], p["wide"]), 0),
                  ({q: v for q, v in cells.items() if q[1] < y0}, round(p["top"]))]
        for layer, up in layers:
            for (x, y), v in layer.items():
                dl.put(g, dl.OX + x, dl.OY + y - up, *v)
        return {(x, y): g[y][x][0] for y in range(dl.CH) for x in range(dl.CW) if g[y][x]}

    return draw


def larva(p):
    """Draws a pose of the baby: its breath rolls back down its segments,
    its tail curls up as it's glad."""
    n = len(baby.SEGMENTS)
    ripple = [p["ripple"](i / (n - 1)) for i in range(n)]
    tail = [(x * p["tail"], y * p["tail"]) for x, y in baby.TAIL["windup"]]
    # up in the air, its little legs tuck up in turn
    legs = [(0, round(p["hang"] * k)) for k in (1, 2, 1)]
    cells = baby.larva(swell=max(0, 1.5 * ripple[0]), step=legs, tail=tail,
                       hump=[r * (1 - 0.08 * i) for i, r in enumerate(ripple)])
    # its head sits close on its body, so it moves less than a grown one's
    up = round(p["top"] * 0.7)
    for (x, y), v in baby.head(f"lid{round(p['lid'])}", antennae_of(p)).items():
        cells[(x, y - up)] = v
    return {(x, y): v[0] for (x, y), v in cells.items() if 0 <= x < baby.CW and 0 <= y < baby.CH}


STAGES = [  # its sheet, its drawing's module, its canvas and how it's drawn
    ("ladybug_baby", baby.dl, (baby.CW, baby.CH), larva),
    ("ladybug_adolescent", adolescent.dl, (grown.CW, grown.CH), upright(adolescent.dl)),
    ("ladybug", grown, (grown.CW, grown.CH), upright(grown)),
    ("roly_poly", roly, (roly.CW, roly.CH), roly.closeup),
]
MOVES = {"idle": (idle, LOOP), "cheer": (cheer, CHEER), "nap": (nap, NAP)}


def ticks(move):
    at, length = MOVES[move]
    return [at(i / FPS) for i in range(round(length * FPS))]


def drawn(stage):
    """Every different frame of the [stage]th of [STAGES], and which one
    each move shows, tick by tick."""
    _, dl, (w, h), draw = STAGES[stage]
    found, images, plan = {}, [], {}
    for move in MOVES:
        plan[move] = []
        for p in ticks(move):
            cells = draw(p)
            key = frozenset(cells.items())
            if key not in found:
                found[key] = len(images)
                im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
                for (x, y), ch in cells.items():
                    c = dl.PAL[dl.KEY[ch]].lstrip("#")
                    im.putpixel((x, y), tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) + (255,))
                images.append(im)
            plan[move].append(found[key])
    return images, plan


def main():
    gifs = Path(sys.argv[sys.argv.index("--gif") + 1]) if "--gif" in sys.argv else None
    dart = ["// Written by art/source/draw_ladybug_closeup.py: don't edit it here.",
            "// dart format off", "",
            "/// A stage's close-up sheet (`<sheet>_closeup.png`), [frames] of them in",
            "/// rows of [columns], and the one each move shows, [fps] times a second.",
            "class BugCloseup {",
            "  const BugCloseup({required this.frames, required this.idle, required this.cheer, required this.nap});",
            "", "  final int frames;", "  final List<int> idle, cheer, nap;", "",
            f"  static const fps = {FPS};", f"  static const columns = {COLUMNS};", "",
            "  /// When a joy hop leaves the ground and lands, in seconds.",
            f"  static const airFrom = {AIR[0]}, airTo = {AIR[1]};", "",
            "  /// Every stage's, by its sheet's name.",
            "  static const of = {"]
    # a process a stage: they don't depend on each other
    with ProcessPoolExecutor(len(STAGES)) as pool:
        sheets = list(pool.map(drawn, range(len(STAGES))))
    for (sheet, _, (w, h), _), (images, plan) in zip(STAGES, sheets):
        rows = math.ceil(len(images) / COLUMNS)
        out = Image.new("RGBA", (w * COLUMNS, h * rows), (0, 0, 0, 0))
        for i, im in enumerate(images):
            out.paste(im, (i % COLUMNS * w, i // COLUMNS * h))
        out.save(ROOT / f"assets/images/critters/{sheet}_closeup.png")
        print(sheet, len(images), "frames", out.size)
        dart.append(f"    '{sheet}': BugCloseup(")
        dart.append(f"      frames: {len(images)},")
        for move, at in plan.items():
            dart.append(f"      {move}: [")
            dart += ["        " + ", ".join(map(str, at[i:i + 18])) + "," for i in range(0, len(at), 18)]
            dart.append("      ],")
        dart.append("    ),")
        if gifs:
            strip(gifs, sheet, plan, images)
    dart += ["  };", "}", ""]
    (ROOT / "lib/art/bug_closeups.dart").write_text("\n".join(dart))


def strip(out, sheet, plan, images):
    """Each move as a gif, four times the size, over the moss's green."""
    w, h = images[0].size
    for move, at in plan.items():
        shots = []
        for i, f in enumerate(at):
            u = (i / FPS - AIR[0]) / (AIR[1] - AIR[0])
            up = 5 * 4 * u * (1 - u) if move == "cheer" and 0 < u < 1 else 0
            bg = Image.new("RGBA", (w, h + 8), (110, 135, 80, 255))
            bg.alpha_composite(images[f], (0, 8 - round(up)))
            shots.append(bg.resize((w * 4, (h + 8) * 4), Image.NEAREST).convert("RGB"))
        shots[0].save(out / f"{sheet}_{move}.gif", save_all=True, append_images=shots[1:],
                      duration=round(1000 / FPS), loop=0)


if __name__ == "__main__":
    main()
