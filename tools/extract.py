"""Dump a Klik & Play game's banks to files: images as PNG, sounds as WAV, fonts as JSON.

usage: python3 tools/extract.py <game dir containing NAME.GAM/IMG/SND/MTF> <out dir>
"""
import json, os, sys
from PIL import Image as PImage
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import knp

src, out = sys.argv[1], sys.argv[2]
base = [f[:-4] for f in os.listdir(src) if f.upper().endswith('.GAM')][0]
P = lambda ext: os.path.join(src, base + ext)
gam = open(P('.GAM'), 'rb').read()
pal = knp.read_palette(gam)
flat = [c for rgb in pal for c in rgb]

os.makedirs(f'{out}/images', exist_ok=True)
os.makedirs(f'{out}/sounds', exist_ok=True)
meta = {'palette': pal, 'images': {}, 'sounds': {}, 'fonts': {}}
for h, raw in enumerate(knp.read_bank(P('.IMG'))):
    if raw is None:
        continue
    im = knp.Image(raw)
    pi = PImage.frombytes('P', (im.width, im.height), im.pixels())
    pi.putpalette(flat)
    pi.info['transparency'] = 0
    pi.save(f'{out}/images/{h:04d}.png', transparency=0)
    meta['images'][h] = dict(w=im.width, h=im.height, mode=im.mode, flags=im.flags,
                             hotspot=im.hotspot, action=im.action)
for h, raw in enumerate(knp.read_bank(P('.SND'))):
    if raw is None:
        continue
    s = knp.Sound(raw)
    open(f'{out}/sounds/{h:02d}_{s.name}.wav', 'wb').write(s.wav())
    meta['sounds'][h] = s.name
for h, raw in enumerate(knp.read_bank(P('.MTF'))):
    if raw is None:
        continue
    f = knp.Font(raw)
    meta['fonts'][h] = dict(face=f.face, height=f.height, weight=f.weight, italic=f.italic)
json.dump(meta, open(f'{out}/banks.json', 'w'), indent=1)
print(len(meta['images']), 'images', len(meta['sounds']), 'sounds', len(meta['fonts']), 'fonts')
