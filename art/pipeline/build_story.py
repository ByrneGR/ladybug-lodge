"""Writes the carpenter ants' build stories: what Randy and Chip do, beat by
beat, while they build each thing (plan: docs/ant-build-story-plan.md).

    python art/pipeline/build_story.py

Each story is written here once, as code (its beats, each ant's keys, the
props), and written out as data twice: into its thing's manifest
(`assets/content/things/<id>.json`, its `story`, which the game plays:
`BuildStory` in `lib/world/build_story.dart`) and for the storyboard
(`docs/ant-build-story/img/story.js`, `window.STORIES`). Rerun it after
changing a story or the ants' poses (it reads their hands from
`art/source/draw_carpenter_ants.py`).

All in art pixels and seconds. x is across from the plot's foot (the
thing's middle), y rows in front of it (negative: behind). It starts as
they get to the spot and ends as the thing is done: the game walks them
there and has them cheer and go. Each key: from its time `t`, an ant plays
the frames `f`, each for its own time in `d` and holding the last, or
cycled at `fps`, or a walk's by the ground it covers (`stride`), at
(`x`, `y`) facing left or not; walking to `to` (its x) and `toY` by `by`,
easing off and in, or hopping `lift`.

**How the work goes.** They're two builders, so everything has a reason
that can be seen: nothing's in place that someone didn't fetch and put
there, and nobody works on thin air. Randy, on the left, has the site: he
says where, marks it, fixes what's put there and says if it's right. Chip,
on the right, has the makings: he keeps them out of the way at his end, cuts
them to the measure they took, brings each over and holds it. Each thing
goes measure, cut, bring, hold, fix, check, then the next; one's done when
the other starts, and waiting is for something (a hand on the plank, a wave
in, the bed for the next stone patted flat). A piece shows in place as it's
put there; the mallet only drives it home. Tools come off a belt or a back
and go back there. The makings are pieces (`lay`, `hold`, `used`), frames of
the thing's own sheet, on the ground or in their hands.

**How they're animated.** The old cartoons' way, in `Act`'s helpers: an
action is gathered up the other way first, goes quick through its arc (a
smear, a frame each), lands past its mark and settles, with a hold wherever
a thought shows on a face. Its times are in frames of film, 24 a second
(`F`): fast things on ones, acting on twos, holds of 6 to 12. No action is
played twice the same way in a story.

**Gags** (`gag`) are stretches a build plays only if it has time to spare:
which ones, and so how it goes, differs from build to build (`StoryCut`).
Each is set where it'd happen: the thumb while he's hammering, the sneeze
after the sawdust, the brow after the heavy lift.
Each begins and ends with both ants as they stand at that point, so the
story reads on with it or without.
"""

from __future__ import annotations

import importlib.util
import json
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
THINGS = ROOT / "assets/content/things"
STORYBOARD = ROOT / "docs/ant-build-story/img/story.js"

RANDY, CHIP = "ant_randy", "ant_chip"

# A frame of film.
F = 1 / 24

# Walking paces in the story, art pixels a second: an easy stroll, Randy
# plodding a little slower than Chip, so their legs keep a natural pace.
PACE = {RANDY: 56, CHIP: 60}

# How far a frame of a walk goes: its four steps and the passing ones
# between them.
STRIDE = {RANDY: 4.5 / 2, CHIP: 5.5 / 2}
WALK = ["walk1", "walk1b", "walk2", "walk2b", "walk3", "walk3b", "walk4", "walk4b"]
TAPE = ["tape1", "tape2", "tape3", "tape4"]

# How far of a walk it takes to get going, and to stop (`eased`).
EASE = 0.2

spec = importlib.util.spec_from_file_location("ants", ROOT / "art/source/draw_carpenter_ants.py")
ants = importlib.util.module_from_spec(spec)
sys.modules["ants"] = ants
spec.loader.exec_module(ants)


def eased(s: float) -> float:
    """How far along a walk [s] of its time in is: picking up speed over
    its first `EASE`, steady, then slowing over its last."""
    s = min(1.0, max(0.0, s))
    top = 1 / (1 - EASE)
    if s < EASE:
        return top * s * s / (2 * EASE)
    if s > 1 - EASE:
        return 1 - top * (1 - s) ** 2 / (2 * EASE)
    return top * (s - EASE / 2)


# ---- Actions, as frames and how many 24ths each shows --------------------

# Randy's swings. The big one, sized up and gathered from his boots; and a
# plain working one.
SIZE_UP = [("rest>aim", 2), ("aim", 10)]
GATHER = [("aim>gather", 2), ("gather", 5), ("gather>heft", 2), ("heft", 2), ("heft>cocked", 1), ("cocked", 3), ("cocked2", 7)]
LAND = [("wham1", 1), ("wham", 3), ("wham2", 3), ("bounce", 3), ("bounce>rest", 2)]
WORK = [("rest>gather", 2), ("gather", 2), ("gather>heft", 1), ("heft", 1), ("heft>cocked", 1), ("cocked", 4)]
TAPS = [("tapup", 2), ("tapdown", 2)]
TWIRL = [("twirl1", 2), ("twirl2", 1), ("twirl3", 1), ("twirl4", 1)]

# His mallet off his belt, and back on it.
DRAW = [("belt", 4), ("rest>sure", 2), ("rest", 3)]
STOW = [("rest", 2), ("rest>sure", 2), ("belt", 4)]

# Chip, holding on for him.
BRACE = [("steady>brace", 2), ("brace", 60)]
JOLT = [("jolted", 2), ("brace>jolted", 2), ("jolted2", 4), ("jolted>peek", 2), ("peek", 8), ("eased", 9), ("steady", 4)]

# Chip on a knee at the timber: his saw off his back, a few strokes, each its
# own length, the dust blown off the cut, and the saw slung again.
SAWING = [
    ("ksling", 5), ("kneel>ksaw", 2), ("ksaw1", 5), ("ksaw2", 2), ("ksaw3", 4), ("ksaw4", 2),
    ("ksaw1", 4), ("ksaw2", 1), ("ksaw3", 3), ("ksaw4", 1), ("ksaw1", 3), ("ksaw2", 1), ("ksaw3", 6),
]
HUFF = [("ksaw4", 2), ("khuff1", 4), ("khuff12", 1), ("khuff2", 6), ("ksling", 5)]
BORE = [("kbore1", 2), ("kbore2", 2)]

# Waiting on the other: what a long hold of each frame shifts to and back,
# and how long each shows, so no one's ever a statue.
WAITING = {
    "sure": ("sideeye", 22, 13), "rest": ("nodup", 20, 10), "watch": ("sink>watch", 20, 8), "press": ("press2", 17, 12), "press2": ("press", 12, 17),
    "drowse": ("yawn2>drowse", 20, 4),
    "idle": ("idle2", 19, 13), "idle2": ("idle", 15, 19), "steady": ("peek", 21, 9), "lower": ("carry", 20, 9), "tapehold": ("tape2", 20, 6),
}


def alive(acts):
    """[acts] with each long wait broken up (`WAITING`)."""
    out = []
    for frame, d in acts:
        if d <= 26 or frame not in WAITING:
            out.append((frame, d))
            continue
        other, a, b = WAITING[frame]
        while d > 0:
            out.append((frame, min(d, a)))
            if d > a:
                out.append((other, min(d - a, b)))
            d -= a + b
    return out


