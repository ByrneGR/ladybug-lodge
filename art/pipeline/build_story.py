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

# Walking paces in the story, art pixels a second: an easy stroll, Randy
# plodding a little slower than Chip, so their legs keep a natural pace.
RANDY_WALK = 42
CHIP_WALK = 48

keys: dict[str, list[dict]] = {RANDY: [], CHIP: []}
props: list[dict] = []
beats: list[dict] = []
loop: list[float] = []

STRIDE = {RANDY: 4.5, CHIP: 5.5}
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


HAMMER = [("raise", 0.16), ("windup", 0.2), ("strike", 0.1), ("recoil", 0.12), ("rest", 0.22)]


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
                    key(CHIP, t + 0.4, "hold", chip_x, y=-4, left=chip_left)
            t += d
        if mark_loop and i == loops - 1:
            loop[:] = [start, t]
    return t


def write_story() -> None:
    TAPE = ["tape1", "tape2"]

    # Survey: they've just got to the spot, grinning from the walk over.
    beat(0, "Survey", "Randy gives the spot a point and plants his hands on his hips. Chip checks the blueprint and nods.")
    key(RANDY, 0, "point", -39)
    key(RANDY, 0.9, "hips", -39)
    key(CHIP, 0, "blueprint2", -66, y=-3)
    key(CHIP, 0.9, "nod", -66, y=-3)
    key(CHIP, 1.3, "tapehold", -66, y=-3)

    # Measuring, once and right: Randy holds the end, Chip walks it out.
    t = 1.4
    beat(t, "Measure", "Randy crouches with the tape's end; Chip walks it out and reads it. Randy pencils an X at his end, Chip sets a stake at his, and the tape reels back in.")
    key(RANDY, t, "crouch", -39)
    props.append({"t": t + 0.1, "kind": "tape", "from": RANDY})
    out = walk(CHIP, t + 0.1, -66, 10, CHIP_WALK, y=-3, frames=TAPE, fps=5)
    key(CHIP, out, "read", 10, y=-3)
    key(RANDY, out, "crouchlook", -39)
    key(RANDY, out + 0.5, ["mark1", "mark2"], -39, fps=6)
    key(CHIP, out + 0.5, "hook", 10, y=-3)
    props.append({"t": out + 0.8, "kind": "x", "x": -24})
    props.append({"t": out + 0.8, "kind": "x", "x": 24})
    props.append({"t": out + 0.9, "kind": "stake", "x": -24})
    props.append({"t": out + 0.9, "kind": "stake", "x": 24})
    props.append({"t": out + 1.3, "kind": "zip", "dur": 0.3})
    key(CHIP, out + 1.3, "prouder", 10, y=-3)
    key(RANDY, out + 1.3, "hips", -39)

    # The legs: Randy hammers, Chip holds each steady, flinching a little.
    t = out + 1.9
    beat(t, "Legs", "Chip crouches to hold the legs steady while Randy hammers them in, one side then the other.")
    props.append({"t": t, "kind": "clear"})
    b = walk(RANDY, t, -39, -46, RANDY_WALK)
    c = walk(CHIP, t, 10, -8, CHIP_WALK, y=-4)
    key(CHIP, c, "hold", -8, y=-4, left=True)
    key(RANDY, b, "rest", -46)
    h = hammer(max(b, c) + 0.1, -46, False, 2, -8, True)
    b = walk(RANDY, h + 0.1, -46, 46, RANDY_WALK)
    key(CHIP, h + 0.1, "rest", -8, y=-4, left=False)
    c = walk(CHIP, b - 0.6, -8, 6, CHIP_WALK, y=-4)
    key(CHIP, c, "hold", 6, y=-4)
    key(RANDY, b, "rest", 46, left=True)
    h = hammer(max(b, c) + 0.1, 46, True, 2, 6, False, mark_loop=True)
    props.append({"t": h, "kind": "build", "frame": "build1"})

    # The hoop: Chip saws it to length, then drills its joints while
    # Randy hammers them, and it springs into place.
    t = h + 0.2
    beat(t, "Hoop", "Chip saws the hoop to length, then swaps his saw for his drill and drills its joints while Randy hammers them. It springs into place, and Randy beams at it.")
    c = walk(CHIP, t, 6, -40, CHIP_WALK, y=2)
    key(CHIP, c, ["sawback", "sawpush"], -40, y=2, fps=5)
    b = walk(RANDY, t, 46, 42, RANDY_WALK)
    key(RANDY, b, "rest", 42, left=True)
    h = hammer(c + 0.3, 42, True, 2)
    key(CHIP, c + 0.8, ["drill1", "drill2"], -40, y=2, fps=12)
    key(CHIP, h - 0.45, "drillpush", -40, y=2)
    key(CHIP, h - 0.15, "drillback", -40, y=2)
    props.append({"t": h, "kind": "build", "frame": "build2", "wobble": True})
    key(RANDY, h, "surprised", 42, left=True)
    key(RANDY, h + 0.35, "proud", 42, left=True)
    key(CHIP, h, "prouder", -40, y=2)

    # The leaf, pulled over from both sides.
    t = h + 0.8
    beat(t, "Leaf", "They pull the leaf over the hoop from either side, and it's on.")
    key(RANDY, t, "pull1", 40, left=True)
    key(CHIP, t, "pull", -38, y=2)
    props.append({"t": t, "kind": "leaf"})
    props.append({"t": t + 0.7, "kind": "build", "frame": "build3"})
    props.append({"t": t + 1.2, "kind": "noLeaf"})
    props.append({"t": t + 1.2, "kind": "build", "frame": "rest"})
    key(RANDY, t + 1.2, "hips", 40, left=True)
    key(CHIP, t + 1.2, "phew", -38, y=2)

    # Trying it out.
    t += 1.6
    beat(t, "Test", "Randy presses the leaf; it springs his hands up, and a smile shows under his mustache. Chip gives a happy phew.")
    b = walk(RANDY, t, 40, 27, RANDY_WALK)
    key(RANDY, b, "press", 27, left=True)
    props.append({"t": b, "kind": "build", "frame": "sag"})
    props.append({"t": b + 0.4, "kind": "build", "frame": "rest", "wobble": True})
    key(RANDY, b + 0.4, "sprung", 27, left=True, lift=2)
    key(RANDY, b + 0.9, "proud", 27, left=True)
    return b + 1.5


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
