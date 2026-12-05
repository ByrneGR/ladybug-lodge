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