TOTE = ["tote1", "tote2", "tote3", "tote4"]
LUG = ["lug1", "lug2", "lug3", "lug4"]


class Story:
    """One thing's story as it's written."""

    def __init__(self, thing: str) -> None:
        self.thing = thing
        self.keys: dict[str, list[dict]] = {RANDY: [], CHIP: []}
        self.props: list[dict] = []
        self.beats: list[dict] = []
        self.gags: list[dict] = []
        self.mirrors = True

    # -- its parts

    def beat(self, t, name, text):
        self.beats.append({"t": t, "name": name, "text": text})

    def prop(self, t, kind, **more):
        self.props.append({"t": t, "kind": kind, **more})

    def build(self, t, frame, wobble=False, flipped=None):
        """The thing shows [frame] from [t] ([flipped] played mirrored)."""
        self.prop(t, "build", frame=frame, **({"wobble": True} if wobble else {}), **({"flipped": flipped} if flipped else {}))

    def play(self, who, t, acts, x, y=0, left=False, lift=None):
        """[who] plays [acts] (frames, and 24ths each) from [t], standing at
        ([x], [y]), holding the last; returns when they're done."""
        acts = alive(acts)
        k = {"t": t, "f": [a[0] for a in acts], "x": x, "y": y}
        if left:
            k["left"] = True
        if len(acts) > 1:
            k["d"] = [a[1] * F for a in acts]
        if lift:
            k["lift"] = lift
        self.keys[who].append(k)
        return t + sum(a[1] for a in acts) * F

    def cycle(self, who, t, until, acts, x, y=0, left=False):
        """[acts] round and round from [t], as many whole times as fit till
        about [until]; returns when they're done."""
        n = max(1, round((until - t) / (sum(a[1] for a in acts) * F)))
        return self.play(who, t, acts * n, x, y, left)

    def walk(self, who, t, frm, to, y=0, to_y=None, frames=None, pace=None, back=False):
        """Walks [who] from x [frm] to [to]; [back]: stepping backward,
        still facing where it was going from. Returns when it's there."""
        to_y = y if to_y is None else to_y
        d = math.hypot(to - frm, to_y - y)
        by = t + d / (pace or PACE[who]) / (1 - EASE)
        k = {"t": t, "f": frames or WALK, "x": frm, "y": y, "stride": STRIDE[who] * (2 if frames else 1), "to": to, "by": by}
        if to_y != y:
            k["toY"] = to_y
        if (to < frm) != back:
            k["left"] = True
        self.keys[who].append(k)
        return by

    def gag(self, name, start, end):
        self.gags.append({"name": name, "from": start, "to": end})

    # -- Randy and Chip together

    def taps(self, t, n, x, left, y=0):
        """[n] light taps of Randy's mallet, not quite evenly."""
        for i in range(n):
            up, down = TAPS
            t = self.play(RANDY, t, [(up[0], up[1] + (i % 2)), down], x, y, left)
            self.prop(t - down[1] * F, "tap", x=x + (-27 if left else 27))
        return t

    def swing(self, t, x, left, y=0, windup=None, hit=27, chip=None):
        """A swing of Randy's mallet, wound up by [windup]; returns when it
        lands and when he's back at rest. [chip], where Chip's down on his
        knee holding on (x, y, left), braces for it and is jolted by it."""
        windup = windup or SIZE_UP + GATHER
        gone = t + sum(d for _, d in windup) * F
        lands = gone + LAND[0][1] * F
        done = self.play(RANDY, t, windup + LAND + [("rest", 4)], x, y, left)
        self.prop(lands, "tap", x=x + (-hit if left else hit), big=True)
        if chip:
            cx, cy, cl = chip
            self.play(CHIP, max(t, gone - 13 * F), BRACE, cx, cy, cl)
            self.play(CHIP, lands, JOLT, cx, cy, cl)
        return lands, done

    # -- the makings: where each is, on the ground or in their hands

    def lay(self, t, piece, frame, x, y=0, up=0, row=None):
        """[piece] lies on the ground at ([x], [y]), [up] rows off it (on
        something), sorted by [row] if not its own."""
        self.prop(t, "piece", id=piece, frame=frame, x=x, y=y, **({"up": up} if up else {}), **({"row": row} if row is not None else {}))

    def hold(self, t, piece, frame, *who, x=0, up=-5):
        """[piece] is in [who]'s hands (between them, if both have it): its
        middle [x] ahead of the hand, its foot [up] rows above it."""
        self.prop(t, "piece", id=piece, frame=frame, by=list(who), x=x, up=up)

    def used(self, t, piece):
        """[piece] is part of the thing now, or gone."""
        self.prop(t, "piece", id=piece)

    def survey(self, rx, cx, y=0):
        """Either side of the makings: Randy looks the spot over under his
        hand and points at it; Chip, in the plan, looks up to where he's
        pointing, back to the plan, and sees it."""
        t = self.play(CHIP, 0, [("plan1", 21), ("plan12", 2), ("plan2", 11), ("plan12", 2), ("plan1", 4), ("plan23", 2), ("plan3", 6), ("plan>yes", 1), ("yes1", 2), ("yes2", 3), ("yes1", 2)], cx, y, True)
        self.play(RANDY, 0, [("hips", 4), ("hips>shade", 2), ("shade", 7), ("shade>shade2", 2), ("shade2", 5), ("hips>pointback", 2), ("pointback", 4), ("pointout", 3), ("pointhold", 13), ("pointhold>sure", 2), ("sure", 12)], rx, y)
        return t

    # -- gags: each where it'd happen, from the job they're on

    def thumb(self, t, rx, left, y, chip, holding=True):
        """Tapping it in while Chip holds it ([chip]: x, y, left; or, not
        [holding], stands by): the mallet finds his thumb. Nothing. Then it
        gets there."""
        s = t
        R = lambda at, acts, lift=None: self.play(RANDY, at, acts, rx, y, left, lift)
        C = lambda at, acts, lift=None: self.play(CHIP, at, acts, *chip, lift)
        t = R(s, WORK + [("wham1", 1), ("numb", 11), ("swell", 9)])
        self.prop(t - 20 * F, "tap", x=rx + (-27 if left else 27), big=True)
        C(s, [("steady", 6), ("steady>brace", 2), ("brace", 3), ("jolted>peek", 2), ("peek", 20)] if holding else [("idle", 13), ("idle2", 20)])
        hop = t
        t = R(t, [("yow", 5), ("yow>yow2", 2)], lift=8)
        t = R(t, [("yow2", 4), ("yow>yow2", 1), ("yow", 4), ("yow>yow2", 1), ("yow2", 4), ("yow2>blowing", 2), ("blowing", 17), ("blowing>rest", 3), ("sideeye", 9), ("sideeye>rest", 2), ("rest", 4)])
        C(hop, [("rise" if holding else "idle", 3), ("ohno", 20), ("titter1", 4), ("titter2", 3), ("titter1", 4), ("titter2", 3), ("idle", 8), *([("kneel1", 3), ("steady", 30)] if holding else [("idle2", 30)])])
        self.gag("thumb", s, t)
        return t

    def sneeze(self, t, randy, chip):
        """The sawdust gets up his nose: it's coming, it's gone, it isn't."""
        s = t
        c = self.play(CHIP, s, [("sniff", 7), ("ah1", 8), ("ah12", 2), ("ah2", 9), ("ah12", 3), ("ah1", 6), ("sniff", 9), ("ah1", 3), ("ah12", 1), ("ah2", 10)], *chip)
        self.play(RANDY, s, [("sure", 9), ("sideeye", 15), ("nodup", 9), ("sideeye", 26)], *randy)
        self.play(CHIP, c, [("chooh", 9), ("choo>sniff", 2), ("sniff", 12), ("shh", 8), ("idle", 6)], *chip)
        t = self.play(RANDY, c, [("startled", 2), ("clutch", 13), ("clutch>sideeye", 2), ("sideeye", 13), ("nodup", 7)], *randy)
        self.prop(c, "puff", x=chip[0] + (-14 if chip[2] else 14))
        self.gag("sneeze", s, t)
        return t

    def tune(self, t, randy, chip):
        """Waiting on the saw, Randy whistles; Chip's saw keeps time."""
        s = t
        t = self.play(RANDY, s, [("belt", 5), *[("sway1", 7), ("sway12", 3), ("sway2", 7), ("sway21", 3)] * 3, ("belt", 5), ("sure", 4)], *randy)
        self.play(CHIP, s, [("ksaw1", 5), *[("ksaw1", 7), ("ksaw2", 3), ("ksaw3", 7), ("ksaw4", 3)] * 3, ("ksaw1", 9)], *chip)
        self.gag("tune", s, t)
        return t

    def hum(self, t, randy, chip):
        """Randy strikes up a tune; Chip, a bar late, can't help it."""
        s = t
        t = self.play(RANDY, s, [("rest", 3), *[("sway1", 7), ("sway12", 3), ("sway2", 7), ("sway21", 3)] * 4, ("rest", 4)], *randy)
        self.play(CHIP, s, [("idle2", 11), ("idle", 4), ("yes1", 5), ("hum12", 3), *[("hum2", 7), ("hum21", 3), ("hum1", 7), ("hum12", 3)] * 3, ("hum2", 4), ("idle", 9)], *chip)
        self.gag("hum", s, t)
        return t

    def stall(self, t, randy, chip):
        """The drill dies; he peers down it, and it isn't dead."""
        s = t
        self.play(CHIP, s, [*[("bore1", 2), ("bore2", 2)] * 2, ("drillpush", 8), ("drillback", 7), ("drillpeek", 17), ("drillwhirr", 10), ("drillback", 9)], *chip)
        t = self.play(RANDY, s, [("rest", 16), ("sideeye", 17), ("startled", 9), ("sideeye", 13), ("rest", 4)], *randy)
        self.gag("stall", s, t)
        return t

    def stuck(self, t, randy, chip):
        """His saw bites and won't let go, till it does."""
        s = t
        c = self.play(CHIP, s, [("kstuck", 9), ("ktug", 6), ("kstuck", 3), ("ktug", 4), ("kstuck", 8), ("ktug", 9)], *chip)
        self.play(CHIP, c, [("pop", 6), *[("wobble1", 2), ("wobble2", 2)] * 4, ("sheepish", 15), ("kneel>ksaw", 3), ("ksaw1", 5)], *chip, lift=5)
        self.play(RANDY, s, [("sure", 8), ("sideeye", 10), ("stroke1", 5), ("stroke2", 5), ("sideeye", 11)], *randy)
        t = self.play(RANDY, c, [("startled", 5), ("sideeye", 17), ("nodup", 6), ("noddown", 4), ("sure", 5)], *randy)
        self.gag("stuck", s, t)
        return t

    def brow(self, t, randy, chip):
        """That was heavy: a wipe each, and they catch each other's eye."""
        s = t
        t = self.play(RANDY, s, [("sure", 3), ("wipe1", 7), ("wipe12", 2), ("wipe2", 7), ("wipe3", 5), ("nodup", 11), ("noddown", 5), ("nodup", 4), ("sure", 7)], *randy)
        self.play(CHIP, s, [("idle", 7), ("rest>mop", 2), ("mop1", 6), ("mop12", 2), ("mop2", 7), ("mop12", 2), ("mop1", 4), ("aye", 14), ("idle", 7)], *chip)
        self.gag("brow", s, t)
        return t

    def twirl(self, t, randy, chip):
        """A flourish of the mallet, not that anyone's looking. Chip is."""
        s = t
        r = self.play(RANDY, s, [("rest", 3), *TWIRL * 3, ("twirl1", 9), ("sideeye", 9), *TWIRL * 2, ("twirl1", 6)], *randy)
        t = self.play(RANDY, r, [("thumbsup", 13), ("rest", 5)], *randy)
        self.play(CHIP, s, [("idle", 8), ("idle2", 12), ("clap1", 9), ("clap12", 1), ("clap2", 2), ("clap12", 1), ("clap1", 2), ("clap12", 1), ("clap2", 2), ("clap12", 1), ("clap1", 6), ("titter1", 4), ("titter2", 3), ("titter1", 4), ("yes2", 5), ("yes1", 4), ("idle", 5)], *chip)
        self.gag("twirl", s, t)
        return t


