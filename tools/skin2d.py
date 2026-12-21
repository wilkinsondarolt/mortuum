"""Draw the 2D remake's player as the skeleton king of our concept art: a crowned skull with one
pale eye and hair blowing in the wind, a fur mantle over a black, gold-hemmed cape, and sleeves
with gold cuffs holding the weapons.

usage: python3 tools/skin2d.py [web/data] [godot/art]

The original game draws the player in three parts at one spot: the body (32 directions, standing
and two walking frames), the weapon with the arms (32 directions, an animation per weapon) and the
skull on top (32 directions of four frames, and 16 of a two-frame golden glow). This draws a new
image for each of those, top-down like the originals, and writes them to one sheet with a map from
the original image's id to its new one. The remake draws the new ones; collisions still use the
originals, so the rules do not change. Each weapon is drawn as long as the original reaches.

Every image is drawn 8 times bigger from shapes turned to its direction, shrunk, snapped to a small
palette and outlined, so all 384 agree with each other.
"""
import json, math, os, sys
from PIL import Image, ImageDraw

data_dir = sys.argv[1] if len(sys.argv) > 1 else 'web/data'
out_dir = sys.argv[2] if len(sys.argv) > 2 else 'godot/art'
NAME = 'skull_king'
SS = 8                      # drawn this many times bigger, then shrunk
C = 90                      # the hotspot, in the middle of a 180-pixel canvas
LIGHT = (-0.6, -0.8)        # on the screen, from the top left; shading does not turn with the sprite

PALETTE = {
    'outline': '#0c0c10',
    'cape': '#3a3a48', 'cape_dark': '#272732', 'coat': '#3c3c48', 'coat_dark': '#2c2c36',
    'gold': '#e0b040', 'gold_dark': '#9a7020', 'gold_light': '#ffe8a0',
    'fur': '#ecEAE4', 'fur_dark': '#b4b0a8',
    'bone': '#e2dccb', 'bone_dark': '#a49c88', 'socket': '#000000', 'eye': '#fffbe8', 'eye_glow': '#a8d8ff',
    'hair': '#d8d6d0', 'hair_dark': '#9ca0a8',
    'steel': '#d0d4dc', 'steel_dark': '#808894', 'iron': '#6c7380', 'iron_dark': '#454a54',
    'wood': '#5c3e24', 'leather': '#2e241e', 'boot': '#141418',
    'glow': '#ffd040', 'glow_light': '#fff4b0', 'glow_dark': '#e07010',
}
PAL = {k: tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) for k, v in PALETTE.items()}


class Pen:
    """Draws shapes given in the sprite's own frame (u ahead, v to its left, in pixels) turned to
    the angle `a` on a canvas SS times bigger."""

    def __init__(self, a):
        self.c, self.s = math.cos(a), math.sin(a)
        self.layers = {}

    def layer(self, name):
        if name not in self.layers:
            self.layers[name] = Image.new('RGBA', (2 * C * SS, 2 * C * SS), (0, 0, 0, 0))
        return ImageDraw.Draw(self.layers[name])

    def pt(self, u, v):
        x = u * self.c - v * self.s
        y = u * self.s + v * self.c
        return ((C + x) * SS, (C - y) * SS)

    def poly(self, pts, col, layer='main'):
        self.layer(layer).polygon([self.pt(u, v) for u, v in pts], fill=PAL[col] + (255,))

    def ellipse(self, cu, cv, ru, rv, col, layer='main', n=28):
        self.poly([(cu + ru * math.cos(t), cv + rv * math.sin(t)) for t in (i * 2 * math.pi / n for i in range(n))], col, layer)

    def round(self, cu, cv, r, col, layer='main'):
        """A shaded ball: the dark side away from the light, which stays put on the screen."""
        self.ellipse(cu, cv, r, r, col + '_dark' if col + '_dark' in PAL else col, layer)
        lu, lv = self.light()
        self.ellipse(cu + lu * r * 0.25, cv + lv * r * 0.25, r * 0.85, r * 0.85, col, layer)

    def light(self):
        """The direction of the light in the sprite's frame."""
        x, y = LIGHT[0], -LIGHT[1]
        return (x * self.c + y * self.s, -x * self.s + y * self.c)

    def line(self, pts, width, col, layer='main'):
        d = self.layer(layer)
        q = [self.pt(u, v) for u, v in pts]
        d.line(q, fill=PAL[col] + (255,), width=max(1, round(width * SS)), joint='curve')
        r = width * SS / 2
        for x, y in (q[0], q[-1]):
            d.ellipse((x - r, y - r, x + r, y + r), fill=PAL[col] + (255,))


