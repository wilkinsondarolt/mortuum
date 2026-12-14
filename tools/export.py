"""Export a Klik & Play game to JSON + texture atlases + WAVs for the web player and remake.

usage: python3 tools/export.py <game dir with NAME.GAM/IMG/SND/MTF> <out dir>

Writes:
  <out>/game.json     palette, fonts, sounds, image atlas map, frames (objects, instances, events)
  <out>/atlas_N.png   RGBA sheets (palette index 0 is transparent)
  <out>/sounds/*.wav
"""
import json
import os
import sys

from PIL import Image as PImage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import knp

u16, i16, u32 = knp.u16, knp.i16, knp.u32
SHEET = 2048


class Atlas:
    """Shelf packer. Images are added by key; returns placement dicts."""

    def __init__(self, palette):
        self.pal = [c for rgb in palette for c in rgb]
        self.sheets = []
        self.map = {}
        self._new()

    def _new(self):
        self.sheets.append(PImage.new('RGBA', (SHEET, SHEET), (0, 0, 0, 0)))
        self.x = self.y = self.row = 0

    def add(self, key, img, transparent=True):
        if key in self.map:
            return key
        w, h = max(img.width, 1), max(img.height, 1)
        pi = PImage.frombytes('P', (img.width, img.height), img.pixels())
        pi.putpalette(self.pal)
        rgba = pi.convert('RGBA')
        if transparent:
            px = img.pixels()
            alpha = PImage.frombytes('L', (img.width, img.height),
                                     bytes(0 if p == 0 else 255 for p in px))
            rgba.putalpha(alpha)
        if self.x + w + 1 > SHEET:
            self.x, self.y, self.row = 0, self.y + self.row + 1, 0
        if self.y + h > SHEET:
            self._new()
        self.sheets[-1].paste(rgba, (self.x, self.y))
        self.map[key] = {'s': len(self.sheets) - 1, 'x': self.x, 'y': self.y, 'w': img.width,
                         'h': img.height, 'hx': img.hotspot[0], 'hy': img.hotspot[1],
                         'ax': img.action[0], 'ay': img.action[1]}
        self.x += w + 1
        self.row = max(self.row, h)
        return key


def movement(b, start, end):
    """Movement record inside an active/counter block (see docs/FORMAT.md)."""
    m = b[start:end]
    if len(m) < 20:
        return {'type': 0}
    t = u16(m, 14)
    mv = {'type': t, 'player': u16(m, 12), 'moveAtStart': u16(m, 16), 'raw': m[20:].hex()}
    p = m[20:]
    if t == 4 and len(p) >= 14:      # bouncing ball
        mv.update(dirs=u32(p, 0), speed=u16(p, 4), randomizer=u16(p, 6), angles=u16(p, 8),
                  security=u16(p, 10), deceleration=u16(p, 12))
    elif t == 3 and len(p) >= 14:    # eight directions
        mv.update(dirs0=u32(p, 0), speed=u16(p, 4), accel=u16(p, 6), decel=u16(p, 8),
                  f10=u16(p, 10), speed2=u16(p, 10), dirs=u32(p, 12))
    elif t == 2 and len(p) >= 14:    # race car
        mv.update(dirs=u32(p, 0), speed=u16(p, 4), accel=u16(p, 6), decel=u16(p, 8),
                  rotation=u16(p, 10), f12=u16(p, 12), f14=u16(p, 14), f16=u16(p, 16))
    elif t == 5:                     # path: list of steps
        mv['path'] = p.hex()
        if len(p) >= 14:
            n = u16(p, 4)
            mv.update(loop=p[10], reposition=p[11], reverse=p[12], steps=[])
            for i in range(n):
                q = 14 + 14 * i
                if q + 14 > len(p):
                    break
                # speed, direction, dx, dy, (cos, sin,) length, pause
                sp, d, dx, dy, _c, _s, ln, pause = knp.struct.unpack_from('<BBhhhhHH', p, q)
                mv['steps'].append([sp, d, dx, dy, ln, pause])
    return mv


