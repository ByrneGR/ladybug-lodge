"""Writes the carpenter ants' build story: what Randy and Chip do, beat by
beat, while they build a thing (plan: docs/ant-build-story-plan.md).

    python art/pipeline/build_story.py

The story is written here once, as code (its beats, each ant's keys, the
props), and written out as data twice: into the trampoline's manifest
(`assets/content/things/trampoline.json`, its `story`, which the game
plays: `BuildStory` in `lib/world/build_story.dart`) and for the
storyboard (`docs/ant-build-story/img/story.js`, `window.STORY`). Rerun it
after changing the story or the ants' poses (it reads their hands from
`art/source/draw_carpenter_ants.py`).

All in art pixels and seconds. x is across from the plot's foot (the
thing's middle), y rows in front of it (negative: behind). It starts as
they get to the spot (Survey) and ends as the thing is done (Test): the
game walks them there and has them cheer and go. Each key: from its time
`t`, an ant shows `f` (a frame, or frames cycled at `fps`) at (`x`, `y`)
facing left or not, walking to `to` (its x) by `by`, hopping `lift`. The
`loop` is a stretch of the story (one swing of the mallet) the game plays
over and over to fill whatever time the build takes beyond the story's
own length. Props: the tape (from an ant's hand or a pebble to Chip's,
`length` the longest it gets, so it droops when its ends come closer),
its zipping back, the pebble, X marks and stakes, the leaf pulled over,
the mallet's taps, and `build`: the thing's frame from then on.
"""

from __future__ import annotations

import importlib.util
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "assets/content/things/trampoline.json"
STORYBOARD = ROOT / "docs/ant-build-story/img/story.js"

RANDY, CHIP = "ant_randy", "ant_chip"

# Walking paces in the story, art pixels a second: slower than their
# visit's, as they potter about the spot. Randy plods; Chip's steps are
# small.
RANDY_WALK = 32
CHIP_WALK = 30

keys: dict[str, list[dict]] = {RANDY: [], CHIP: []}
props: list[dict] = []
beats: list[dict] = []
loop: list[float] = []

STRIDE = {RANDY: 3, CHIP: 4}
WALK = ["walk1", "walk2", "walk3", "walk4"]


def key(who, t, f, x, y=0, left=False, fps=6, to=None, by=None, lift=None):
    k = {"t": t, "f": f if isinstance(f, list) else [f], "x": x, "y": y}
    if left:
        k["left"] = True
    if isinstance(f, list) and len(f) > 1:
        k["fps"] = fps
    if to is not None:
        k["to"], k["by"] = to, by
    if lift:
        k["lift"] = lift
    keys[who].append(k)


def walk(who, t, frm, to, speed, y=0, frames=None, fps=None):
    """Walks [who] from x [frm] to [to] at [speed], its legs stepping a
    frame a stride; returns when it gets there."""
    by = t + abs(to - frm) / speed
    key(who, t, frames or WALK, frm, y=y, left=to < frm, to=to, by=by, fps=fps or speed / STRIDE[who])
    return by


def beat(t, name, text):
    beats.append({"t": t, "name": name, "text": text})


HAMMER = [("raise", 0.14), ("windup", 0.16), ("strike", 0.09), ("recoil", 0.09), ("rest", 0.24)]


def hammer(t, x, left, loops, chip_x=None, chip_left=False, mark_loop=False):
    """Randy swings his mallet [loops] times at x (Chip holding the leg
    steady at [chip_x], flinching at each strike); the last swing is the
    story's loop if [mark_loop]."""
    for i in range(loops):
        start = t
        for f, d in HAMMER:
            key(RANDY, t, f, x, left=left)
            if f == "strike":
                props.append({"t": t, "kind": "tap", "x": x + (-27 if left else 27)})
                if chip_x is not None:
                    key(CHIP, t, "flinch", chip_x, y=-4, left=chip_left)
                    key(CHIP, t + 0.28, "hold", chip_x, y=-4, left=chip_left)
            t += d
        if mark_loop and i == loops - 1:
            loop[:] = [start, t]
    return t