# ---- The trampoline -------------------------------------------------------

def trampoline() -> Story:
    s = Story("trampoline")
    s.beat(0, "Survey", "Either side of the makings, Randy looks the spot over and points: right there. Chip looks up from the plan, sees it, and nods.")
    s.lay(0, "pile", "build0", 0)
    s.build(0, "bare")
    t = s.survey(-34, 32)

    s.beat(t, "Clear", "It's all lying where it has to go. They take an end each and shuffle it out of the way, to Chip's side.")
    s.play(CHIP, t, [("kneel1", 2), ("lugdown", 5)], 32, 0, True)
    r = s.play(RANDY, t, [("sure>heave", 2), ("lugdown", 5)], -34)
    s.hold(r, "pile", "build0", RANDY, CHIP)
    e = s.walk(CHIP, r, 32, 66, to_y=-4, frames=LUG, pace=44, back=True)
    s.walk(RANDY, r, -34, 0, to_y=-2, frames=LUG, pace=44)
    s.lay(e + 3 * F, "pile", "build0", 34, -7)
    s.play(RANDY, e, [("lugdown", 5), ("sure>heave", 2), ("sure", 20)], 0, -2)
    c = s.play(CHIP, e, [("lugdown", 6), ("rise", 3)], 66, -4, True)

    s.beat(c, "Measure", "Randy takes the tape's end from Chip and walks it across. He marks his side; Chip gets the number, the tape snaps home and gives him a fright, and he marks his.")
    c = s.walk(CHIP, c, 66, 30, y=-4, to_y=-2, frames=TAPE, pace=74)
    s.play(CHIP, c, [("tapehold", 30)], 30, -2, True)
    r = s.play(RANDY, c - 3 * F, [("sure>sink", 2), ("sink", 4)], 0, -2)
    s.prop(c, "tape", **{"from": RANDY})
    r = s.walk(RANDY, r, 0, -36, y=-2, to_y=0, pace=62)
    s.play(RANDY, r, [("sure>sink", 2), ("sink>watch", 2), ("scribe1", 3), ("scribe2", 2), ("scribe1", 2), ("scribe2", 3), ("scribe1", 2), ("scribe2", 3), ("sink>watch", 2), ("watch", 30)], -36)
    s.prop(r + 9 * F, "x", x=-17)
    s.prop(r + 17 * F, "stake", x=-17)
    c = s.play(CHIP, r + 3 * F, [("read1", 11), ("read12", 2), ("read2", 7)], 30, -2, True)
    s.prop(c, "zip", dur=0.2)
    c = s.play(CHIP, c + 0.2, [("snap", 4), ("snap12", 2)], 30, -2, True, lift=5)
    c = s.play(CHIP, c, [("snap2", 5), ("kneel1", 2), ("poke", 9)], 30, -2, True)
    s.prop(c - 6 * F, "x", x=17)
    s.prop(c - 3 * F, "stake", x=17)

    s.beat(c, "Cut", "Chip gets down to the twig with his saw and cuts the legs to length. Randy beds the ground at his mark, squints across to see it's level, and gets his mallet out.")
    c = s.play(CHIP, c, [("rise", 3)], 30, -2, True)
    c = s.walk(CHIP, c, 30, 6, y=-2, to_y=-4, pace=74)
    c = s.play(CHIP, c, [("kneel1", 3), *SAWING[:-6]], 6, -4)
    r = s.play(RANDY, r + 26 * F, [("sink>watch", 2), ("pat1", 3), ("pat2", 3), ("pat1", 3), ("pat2", 4), ("pat1", 2), ("pat2", 4), ("sure>pat", 2), ("sight", 13), ("sight2", 8), ("sure", 3)], -36)
    r = s.walk(RANDY, r, -36, -44, back=True)
    t = max(r, c)
    s.play(RANDY, r, [("sure", 30)], -44)
    t = s.tune(t, (-44, 0), (6, -4))
    t = s.stuck(t, (-44, 0), (6, -4))
    c = s.play(CHIP, t, SAWING[-6:], 6, -4)
    s.lay(c, "pile", "pile1", 34, -7)
    s.lay(c, "legs", "legs", 24, -3)
    c = s.play(CHIP, c, HUFF, 6, -4)
    s.play(RANDY, t, [("nodup", 8), ("noddown", 3), *DRAW, ("rest", 40)], -44)

    s.beat(c, "Legs", "Chip brings the legs over, stands a pair at the mark and holds on, one eye shut. A tap, a tap, and Randy winds up from his boots: wham. Then round to the other side for the other pair.")
    s.hold(c + 2 * F, "legs", "legs", CHIP)
    c = s.play(CHIP, c, [("steady", 4), ("steady>tote", 2)], 6, -4)
    c = s.play(CHIP, c, [("tote", 5)], 4, -4, True)
    c = s.play(CHIP, c, [("kneel1", 2), ("steady", 60)], 0, -4, True) - 60 * F
    s.build(c + 1 * F, "legsL", flipped="legsR")
    s.prop(c + 1 * F, "clear", at=-17)
    s.lay(c + 1 * F, "legs", "legs2", 24, -3)
    t = s.taps(c + 5 * F, 2, -44, False)
    lands, t = s.swing(t, -44, False, windup=GATHER, chip=(0, -4, True))
    s.build(lands, "legsL", True, flipped="legsR")
    t = s.thumb(t, -44, False, 0, (0, -4, True))
    r = s.play(RANDY, t, STOW, -44)
    r = s.walk(RANDY, r, -44, 44, to_y=2, pace=84)
    c = s.play(CHIP, t, [("jolted>peek", 1), ("peek", 6), ("eased", 7)], 0, -4, True)
    s.hold(c + 5 * F, "legs", "legs2", CHIP)
    c = s.play(CHIP, c, [("steady", 7), ("kneel1", 3), ("steady", 60)], 0, -4)
    s.build(c - 60 * F, "build1")
    s.prop(c - 60 * F, "clear", at=17)
    s.used(c - 60 * F, "legs")
    r = s.play(RANDY, r, DRAW, 44, 2, True)
    r = s.taps(r, 1, 44, True, 2)
    s.play(CHIP, r - 16 * F, [("steady", 40)], 0, -4)
    lands, t = s.swing(r, 44, True, 2, windup=WORK, chip=(0, -4, False))
    s.build(lands, "build1", True)
    # Time to spare: one more for luck, sized up with the greatest care.
    g = t
    s.play(CHIP, g, [("steady", 60)], 0, -4)
    _, t = s.swing(g, 44, True, 2, chip=(0, -4, False))
    t = s.play(RANDY, t, [*TWIRL, *TWIRL, ("twirl1", 8), ("rest", 5)], 44, 2, True)
    s.play(CHIP, t - 2 * F, [("steady", 2)], 0, -4)
    s.gag("luck", g, t)

    s.beat(t, "Hoop", "The hoop next: Chip backs up with it while Randy waves him in, on, on, and stop. Randy leans on it while Chip drills it to its legs, then knocks it round, and it springs tight under them both.")
    c = s.play(CHIP, t, [("rise", 3)], 0, -4)
    c = s.walk(CHIP, c, 0, 8, y=-4)
    c = s.play(CHIP, c, [("kneel1", 2), ("lugdown", 5)], 8, -4)
    s.used(c, "pile")
    s.lay(c, "leaf", "roll", 34, -7)
    s.hold(c, "hoop", "hoop", CHIP, x=9, up=-8)
    c = s.play(CHIP, c, [("steady>tote", 3), ("tote", 3)], 8, -4)
    c = s.walk(CHIP, c, 8, -22, y=-4, frames=TOTE, pace=46, back=True)
    r = s.play(RANDY, t, STOW, 44, 2, True)
    r = s.play(RANDY, r, [("sure", max(4, round((c - 26 * F - r) / F))), ("sure>beckon", 2), ("beckon1", 3), ("beckon12", 1), ("beckon2", 4), ("beckon12", 1), ("beckon1", 3), ("beckon12", 1), ("beckon2", 4), ("beckon12", 1), ("beckon1", 3), ("halt", 9), ("halt>sure", 2), ("sure>press", 2), ("press", 50)], 44, 2, True)
    c = s.play(CHIP, c, [("tote", 4), ("tote>lower", 2), ("lower", 6)], -22, -4)
    s.used(c, "hoop")
    s.build(c, "build2")
    c = s.walk(CHIP, c, -22, -48, y=-4, to_y=0, pace=70)
    s.play(RANDY, c - 6 * F, [("press", 12), ("press2", 9), ("press", 8), ("press2", 40)], 44, 2, True)
    c = s.play(CHIP, c, [("kneel1", 2), ("kdrillback", 5), *BORE * 5, ("kdrillback", 5), ("rise", 3), ("idle", 40)], -48)
    done = c - 40 * F
    r = s.play(RANDY, done - 8 * F, DRAW, 44, 2, True)
    r = s.taps(r, 2, 44, True, 2)
    lands, _ = s.swing(r, 44, True, 2, windup=WORK)
    s.play(CHIP, done, [("idle2", 60)], -48)
    s.build(lands + 2 * F, "build2", True)
    j = lands + 3 * F
    s.play(RANDY, j, [("startled", 6)], 44, 2, True, lift=4)
    t = s.play(RANDY, j + 6 * F, [("startled>delight", 2), ("delight2", 8), ("delight>sure", 2), ("ahem", 6), ("rest", 3)], 44, 2, True)
    s.play(CHIP, j, [("gasp", 6)], -48, lift=4)
    s.play(CHIP, j + 6 * F, [("clap1", 4), ("clap2", 2), ("clap12", 1), ("clap1", 2), ("clap2", 3), ("titter1", 5), ("idle", 6)], -48)
    t = s.twirl(t, (44, 2, True), (-48, 0))

    s.beat(t, "Leaf", "Last, the leaf: Randy picks up the roll, gives Chip the end across the hoop, and heave, and ho, it's stretched over and on.")
    r = s.play(RANDY, t, [*STOW, ("lugdown", 6)], 44, 2, True)
    s.hold(r - 2 * F, "leaf", "roll", RANDY)
    c = s.play(CHIP, t, [("idle2", 5)], -48)
    c = s.walk(CHIP, c, -48, -40, to_y=2)
    s.play(CHIP, c, [("rest>haul", 2), ("haul1", 40)], -40, 2)
    heave = [("sure>heave", 2), ("heave1", 6), ("heave12", 1), ("heave2", 8), ("heave21", 2), ("heave1", 5), ("heave12", 1), ("heave2", 10)]
    haul = [("haul1", 8), ("haul12", 1), ("haul2", 7), ("haul21", 2), ("haul1", 6), ("haul12", 1), ("haul2", 10)]
    t = max(r, c + 2 * F)
    s.prop(t, "leaf")
    e = s.play(RANDY, t, heave, 42, 2, True)
    s.play(CHIP, t, haul, -40, 2)
    s.used(t + 10 * F, "leaf")
    s.build(t + 10 * F, "build3")
    s.build(t + 26 * F, "rest", True)
    s.prop(e, "noLeaf")
    s.play(CHIP, e, [("carry", 2), ("idle", 8)], -40, 2)
    t = s.play(RANDY, e, [("sure>heave", 2), ("sure", 6)], 42, 2, True)
    t = s.brow(t, (42, 2, True), (-40, 2))

    s.beat(t, "Test", "Randy gives the leaf a push to see. It throws him. He's delighted, quite forgets himself, coughs, and is gruff again. Chip saw.")
    r = s.walk(RANDY, t, 42, 27, y=2, to_y=0)
    r = s.play(RANDY, r, [("sure>lay", 2), ("lay", 6), ("lay>bear", 2)], 27, left=True)
    s.build(r, "sag")
    r = s.play(RANDY, r, [("bear", 6)], 27, left=True)
    s.build(r, "rest", True)
    s.play(RANDY, r, [("startled", 8)], 27, left=True, lift=9)
    s.play(CHIP, t, [("idle", 5), ("idle2", 14)], -40, 2)
    s.play(CHIP, r, [("gasp", 8), ("clap1", 6), ("titter1", 5), ("titter2", 3), ("titter1", 4), ("titter2", 3), ("yes1", 9)], -40, 2)
    s.end = s.play(RANDY, r + 10 * F, [("startled>delight", 2), ("delight", 5), ("delight2", 8), ("delight>sure", 2), ("ahem", 8), ("ahem>stroke", 2), ("stroke1", 5), ("stroke2", 5), ("sure", 4)], 27, left=True)
    return s