def animations(b, B, atlas, bank_imgs):
    anims = {}
    for a in range(16):
        ao = i16(b, B + 4 + 2 * a)
        if ao <= 0:
            continue
        A = B + ao
        dirs = {}
        for k in range(32):
            do = i16(b, A + 2 * k)
            if do <= 0:
                continue
            D = A + do
            n = u16(b, D + 6)
            frames = [u16(b, D + 8 + 2 * i) for i in range(n)]
            for h in frames:
                if h < len(bank_imgs) and bank_imgs[h] is not None:
                    atlas.add('b%d' % h, knp.Image(bank_imgs[h]))
            dirs[k] = {'minSpeed': b[D], 'maxSpeed': b[D + 1], 'repeat': u16(b, D + 2),
                       'backTo': u16(b, D + 4), 'frames': ['b%d' % h for h in frames]}
        anims[a] = dirs
    return anims


def text_block(b):
    # b: block starting with u16 size. Text data starts at +18 (u16 size, u16 ?, u16 n, offsets)
    t = 18
    n = u16(b, t + 4)
    paras = []
    for i in range(n):
        po = t + u16(b, t + 6 + 2 * i)
        # u16 record size, u16 font handle (.MTF), u32 COLORREF, u16 flags, text
        paras.append({'font': u16(b, po + 2), 'color': u32(b, po + 4), 'flags': u16(b, po + 8),
                      'text': knp._name(b[po + 10:])})
    return {'unk': u16(b, t + 2), 'paragraphs': paras}


def counter_block(b, atlas, bank_imgs):
    # a movement record (u16 size first) sits at +18, as in actives; counter data follows
    ms = 18 + u16(b, 18)
    c = {'value': struct_i32(b, ms + 2), 'min': struct_i32(b, ms + 6), 'max': struct_i32(b, ms + 10),
         'display': u16(b, ms + 16), 'raw': b[ms:].hex()}
    if c['display'] in (1, 4):   # digits 0-9 and minus, or one image per value
        n = u16(b, ms + 20)
        hs = [u16(b, ms + 22 + 2 * i) for i in range(n)]
        for h in hs:
            if bank_imgs[h] is not None:
                atlas.add('b%d' % h, knp.Image(bank_imgs[h]))
        c['frames'] = ['b%d' % h for h in hs]
    elif c['display'] == 2:
        c['bar'] = {'f18': u16(b, ms + 18), 'color': u32(b, ms + 20)}
    return c


def score_block(b, atlas, bank_imgs):
    # +10 and +12 point at two image records (u16 size, player, display, n, handles);
    # the second holds the digits actually drawn (the first held unrelated sprites in Mortuum)
    ms = u16(b, 12) if u16(b, 12) else 18
    n = u16(b, ms + 6)
    hs = [u16(b, ms + 8 + 2 * i) for i in range(n)]
    for h in hs:
        if bank_imgs[h] is not None:
            atlas.add('b%d' % h, knp.Image(bank_imgs[h]))
    return {'player': u16(b, ms + 2), 'display': u16(b, ms + 4), 'digits': ['b%d' % h for h in hs],
            'raw': b.hex()}


def struct_i32(b, o):
    return knp.struct.unpack_from('<i', b, o)[0]