def finish(pen, outline='outline', glow=None):
    """Shrink each layer, snap it to the palette and outline the main one; hair goes under it
    without an outline, so the strands stay thin. Returns the image and its hotspot."""
    out = None
    for name in ['under', 'main']:
        if name not in pen.layers:
            continue
        im = pen.layers[name].resize((2 * C, 2 * C), Image.BOX)
        px = im.load()
        cols = list(PAL.values())
        for y in range(2 * C):
            for x in range(2 * C):
                r, g, b, a = px[x, y]
                if a < 110:
                    px[x, y] = (0, 0, 0, 0)
                    continue
                r, g, b = r * 255 // a, g * 255 // a, b * 255 // a      # undo the premultiplied edge
                px[x, y] = min(cols, key=lambda k: (k[0] - r) ** 2 + (k[1] - g) ** 2 + (k[2] - b) ** 2) + (255,)
        if name == 'main':
            im = outlined(im, PAL[outline])
        out = im if out is None else Image.alpha_composite(out, im)
    box = out.getbbox()
    return out.crop(box), (C - box[0], C - box[1])


def outlined(im, col):
    src = im.load()
    o = im.copy()
    dst = o.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            if src[x, y][3]:
                continue
            if any(0 <= x + dx < w and 0 <= y + dy < h and src[x + dx, y + dy][3] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                dst[x, y] = col + (255,)
    return o


# --- the parts ---

def body(a, step):
    """step: None standing, 0 or 1 the walking frames (which foot is ahead)."""
    p = Pen(a)
    sway = 0 if step is None else (2.0 if step == 0 else -2.0)
    if step is not None:                                   # boots step out from under the coat
        for side, ahead in ((1, step == 0), (-1, step == 1)):
            p.ellipse(9 if ahead else 2, 5 * side, 3.2, 2.2, 'boot')
    # the cape: from the shoulders back to a gold hem that swings as you walk
    hem = [(-14 - 2.5 * math.sin(i * 1.3) + (0.6 * sway * (i - 3) / 3 if i else 0), -14 + i * 28 / 6 + sway * 0.5) for i in range(7)]
    back = [(3, -16)] + hem + [(3, 16)]
    p.poly([(u - 1.6 if u < 0 else u, v * 1.1) for u, v in back], 'gold')
    p.poly([(u, v) for u, v in back], 'cape_dark')
    p.poly([(u + 1.2, v * 0.86) for u, v in back], 'cape')
    p.ellipse(5, 0, 7, 10, 'coat')                         # the coat over the chest
    p.ellipse(5, 0, 7, 3, 'coat_dark')
    p.ellipse(2.5, 0, 12.6, 15.2, 'cape_dark')              # the capelet, its gold hem showing behind
    p.line([(2.5 + 12.4 * math.cos(t), 15 * math.sin(t)) for t in (math.pi / 2 + i * math.pi / 10 for i in range(11))], 1.1, 'gold')
    # the fur: tufts round the shoulders, longest over them, shaded away from the light
    lu, lv = p.light()
    for shade, k, off in (('fur_dark', 1.0, 0.0), ('fur', 0.94, 0.9)):
        pts = []
        n = 30
        for i in range(n):
            t = i * 2 * math.pi / n
            shag = (math.sin(i * 12.9898) * 43758.5453) % 1.0           # fixed, but uneven
            r = (11.0 + 2.4 * shag if i % 2 else 9.6 + 0.8 * shag) + 1.8 * abs(math.sin(t)) * (i % 2)
            pts.append((2.5 + r * k * math.cos(t) * 0.92 + lu * off, r * k * math.sin(t) * 1.08 + lv * off))
        p.poly(pts, shade)
    p.ellipse(3, 0, 4.5, 4.5, 'cape_dark')                 # the neck, under the skull
    return finish(p)


def skull(a, frame, golden=False):
    """Seen from above and a little ahead, as the originals are, so the face shows: sockets, one
    pale eye, the nose and the teeth, with the crown on the back of the head and hair blown back
    and to the screen's right by a wind that does not turn with the skull."""
    p = Pen(a)
    cu = 2.0
    wind = (math.cos(-a), math.sin(-a))                    # the screen's right, in the sprite's frame
    for i, v0 in enumerate((-4.5, -2, 0.5, 3, 5)):
        pts = []
        for k in range(6):
            f = k / 5
            wave = math.sin(frame * math.pi / 2 + k * 1.1 + i * 1.7) * 1.3 * f
            pts.append((cu - 5 - 11 * f + wind[0] * 9 * f * f, v0 * (1 + 0.3 * f) + wind[1] * 9 * f * f + wave))
        p.line(pts, 1.1 if i % 2 else 1.4, 'glow' if golden else ('hair' if i % 2 else 'hair_dark'), 'under')
    bone = 'glow' if golden else 'bone'
    hole = 'glow_dark' if golden else 'socket'
    p.round(cu, 0, 8.0, bone)
    p.ellipse(cu + 7.2, 0, 1.8, 3.6, bone)                 # the jaw ahead of the face
    p.line([(cu + 7.6, -2.6), (cu + 7.6, 2.6)], 0.7, hole)  # the line of the teeth
    p.poly([(cu + 5.0, 0), (cu + 6.4, -0.9), (cu + 6.4, 0.9)], hole)   # the nose
    for side, lit in ((-1, True), (1, False)):             # the right socket holds the eye, which flickers
        p.ellipse(cu + 3.8, 3.1 * side, 2.4, 2.1, hole)
        if lit:
            p.ellipse(cu + 4.2, 3.1 * side, 1.35 if frame in (1, 2) else 1.05, 1.35 if frame in (1, 2) else 1.05, 'glow_light' if golden else 'eye')
    # the crown: a band round the back of the head, its points standing up, which from here is back
    gold, dark, light = ('glow_light', 'glow', 'glow_light') if golden else ('gold', 'gold_dark', 'gold_light')
    cc, ru, rv = cu - 1.2, 5.6, 7.4
    for i in range(9):
        t = math.pi / 2 + i * math.pi / 8                  # round the back, side to side
        bu, bv = cc + (ru + 0.8) * math.cos(t), (rv + 0.8) * math.sin(t)
        tall = 4.4 if i == 4 else (3.4 if i % 2 == 0 else 2.2)
        tip = (bu + 0.45 * tall * math.cos(t) - 0.7 * tall, bv + 0.45 * tall * math.sin(t))
        p.poly([(bu + 1.1 * math.sin(t), bv - 1.1 * math.cos(t)), tip, (bu - 1.1 * math.sin(t), bv + 1.1 * math.cos(t))], gold)
    band = [(cc + (ru + 1.2) * math.cos(t), (rv + 1.2) * math.sin(t)) for t in (math.pi / 2 + i * math.pi / 12 for i in range(13))]
    band += [(cc + (ru - 1.0) * math.cos(t), (rv - 1.0) * math.sin(t)) for t in (3 * math.pi / 2 - i * math.pi / 12 for i in range(13))]
    p.poly(band, gold)
    p.ellipse(cc - ru, 0, 0.9, 1.0, light)                 # a gem at the back
    return finish(p, 'glow_dark' if golden else 'outline')


def weapon(a, kind, reach):
    """The arms and what they hold, ahead along u to `reach` pixels."""
    p = Pen(a)
    for sh, hand in (((1, -10), (13, -1.2)), ((1, 10), (10, 1.2))):
        cuff = (sh[0] + (hand[0] - sh[0]) * 0.72, sh[1] + (hand[1] - sh[1]) * 0.72)
        p.line([sh, cuff], 4.4, 'coat')
        p.line([cuff, (cuff[0] + (hand[0] - cuff[0]) * 0.45, cuff[1] + (hand[1] - cuff[1]) * 0.45)], 4.8, 'gold')
    L = reach
    if kind == 'sword':                                    # a rapier
        p.line([(7.5, 0), (15, 0)], 2.4, 'leather')
        p.round(7.2, 0, 1.6, 'gold')
        p.line([(17, 0), (L - 4, 0)], 2.3, 'steel')
        p.poly([(L - 4.5, -1.15), (L + 0.5, 0), (L - 4.5, 1.15)], 'steel')
        p.line([(16.5, -6.5), (16.5, 6.5)], 1.3, 'steel_dark')
        for s in (-1, 1):
            p.round(16.5, 6.5 * s, 1.2, 'steel')
        p.ellipse(16.2, 0, 2.6, 3.4, 'steel_dark')         # the cup
        p.ellipse(16.6, 0, 1.8, 2.5, 'steel')
    elif kind == 'mace':
        p.line([(7, 0), (L - 9, 0)], 2.4, 'wood')
        p.line([(L - 15, 0), (L - 13.5, 0)], 2.8, 'gold')
        for i in range(8):
            t = i * math.pi / 4
            p.poly([(L - 5.5 + 4.4 * math.cos(t - 0.35), 4.4 * math.sin(t - 0.35)), (L - 5.5 + 7.6 * math.cos(t), 7.6 * math.sin(t)),
                    (L - 5.5 + 4.4 * math.cos(t + 0.35), 4.4 * math.sin(t + 0.35))], 'iron_dark')
        p.round(L - 5.5, 0, 5.3, 'iron')
        p.round(L - 5.5, 0, 1.4, 'gold')
    elif kind == 'axe':
        p.line([(7, 0), (L, 0)], 2.6, 'wood')
        for s in (-1, 1):                                  # two bits, curved
            p.poly([(L - 12, 1.2 * s), (L - 15, 10.5 * s), (L - 8.5, 8.5 * s), (L - 3, 11 * s), (L - 5, 1.2 * s)], 'steel_dark')
            p.poly([(L - 11.5, 2 * s), (L - 13.5, 9.2 * s), (L - 8.5, 7.6 * s), (L - 4.5, 9.4 * s), (L - 6, 2 * s)], 'steel')
        p.round(L - 8.5, 0, 1.5, 'gold')
    else:                                                  # the war hammer
        p.line([(7, 0), (L - 7, 0)], 3.0, 'wood')
        p.poly([(L - 11, -8), (L, -8), (L, 8), (L - 11, 8)], 'iron_dark')
        p.poly([(L - 10, -7), (L - 1, -7), (L - 1, 7), (L - 10, 7)], 'iron')
        for v in (-5, 5):
            p.line([(L - 11, v), (L, v)], 1.4, 'gold')
    return finish(p)


# --- the sheet ---

def main():
    game = json.load(open(os.path.join(data_dir, 'game.json')))
    sheets = [Image.open(os.path.join(data_dir, f'atlas_{i}.png')).convert('RGBA') for i in range(int(game['sheets']))]
    frame = next(f for f in game['frames'] if any(o and o['name'] == 'skull' for o in f['objects']))
    objs = {o['name']: o for o in frame['objects'] if o}

    def reach(anim):
        """How far ahead of its hotspot the original weapon goes, facing right."""
        im = game['images'][objs['sword']['animations'][anim]['0']['frames'][0]]
        crop = sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h']))
        return max(x - im['hx'] for y in range(im['h']) for x in range(im['w']) if crop.getpixel((x, y))[3])

    drawn = {}                                             # original id -> (image, hotspot)
    def put(id, made):
        if id in drawn:
            raise SystemExit(f'{id} is drawn twice')
        drawn[id] = made

    for anim, dirs in objs['body']['animations'].items():
        for d, e in dirs.items():
            for i, id in enumerate(e['frames']):
                put(id, body(int(d) * math.pi / 16, None if anim == '0' else i % 2))
    for anim, kind in (('0', 'sword'), ('12', 'mace'), ('13', 'axe'), ('14', 'hammer')):
        r = reach(anim)
        print(f'{kind}: {r} pixels')
        for d, e in objs['sword']['animations'][anim].items():
            for id in e['frames']:
                put(id, weapon(int(d) * math.pi / 16, kind, r))
    for anim, dirs in objs['skull']['animations'].items():
        for d, e in dirs.items():
            for i, id in enumerate(e['frames']):
                put(id, skull(int(d) * math.pi / 16, i % 4, golden=anim == '12'))

    # shelves, tallest first, on a sheet 1024 wide
    order = sorted(drawn, key=lambda k: (-drawn[k][0].height, k))
    x = y = row = 0
    at = {}
    for id in order:
        im = drawn[id][0]
        if x + im.width > 1024:
            x, y, row = 0, y + row + 1, 0
        at[id] = (x, y)
        x += im.width + 1
        row = max(row, im.height)
    sheet = Image.new('RGBA', (1024, y + row), (0, 0, 0, 0))
    spr = {}
    for id in sorted(drawn):
        im, (hx, hy) = drawn[id]
        sheet.paste(im, at[id])
        spr[id] = [at[id][0], at[id][1], im.width, im.height, hx, hy]
    os.makedirs(out_dir, exist_ok=True)
    sheet.save(os.path.join(out_dir, NAME + '.png'), optimize=True)
    with open(os.path.join(out_dir, NAME + '.json'), 'w') as f:
        json.dump({'about': 'drawn by tools/skin2d.py; [x, y, w, h, hotspot x, hotspot y] by the original image id', 'sprites': spr}, f, separators=(',', ':'))
    print(f'{len(spr)} images on a {sheet.width}x{sheet.height} sheet in {out_dir}')


if __name__ == '__main__':
    main()