# ---- The bed --------------------------------------------------------------

def bed() -> Story:
    s = Story("bed")
    s.beat(0, "Survey", "Either side of the makings, Randy looks the spot over and points; Chip looks up from the plan and sees it.")
    s.lay(0, "bedding", "bedding", 0, 1, up=13)
    s.build(0, "timber")
    t = s.survey(-46, 44, 3)

    s.beat(t, "Unload", "Clean things first: Chip carries the bedding off the timber and sets it down out of the dust. Randy gets a hand on the plank to be cut.")
    c = s.walk(CHIP, t, 44, 30, y=3)
    c = s.play(CHIP, c, [("tote>lower", 2), ("lower", 5)], 30, 3, True)
    s.hold(c, "bedding", "bedding", CHIP, x=13)
    c = s.play(CHIP, c, [("steady>tote", 3), ("tote", 2)], 30, 3, True)
    c = s.walk(CHIP, c, 30, 68, y=3, to_y=-6, frames=TOTE, pace=62, back=True)
    c = s.play(CHIP, c, [("tote>lower", 2), ("lower", 5)], 68, -6, True)
    s.lay(c, "bedding", "bedding", 44, -9)
    r = s.play(RANDY, t, [("sure", 5), ("nodup", 6)], -46, 3)
    s.play(RANDY, r, [("sure>press", 2), ("press", 17), ("press2", 7), ("press", 14), ("press2", 30)], -46, 3)

    s.beat(c, "Cut", "Chip kneels to the plank and saws a rail while Randy leans on the end to keep it still, and gets the dust in his mustache for it.")
    c = s.walk(CHIP, c, 68, 34, y=-6, to_y=3, pace=74)
    s.play(RANDY, c, [("press", 9), ("press2", 9), ("press", 9), ("press2", 30)], -46, 3)
    t = s.play(CHIP, c, [("kneel1", 3), *SAWING[:-6]], 34, 3, True)
    t = s.tune(t, (-46, 3), (34, 3, True))
    t = s.stuck(t, (-46, 3), (34, 3, True))
    s.play(RANDY, t, [("press", 8), ("press2", 30)], -46, 3)
    c = s.play(CHIP, t, SAWING[-6:], 34, 3, True)
    s.lay(c, "rail", "rail", 2, 5)
    blown = c + 7 * F
    s.play(CHIP, c, HUFF, 34, 3, True)
    s.play(RANDY, blown, [("clutch", 9), ("clutch>sideeye", 2), ("wipe3", 5), ("sure", 5)], -46, 3)
    c = s.play(CHIP, c + 18 * F, [("rise", 3), ("titter1", 3)], 34, 3, True)
    t = max(c, blown + 21 * F)
    t = s.sneeze(t, (-46, 3), (34, 3, True))

    s.beat(t, "Headboard", "A side each, and up it goes. Chip keeps it standing; Randy knocks its post in, tap, tap, and one from his boots.")
    s.walk(CHIP, t, 34, 48, y=3, to_y=-5)
    r = s.walk(RANDY, t, -46, -49, y=3, to_y=-5)
    b = max(t + 0.35, r)
    e = s.play(RANDY, b, [("sure>heave", 2), ("heave1", 6), ("heave12", 1), ("heave2", 7), ("heave21", 2), ("heave1", 5), ("heave12", 1), ("heave2", 6)], -49, -5)
    s.play(CHIP, b, [("rest>haul", 2), ("haul1", 6), ("haul12", 1), ("haul2", 7), ("haul21", 2), ("haul1", 5), ("haul12", 1), ("haul2", 6), ("lower", 24)], 48, -5, True)
    s.build(b + 10 * F, "tilt")
    s.build(b + 25 * F, "head", True)
    s.prop(b + 25 * F, "puff", x=-26)
    s.prop(b + 25 * F, "puff", x=26)
    r = s.play(RANDY, e, DRAW, -49, -5)
    r = s.taps(r, 2, -49, False, -5)
    s.play(CHIP, r - 8 * F, [("lower", 8), ("carry", 9), ("lower", 60)], 48, -5, True)
    lands, r = s.swing(r, -49, False, -5, windup=GATHER, hit=24)
    s.build(lands, "head", True)
    s.play(CHIP, lands, [("gasp", 4)], 48, -5, True, lift=3)
    c = s.play(CHIP, lands + 5 * F, [("gasp>ohno", 2), ("lower", 5), ("yes1", 4), ("yes2", 3)], 48, -5, True)

    s.beat(r, "Rails", "The rail Chip cut, an end each, and it fits. Chip drills his corner; Randy pegs his. He puts his weight on it: that'll do.")
    c = s.walk(CHIP, c, 48, 36, y=-5, to_y=3)
    r2 = s.play(RANDY, r, STOW, -49, -5)
    r2 = s.walk(RANDY, r2, -49, -38, y=-5, to_y=3)
    b = max(c, r2)
    s.play(CHIP, c, [("idle2", 60)], 36, 3, True)
    s.play(CHIP, b, [("kneel1", 2), ("lugdown", 5)], 36, 3, True)
    e = s.play(RANDY, b, [("sure>heave", 2), ("lugdown", 5)], -38, 3)
    s.hold(e, "rail", "rail", RANDY, CHIP)
    s.play(RANDY, e, [("lug2", 9), ("lugdown", 5)], -38, 3)
    e = s.play(CHIP, e, [("lug2", 9), ("lugdown", 5)], 36, 3, True)
    s.used(e, "rail")
    s.build(e, "build1", True)
    c = s.walk(CHIP, e, 36, 54, y=3, pace=74)
    c = s.play(CHIP, c, [("kneel1", 2), ("kdrillback", 4), *BORE * 5, ("kdrillback", 5)], 54, 3, True)
    r = s.walk(RANDY, e, -38, -50, y=3, back=True)
    r = s.play(RANDY, r, DRAW, -50, 3)
    r = s.taps(r, 2, -50, False, 3)
    _, r = s.swing(r, -50, False, 3, windup=WORK)
    t = max(r, c)
    s.play(CHIP, c, [("steady", 60)], 54, 3, True)
    t = s.thumb(t, -50, False, 3, (54, 3, True))
    c = s.play(CHIP, t, [("rise", 3), ("idle2", 5)], 54, 3, True)
    t = s.twirl(max(t + 8 * F, c), (-50, 3), (54, 3, True))
    r = s.play(RANDY, t, [*STOW], -50, 3)
    r = s.play(RANDY, r, [("sure>lay", 2), ("lay", 4), ("lay>bear", 2), ("bear", 7), ("lay", 3), ("nodup", 5), ("noddown", 4), ("sure", 30)], -50, 3)

    s.beat(t, "Mattress", "Now the clean things. Chip brings the mattress over, seeing none of where he's going; Randy waves him in, takes his end, and it flops on in a cloud of down.")
    c = s.walk(CHIP, t, 54, 68, y=3, to_y=-6, pace=74)
    c = s.play(CHIP, c, [("tote>lower", 2), ("lower", 5)], 68, -6, True)
    s.lay(c, "bedding", "linens", 44, -9)
    s.hold(c, "mattress", "mattress", CHIP, x=13, up=0)
    c = s.play(CHIP, c, [("steady>tote", 3), ("tote", 2)], 68, -6, True)
    c = s.walk(CHIP, c, 68, 40, y=-6, to_y=3, frames=TOTE, pace=54)
    s.play(RANDY, c - 24 * F, [("sure>beckon", 2), ("beckon1", 3), ("beckon12", 1), ("beckon2", 4), ("beckon12", 1), ("beckon1", 3), ("beckon12", 1), ("beckon2", 4), ("halt", 8), ("sure>heave", 2)], -48, 3)
    s.hold(c + 5 * F, "mattress", "mattress", RANDY, CHIP, up=2)
    e = s.play(RANDY, c + 5 * F, [("heave1", 6), ("heave12", 1), ("heave2", 8), ("heave21", 1)], -46, 3)
    s.play(CHIP, c, [("tote", 5), ("haul1", 6), ("haul12", 1), ("haul2", 8), ("haul21", 1)], 40, 3, True)
    s.used(e, "mattress")
    s.build(e, "build2", True)
    s.prop(e, "puff", x=-26)
    s.prop(e, "puff", x=26)
    s.play(RANDY, e, [("startled", 6)], -46, 3, lift=4)
    s.play(CHIP, e, [("gasp", 6)], 40, 3, True, lift=5)
    t = s.play(RANDY, e + 6 * F, [("startled>delight", 2), ("sure", 5)], -46, 3)
    s.play(CHIP, e + 6 * F, [("clap1", 4), ("idle", 3)], 40, 3, True)
    t = s.brow(t, (-46, 3), (40, 3, True))

    s.beat(t, "Test", "Randy tries it while Chip goes for the pillow. It's soft. It's very soft... Chip tiptoes back, shh, and sets the pillow down. Randy was never asleep.")
    r = s.play(RANDY, t, [("sure>lay", 2), ("lay", 5), ("lay>bear", 2), ("bear", 6), ("lay>bear", 2), ("bear", 5), ("lay", 3), ("sure>yawn", 3), ("yawn1", 5), ("yawn12", 2), ("yawn2", 10), ("yawn2>drowse", 3)], -46, 3)
    c = s.walk(CHIP, t, 40, 66, y=3, to_y=-6, pace=74)
    c = s.play(CHIP, c, [("kneel1", 2), ("lugdown", 5)], 66, -6, True)
    s.hold(c, "bedding", "linens", CHIP)
    c = s.play(CHIP, c, [("steady>tote", 3), ("tote", 2)], 66, -6, True)
    c = s.walk(CHIP, c, 66, 50, y=-6, to_y=3, frames=TOTE, pace=50)
    c = s.play(CHIP, c, [("tote", 7)], 50, 3, True)
    c = s.walk(CHIP, max(c, r - 4 * F), 50, 38, y=3, frames=TOTE, pace=22)
    woke = s.play(CHIP, c, [("tote", 3), ("tote>lower", 3), ("lower", 9)], 38, 3, True)
    s.play(RANDY, r, [("drowse", 13), ("yawn2>drowse", 3), ("drowse", 60)], -46, 3)
    s.hold(woke, "bedding", "quilt", CHIP)
    s.build(woke, "sheet", True)
    s.play(RANDY, woke + 3 * F, [("startled", 6)], -46, 3, lift=5)
    t = s.play(RANDY, woke + 9 * F, [("shade2", 7), ("ahem", 8), ("sure", 4)], -46, 3)
    s.play(CHIP, woke, [("lower", 4), ("shh", 0), ("tote", 24)], 38, 3, True)

    s.beat(t, "Quilt", "The quilt goes over in one good pull, a side each. Randy strokes his mustache; Chip can't help clapping.")
    e = s.play(RANDY, t, [("sure>heave", 2), ("heave1", 6), ("heave12", 1), ("heave2", 9)], -46, 3)
    s.play(CHIP, t, [("rest>haul", 2), ("haul1", 7), ("haul12", 1), ("haul2", 8)], 40, 3, True)
    s.used(t + 9 * F, "bedding")
    s.build(t + 9 * F, "rest", True)
    s.play(CHIP, e, [("carry", 2), ("clap1", 5), ("clap2", 2), ("clap12", 1), ("clap1", 2), ("clap12", 1), ("clap2", 2), ("clap1", 12)], 40, 3, True)
    s.end = s.play(RANDY, e, [("sure>heave", 2), ("ahem>stroke", 2), ("stroke1", 5), ("stroke2", 5), ("stroke1", 5), ("sure", 8)], -46, 3)
    return s


