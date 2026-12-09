"""The game's content manifests (`assets/content/<kind>/<id>.json`), the one
place each kind's size, foot, frames and sources are written down. The
game reads the same files (`ContentRegistry` in `lib/content/content.dart`).
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONTENT = ROOT / "assets/content"


def manifests(kind: str) -> list[dict]:
    """Every manifest of [kind] (`critters`, `plants`, `soil_patches`), by file name."""
    return [json.loads(p.read_text()) for p in sorted((CONTENT / kind).glob("*.json"))]


def bitten_looks(plant: dict) -> list[tuple[int, int]]:
    """A plant's bitten looks, as (left, right) bites taken, in the order
    its sheet holds them after its stages (`PlantType.looks`): every pair
    from 0 to its `bites.perSide` but (0, 0), left-major. None if it
    can't be eaten."""
    per = plant.get("bites", {}).get("perSide", 0)
    return [(l, r) for l in range(per + 1) for r in range(per + 1) if (l, r) != (0, 0)]


def grow_frames(plant: dict) -> int:
    """How many frames each stage but the last is drawn in as it grows
    toward the next (`growFrames`; 1, just the stage, if none)."""
    return max(1, int(plant.get("growFrames", 1)))


def plant_looks() -> list[dict]:
    """Every plant's every look: each stage (its `name`, `source` and
    `tones`), then its last stage bitten (`bitten_looks`), named and
    sourced `<last>_bitten_<left>_<right>`, with the last stage's tones and
    its `bitten` pair, then each stage but the last part way grown toward
    the next (`grow_frames`), `<stage>_g<k>` with the stage's tones. Each also carries its kind's `shape` (how
    `build_plants.py` reads its parts: "toadstool", the default, or
    "foliage") and `foot`."""
    out = []
    for m in manifests("plants"):
        kind = {"shape": m.get("shape", "toadstool"), "foot": tuple(m["foot"])}
        out += [{**s, **kind} for s in m["stages"]]
        last = m["stages"][-1]
        stem = last["source"].rsplit(".", 1)[0]
        for l, r in bitten_looks(m):
            out.append({
                "name": f"{last['name']}_bitten_{l}_{r}",
                "source": f"{stem}_bitten_{l}_{r}.png",
                "tones": last.get("tones", {}),
                "bitten": (l, r),
                **kind,
            })
        for stage in m["stages"][:-1]:
            stem = stage["source"].rsplit(".", 1)[0]
            for k in range(1, grow_frames(m)):
                out.append({
                    "name": f"{stage['name']}_g{k}",
                    "source": f"{stem}_g{k}.png",
                    "tones": stage.get("tones", {}),
                    **kind,
                })
    return out


def critter_stages() -> list[dict]:
    """Every critter's every stage (its sheet, source, parts, size, foot
    and poses), first to last, each with its critter's `id` and
    `paintedLight` added."""
    return [
        {"id": m["id"], "paintedLight": m.get("paintedLight", []), **stage}
        for m in manifests("critters")
        for stage in m["stages"]
    ]
