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

**How they're animated.** The old cartoons' way, in `Act`'s helpers: an
action is gathered up the other way first, goes quick through its arc (a
smear, a frame each), lands past its mark and settles, with a hold wherever
a thought shows on a face. Its times are in frames of film, 24 a second
(`F`): fast things on ones, acting on twos, holds of 6 to 12. No action is
played twice the same way in a story.

**Gags** (`gag`) are stretches a build plays only if it has time to spare:
which ones, and so how it goes, differs from build to build (`StoryCut`).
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

# Chip, holding on for him.
BRACE = [("steady>brace", 2), ("brace", 60)]
JOLT = [("jolted", 2), ("brace>jolted", 2), ("jolted2", 4), ("jolted>peek", 2), ("peek", 8), ("eased", 9), ("steady", 4)]


class Story:
    """One thing's story as it's written."""

    def __init__(self, thing: str) -> None:
        self.thing = thing
        self.keys: dict[str, list[dict]] = {RANDY: [], CHIP: []}
        self.props: list[dict] = []
        self.beats: list[dict] = []
        self.gags: list[dict] = []

    # -- its parts

    def beat(self, t, name, text):
        self.beats.append({"t": t, "name": name, "text": text})

    def prop(self, t, kind, **more):
        self.props.append({"t": t, "kind": kind, **more})

    def build(self, t, frame, wobble=False):
        self.prop(t, "build", frame=frame, **({"wobble": True} if wobble else {}))

    def play(self, who, t, acts, x, y=0, left=False, lift=None):
        """[who] plays [acts] (frames, and 24ths each) from [t], standing at
        ([x], [y]), holding the last; returns when they're done."""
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

    def survey(self, rx, cx, cy=-3):
        """At the spot: Randy looks it over under his hand and gives it a
        point; Chip reads the plan, looks from it to the spot and sees it."""
        self.play(RANDY, 0, [("hips", 5), ("hips>shade", 2), ("shade", 8), ("shade>shade2", 2), ("shade2", 6), ("hips>pointback", 2), ("pointback", 4), ("pointout", 3), ("pointhold", 11), ("pointhold>sure", 2), ("sure", 60)], rx)
        return self.play(CHIP, 0, [("plan1", 13), ("plan12", 2), ("plan2", 9), ("plan12", 2), ("plan1", 6), ("plan23", 2), ("plan3", 8), ("plan>yes", 2), ("yes1", 2), ("yes12", 1), ("yes2", 3), ("yes12", 1), ("yes1", 2)], cx, cy)

    def gags_across(self, t, rx, cx, ry=0, cy=2, rleft=True, only=None):
        """The gags they have facing each other over it, both at rest with
        their tools: Randy at [rx], Chip at [cx]. Returns when they're
        done."""
        hit = -27 if rleft else 27
        R = lambda at, acts, lift=None: self.play(RANDY, at, acts, rx, ry, rleft, lift)
        C = lambda at, acts, lift=None: self.play(CHIP, at, acts, cx, cy, not rleft, lift)
        only = only or ("thumb", "sneeze", "tune", "brow", "stuck", "twirl")

        if "thumb" in only:
            s = t
            C(s, [("rest", 5), ("saw1", 4), ("saw2", 2), ("saw3", 4), ("saw4", 2), ("saw1", 4), ("saw2", 2), ("saw3", 4), ("saw4", 2), ("rest", 5), ("blink", 2), ("rest", 3)])
            t = self.taps(s + 4 * F, 2, rx, rleft, ry)
            # Down it comes, on his thumb. Nothing. Then it gets there.
            t = R(t, WORK + [("wham1", 1), ("numb", 11), ("swell", 9)])
            self.prop(t - 20 * F, "tap", x=rx + hit, big=True)
            hop = t
            t = R(t, [("yow", 5), ("yow>yow2", 2)], lift=8)
            t = R(t, [("yow2", 4), ("yow>yow2", 1), ("yow", 4), ("yow>yow2", 1), ("yow2", 4), ("yow2>blowing", 2), ("blowing", 17), ("blowing>rest", 3), ("sideeye", 9), ("sideeye>rest", 2), ("rest", 4)])
            C(hop - 11 * F, [("scratch", 5), ("scratch2", 6)])
            C(hop, [("gasp", 5)], lift=4)
            C(hop + 5 * F, [("gasp>ohno", 2), ("ohno", 26), ("titter1", 4), ("titter2", 3), ("titter1", 4), ("titter2", 3), ("sniff>rest", 2), ("rest", 4)])
            self.gag("thumb", s, t)

        if "sneeze" in only:
            s = t
            # It's coming. It's gone. It isn't.
            c = C(s, [("rest>ah", 2), ("ah1", 8), ("ah12", 2), ("ah2", 9), ("ah12", 3), ("ah1", 8), ("sniff", 9), ("ah1", 3), ("ah12", 1), ("ah2", 10)])
            r = self.taps(s + 2 * F, 3, rx, rleft, ry)
            R(r, [("rest", 4), ("sideeye>rest", 2), ("sideeye", 13), ("sideeye>rest", 2), ("nodup", 9), ("sideeye", 30)])
            C(c, [("chooh", 9), ("choo>sniff", 2), ("sniff", 14), ("sheepish", 14), ("rest", 4)])
            t = R(c, [("startled", 2), ("clutch", 13), ("clutch>sideeye", 2), ("sideeye", 17), ("sideeye>rest", 2), ("rest", 7)])
            self.prop(c, "puff", x=cx + (14 if rleft else -14))
            self.gag("sneeze", s, t)

        if "tune" in only:
            s = t
            # Randy strikes up; Chip, a bar late, can't help it.
            sway = [("sway1", 7), ("sway12", 3), ("sway2", 7), ("sway21", 3)]
            t = R(s, sway * 4 + [("rest", 4)])
            C(s, [("rest", 8), ("blink", 3), ("rest", 3), ("yes1", 5), ("hum12", 3), ("hum2", 7), ("hum21", 3), ("hum1", 7), ("hum12", 3), ("hum2", 7), ("hum21", 3), ("hum1", 7), ("hum12", 3), ("hum2", 6), ("hum21", 2), ("rest", 5)])
            self.gag("tune", s, t)

        if "brow" in only:
            s = t
            # Hot work: a wipe each, and they catch each other's eye.
            t = R(s, [("rest", 3), ("rest>wipe", 2), ("wipe1", 6), ("wipe12", 2), ("wipe2", 7), ("wipe3", 5), ("wipe>rest", 2), ("nodup", 9), ("noddown", 5), ("nodup", 4), ("rest", 9)])
            C(s, [("rest", 9), ("rest>mop", 2), ("mop1", 6), ("mop12", 2), ("mop2", 7), ("mop12", 2), ("mop1", 4), ("rest>mop", 2), ("aye", 13), ("rest", 7)])
            self.gag("brow", s, t)

        if "stuck" in only:
            s = t
            # His saw bites and won't let go, till it does.
            c = C(s, [("saw1", 4), ("saw2", 2), ("saw3", 4), ("saw4", 2), ("saw1", 4), ("saw2", 2), ("stuck", 9), ("tug", 6), ("stuck", 3), ("tug", 4), ("stuck", 2), ("tug", 8)])
            C(c, [("pop", 6), *[("wobble1", 2), ("wobble2", 2)] * 4, ("scratch", 7), ("sheepish", 13), ("rest", 4)], lift=5)
            r = self.taps(s + 3 * F, 4, rx, rleft, ry)
            R(r, [("rest", 5), ("sideeye", 8), ("stroke1", 5), ("stroke2", 5), ("sideeye", 60)])
            t = R(c, [("startled", 5), ("sideeye", 21), ("ahem", 5), ("noddown", 5), ("sideeye>rest", 2), ("rest", 7)])
            self.gag("stuck", s, t)

        if "twirl" in only:
            s = t
            # A flourish of the mallet, not that anyone's looking. Chip is.
            r = R(s, [("rest", 3), *TWIRL * 3, ("twirl1", 9), ("sideeye", 9), *TWIRL * 2, ("twirl1", 6)])
            t = R(r, [("thumbsup", 14), ("rest", 5)])
            C(s, [("saw1", 4), ("saw2", 2), ("saw3", 4), ("scratch", 3), ("blink", 2), ("clap1", 9), ("clap12", 1), ("clap2", 2), ("clap12", 1), ("clap1", 2), ("clap12", 1), ("clap2", 2), ("clap12", 1), ("clap1", 2), ("clap12", 1), ("clap2", 3), ("clap1", 9), ("titter1", 4), ("titter2", 3), ("titter1", 4), ("yes2", 5), ("yes1", 4), ("rest", 5)])
            self.gag("twirl", s, t)
        return t


