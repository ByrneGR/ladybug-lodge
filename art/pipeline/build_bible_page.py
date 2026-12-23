"""Writes the design bible's bugs-and-plants page (docs/design-bible/bugs-and-plants/)
from the game's assets.

Run from the repo root after a bug, an ant, a plant or the planter changes:

    .venv/bin/python art/pipeline/build_bible_page.py

A page in three tabs, Bugs (the ladybug's stages and the carpenter ants),
Plants (each kind's growth frames, bitten looks, overgrowth and colors) and
Tank (the planter by itself, bare), each with the palette families it uses. It copies the sheets it shows to img/ at
the game's own pixel size (the plants composited on their soil patch, a sheet
of every frame in order) and fills art/pipeline/bible_page.html with what the
page needs from the manifests (frames, sizes, facts, frame times). The page
draws them scaled by whole numbers, crisp, and plays the game's animations.
"""
import json
import re
import shutil
from pathlib import Path

from PIL import Image

OUT = Path('docs/design-bible/bugs-and-plants')
TEMPLATE = Path('art/pipeline/bible_page.html')
IMG = OUT / 'img'
shutil.rmtree(IMG, ignore_errors=True)
IMG.mkdir(parents=True, exist_ok=True)
A = Path('assets/images')
C = Path('assets/content')


def load(p):
    return Image.open(p).convert('RGBA')


def man(p):
    return json.loads((C / p).read_text())


# Palette: hex -> name.
PAL = {}
for name, hexa in re.findall(r'static const (\w+) = Color\(0xFF([0-9A-F]{6})\)', Path('lib/art/palette.dart').read_text()):
    PAL.setdefault(hexa.lower(), name)


def colors_of(images):
    seen = {}
    for im in images:
        for count, (r, g, b, a) in im.getcolors(1 << 20) or []:
            if a < 255:
                continue
            h = f'{r:02x}{g:02x}{b:02x}'
            seen[h] = seen.get(h, 0) + count
    fams = {}
    for h, n in seen.items():
        name = PAL.get(h)
        if not name:
            continue
        fam = re.sub(r'\d+$', '', name)
        fams.setdefault(fam, []).append((int(re.search(r'\d+$', name).group()), h, name))
    out = []
    for fam, cs in sorted(fams.items(), key=lambda kv: -sum(seen[h] for _, h, _ in kv[1])):
        out.append({'family': fam, 'colors': [{'hex': '#' + h, 'name': n} for _, h, n in sorted(cs)]})
    return out


def sheet(src, name, strip=None):
    """Copies a sheet for the page; [strip], a frame's size and how many of
    them, lays the first of one in rows out side by side."""
    im = load(src)
    if strip:
        (w, h), n = strip
        columns = im.width // w
        row = Image.new('RGBA', (w * n, h))
        for i in range(n):
            x, y = i % columns * w, i // columns * h
            row.paste(im.crop((x, y, x + w, y + h)), (i * w, 0))
        im = row
    im.save(IMG / f'{name}.png')
    return im


data = {'bugs': {}, 'plants': {}}

# ---- Ladybug stages
lb = man('critters/ladybug.json')
stages = []
bug_images = []
for st in lb['stages']:
    im = sheet(A / f"critters/{st['sheet']}.png", st['sheet'])
    bug_images.append(im)
    stages.append({
        'name': st['name'], 'sheet': f"img/{st['sheet']}.png", 'size': st['size'],
        'foot': st['foot'], 'poses': st['poses'], 'fact': st.get('fact'),
        'flight': st.get('flight'), 'sips': st.get('sips'), 'growHours': st.get('growHours'),
        'needs': st.get('needs'),
    })
data['bugs']['ladybug'] = {'name': lb['name'], 'price': lb['price'], 'eats': lb['eats'],
                           'names': lb['names'], 'stages': stages}

# ---- Ants
ants = []
for f in ['ant_randy', 'ant_chip']:
    m = man(f'visitors/{f}.json')
    im = sheet(A / f'visitors/{f}.png', f, strip=(m['size'], len(m['frames'])))
    bug_images.append(im)
    jobs = m.get('jobs') or [{'work': m['work'], 'fidgets': m['fidgets']}]
    ants.append({'id': f, 'name': m['name'], 'size': m['size'], 'foot': m['foot'], 'frames': m['frames'],
                 'sheet': f'img/{f}.png', 'jobs': [j['work'] for j in jobs],
                 'fidgets': [g for j in jobs for g in j['fidgets']], 'cheer': m['cheer'],
                 'speed': m['speed'], 'stride': m['stride']})
data['bugs']['ants'] = ants
data['bugs']['palette'] = colors_of(bug_images)

