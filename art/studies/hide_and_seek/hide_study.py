"""Hide and seek: can a bug hide in the jar and look like it belongs there?
A sketch from the game's own art, before building anything.

    .venv/bin/python art/studies/hide_and_seek/hide_study.py [out_dir]

Each scene puts the game's real sprites on the real planter, lit with
`light_model.py` (the shader's math, no beams) from each image's own maps,
and drawn in the game's depth order (by the row each one's foot is on, a
soil patch by its top row). A hiding bug stands a few rows behind what
hides it, so it's drawn first and covered pixel for pixel; the plant
doesn't fade for it (the game's brush fade, which a hiding bug would turn
off). For each scene the share of the bug's pixels covered is measured
(`covered`): the number a game could pick hiding spots by, wanting it
hidden but findable.

Writes `out/sheet.png` (every scene, 4x, an iPhone 17's scale, labeled)
and `out/<scene>.png` each.
"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "art/pipeline"))
from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light  # noqa: E402

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).parent / "out"
IMG = ROOT / "assets/images"
SCALE = 4
SHADE_MAX = 3.0  # lighting.py
DEPTH_FRONT, DEPTH_BACK = 590.0, -1160.0  # lighting.py


def rgba(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGBA"), float) / 255


def normals(path: Path) -> tuple[np.ndarray, np.ndarray]:
    """lighting.py's format back: the facing and the response."""
    a = rgba(path)
    xy = a[..., :2] * 2 - 1
    z = np.sqrt(np.clip(1 - (xy ** 2).sum(-1), 0, 1))
    return np.dstack([xy, z]), a[..., 2]


def gray(path: Path) -> np.ndarray:
    return rgba(path)[..., 0]


def depth_of_row(row: float) -> float:
    return float(np.clip((DEPTH_FRONT - row) / (DEPTH_FRONT - DEPTH_BACK), 0, 1))


RAMPS = rgba(IMG / "light_ramps.png")[..., :3]
SPRITE_RAMPS = rgba(IMG / "sprite_ramps.png")[..., :3]


def lit_art() -> np.ndarray:
    art = rgba(IMG / "terrarium.png")
    n, r = normals(IMG / "terrarium_normal.png")
    shade = gray(IMG / "terrarium_occlusion.png") * SHADE_MAX
    depth = gray(IMG / "terrarium_depth.png")
    return light(art, n, r, RAMPS, shade, depth)


@dataclass
class Sprite:
    """A lit image with its foot at [foot] in the jar, sorting by [row]."""

    image: np.ndarray
    foot: tuple[float, float]
    anchor: tuple[int, int]  # the foot on the image
    row: float
    hider: bool = False  # the bug that's hiding

    @property
    def top_left(self) -> tuple[int, int]:
        return round(self.foot[0] - self.anchor[0]), round(self.foot[1] - self.anchor[1])


def lit_sprite(stem: Path, cell: tuple[int, int, int, int] | None, foot, anchor, mirrored=False) -> np.ndarray:
    """[stem].png lit where its foot stands, with its normal, occlusion and
    haze maps; [cell] (x, y, w, h) cuts one frame out of a sheet."""
    def cut(a):
        if cell:
            x, y, w, h = cell
            a = a[y:y + h, x:x + w]
        return a[:, ::-1] if mirrored else a

    art = cut(rgba(stem.with_suffix(".png")))
    n, r = normals(stem.parent / f"{stem.name}_normal.png")
    n, r = cut(n), cut(r)
    if mirrored:
        n = n * np.array([-1, 1, 1])
    occ = stem.parent / f"{stem.name}_occlusion.png"
    haze = stem.parent / f"{stem.name}_haze.png"
    shade = cut(gray(occ)) * SHADE_MAX if occ.exists() else None
    h = cut(gray(haze)) if haze.exists() else np.ones(art.shape[:2])
    offset = (foot[0] - anchor[0], foot[1] - anchor[1])
    return light(art, n, r, SPRITE_RAMPS, shade, h * depth_of_row(foot[1]), offset=offset,
                 haze_tint=HAZE_TINT * SPRITE_HAZE_TINT)