def write_story() -> None:
    TAPE = ["tape1", "tape2"]

    # Survey: they've just got to the spot.
    beat(0, "Survey", "Randy gives the spot a curt point. Chip checks the blueprint, finds it's upside down, turns it round and nods.")
    key(RANDY, 0, "hips", -37)
    key(CHIP, 0, "rest", -66, y=-3)
    key(RANDY, 0.6, "point", -37)
    key(RANDY, 2.0, "hips", -37)
    key(RANDY, 2.8, "hips", -37, left=True)
    key(CHIP, 0.9, "blueprint", -66, y=-3)
    key(CHIP, 2.6, "blueprint2", -66, y=-3)
    key(CHIP, 3.6, ["nod", "blueprint2"], -66, y=-3, fps=4)
    key(CHIP, 4.4, "tapehold", -66, y=-3)

    # Measuring, the first try: Randy lets go.
    t = 4.8
    beat(t, "Measure, try 1", "Randy holds the tape's end; Chip walks it out. Randy's mind wanders, he lets go, and the tape zips back. Chip startles; Randy grumbles “hmph” and shrugs.")
    key(RANDY, t, "walk1", -37, left=True)
    key(RANDY, t + 0.2, "crouch", -37)
    out = walk(CHIP, t + 0.5, -66, 10, CHIP_WALK, y=-3, frames=TAPE, fps=4)
    key(CHIP, out, "tapehold", 10, y=-3)
    props.append({"t": t + 0.5, "kind": "tape", "from": RANDY})
    key(RANDY, t + 3.2, "crouchlook", -37)
    props.append({"t": t + 4.0, "kind": "zip", "dur": 0.25})
    key(CHIP, t + 4.25, "startle", 10, y=-3, lift=3)
    key(CHIP, t + 4.8, "sweat", 10, y=-3)
    key(RANDY, t + 4.3, "oops", -37)
    key(RANDY, t + 5.2, "shrug", -37)
    key(RANDY, t + 5.8, "hips", -37)

    # The second: Randy wanders over to read it, and it droops.
    t += 6.0
    beat(t, "Measure, try 2", "Chip brings the end back. This time Randy holds on, then wanders over to read it, and the tape droops between them. They meet in the middle and look at each other.")
    back = walk(CHIP, t, 10, -18, CHIP_WALK, y=-3, frames=TAPE, fps=4)
    key(CHIP, back, "tapehold", -18, y=-3, left=True)
    key(RANDY, back, "crouch", -37)
    props.append({"t": back + 0.3, "kind": "tape", "from": RANDY})
    out = walk(CHIP, back + 0.4, -18, 36, CHIP_WALK, y=-3, frames=TAPE, fps=4)
    key(CHIP, out, "tapehold", 36, y=-3, left=True)
    key(RANDY, out + 0.3, "hips", -37)
    meet = walk(RANDY, out + 0.8, -37, -6, RANDY_WALK * 0.7)
    key(CHIP, out + 1.2, "tape1", 36, y=-3, left=True, to=30, by=out + 1.6)
    key(CHIP, out + 1.6, "tapehold", 30, y=-3, left=True)
    key(RANDY, meet, "oops", -6)
    key(CHIP, meet, "sweat", 30, y=-3, left=True)
    key(RANDY, meet + 1.2, "shrug", -6)
    props.append({"t": meet + 1.9, "kind": "zip", "dur": 0.35})
    key(CHIP, meet + 1.9, "tapehold", 30, y=-3, left=True)

    # The third: Chip does it himself.
    t = meet + 2.5
    beat(t, "Measure, try 3", "Randy wanders off whistling. Chip quietly hooks the tape on a pebble, measures it himself, has a tiny proud moment, and glances to see if Randy noticed.")
    away = walk(RANDY, t, -6, 66, RANDY_WALK * 0.7)
    key(RANDY, away, ["whistle", "whistle2"], 66, fps=2)
    corner = walk(CHIP, t + 0.6, 30, -38, CHIP_WALK, y=-3, frames=TAPE, fps=4)
    key(CHIP, corner, "hook", -38, y=-3)
    props.append({"t": corner + 0.5, "kind": "pebble", "x": -24})
    props.append({"t": corner + 0.6, "kind": "tape", "pebble": -24})
    key(CHIP, corner + 1.1, "tapehold", -38, y=-3)
    measured = walk(CHIP, corner + 1.4, -38, 10, CHIP_WALK, y=-3, frames=TAPE, fps=4)
    key(CHIP, measured, "read", 10, y=-3)
    key(CHIP, measured + 1.1, ["prouder", "nod"], 10, y=-3, fps=3)
    key(CHIP, measured + 1.8, "tapehold", 10, y=-3)
    key(CHIP, measured + 2.6, "shy", 10, y=-3)
    props.append({"t": measured + 3.0, "kind": "zip", "dur": 0.4})
    key(CHIP, measured + 3.4, "rest", 10, y=-3)

    # Marking out where it goes.
    t = measured + 3.6
    beat(t, "Mark", "Randy strolls back, pencils an X at each end of the spot, and two stakes pop up. He looks them over, with a small smile.")
    at_l = walk(RANDY, t, 66, -39, RANDY_WALK)
    key(RANDY, at_l, ["mark1", "mark2"], -39, fps=5)
    props.append({"t": at_l + 0.9, "kind": "x", "x": -24})
    props.append({"t": at_l + 1.2, "kind": "stake", "x": -24})
    key(CHIP, t + 0.4, "rest", 10, y=-3, left=True)
    aside = walk(CHIP, at_l, 10, 40, CHIP_WALK, y=-3)
    key(CHIP, aside, "rest", 40, y=-3, left=True)
    at_r = walk(RANDY, at_l + 1.4, -39, 8, RANDY_WALK)
    key(RANDY, at_r, ["mark1", "mark2"], 8, fps=5)
    props.append({"t": at_r + 0.9, "kind": "x", "x": 24})
    props.append({"t": at_r + 1.2, "kind": "stake", "x": 24})
    key(RANDY, at_r + 1.4, "proud", 8)
    key(CHIP, at_r + 1.4, ["nod", "rest"], 40, y=-3, left=True, fps=3)
    key(CHIP, at_r + 2.2, "rest", 40, y=-3, left=True)

    # The legs: Randy hammers, Chip holds each steady and flinches.
    t = at_r + 2.6
    beat(t, "Legs", "Chip crouches to hold each leg steady and flinches at every strike. Randy hammers away, and once catches his thumb.")
    props.append({"t": t, "kind": "clear"})
    b = walk(RANDY, t, 8, -46, RANDY_WALK)
    c = walk(CHIP, t, 40, -8, CHIP_WALK, y=-4)
    key(CHIP, c, "hold", -8, y=-4, left=True)
    h = hammer(max(b, c) + 0.2, -46, False, 2, -8, True)
    key(RANDY, h, "ouch", -46)
    key(RANDY, h + 0.3, "ouch2", -46)
    key(RANDY, h + 0.6, "ouch", -46)
    key(RANDY, h + 0.9, "blow", -46)
    key(CHIP, h, "flinch", -8, y=-4, left=True)
    key(CHIP, h + 1.0, "hold", -8, y=-4, left=True)
    h = hammer(h + 1.5, -46, False, 2, -8, True)
    b = walk(RANDY, h + 0.2, -46, 46, RANDY_WALK)
    c = walk(CHIP, h + 0.2, -8, 6, CHIP_WALK, y=-4)
    key(CHIP, c, "hold", 6, y=-4)
    h = hammer(max(b, c) + 0.2, 46, True, 3, 6, False, mark_loop=True)
    props.append({"t": h, "kind": "build", "frame": "build1"})
    key(RANDY, h, "proud", 46, left=True)
    key(CHIP, h, "prouder", 6, y=-4)

    # The hoop.
    t = h + 1.0
    beat(t, "Hoop", "Chip saws and bends the hoop while Randy hammers the joints. The hoop springs into place; Randy leans back, startled, then grumbles at it.")
    c = walk(CHIP, t, 6, 40, CHIP_WALK, y=2)
    key(CHIP, c, ["sawback", "sawpush"], 40, y=2, left=True, fps=4)
    b = walk(RANDY, t, 46, -42, RANDY_WALK)
    h = hammer(b + 0.1, -42, False, 4)
    props.append({"t": h, "kind": "build", "frame": "build2", "wobble": True})
    key(RANDY, h, "surprised", -42)
    key(CHIP, h, "slip", 40, y=2, left=True)
    key(RANDY, h + 0.8, "oops", -42)
    key(RANDY, h + 1.6, "hips", -42)
    key(CHIP, h + 1.0, "rest", 40, y=2, left=True)

    # The leaf: pulled over, slips, pulled over again.
    t = h + 2.0
    beat(t, "Leaf", "They pull the leaf over the hoop from either side. It slips out of Chip's hands and Randy stumbles back a step. Chip's sheepish; again, and it's on.")
    key(RANDY, t, "pull1", -40)
    key(CHIP, t, "pull", 38, y=2, left=True)
    props.append({"t": t, "kind": "leaf"})
    props.append({"t": t + 1.6, "kind": "noLeaf"})
    key(CHIP, t + 1.6, "slip", 38, y=2, left=True)
    key(RANDY, t + 1.6, "pull2", -40, to=-46, by=t + 2.0)
    key(RANDY, t + 2.3, "oops", -46)
    key(CHIP, t + 2.3, "shy", 38, y=2, left=True)
    b = walk(RANDY, t + 3.2, -46, -40, RANDY_WALK)
    key(RANDY, b, "pull1", -40)
    key(CHIP, t + 3.3, "pull", 38, y=2, left=True)
    props.append({"t": t + 3.3, "kind": "leaf"})
    props.append({"t": t + 4.5, "kind": "build", "frame": "build3"})
    props.append({"t": t + 5.4, "kind": "noLeaf"})
    props.append({"t": t + 5.4, "kind": "build", "frame": "rest"})
    key(RANDY, t + 5.4, "hips", -40)
    key(CHIP, t + 5.4, "phew", 38, y=2, left=True)

    # Trying it out.
    t += 6.6
    beat(t, "Test", "Randy presses the leaf; it springs his hands up. He looks at it a moment, and a small smile shows under his mustache. Chip pokes it with one finger, a tiny nod, and a relieved phew.")
    b = walk(RANDY, t, -40, -27, RANDY_WALK * 0.6)
    key(RANDY, b, "press", -27)
    props.append({"t": b, "kind": "build", "frame": "sag"})
    props.append({"t": b + 0.7, "kind": "build", "frame": "rest", "wobble": True})
    key(RANDY, b + 0.7, "sprung", -27, lift=2)
    key(RANDY, b + 1.3, "rest", -27)
    key(RANDY, b + 2.2, "proud", -27)
    c = walk(CHIP, b + 1.2, 38, 22, CHIP_WALK * 0.7, y=2)
    key(CHIP, c, "poke", 22, y=2, left=True)
    props.append({"t": c + 0.3, "kind": "build", "frame": "sag"})
    props.append({"t": c + 0.5, "kind": "build", "frame": "rest"})
    key(CHIP, c + 0.8, ["prouder", "nod"], 22, y=2, left=True, fps=3)
    key(CHIP, c + 1.6, "phew", 22, y=2, left=True)
    return c + 2.4