# ---- Plants
patch = man('soil_patches/soil_patch.json')
soil = load(A / 'plants/soil_patch.png')
plant_images = []
plants = []
for pid in ['fittonia', 'fern', 'mushroom']:
    m = man(f'plants/{pid}.json')
    w, h = m['size']
    fx, fy = m['foot']
    sx, sy = fx - patch['foot'][0], fy - patch['foot'][1]
    ch = max(h, sy + soil.height)
    def on_soil(im, with_soil=True):
        c = Image.new('RGBA', (w, ch))
        if with_soil:
            c.alpha_composite(soil, (sx, sy))
        c.alpha_composite(im, (0, 0))
        return c
    # Growth reel: every stage and its in-between frames, in order.
    frames, marks = [], []
    gf = m.get('growFrames', 1)
    for i, st in enumerate(m['stages']):
        marks.append({'stage': st['name'].split('_', 1)[1], 'at': len(frames)})
        frames.append(load(A / f"plants/{st['name']}.png"))
        if i < len(m['stages']) - 1:
            for k in range(1, gf):
                frames.append(load(A / f"plants/{st['name']}_g{k}.png"))
    plant_images += frames
    reel = Image.new('RGBA', (w * len(frames), ch))
    for i, fr in enumerate(frames):
        reel.alpha_composite(on_soil(fr), (i * w, 0))
    reel.save(IMG / f'{pid}_reel.png')
    last = m['stages'][-1]['name']
    # Bitten looks, left-major.
    per = m['bites']['perSide']
    bites = []
    for l in range(per + 1):
        for r in range(per + 1):
            p = A / f'plants/{last}.png' if l == r == 0 else A / f'plants/{last}_bitten_{l}_{r}.png'
            bites.append((l, r, on_soil(load(p))))
    bsheet = Image.new('RGBA', (w * len(bites), ch))
    for i, (_, _, im) in enumerate(bites):
        bsheet.alpha_composite(im, (i * w, 0))
    bsheet.save(IMG / f'{pid}_bites.png')
    # Overgrowth: each piece drying in, then all at once.
    over = None
    pieces = [p['name'] for p in m.get('overgrowth', {}).get('pieces', [])]
    if pieces:
        nf = m['overgrowth'].get('frames', 8)
        grown = load(A / f'plants/{last}.png')
        steps = []
        for k in range(0, nf + 1):
            im = grown.copy()
            for pc in pieces:
                if k:
                    im.alpha_composite(load(A / f'plants/{last}_over_{pc}_{k}.png'))
            steps.append(on_soil(im))
        osheet = Image.new('RGBA', (w * len(steps), ch))
        for i, im in enumerate(steps):
            osheet.alpha_composite(im, (i * w, 0))
        osheet.save(IMG / f'{pid}_over.png')
        over = {'frames': len(steps), 'pieces': pieces, 'tidyMinutes': m['overgrowth'].get('tidyMinutes')}
    # Colors (the mushroom's): swap tones on the grown look.
    colors = []
    if m.get('colors'):
        inv = {v: k for k, v in PAL.items()}
        grown = load(A / f'plants/{last}.png')
        base_tones = m['stages'][-1].get('tones', {})
        cs = Image.new('RGBA', (w * len(m['colors']), ch))
        for i, col in enumerate(m['colors']):
            swap = {}
            for frm, to in col.get('tones', {}).items():
                swap[inv[frm]] = inv[to]
            im = grown.copy()
            px = im.load()
            for y in range(im.height):
                for x in range(im.width):
                    r, g, b, a = px[x, y]
                    hx = f'{r:02x}{g:02x}{b:02x}'
                    if a and hx in swap:
                        t = swap[hx]
                        px[x, y] = (int(t[0:2], 16), int(t[2:4], 16), int(t[4:6], 16), a)
            cs.alpha_composite(on_soil(im), (i * w, 0))
            colors.append(col['name'])
        cs.save(IMG / f'{pid}_colors.png')
    stage_hours = [st.get('growHours') for st in m['stages']]
    plants.append({
        'id': pid, 'name': m['name'], 'price': m.get('price'), 'fact': m.get('fact'),
        'shelved': m.get('shelved', False), 'size': [w, ch], 'canvas': m['size'], 'foot': m['foot'],
        'reel': f'img/{pid}_reel.png', 'reelFrames': len(frames), 'marks': marks,
        'bites': f'img/{pid}_bites.png', 'biteLooks': [[l, r] for l, r, _ in bites], 'perSide': per,
        'regrowHours': m['bites'].get('regrowHours'),
        'over': over, 'overSheet': f'img/{pid}_over.png' if over else None,
        'colors': colors, 'colorSheet': f'img/{pid}_colors.png' if colors else None,
        'wetHours': m.get('wetHours'), 'stageHours': stage_hours, 'growFrames': gf,
        'nectarHours': m.get('nectar', {}).get('refillHours'), 'shape': m.get('shape'),
    })
data['plants']['list'] = plants
data['plants']['palette'] = colors_of(plant_images + [soil])

# ---- The tank: the planter by itself, bare, as the game draws it.
tank = load(A / 'terrarium.png')
tank.save(IMG / 'tank.png')
data['tank'] = {'sheet': 'img/tank.png', 'size': list(tank.size), 'palette': colors_of([tank])}
page = TEMPLATE.read_text().replace('__DATA__', json.dumps(data))
(OUT / 'index.html').write_text(page)
print(f'Wrote {OUT}/index.html and {len(list(IMG.iterdir()))} images')