# ---- The waterfall --------------------------------------------------------

def waterfall() -> Story:
    s = Story("waterfall")
    # Its rim has the one gap, on the right.
    s.mirrors = False
    s.beat(0, "Survey", "Either side of the basin, Randy looks it over and points at the wall; Chip looks up from the plan and sees it.")
    s.lay(0, "heap", "heap", -14, -3, row=1)
    t = s.survey(-38, 44, 8)

    s.beat(t, "Rim", "Hand to hand: Randy takes stones off the heap and passes them over, Chip beds them round the rim, one, two. The last is Randy's: he pats the ground flat, sets it and taps it home.")
    r = s.walk(RANDY, t, -38, 4, y=8, pace=74)
    c = s.play(CHIP, t, [("idle", 5), ("idle2", 14), ("idle", 40)], 44, 8, True)
    for i, (at, left, frame) in enumerate([(46, False, "rim1"), (60, True, "rim2")]):
        # Off the heap, round, and into Chip's hands.
        r = s.play(RANDY, r, [("sure>pat", 2), ("pat2", 5 - i)], 4, 8, True)
        s.hold(r, f"stone{i}", "stone", RANDY, up=-2)
        r = s.play(RANDY, r, [("sure>pat", 2), ("press", 6)], 4, 8)
        s.play(CHIP, r - 6 * F, [("lower", 7)], 42, 8, True)
        s.hold(r, f"stone{i}", "stone", CHIP, up=-2)
        c = s.play(CHIP, r + 1 * F, [("carry", 3)], 42, 8, True)
        r = s.play(RANDY, r, [("nodup", 7 - i), ("sure", 3)], 4, 8)
        if left:
            c = s.walk(CHIP, c, 42, at, y=8, pace=74)
        c = s.play(CHIP, c, [("kneel1", 2), ("steady", 5), ("poke", 6), ("steady", 4), ("rise", 3)], at, 8, left)
        s.used(c - 13 * F, f"stone{i}")
        s.build(c - 13 * F, frame)
        if not left:
            s.play(CHIP, c, [("idle", 40)], 44, 8, True)
            r = max(r, c - 6 * F)
    s.play(CHIP, c, [("idle2", 12), ("idle", 14), ("idle2", 16), ("idle", 40)], 60, 8, True)
    r = s.play(RANDY, r, [("sure>pat", 2), ("pat2", 5)], 4, 8, True)
    s.hold(r, "stone2", "stone", RANDY, up=-2)
    r = s.play(RANDY, r, [("sure>pat", 2)], 4, 8, True)
    r = s.walk(RANDY, r, 4, -16, y=8, pace=74)
    r = s.play(RANDY, r, [("sure>pat", 2), ("pat1", 3), ("pat2", 4)], -16, 8)
    s.used(r, "stone2")
    s.build(r, "build1")
    s.lay(r, "heap", "heap1", -14, -3, row=1)
    r = s.play(RANDY, r, [("pat1", 3), ("pat2", 3), ("sure>pat", 2), *DRAW], -16, 8)
    t = s.taps(r, 3, -16, False, 8)
    s.build(t - 2 * F, "build1", True)
    c = s.play(CHIP, t - 6 * F, [("yes1", 3), ("yes2", 3)], 60, 8, True)
    t = s.thumb(t, -16, False, 8, (60, 8, True), holding=False)
    t = s.twirl(t, (-16, 8), (60, 8, True))

    s.beat(t, "Boulders", "Two to a boulder. Down, and lift, and swing it, up against the wall, with a thud that lifts both their hats. The next is worse.")
    r = s.play(RANDY, t, STOW, -16, 8)
    r = s.walk(RANDY, r, -16, -48, y=8, pace=78)
    c = s.walk(CHIP, t, 60, 4, y=8, pace=78)
    t = max(r, c)
    s.play(RANDY, r, [("sure", 40)], -48, 8)
    s.play(CHIP, c, [("idle", 40)], 4, 8, True)
    for i, (rx, cx, frame, left, swings, puffs) in enumerate([
        (-48, 4, "boulder", "heap2", [(6, 6), (5, 8)], (-46, -30)),
        (-32, 24, "heap2", None, [(8, 7), (6, 8), (6, 12)], (-20, 16, 40)),
    ]):
        if i:
            c = s.walk(CHIP, t, 4, cx, y=8, back=True)
            r = s.walk(RANDY, t, -48, rx, y=8)
            t = max(c, r)
        s.play(CHIP, t, [("kneel1", 2), ("lugdown", 7)], cx, 8, True)
        g = s.play(RANDY, t, [("sure>heave", 2), ("lugdown", 7)], rx, 8)
        s.hold(g, "boulder", frame, RANDY, CHIP, x=-9 if i else 0)
        if left:
            s.lay(g, "heap", left, -14, -3, row=1)
        else:
            s.used(g, "heap")
        e = s.play(RANDY, g, [a for lo, up in swings for a in (("heave1", lo), ("heave12", 1), ("heave2", up), ("heave21", 1))], rx, 8)
        s.play(CHIP, g, [a for lo, up in swings for a in (("haul1", lo), ("haul12", 1), ("haul2", up), ("haul21", 1))], cx, 8, True)
        s.used(e, "boulder")
        s.build(e, "build2" if i else "rocks1", True)
        for x in puffs:
            s.prop(e, "puff", x=x)
        s.play(RANDY, e, [("startled", 6)], rx, 8, lift=3 + 2 * i)
        s.play(CHIP, e, [("gasp", 6)], cx, 8, True, lift=4 + 2 * i)
        t = s.play(RANDY, e + 6 * F, [("sure", 5)], rx, 8)
        s.play(CHIP, e + 6 * F, [("gasp>ohno", 2), ("idle", 3)], cx, 8, True)
    t = s.brow(t, (-32, 8), (24, 8, True))

    s.beat(t, "Spout", "Chip drills through for the water. Randy gives the last stone one from his boots, and squints along it: true.")
    r = s.walk(RANDY, t, -32, -46, y=8, back=True)
    r = s.play(RANDY, r, DRAW, -46, 8)
    c = s.walk(CHIP, t, 24, 46, y=8, back=True)
    t = max(c, r)
    s.play(RANDY, r, [("rest", 40)], -46, 8)
    s.play(CHIP, c, [("idle", 40)], 46, 8, True)
    t = s.hum(t, (-46, 8), (46, 8, True))
    r = s.play(RANDY, t, [("rest", 3)], -46, 8)
    c = s.play(CHIP, t, [("drillback", 4), *[("bore1", 2), ("bore2", 2)] * 5], 46, 8, True)
    t = max(r, c)
    s.play(RANDY, r, [("rest", 30)], -46, 8)
    r = t = s.stall(t, (-46, 8), (46, 8, True))
    c = s.play(CHIP, t, [("drillback", 3), *[("bore1", 2), ("bore2", 2)] * 9, ("drillpush", 6), ("bore>bored", 2), ("bored", 8), ("idle", 4)], 46, 8, True)
    _, r = s.swing(r, -46, False, 8, windup=GATHER)
    r = s.taps(r, 2, -46, False, 8)
    r = s.play(RANDY, r, [*STOW, ("sight", 10), ("sight2", 7), ("nodup", 5), ("noddown", 4), ("sure", 4)], -46, 8)
    t = max(c, r)
    s.play(RANDY, r, [("sure", 40)], -46, 8)
    t = s.sneeze(t, (-46, 8), (46, 8, True))

    s.beat(t, "Listen", "They lean in to listen. Is that...? It is. Out of the way, quick, the pair of them.")
    r = s.play(RANDY, t, [("sure>lay", 2), ("lay", 14), ("press2", 9)], -46, 8)
    s.play(CHIP, t, [("idle", 5), ("idle2", 11), ("lower", 9)], 46, 8, True)
    s.play(RANDY, r, [("startled", 7)], -46, 8, lift=5)
    s.play(CHIP, r, [("gasp", 7)], 46, 8, True, lift=5)
    r2 = s.walk(RANDY, r + 7 * F, -46, -66, y=8, pace=78)
    c2 = s.walk(CHIP, r + 7 * F, 46, 66, y=8, pace=84)
    s.end = s.play(RANDY, r2, [("sure", 4), ("delight", 5), ("delight2", 10)], -66, 8)
    s.play(CHIP, c2, [("clap1", 5), ("clap2", 3), ("clap12", 1), ("clap1", 11)], 66, 8, True)
    return s