CONTENT = ROOT / "assets/content"
LADYBUG = json.loads((CONTENT / "critters/ladybug.json").read_text())
STAGES = {s["name"]: s for s in LADYBUG["stages"]}


def bug(stage: str, pose: str, foot, facing_left=False) -> Sprite:
    s = STAGES[stage]
    w, h = s["size"]
    i = s["poses"].index(pose)
    sheet = "ladybug" if stage == "grown" else s["sheet"]
    stem = IMG / "critters" / (sheet + ("_left" if facing_left else ""))
    anchor = (w - s["foot"][0], s["foot"][1]) if facing_left else tuple(s["foot"])
    img = lit_sprite(stem, (i * w, 0, w, h), foot, anchor)
    return Sprite(img, foot, anchor, foot[1], hider=True)


def plant(kind: str, foot) -> list[Sprite]:
    """A grown plant and its soil patch (sorting by the patch's top)."""
    m = json.loads((CONTENT / f"plants/{kind}.json").read_text())
    anchor = tuple(m["foot"])
    out = [Sprite(lit_sprite(IMG / f"plants/{kind}_grown", None, foot, anchor), foot, anchor, foot[1])]
    patch = (26, 6)  # `SoilPatch`: 52 x 14, the plant's foot six rows down
    out.append(Sprite(lit_sprite(IMG / "plants/soil_patch", (0, 0, 52, 14), foot, patch), foot, patch, foot[1] - 6))
    return out


def thing(kind: str, foot, frame="rest") -> Sprite:
    m = json.loads((CONTENT / f"things/{kind}.json").read_text())
    w, h = m["size"]
    i = m["frames"].index(frame)
    anchor = tuple(m["foot"])
    return Sprite(lit_sprite(IMG / f"things/{kind}", (i * w, 0, w, h), foot, anchor), foot, anchor, foot[1])


def walls() -> list[tuple[str, list[tuple[float, float]], float]]:
    """The map's occluders (planter_map.dart): id, outline, baseY."""
    src = (ROOT / "lib/world/planter_map.dart").read_text()
    out = []
    for m in re.finditer(r"Occluder\('(\w+)', \[(.*?)\], baseY: ([\d.]+)\)", src, re.S):
        pts = [(float(a), float(b)) for a, b in re.findall(r"Offset\(([\d.]+), ([\d.]+)\)", m.group(2))]
        out.append((m.group(1), pts, float(m.group(3))))
    return out


@dataclass
class Scene:
    name: str
    title: str
    sprites: list[Sprite]
    view: tuple[int, int, int, int]  # x, y, w, h in the jar
    wall: str | None = None  # draw this occluder's art over the bug
    notes: list[str] = field(default_factory=list)


def render(scene: Scene, art: np.ndarray) -> tuple[np.ndarray, float]:
    """The scene composited in depth order, and the share of the hiding
    bug's pixels something drawn after it covers."""
    canvas = art.copy()
    H, W = canvas.shape[:2]
    bug_mask = np.zeros((H, W), bool)
    cover = np.zeros((H, W), bool)
    for s in sorted(scene.sprites, key=lambda s: s.row):
        x0, y0 = s.top_left
        img = s.image
        h, w = img.shape[:2]
        sl = (slice(max(y0, 0), min(y0 + h, H)), slice(max(x0, 0), min(x0 + w, W)))
        sub = img[sl[0].start - y0:sl[0].stop - y0, sl[1].start - x0:sl[1].stop - x0]
        a = sub[..., 3:] > 0.5
        canvas[sl] = np.where(a, sub, canvas[sl])
        if s.hider:
            bug_mask[sl] |= a[..., 0]
        elif bug_mask.any():
            cover[sl] |= a[..., 0] & bug_mask[sl]
    if scene.wall:
        from PIL import ImageDraw as D
        _, pts, _ = next(w for w in walls() if w[0] == scene.wall)
        m = Image.new("L", (W, H), 0)
        D.Draw(m).polygon(pts, fill=255)
        wall = np.asarray(m) > 0
        canvas[wall] = art[wall]
        cover |= wall & bug_mask
    share = cover.sum() / max(bug_mask.sum(), 1)
    x, y, w, h = scene.view
    return canvas[y:y + h, x:x + w], share