def strip(o):
    """JSON-friendly copy."""
    if isinstance(o, bytes):
        return o.hex()
    if isinstance(o, dict):
        return {k: strip(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [strip(v) for v in o]
    return o


def main():
    src, out = sys.argv[1], sys.argv[2]
    base = [f[:-4] for f in os.listdir(src) if f.upper().endswith('.GAM')][0]
    P = lambda ext: os.path.join(src, base + ext)
    gam = open(P('.GAM'), 'rb').read()
    pal = knp.read_palette(gam)
    bank_imgs = knp.read_bank(P('.IMG'))
    atlas = Atlas(pal)
    os.makedirs(os.path.join(out, 'sounds'), exist_ok=True)

    sounds = {}
    for h, raw in enumerate(knp.read_bank(P('.SND'))):
        if raw is None:
            continue
        s = knp.Sound(raw)
        fn = 'sounds/%02d_%s.wav' % (h, s.name)
        open(os.path.join(out, fn), 'wb').write(s.wav())
        sounds[h] = {'name': s.name, 'file': fn}
    fonts = {}
    for h, raw in enumerate(knp.read_bank(P('.MTF'))):
        if raw is None:
            continue
        f = knp.Font(raw)
        fonts[h] = {'face': f.face, 'height': f.height, 'weight': f.weight, 'italic': f.italic}

    frames = []
    for fi, fr in enumerate(knp.frames(gam)):
        objs = []
        for d in fr['defs']:
            o = {k: d[k] for k in ('index', 'name', 'type', 'type_raw', 'color1', 'color2', 'fill',
                                   'w', 'h', 'flags40', 'class_id', 'obj_index', 'f44', 'f48',
                                   'f52', 'f54', 'f56')}
            o['obstacle'] = bool(d['type_raw'] & 0x100)
            if d['type'] == 'deleted':
                objs.append(o)
                continue
            b = d['block']
            if d['type'] in ('backdrop', 'quick_backdrop'):
                # The inline image is only the editor icon (at most 30x30); the picture
                # itself is the bank image at handle f54 (0xffff: none, a plain fill).
                h = d['f54']
                if h != 0xffff and h < len(bank_imgs) and bank_imgs[h] is not None:
                    img = knp.Image(bank_imgs[h])
                else:
                    img = knp.Image(d['image'])
                key = atlas.add('f%d_%d' % (fi, d['index']), img,
                                transparent=d['type'] == 'backdrop')
                # backdrops are placed by their top-left corner; the bank image's
                # hotspot is for sprites and does not apply here
                atlas.map[key]['hx'] = atlas.map[key]['hy'] = 0
                o['image'] = key
            elif d['type'] == 'active':
                B = u16(b, 6)
                o['movement'] = movement(b, 8, B)
                o['animations'] = animations(b, B, atlas, bank_imgs)
            elif d['type'] == 'text':
                o['text'] = text_block(b)
            elif d['type'] == 'counter':
                o['counter'] = counter_block(b, atlas, bank_imgs)
            elif d['type'] == 'score':
                o['score'] = score_block(b, atlas, bank_imgs)
            objs.append(o)
        groups, tail = knp.parse_events(fr['events_raw'])
        frames.append({'index': fi, 'name': fr['name'], 'number': fr['number'],
                       'width': fr['width'], 'height': fr['height'],
                       'objects': objs, 'instances': strip(fr['instances']),
                       'events': strip(groups)})

    for i, sh in enumerate(atlas.sheets):
        sh.save(os.path.join(out, 'atlas_%d.png' % i), optimize=True)
    game = {'name': knp._name(gam[6:0x56]), 'author': knp._name(gam[0x56:0xf6]),
            'width': u16(gam, 0xf8), 'height': u16(gam, 0xfa),
            'palette': pal, 'fonts': fonts, 'sounds': sounds, 'images': atlas.map,
            'sheets': len(atlas.sheets), 'frames': frames,
            # JumpToFrame(n) goes to frame frameHandles[n]; NextFrame goes to index + 1
            'frameHandles': [u16(gam, 0x566 + 2 * i) for i in range(len(frames))]}
    json.dump(game, open(os.path.join(out, 'game.json'), 'w'), separators=(',', ':'))
    print('%d frames, %d images on %d sheets, %d sounds' %
          (len(frames), len(atlas.map), len(atlas.sheets), len(sounds)))


main()