# ---- The trampoline -------------------------------------------------------

def trampoline() -> Story:
    s = Story("trampoline")
    s.beat(0, "Survey", "Randy looks the spot over from under his hand, winds up and gives it a point. Chip reads the plan, peers over it at the spot, sees it there and nods, all eagerness.")
    t = s.survey(-39, -66)

    s.beat(t, "Measure", "Randy sinks down with the tape's end and watches Chip walk it out. Chip gets his number; Randy pencils an X; the tape snaps home and Chip leaves the ground.")
    s.play(RANDY, t, [("sure>sink", 2), ("sink", 3), ("sink>watch", 2), ("watch", 15), ("sink>watch", 2), ("watch", 60)], -39)
    s.prop(t + 5 * F, "tape", **{"from": RANDY})
    s.play(CHIP, t, [("tapehold", 5)], -66, -3)
    out = s.walk(CHIP, t + 5 * F, -66, 10, y=-3, frames=TAPE, pace=70)
    read = s.play(CHIP, out, [("read1", 9), ("read12", 2), ("read2", 8)], 10, -3)
    m = s.play(RANDY, out + 2 * F, [("sink>watch", 2), ("scribe1", 3), ("scribe2", 2), ("scribe1", 2), ("scribe2", 3), ("scribe1", 2), ("scribe2", 4)], -39)
    s.prop(out + 8 * F, "x", x=-24)
    s.prop(out + 13 * F, "stake", x=-24)
    s.prop(out + 12 * F, "x", x=24)
    s.prop(out + 17 * F, "stake", x=24)
    s.play(RANDY, m, [("scribe>sure", 2), ("sure", 20)], -39)
    s.prop(read, "zip", dur=0.2)
    snap = read + 0.2
    s.play(CHIP, snap, [("snap", 4), ("snap12", 2)], 10, -3, lift=5)
    t = s.play(CHIP, snap + 7 * F, [("snap2", 5), ("snap>rest", 6)], 10, -3)

    s.beat(t, "Legs", "Chip kneels and holds a leg steady, one eye shut. Randy gives it a tap, a tap, and winds up from his boots: wham, and Chip's hat leaves his head. The other side goes in quicker, with a twirl to finish.")
    s.prop(t, "clear")
    c = s.walk(CHIP, t, 10, -8, y=-3, to_y=-4)
    c = s.play(CHIP, c, [("kneel1", 2), ("steady", 60)], -8, -4, True)
    r = s.walk(RANDY, t, -39, -46)
    r = s.play(RANDY, r, [("rest>sure", 2), ("rest", 3)], -46)
    t = s.taps(max(c - 60 * F, r), 2, -46, False)
    _, t = s.swing(t, -46, False, windup=GATHER, chip=(-8, -4, True))
    there = s.walk(RANDY, t, -46, 46)
    s.play(RANDY, there, [("rest>sure", 2), ("rest", 3)], 46, left=True)
    s.play(CHIP, t + 19 * F, [("steady", 5), ("rise", 3), ("nod", 5)], -8, -4, True)
    c = s.walk(CHIP, t + 32 * F, -8, 6, y=-4)
    s.play(CHIP, c, [("kneel1", 2), ("steady", 60)], 6, -4)
    t = max(there + 5 * F, c + 3 * F)
    t = s.taps(t, 1, 46, True)
    lands, t = s.swing(t, 46, True, windup=WORK, chip=(6, -4, False))
    s.build(lands, "build1", True)
    # Time to spare: one more for luck, sized up with the greatest care.
    g = t
    s.play(CHIP, g, [("steady", 60)], 6, -4)
    _, t = s.swing(g, 46, True, chip=(6, -4, False))
    t = s.play(RANDY, t, [*TWIRL, *TWIRL, ("twirl1", 8), ("rest", 5)], 46, left=True)
    s.play(CHIP, t - 2 * F, [("steady", 2)], 6, -4)
    s.gag("luck", g, t)

    s.beat(t, "Hoop", "Chip saws the hoop to length with his whole long self and blows off the dust, then drills it while Randy taps it round. It springs into place: they both jump, and Randy's rather pleased.")
    s.play(CHIP, t, [("rise", 3), ("nod", 2)], 6, -4)
    c = s.walk(CHIP, t + 5 * F, 6, -40, y=-4, to_y=2, pace=66)
    c = s.play(CHIP, c, [("saw1", 5), ("saw2", 2), ("saw3", 4), ("saw4", 2), ("saw1", 3), ("saw2", 1), ("saw3", 5), ("saw>huff", 2), ("huff1", 4), ("huff12", 1), ("huff2", 6)], -40, 2)
    bore = [("bore1", 2), ("bore2", 2)]
    c2 = s.play(CHIP, c, [("drillback", 3), *bore * 4, ("bore>bored", 2), ("bored", 7)], -40, 2)
    r = s.play(RANDY, t, [*TWIRL, ("twirl1", 7), ("rest", 3)], 46, left=True)
    r = s.walk(RANDY, r, 46, 42)
    r = s.play(RANDY, r, [("rest", 5), ("nodup", 7), ("rest", 3)], 42, left=True)
    r = s.taps(max(r, c - 8 * F), 3, 42, True)
    lands, _ = s.swing(max(r, c2 - 14 * F), 42, True, windup=WORK)
    s.build(lands + 2 * F, "build2", True)
    j = lands + 3 * F
    s.play(RANDY, j, [("startled", 6)], 42, left=True, lift=4)
    t = s.play(RANDY, j + 6 * F, [("startled>delight", 2), ("delight2", 9), ("delight>sure", 2), ("ahem", 7), ("sideeye>rest", 2), ("rest", 5)], 42, left=True)
    s.play(CHIP, j, [("gasp", 6)], -40, 2, lift=4)
    s.play(CHIP, j + 6 * F, [("clap1", 4), ("clap2", 2), ("clap12", 1), ("clap1", 2), ("clap2", 3), ("titter1", 5), ("titter2", 3), ("rest", 5)], -40, 2)
    t = s.gags_across(t, 42, -40)

    s.beat(t, "Leaf", "Heave, and ho: they lean in, then haul the leaf over from either side with all they've got, and it's on.")
    s.prop(t + 5 * F, "leaf")
    heave = [("sure>heave", 2), ("heave1", 6), ("heave12", 1), ("heave2", 8), ("heave21", 2), ("heave1", 5), ("heave12", 1), ("heave2", 10)]
    haul = [("rest>haul", 2), ("haul1", 7), ("haul12", 1), ("haul2", 7), ("haul21", 2), ("haul1", 6), ("haul12", 1), ("haul2", 9)]
    e = s.play(RANDY, t, heave, 40, left=True)
    s.play(CHIP, t, haul, -38, 2)
    s.build(t + 10 * F, "build3")
    s.build(t + 26 * F, "rest", True)
    s.prop(e, "noLeaf")
    s.play(CHIP, e, [("carry", 2), ("rest>mop", 2), ("mop1", 4), ("mop2", 7), ("mop1", 3), ("rest", 5), ("steady", 0)][:-1], -38, 2)
    t = s.play(RANDY, e, [("sure>heave", 2), ("sure", 6)], 40, left=True)

    s.beat(t, "Test", "Randy gives the leaf a push to see. It throws him. He's delighted, quite forgets himself, coughs, and is gruff again. Chip saw.")
    r = s.walk(RANDY, t, 40, 27)
    r = s.play(RANDY, r, [("sure>lay", 2), ("lay", 6), ("lay>bear", 2)], 27, left=True)
    s.build(r, "sag")
    r = s.play(RANDY, r, [("bear", 6)], 27, left=True)
    s.build(r, "rest", True)
    s.play(RANDY, r, [("startled", 8)], 27, left=True, lift=9)
    s.play(CHIP, r - 6 * F, [("rest", 6), ("gasp", 8), ("clap1", 6), ("titter1", 5), ("titter2", 3), ("titter1", 4), ("titter2", 3), ("titter1", 4), ("yes1", 9)], -38, 2)
    s.end = s.play(RANDY, r + 10 * F, [("startled>delight", 2), ("delight", 5), ("delight2", 8), ("delight>sure", 2), ("ahem", 9), ("ahem>stroke", 2), ("stroke1", 5), ("stroke2", 5), ("stroke1", 5), ("sure", 4)], 27, left=True)
    return s