def scenes() -> list[Scene]:
    out = []
    # The front terrace's plots (planter_map.dart): r7c2 at (175, 535),
    # r6c2 at (137, 499), r6c3 at (214, 499).
    f = (175, 535)
    v = (f[0] - 70, f[1] - 92, 140, 112)
    out.append(Scene("fern_behind", "Behind a fern", plant("fern", f) + [bug("grown", "crouch", (f[0] + 2, f[1] - 4))], v))
    out.append(Scene("fern_peek", "Peeking round a fern", plant("fern", f) + [bug("grown", "curious", (f[0] + 30, f[1] - 4))], v))
    out.append(Scene("fern_baby", "Baby behind a fern", plant("fern", f) + [bug("baby", "crouch", (f[0] + 14, f[1] - 4))], v))
    out.append(Scene("fittonia_behind", "Behind a fittonia", plant("fittonia", f) + [bug("grown", "crouch", (f[0] + 2, f[1] - 4))], v))
    out.append(Scene("fittonia_baby", "Baby behind a fittonia", plant("fittonia", f) + [bug("baby", "crouch", (f[0] + 12, f[1] - 4))], v))
    # Two ferns along a row with the bug between and behind them.
    a, b = (137, 499), (214, 499)
    pair = plant("fern", a) + plant("fern", b) + plant("fittonia", f)
    out.append(Scene("between", "Between plants", pair + [bug("grown", "crouch", (176, 492))], (100, 400, 152, 150)))
    out.append(Scene("bed", "Behind the bed", [thing("bed", f), bug("grown", "crouch", (f[0] - 8, f[1] - 4))], v))
    out.append(Scene("bed_baby", "Baby behind the bed", [thing("bed", f), bug("baby", "crouch", (f[0] + 6, f[1] - 4))], v))
    out.append(Scene("trampoline", "Behind the trampoline", [thing("trampoline", f), bug("baby", "crouch", (f[0] + 10, f[1] - 4))], v))
    # The middle terrace's front wall: a bug on the front terrace just
    # under it, and one on the middle terrace behind its top.
    wid, pts, base = next(w for w in walls() if w[0] == "lowerWall2")
    xs = [p[0] for p in pts]
    mid = (min(xs) + max(xs)) / 2
    out.append(Scene("wall", "Behind the pebble wall", [bug("baby", "crouch", (mid, base - 4))],
                     (int(mid) - 70, int(base) - 92, 140, 112), wall=wid))
    return out


def label(img: Image.Image, text: str, sub: str) -> Image.Image:
    pad = 34
    out = Image.new("RGB", (img.width, img.height + pad), (34, 28, 30))
    out.paste(img, (0, pad))
    d = ImageDraw.Draw(out)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 15)
        small = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 12)
    except OSError:
        font = small = ImageFont.load_default()
    d.text((8, 3), text, fill=(250, 238, 220), font=font)
    d.text((8, 19), sub, fill=(200, 186, 170), font=small)
    return out


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    art = lit_art()
    tiles = []
    for s in scenes():
        img, share = render(s, art)
        im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).convert("RGB")
        im = im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
        tile = label(im, s.title, f"{share:.0%} of the bug covered")
        tile.save(OUT / f"{s.name}.png")
        tiles.append(tile)
        print(f"{s.name}: {share:.0%} covered")
    cols = 5
    tw = max(t.width for t in tiles)
    th = max(t.height for t in tiles)
    gap = 8
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw + (cols + 1) * gap, rows * th + (rows + 1) * gap), (24, 20, 22))
    for i, t in enumerate(tiles):
        sheet.paste(t, (gap + (i % cols) * (tw + gap), gap + (i // cols) * (th + gap)))
    sheet.save(OUT / "sheet.png")
    print(f"wrote {OUT / 'sheet.png'}")


if __name__ == "__main__":
    main()