# ---- Where hands are, and how long each tape gets -----------------------

def visitor(who) -> dict:
    return json.load(open(ROOT / f"assets/content/visitors/{who}.json"))


def pose_at(s: Story, who, t):
    """Where [who] is and what it shows [t] seconds in (as the game has it)."""
    k = s.keys[who][0]
    for q in s.keys[who]:
        if q["t"] <= t:
            k = q
        else:
            break
    since, x, y = max(0.0, t - k["t"]), k["x"], k["y"]
    f = k["f"][0]
    if "to" in k:
        e = eased(since / (k["by"] - k["t"]))
        dx, dy = k["to"] - x, k.get("toY", y) - y
        x, y = x + dx * e, y + dy * e
        f = k["f"][int(math.hypot(dx, dy) * e / k["stride"]) % len(k["f"])]
    elif "d" in k:
        f = k["f"][-1]
        for name, d in zip(k["f"], k["d"]):
            if since < d:
                f = name
                break
            since -= d
    return x, y, f, k.get("left", False)


def hand_at(s: Story, who, t, hands, sizes):
    x, y, f, left = pose_at(s, who, t)
    hx, hy = hands[who].get(f, hands[who]["rest"])
    width, foot = sizes[who]
    if left:
        hx = (width - 1 - (foot + hx)) - foot
    return x + hx + (-1 if left else 1), y + hy