# ---- The bed --------------------------------------------------------------

def bed() -> Story:
    s = Story("bed")
    s.beat(0, "Survey", "Randy looks the spot over and points; Chip matches it to the plan.")
    t = s.survey(-48, -72)

    s.beat(t, "Frame", "Randy takes the far side. Chip saws a rail to length and blows it clean; Randy taps the posts true, then sinks them with one from his boots, and the bed's frame stands.")
    c = s.walk(CHIP, t, -72, -46, y=-3, to_y=2)
    c = s.play(CHIP, c, [("saw1", 5), ("saw2", 2), ("saw3", 4), ("saw4", 2), ("saw1", 4), ("saw2", 2), ("saw3", 3), ("saw4", 1), ("saw1", 3), ("saw2", 1), ("saw3", 5), ("saw>huff", 2), ("huff1", 6), ("huff12", 1), ("huff2", 7), ("mop1", 6), ("mop12", 2), ("mop2", 7), ("rest", 9), ("sniff", 9)], -46, 2)
    r = s.walk(RANDY, t, -48, 48, y=0, to_y=3, pace=58)
    r = s.play(RANDY, r, [("rest>sure", 2), ("rest", 4)], 48, 3, True)
    r = s.taps(r, 3, 48, True, 3)
    lands, r = s.swing(max(r, c - 34 * F), 48, True, 3)
    s.build(lands, "build1", True)
    s.play(CHIP, lands, [("gasp", 4)], -46, 2, lift=3)
    c = s.play(CHIP, lands + 5 * F, [("gasp>ohno", 2), ("yes1", 5), ("yes2", 3), ("rest", 4)], -46, 2)
    s.play(RANDY, r, [*TWIRL, ("twirl1", 6), ("rest", 5)], 48, 3, True)

    s.beat(c, "Joints", "Chip leans into his drill till his teeth rattle, and blows the smoke off its bit like a gunslinger. Randy knocks in a peg.")
    c = s.play(CHIP, c, [("drillback", 4), *[("bore1", 2), ("bore2", 2)] * 7, ("bore>bored", 2), ("bored", 13), ("drillblink", 3), ("drillback", 5), *[("bore1", 2), ("bore2", 2)] * 4, ("bore>bored", 2), ("bored", 9), ("rest", 4)], -46, 2)
    _, r = s.swing(r + 20 * F, 48, True, 3, windup=WORK)
    r = s.taps(r, 1, 48, True, 3)
    _, r = s.swing(r, 48, True, 3, windup=WORK[2:])
    t = max(c, r + 4 * F)
    s.play(RANDY, r, [("rest", 5)], 48, 3, True)
    t = s.gags_across(t, 48, -46, 3, 2)

    s.beat(t, "Mattress", "Heave, and ho, and it flops on in a cloud of down. Both of them jump.")
    e = s.play(RANDY, t, [("sure>heave", 2), ("heave1", 7), ("heave12", 1), ("heave2", 8), ("heave21", 2), ("heave1", 5), ("heave12", 1), ("heave2", 8), ("heave21", 1)], 46, 3, True)
    s.play(CHIP, t, [("rest>haul", 3), ("haul1", 7), ("haul12", 1), ("haul2", 7), ("haul21", 2), ("haul1", 6), ("haul12", 1), ("haul2", 7), ("haul21", 1)], -44, 2)
    s.build(e, "build2", True)
    s.prop(e, "puff", x=-26)
    s.prop(e, "puff", x=26)
    s.play(RANDY, e, [("startled", 6)], 46, 3, True, lift=4)
    s.play(CHIP, e, [("gasp", 7)], -44, 2, lift=5)
    s.play(CHIP, e + 7 * F, [("clap1", 5), ("clap2", 3), ("clap1", 5), ("plan1", 16), ("plan12", 2), ("plan2", 60)], -44, 2)

    s.beat(e, "Test", "Randy tries the mattress. It's soft. It's very soft... Chip lets him have a moment, finger to his lips, till Randy wakes himself up and was never asleep.")
    r = s.play(RANDY, e + 7 * F, [("startled>delight", 2), ("sure", 7)], 46, 3, True)
    r = s.play(RANDY, r, [("sure>lay", 2), ("lay", 5), ("lay>bear", 2), ("bear", 6), ("lay>bear", 2), ("bear", 5), ("lay", 3), ("sure>yawn", 3), ("yawn1", 6), ("yawn12", 2), ("yawn2", 12), ("yawn2>drowse", 3)], 46, 3, True)
    woke = s.play(RANDY, r, [("drowse", 11), ("yawn2>drowse", 3), ("drowse", 18)], 46, 3, True)
    s.play(CHIP, r - 6 * F, [("plan12", 2), ("titter1", 4), ("titter2", 3), ("titter1", 4), ("shh", 28)], -44, 2)
    s.play(RANDY, woke, [("startled", 6)], 46, 3, True, lift=5)
    t = s.play(RANDY, woke + 7 * F, [("shade2", 7), ("ahem", 9), ("sure", 5)], 46, 3, True)
    s.play(CHIP, woke, [("gasp", 5), ("sniff", 6), ("yes1", 11)], -44, 2)

    s.beat(t, "Quilt", "The pillow and quilt go on in one good pull. Randy strokes his mustache; Chip can't help clapping.")
    e = s.play(RANDY, t, [("sure>heave", 2), ("heave1", 6), ("heave12", 1), ("heave2", 9)], 46, 3, True)
    s.play(CHIP, t, [("rest>haul", 2), ("haul1", 7), ("haul12", 1), ("haul2", 8)], -44, 2)
    s.build(t + 10 * F, "rest", True)
    s.play(CHIP, e, [("carry", 2), ("rest>mop", 1), ("clap1", 5), ("clap2", 2), ("clap12", 1), ("clap1", 2), ("clap12", 1), ("clap2", 2), ("clap1", 12)], -44, 2)
    s.end = s.play(RANDY, e, [("sure>heave", 2), ("ahem>stroke", 2), ("stroke1", 5), ("stroke2", 5), ("stroke1", 5), ("sure", 8)], 46, 3, True)
    return s