# ---- Where hands are, and how long each tape gets -----------------------

def hands_of() -> dict[str, dict[str, list[int]]]:
    """Each ant's near hand from its feet, facing right, per frame."""
    spec = importlib.util.spec_from_file_location("ants", ROOT / "art/source/draw_carpenter_ants.py")
    ants = importlib.util.module_from_spec(spec)
    sys.modules["ants"] = ants
    spec.loader.exec_module(ants)
    out = {}
    for who, poses, middle, ground in ((RANDY, ants.RANDY, 17.5, 64), (CHIP, ants.CHIP, 14.0, 86)):
        m = json.load(open(ROOT / f"assets/content/visitors/{who}.json"))
        fx, fy = m["foot"]
        at = (round(fx - middle), fy - ground)
        out[who] = {}
        for name in m["frames"]:
            pose = poses.get(name)
            if pose is None:
                continue
            hx, hy = pose.near[1]
            out[who][name] = [hx + at[0] - fx, hy + pose.bob + at[1] - fy]
    return out


def size_of(who) -> list[int]:
    return json.load(open(ROOT / f"assets/content/visitors/{who}.json"))["size"]


def pose_at(who, t):
    """Where [who] is and what it shows [t] seconds in (as the game has it)."""
    ks = keys[who]
    k = ks[0]
    for q in ks:
        if q["t"] <= t:
            k = q
        else:
            break
    x = k["x"]
    if "to" in k:
        s = min(1, max(0, (t - k["t"]) / (k["by"] - k["t"])))
        x = k["x"] + (k["to"] - k["x"]) * s
    f = k["f"][int((t - k["t"]) * k.get("fps", 6)) % len(k["f"])]
    return x, k["y"], f, k.get("left", False)