def tape_lengths(s: Story, hands, sizes) -> None:
    """Each tape's longest stretch, till it zips back or another starts."""
    for i, p in enumerate(s.props):
        if p["kind"] != "tape":
            continue
        end = next((q["t"] for q in s.props[i + 1 :] if q["kind"] in ("tape", "zip") and q["t"] > p["t"]), p["t"] + 10)
        longest, t = 0.0, p["t"]
        while t < end:
            bx, by = hand_at(s, CHIP, t, hands, sizes)
            ax, ay = hand_at(s, RANDY, t, hands, sizes)
            longest = max(longest, math.hypot(bx - ax, by - ay))
            t += 1 / 30
        p["length"] = round(longest, 2)


# ---- Writing it out -----------------------------------------------------

def rounded(v):
    if isinstance(v, float):
        return round(v, 3)
    if isinstance(v, list):
        return [rounded(x) for x in v]
    if isinstance(v, dict):
        return {k: rounded(x) for k, x in v.items()}
    return v


def finish(s: Story) -> dict:
    """[s] as it's written out: its keys in order, each ant's shown frames'
    hands, its frames all ones its ant has."""
    sizes = {who: (visitor(who)["size"][0], visitor(who)["foot"][0]) for who in s.keys}
    hands = {}
    for who, ks in s.keys.items():
        # A key begun at the same moment as another takes over from it.
        ks.sort(key=lambda q: q["t"])
        for k in ks:
            if "d" in k:
                shown = [(f, d) for f, d in zip(k["f"], k["d"]) if d > 0]
                k["f"], k["d"] = [f for f, _ in shown], [d for _, d in shown]
        used = sorted({f for k in ks for f in k["f"]} | {"rest"})
        have = visitor(who)["frames"]
        if missing := [f for f in used if f not in have]:
            raise SystemExit(f"{s.thing}: {who} has no {missing}")
        hands[who] = {f: list(ants.hand_of(who, f)) for f in used}
    s.props.sort(key=lambda q: q["t"])
    tape_lengths(s, hands, sizes)
    return rounded({
        "seconds": s.end,
        "beats": s.beats,
        "gags": s.gags,
        "keys": s.keys,
        "props": s.props,
        "hands": hands,
        **({} if s.mirrors else {"mirrors": False}),
    })