# ---- The waterfall --------------------------------------------------------

def waterfall() -> Story:
    s = Story("waterfall")
    s.beat(0, "Survey", "Randy looks the dry basin over and points at the wall; Chip checks it against the plan.")
    t = s.survey(-26, -52, 4)

    s.beat(t, "Rim", "Round the rim they go: Chip beds the stones on one knee while Randy pats the earth down, then taps each one home.")
    c = s.walk(CHIP, t, -52, -40, y=4, to_y=8)
    c = s.play(CHIP, c, [("kneel1", 2), ("steady", 14), ("poke", 7), ("steady", 5), ("poke", 7), ("steady", 9), ("eased", 8), ("steady", 5), ("poke", 6), ("steady", 7), ("rise", 3), ("rest", 4), ("mop1", 6), ("mop12", 2), ("mop2", 8), ("rest", 4)], -40, 8, True)
    r = s.walk(RANDY, t, -26, 30, y=0, to_y=8, pace=58)
    r = s.play(RANDY, r, [("sure", 3), ("sure>pat", 2), ("pat1", 3), ("pat2", 3), ("pat1", 4), ("pat2", 3), ("pat1", 2), ("pat2", 5), ("sure>pat", 2), ("sure", 5), ("rest>sure", 2), ("rest", 3)], 30, 8)
    r = s.taps(r, 3, 30, False, 8)
    s.build(r, "build1", True)
    r = s.play(RANDY, r, [("rest", 4), *TWIRL, *TWIRL, ("twirl1", 6), ("rest", 4)], 30, 8)
    c = s.walk(CHIP, c, -40, -44, y=8)
    t = max(r, c + 3 * F)
    s.play(CHIP, c, [("rest", 5)], -44, 8)
    s.walk(RANDY, t, 30, 44, y=8)
    t = s.play(RANDY, t + 0.5, [("rest>sure", 2), ("rest", 4)], 44, 8, True)
    t = s.gags_across(t, 44, -44, 8, 8, only=("sneeze", "tune", "brow", "twirl"))

    s.beat(t, "Boulders", "Up go the boulders, one heave after another, each harder than the last; they drop into place with a thud that lifts both their hats.")
    pulls = [(7, 8), (6, 10), (7, 15)]
    r = s.play(RANDY, t, [("sure>heave", 2)] + [a for lo, up in pulls for a in (("heave1", lo), ("heave12", 1), ("heave2", up), ("heave21", 2))], 42, 8, True)
    s.play(CHIP, t, [("rest>haul", 3)] + [a for lo, up in pulls for a in (("haul1", lo), ("haul12", 1), ("haul2", up - 1), ("haul21", 2))], -42, 8)
    s.build(r, "build2", True)
    for x in (-34, 0, 34):
        s.prop(r, "puff", x=x)
    s.play(RANDY, r, [("startled", 6)], 42, 8, True, lift=5)
    s.play(CHIP, r, [("gasp", 6)], -42, 8, lift=6)
    s.play(CHIP, r + 6 * F, [("gasp>ohno", 2), ("ohno", 6), ("rest>mop", 2), ("mop1", 4), ("mop2", 8), ("mop1", 3), ("rest", 5)], -42, 8)
    t = s.play(RANDY, r + 6 * F, [("wipe1", 5), ("wipe12", 2), ("wipe2", 6), ("wipe3", 5), ("wipe>rest", 2), ("rest", 5)], 42, 8, True)

    s.beat(t, "Spout", "Chip drills the spout through while Randy sinks the last stone with one from his boots.")
    c = s.play(CHIP, t, [("drillback", 4), *[("bore1", 2), ("bore2", 2)] * 6, ("drillpeek", 13), ("drillwhirr", 7), ("drillback", 5), *[("bore1", 2), ("bore2", 2)] * 6, ("drillpush", 7), ("bore>bored", 2), ("bored", 11), ("rest", 5)], -42, 8)
    _, r = s.swing(t, 42, True, 8)
    r = s.taps(r, 2, 42, True, 8)
    r = s.play(RANDY, r, [("rest", 7), ("nodup", 7), ("noddown", 4), ("nodup", 4), ("sure", 5)], 42, 8, True)
    t = max(c, r)
    t = s.gags_across(t, 42, -42, 8, 8, only=("thumb", "stuck"))

    s.beat(t, "Listen", "They lean in to listen. Is that...? It is. Out of the pool, quick, the pair of them.")
    r = s.play(RANDY, t, [("sure>lay", 2), ("lay", 17), ("aim", 11)], 42, 8, True)
    s.play(CHIP, t, [("rest", 5), ("sniff", 9), ("ah1", 9), ("scratch", 7)], -42, 8)
    s.play(RANDY, r, [("startled", 7)], 42, 8, True, lift=5)
    s.play(CHIP, r, [("gasp", 7)], -42, 8, lift=5)
    r2 = s.walk(RANDY, r + 7 * F, 42, 66, y=8, pace=78)
    s.walk(CHIP, r + 7 * F, -42, -66, y=8, pace=84)
    s.end = s.play(RANDY, r2, [("sure", 4), ("delight", 5), ("delight2", 10)], 66, 8, True)
    s.play(CHIP, r2, [("clap1", 5), ("clap2", 3), ("clap12", 1), ("clap1", 8)], -66, 8)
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
    })


def as_text(story: dict) -> str:
    """The story as its manifest has it: a line a beat, key and prop."""

    def lines(items, pad):
        return "[\n" + ",\n".join(pad + "  " + json.dumps(i, ensure_ascii=False) for i in items) + "\n" + pad + "]"

    pad = "    "
    text = "{\n"
    text += f'{pad}"seconds": {story["seconds"]},\n'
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
