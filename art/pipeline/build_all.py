"""Reruns the art pipeline, every script in the order they depend on.

    .venv/bin/python art/pipeline/build_all.py                 # everything
    .venv/bin/python art/pipeline/build_all.py plants critters # just those groups
    .venv/bin/python art/pipeline/build_all.py --check         # is everything up to date?
    .venv/bin/python art/pipeline/build_all.py --list          # the groups and their steps

Groups run in the order below whatever order they're named in, since later
ones read what earlier ones write: the planter writes the palette and light
ramps every sprite is built on, the plants' drawings are what their clippings
are cut from, and the bible pictures the finished assets.

`--check` copies the working tree (tracked and untracked files, not ignored
ones) to a scratch folder, runs the groups there and lists every file that
came out different or new, so it says whether the committed art matches its
sources without touching yours. It exits 1 if anything's stale, or if a
`draw_*.py` or `build_*.py` is in no group (every run warns of one).

Adding a plant, bug or thing: add its `draw_<name>.py` to its group's steps.
"""

from __future__ import annotations

import filecmp
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Each group: its steps in order, each a script (from the repo's root) and its
# arguments.
GROUPS: dict[str, list[list[str]]] = {
    "planter": [
        ["art/pipeline/build_planter.py", "--write"],
        ["art/pipeline/build_days.py", "--write"],
        ["art/pipeline/build_terrain.py", "--write"],
    ],
    "plants": [
        ["art/source/draw_fern.py"],
        ["art/source/draw_fittonia.py"],
        ["art/source/draw_mushroom.py"],
        ["art/pipeline/build_plants.py"],
        ["art/source/draw_debris.py"],
        ["art/pipeline/build_debris.py"],
    ],
    "critters": [
        ["art/source/draw_ladybug.py"],
        ["art/source/draw_ladybug_egg.py"],
        ["art/source/draw_ladybug_baby.py"],
        ["art/source/draw_ladybug_adolescent.py"],
        ["art/source/draw_roly_poly.py"],
        ["art/source/draw_roly_poly_egg.py"],
        ["art/source/draw_ladybug_closeup.py"],
        ["art/pipeline/build_critters.py"],
    ],
    "visitors": [
        ["art/source/draw_carpenter_ants.py"],
        ["art/source/draw_ladder.py"],
        ["art/pipeline/build_visitors.py"],
    ],
    "things": [
        ["art/pipeline/build_story.py"],
        ["art/source/draw_trampoline.py"],
        ["art/source/draw_bed.py"],
        ["art/source/draw_boombox.py"],
        ["art/pipeline/build_waterfall.py"],
        ["art/pipeline/build_things.py"],
    ],
    "icons": [
        ["art/source/draw_icons.py"],
        ["art/source/draw_mister.py"],
        ["art/pipeline/build_icons.py"],
    ],
    "room": [["art/source/draw_cat.py"], ["art/source/draw_cat_moves.py"]],
    "scout": [
        ["art/pipeline/build_scout.py", "--write"],
        ["art/pipeline/build_scout_visit.py", "--write"],
    ],
    "sounds": [["art/pipeline/build_sounds.py"]],
    "bible": [["art/pipeline/build_bible.py"]],
}

# What --check compares: everything the pipeline writes lives under these.
OUTPUTS = ["assets", "art/source", "art/palette", "lib/art", "lib/world", "docs"]


def unlisted() -> list[str]:
    """Draw and build scripts in no group, so a new one isn't forgotten."""
    listed = {step[0] for steps in GROUPS.values() for step in steps}
    scripts = [*ROOT.glob("art/source/draw_*.py"), *ROOT.glob("art/pipeline/build_*.py")]
    return sorted(str(p.relative_to(ROOT)) for p in scripts if p.name != "build_all.py" and str(p.relative_to(ROOT)) not in listed)


def run(root: Path, groups: list[str]) -> bool:
    """Runs [groups]' steps in [root]; false if one fails (it stops there)."""
    for group in groups:
        for step in GROUPS[group]:
            start = time.monotonic()
            done = subprocess.run([sys.executable, *step], cwd=root, capture_output=True, text=True)
            took = time.monotonic() - start
            print(f"  {group:9} {' '.join(step):48} {took:5.1f}s", flush=True)
            if done.returncode:
                print(done.stdout + done.stderr, file=sys.stderr)
                print(f"{step[0]} failed", file=sys.stderr)
                return False
    return True


def files(root: Path) -> list[str]:
    """The working tree's files: tracked and untracked, not ignored."""
    out = subprocess.run(
        ["git", "ls-files", "-co", "--exclude-standard", "-z"], cwd=root, capture_output=True, text=True, check=True
    ).stdout
    return [p for p in out.split("\0") if p and (root / p).is_file()]


def check(groups: list[str]) -> int:
    with tempfile.TemporaryDirectory(prefix="build_all_") as tmp:
        copy = Path(tmp)
        for p in files(ROOT):
            (copy / p).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / p, copy / p)
        print(f"Building in a copy, {copy}")
        if not run(copy, groups):
            return 2
        stale = []
        for top in OUTPUTS:
            for path in sorted((copy / top).rglob("*")):
                if not path.is_file():
                    continue
                rel = path.relative_to(copy)
                mine = ROOT / rel
                if not mine.exists():
                    stale.append(f"new      {rel}")
                elif not filecmp.cmp(path, mine, shallow=False):
                    stale.append(f"changed  {rel}")
    if stale:
        print(f"\n{len(stale)} files are out of date with their sources:")
        print("\n".join(stale))
        return 1
    print("\nEverything's up to date.")
    return 0


def main() -> int:
    args = sys.argv[1:]
    if "--list" in args:
        for name, steps in GROUPS.items():
            print(name)
            for step in steps:
                print("   ", " ".join(step))
        return 0
    named = [a for a in args if not a.startswith("--")]
    unknown = [g for g in named if g not in GROUPS]
    if unknown:
        print(f"No group {', '.join(unknown)}; there's {', '.join(GROUPS)}", file=sys.stderr)
        return 2
    groups = [g for g in GROUPS if g in named] or list(GROUPS)
    missing = unlisted()
    if missing:
        print(f"Not in any group in build_all.py: {', '.join(missing)}", file=sys.stderr)
    if "--check" in args:
        return check(groups) or (1 if missing else 0)
    return 0 if run(ROOT, groups) else 1


if __name__ == "__main__":
    sys.exit(main())