def as_text(story: dict) -> str:
    """The story as its manifest has it: a line a beat, key and prop."""

    def lines(items, pad):
        return "[\n" + ",\n".join(pad + "  " + json.dumps(i, ensure_ascii=False) for i in items) + "\n" + pad + "]"

    pad = "    "
    text = "{\n"
    text += f'{pad}"seconds": {story["seconds"]},\n'
    if "mirrors" in story:
        text += f'{pad}"mirrors": {json.dumps(story["mirrors"])},\n'
    text += f'{pad}"beats": {lines(story["beats"], pad)},\n'
    text += f'{pad}"gags": {lines(story["gags"], pad)},\n'
    text += f'{pad}"keys": {{\n'
    text += ",\n".join(f'{pad}  "{who}": {lines(ks, pad + "  ")}' for who, ks in story["keys"].items())
    text += f"\n{pad}}},\n"
    text += f'{pad}"props": {lines(story["props"], pad)},\n'
    text += f'{pad}"hands": {{\n'
    text += ",\n".join(f'{pad}  "{who}": {json.dumps(h)}' for who, h in story["hands"].items())
    return text + f"\n{pad}}}\n  }}"


def into_manifest(thing: str, story: dict) -> None:
    """Puts [story] into its thing's manifest, last, the rest as it was."""
    path = THINGS / f"{thing}.json"
    text = path.read_text()
    text = re.sub(r',\n  "story": \{.*?\n  \}(?=,?\n)', "", text, flags=re.S)
    body = text.rstrip().removesuffix("}").rstrip()
    out = f'{body},\n  "story": {as_text(story)}\n}}\n'
    json.loads(out)
    path.write_text(out)


def main() -> None:
    stories = {}
    for write in (trampoline, bed, waterfall):
        s = write()
        story = stories[s.thing] = finish(s)
        into_manifest(s.thing, story)
        gags = sum(g["to"] - g["from"] for g in story["gags"])
        print(f"{s.thing}: {story['seconds'] - gags:.1f}s, and {len(story['gags'])} gags ({gags:.1f}s)")
    STORYBOARD.write_text("window.STORIES = " + json.dumps(stories, ensure_ascii=False) + ";\n")


if __name__ == "__main__":
    main()