def hand_at(who, t, hands):
    x, y, f, left = pose_at(who, t)
    hx, hy = hands[who].get(f, hands[who]["rest"])
    if left:
        w = size_of(who)[0]
        foot = json.load(open(ROOT / f"assets/content/visitors/{who}.json"))["foot"][0]
        hx = (w - 1 - (foot + hx)) - foot
    return x + hx + (-1 if left else 1), y + hy


def tape_lengths(hands) -> None:
    """Each tape's longest stretch, till it zips back or another starts."""
    for i, p in enumerate(props):
        if p["kind"] != "tape":
            continue
        end = next((q["t"] for q in props[i + 1 :] if q["kind"] in ("tape", "zip") and q["t"] > p["t"]), p["t"] + 10)
        longest, t = 0.0, p["t"]
        while t < end:
            bx, by = hand_at(CHIP, t, hands)
            ax, ay = (p["pebble"], 0) if "pebble" in p else hand_at(RANDY, t, hands)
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


def main() -> None:
    seconds = write_story()
    for k in keys.values():
        k.sort(key=lambda q: q["t"])
    props.sort(key=lambda q: q["t"])
    hands = hands_of()
    tape_lengths(hands)
    story = rounded({
        "seconds": seconds,
        "loop": loop,
        "beats": beats,
        "keys": keys,
        "props": props,
        "hands": hands,
    })

    def lines(items, pad):
        return ("[\n" + ",\n".join(pad + "  " + json.dumps(i, ensure_ascii=False) for i in items) + "\n" + pad + "]")

    pad = "    "
    text = "{\n"
    text += f'{pad}"seconds": {story["seconds"]},\n'
    text += f'{pad}"loop": {json.dumps(story["loop"])},\n'
    text += f'{pad}"beats": {lines(story["beats"], pad)},\n'
    text += f'{pad}"keys": {{\n'
    text += ",\n".join(f'{pad}  "{who}": {lines(ks, pad + "  ")}' for who, ks in story["keys"].items())
    text += f"\n{pad}}},\n"
    text += f'{pad}"props": {lines(story["props"], pad)},\n'
    text += f'{pad}"hands": {{\n'
    text += ",\n".join(f'{pad}  "{who}": {json.dumps(h)}' for who, h in story["hands"].items())
    text += f"\n{pad}}}\n  }}"

    manifest = json.load(open(MANIFEST))
    manifest["story"] = "STORY"
    out = json.dumps(manifest, indent=2, ensure_ascii=False).replace('"STORY"', text)
    json.loads(out)
    MANIFEST.write_text(out + "\n")
    STORYBOARD.write_text("window.STORY = " + json.dumps(story, ensure_ascii=False) + ";\n")
    print(f"wrote the story ({seconds:.1f}s, its loop {loop[1] - loop[0]:.2f}s) into {MANIFEST.relative_to(ROOT)} and {STORYBOARD.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
