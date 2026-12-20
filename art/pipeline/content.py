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


def regrow_looks(plant: dict) -> list[tuple[str, int, int]]:
    """A plant's bites growing back (`art/pipeline/regrowth.py`), as
    (side, bite, k), in the order its sheet holds them after its
    overgrowth (`PlantType.looks`): left then right, each bite from 1 to
    its `bites.perSide`, k from 1 to its `bites.regrowFrames` less one.
    None if it has no regrow frames."""
    bites = plant.get("bites", {})
    frames = int(bites.get("regrowFrames", 0))
    if frames < 2:
        return []
    return [
        (side, b, k)
        for side in ("left", "right")
        for b in range(1, bites["perSide"] + 1)
        for k in range(1, frames)
    ]


def grow_frames(plant: dict) -> int:
    """How many frames each stage but the last is drawn in as it grows
    toward the next (`growFrames`; 1, just the stage, if none)."""
    return max(1, int(plant.get("growFrames", 1)))


def plant_looks() -> list[dict]:
    """Every plant's every look: each stage (its `name`, `source` and
    `tones`), then its last stage bitten (`bitten_looks`), named and
    sourced `<last>_bitten_<left>_<right>`, with the last stage's tones and
    its `bitten` pair, then each stage but the last part way grown toward
    the next (`grow_frames`), `<stage>_g<k>` with the stage's tones, then
    each piece of its overgrowth (`overgrowth_looks`), `<last>_over_<piece>_<k>`
    with the last stage's tones and its source as `under` (an overlay,
    lit as part of the grown plant), then each of its bites growing back
    (`regrow_looks`), `<last>_regrow_<side>_<bite>_<k>`, overlays the same
    way. Each also carries its kind's `shape` (how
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
        stem = last["source"].rsplit(".", 1)[0]
        for piece, k in overgrowth_looks(m):
            out.append({
                "name": f"{last['name']}_over_{piece}_{k}",
                "source": f"{stem}_over_{piece}_{k}.png",
                "tones": last.get("tones", {}),
                "under": last["source"],
                **kind,
            })
        for side, b, k in regrow_looks(m):
            out.append({
                "name": f"{last['name']}_regrow_{side}_{b}_{k}",
                "source": f"{stem}_regrow_{side}_{b}_{k}.png",
                "tones": last.get("tones", {}),
                "under": last["source"],
                **kind,
            })
    return out


def overgrowth_looks(plant: dict) -> list[tuple[str, int]]:
    """A plant's overgrowth looks, as (piece, k), in the order its sheet
    holds them after its grow frames (`PlantType.looks`): each piece of
    its `overgrowth`, drying in over its `frames`, k from 1 (just its tip)
    to `frames` (whole). None if it doesn't overgrow."""
    over = plant.get("overgrowth")
    if not over:
        return []
    return [(p["name"], k) for p in over["pieces"] for k in range(1, over["frames"] + 1)]


def critter_stages() -> list[dict]:
    """Every critter's every stage (its sheet, source, parts, size, foot
    and poses), first to last, each with its critter's `id` and
    `paintedLight` added."""
    return [
        {"id": m["id"], "paintedLight": m.get("paintedLight", []), **stage}
        for m in manifests("critters")
        for stage in m["stages"]
    ]
