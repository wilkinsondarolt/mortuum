"""Draw the 2D remake's sprites in the look of the skeleton king of our concept art: a crowned skull with one
pale eye and hair blowing in the wind, a fur mantle over a black, gold-hemmed cape, and sleeves
with gold cuffs holding the weapons.

usage: python3 tools/skin2d.py [web/data] [godot/art]

The original game draws the player in three parts at one spot: the body (32 directions, standing
and two walking frames), the weapon with the arms (32 directions, an animation per weapon) and the
skull on top (32 directions of four frames, and 16 of a two-frame golden glow). This draws a new
image for each of those, top-down like the originals, and writes them to one sheet with a map from
the original image's id to its new one. The remake draws the new ones; collisions still use the
originals, so the rules do not change. Each weapon is drawn as long as the original reaches.

It redraws the enemies as a winter army, each army in the colour the original gave it, so a
level's troops can still be told apart: spearmen in fur hats, kettle hats and great helms;
hooded crossbowmen; robed magicians with a staff; the angel in gold on white wings; and the
crossbow bolts. Every frame of theirs is drawn, as far ahead as the original's reaches, and the
last level's crossbowmen still come dressed as magicians.

And it redraws the spells: the king's own in pale soul-light ringed with gold (the Dragon's
fire, the Lightning bolt, the Gate's pentagram and the flash of casting), blasts in gold fire with
a ring of snow round them, and the magicians' bolts, crystals and teleport discs in the colour of
each army's magic.

The pickups too: a freed soul is a wisp of soul-light with a hollow-eyed face over its shadow,
and a potion a gold-edged flask whose colour tells what it gives, blood-red might, soul-blue the
shield or gold the hammer, by the same frames that decide it in the rules.

The doors keep the shape of the original's slots in the walls but become iron portcullises between
gold rails, soul-light shimmering behind the bars and blazing white as they open; what comes out is
a swirl of soul-mist and snow, dimming as it takes shape.

So are the sparks of swords meeting and of the title's pointer, blood and gore, the summoning
rings, the title's pointer, glints, emblem and Gate, and the game-over screen's snowflakes,
mist and numbers. Only the original's invisible helpers keep their images.

It redraws the HUD's icons too, in the same style, each frame meaning what the original's did:
the souls' pentagram filling with pale light, the cracking skull of the life meter, the flexing arm
of might, the shield, the spells and the hourglass; and the title screen's corner skulls, which are
the player's skull. Frames the original leaves all but empty stay the original's.

Every image is drawn 8 times bigger from shapes turned to its direction, shrunk, snapped to a small
palette and outlined, so they all agree with each other.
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
    'soul': '#9cc8f0', 'soul_light': '#e4f4ff', 'soul_dark': '#4a6a9c', 'sand': '#ece6d6',
    'red': '#d02830', 'red_dark': '#5a0c14',
}
# the enemies' own colours: each army's cloth, dark or bright enough to stand off the teal floors,
# with a few bright ones for magic
FOE_PALETTE = {
    'rust': '#8a5430', 'rust_dark': '#56341e', 'moss': '#6e8060', 'moss_dark': '#46543e',
    'plate': '#b4bcc8', 'plate_dark': '#6c7480', 'crimson': '#8c2632', 'crimson_dark': '#56141e',
    'slate': '#6a707c', 'slate_dark': '#454a54', 'blue': '#2a3c72', 'blue_dark': '#18224a',
    'robe': '#cdd2da', 'robe_dark': '#8d94a2', 'ember': '#b84a28', 'ember_dark': '#702818',
    'night': '#26242e', 'night_dark': '#141218', 'violet': '#b45ae6', 'violet_light': '#f2c4ff',
    'violet_dark': '#5c2484', 'skin': '#d6ad98', 'skin_dark': '#9a6e5e', 'snow': '#f4f8ff',
}
PAL = {k: tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) for k, v in (PALETTE | FOE_PALETTE).items()}
BASE = [PAL[k] for k in PALETTE]                           # what the player and the HUD snap to


class Pen:
    """Draws shapes given in the sprite's own frame (u ahead, v to its left, in pixels) turned to
    the angle `a` on a canvas SS times bigger."""

    def __init__(self, a, k=1.0, own=False):
        self.c, self.s = math.cos(a) * k, math.sin(a) * k      # k: how big
        self.k = k
        self.own = own                                     # snap only to the colours it was drawn in
        self.used = set()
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
        self.used.add(col)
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
        return ((x * self.c + y * self.s) / self.k, (-x * self.s + y * self.c) / self.k)

    def line(self, pts, width, col, layer='main'):
        self.used.add(col)
        d = self.layer(layer)
        q = [self.pt(u, v) for u, v in pts]
        d.line(q, fill=PAL[col] + (255,), width=max(1, round(width * self.k * SS)), joint='curve')
        r = width * self.k * SS / 2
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
        cols = [PAL[c] for c in pen.used] if pen.own else BASE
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


# --- the HUD and the title ---

class Icon(Pen):
    """Draws unturned, in the original image's own pixels (x right, y down), so the hotspot stays
    where the original's was."""

    def __init__(self, hx, hy, own=False):
        super().__init__(0, own=own)
        self.hx, self.hy = hx, hy

    def pt(self, x, y):
        return ((C + x - self.hx) * SS, (C + y - self.hy) * SS)

    def light(self):
        return LIGHT

    def star(self, cx, cy, r, width, col, layer='main'):
        p = [(cx + r * math.sin(k * 2 * math.pi / 5), cy - r * math.cos(k * 2 * math.pi / 5)) for k in range(5)]
        for k in range(5):
            self.line([p[k], p[(k + 2) % 5]], width, col, layer)

    def segment(self, cx, cy, r, level, col, layer='main'):
        """The part of a disc below the height `level`."""
        self.poly([(cx + r * math.cos(t), max(level, cy + r * math.sin(t))) for t in (i * 2 * math.pi / 40 for i in range(40))], col, layer)


def pentagram(im, i):
    """The souls: a gold-rimmed disc that fills with pale soul-light; full, it blazes gold."""
    p = Icon(im['hx'], im['hy'])
    cx, cy, r = im['w'] / 2 - 0.35, im['h'] / 2 - 0.35, min(im['w'], im['h']) / 2 + 4.0     # over the ring the HUD has behind it
    full = i == 12
    p.ellipse(cx, cy, r, r, 'gold_dark')
    p.ellipse(cx, cy, r - 3.5, r - 3.5, 'glow' if full else 'cape_dark')
    if not full and i:
        p.segment(cx, cy, r - 3.5, cy + (r - 3.5) * (1 - 2 * i / 11), 'soul_dark')
        p.segment(cx, cy, r - 3.5, cy + (r - 3.5) * (1 - 2 * i / 11) + 2.2, 'soul')
    p.star(cx, cy + 0.8, r - 5, 1.6, 'glow_light' if full else ('gold_light' if i > 8 else 'gold'))
    return finish(p, 'glow_dark' if full else 'outline')


def lifemeter(im, i):
    """The skull's state, as the original's: whole, then cracking, the eye going out, the crown
    knocked askew."""
    p = Icon(im['hx'], im['hy'])
    cx, w, h = im['w'] / 2, im['w'], im['h']
    top, mid = 9, 22
    gold, dark = 'gold', 'gold_dark'
    # the crown, tipping as it breaks
    tilt = (0, 0, 0.08, 0.16, 0.35)[i]
    def crown(x, y):
        return (cx + (x - cx) * math.cos(tilt) - (y - top) * math.sin(tilt) + 3 * tilt, top + (x - cx) * math.sin(tilt) + (y - top) * math.cos(tilt))
    pts = [crown(x, y) for x, y in [(cx - 12, top + 4), (cx - 13, top - 5), (cx - 8, top - 1), (cx - 4, top - 8), (cx, top - 2),
                                    (cx + 4, top - 8), (cx + 8, top - 1), (cx + 13, top - 5), (cx + 12, top + 4)]]
    p.poly([(x, y + 1) for x, y in pts], dark)
    p.poly(pts, gold)
    p.ellipse(*crown(cx, top - 1), 1.3, 1.3, 'gold_light')
    # the skull, face on
    p.ellipse(cx, mid, 14, 15, 'bone_dark')
    p.ellipse(cx - 1, mid - 1, 13, 14, 'bone')
    p.poly([(cx - 9, mid + 8), (cx + 9, mid + 8), (cx + 7, h - 3), (cx - 7, h - 3)], 'bone')   # the jaw
    for x in range(-6, 7, 3):
        p.line([(cx + x, mid + 10), (cx + x, h - 5)], 0.8, 'socket')
    p.line([(cx - 8, mid + 13), (cx + 8, mid + 13)], 0.8, 'socket')
    p.poly([(cx, mid + 3), (cx - 2.2, mid + 7.5), (cx + 2.2, mid + 7.5)], 'socket')              # the nose
    for side in (-1, 1):
        p.ellipse(cx + 5.5 * side, mid - 1, 4.4, 4.0, 'socket')
    if i < 3:                                              # the pale eye, dimming, then out
        p.ellipse(cx - 5.5, mid - 1, 1.9 - 0.4 * i, 1.9 - 0.4 * i, 'eye')
    # cracks, more each step
    cracks = [[(cx + 2, mid - 14), (cx + 4, mid - 8), (cx + 2, mid - 5)],
              [(cx - 12, mid - 3), (cx - 9, mid - 1), (cx - 10, mid + 4)],
              [(cx + 13, mid + 1), (cx + 9, mid - 1), (cx + 10, mid - 6), (cx + 7, mid - 9)],
              [(cx - 3, mid - 14), (cx - 2, mid - 9), (cx - 5, mid - 6)]]
    for c in cracks[:i]:
        p.line(c, 0.9, 'socket')
    if i >= 3:                                             # a piece gone
        p.poly([(cx + 7, mid - 13), (cx + 13, mid - 8), (cx + 9, mid - 6)], 'socket')
    if i >= 4:
        p.poly([(cx - 13, mid + 3), (cx - 8, mid + 6), (cx - 12, mid + 9)], 'socket')
    return finish(p)


def might(im, i, n):
    """A sleeved arm flexing, thicker as the might grows; at the top, veined and edged in gold. The
    sleeve is lighter than the coat, to show on the HUD's black."""
    p = Icon(im['hx'], im['hy'])
    x0, y0, x1, y1 = im['box']
    k = min(x1 - x0, y1 - y0) / 40
    def at(x, y): return (x0 + x * k, y1 - y * k)          # drawn in a 40-pixel square, y up
    top = i == n - 1
    g = 0.7 + 0.3 * i / max(1, n - 1)                       # how thick
    p.line([at(4, 9), at(25, 9)], 10 * g * k, 'iron')       # the upper arm, level
    p.ellipse(*at(15, 12 + 3 * g), 9 * k, (5 + 5 * g) * k, 'iron')     # the biceps
    p.ellipse(*at(14, 14 + 3 * g), 5 * k, (2 + 3 * g) * k, 'steel_dark')     # its light
    p.round(*at(26, 10), 5.5 * g * k, 'iron')               # the elbow
    p.line([at(27, 12), at(31, 27)], 8 * g * k, 'iron')     # the forearm, up
    p.line([at(30.5, 26), at(31.5, 30)], 9.5 * g * k, 'glow_light' if top else 'gold')   # the cuff
    p.round(*at(32, 34.5), 5.2 * k, 'bone')                 # the fist
    for d in (-2.2, 0, 2.2):
        p.line([at(30 + d, 37), at(31 + d, 38.5)], 0.9 * k, 'bone_dark')
    if top:                                                 # veins of gold
        p.line([at(6, 10), at(11, 14), at(17, 13), at(22, 17)], 1.0 * k, 'gold')
        p.line([at(26, 12), at(29, 19), at(28, 24)], 1.0 * k, 'gold')
    return finish(p, 'glow_dark' if top else 'outline')


def shield(im, i):
    """A heater shield, black with a gold rim and a crown on it, as big as the original's."""
    p = Icon(im['hx'], im['hy'])
    x0, y0, x1, y1 = im['box']
    cx, w, h = (x0 + x1) / 2, x1 - x0, y1 - y0
    def shape(m):
        return [(x0 + m, y0 + m), (x1 - m, y0 + m), (x1 - m, y0 + h * 0.45), (cx, y1 - m * 1.3), (x0 + m, y0 + h * 0.45)]
    p.poly(shape(0), 'gold_dark')
    p.poly(shape(1.2), 'gold')
    rim = max(2.4, w * 0.11)
    p.poly(shape(rim), 'cape')
    p.poly([(x, y) for x, y in shape(rim)][:3] + [(cx, y0 + h * 0.62)], 'cape_dark')
    if w > 14:                                             # the crown on it
        s = w / 40
        cy = y0 + h * 0.38
        p.poly([(cx - 9 * s, cy + 4 * s), (cx - 10 * s, cy - 5 * s), (cx - 5 * s, cy - 1 * s), (cx, cy - 8 * s),
                (cx + 5 * s, cy - 1 * s), (cx + 10 * s, cy - 5 * s), (cx + 9 * s, cy + 4 * s)], 'gold')
    return finish(p)


def spell_ready(im, i):
    """Whether there are souls enough for the spell: a dim star, or a lit disc."""
    p = Icon(im['hx'], im['hy'])
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) / 2 - 1.5
    if i == 0:
        p.star(cx, cy + 1, r - 1, 2.0, 'iron_dark')
    else:
        p.ellipse(cx, cy, r, r, 'gold_dark')
        p.ellipse(cx, cy, r - 1.8, r - 1.8, 'soul')
        p.ellipse(cx + 1, cy + 1, r - 4, r - 4, 'soul_light')
        p.star(cx, cy + 0.8, r - 3, 1.5, 'gold')
    return finish(p)


def spell(im, i):
    """The chosen spell: the Dragon, Lightning, Apocalypse or the Gate, in soul-light and gold."""
    p = Icon(im['hx'], im['hy'])
    x0, y0, x1, y1 = im['box']
    cx, cy, w, h = (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0
    if i == 0:                                             # a dragon's head breathing pale fire, facing left
        k = min(w / 47, h / 40)
        def at(x, y): return (x0 + x * k, y0 + y * k)
        p.poly([at(16, 30), at(4, 22), at(2, 32), at(14, 38)], 'soul')
        p.poly([at(12, 31), at(5, 27), at(6, 34)], 'soul_light')
        p.poly([at(46, 40), at(40, 16), at(30, 10), at(20, 14), at(14, 22), at(16, 30), at(24, 28), at(32, 40)], 'iron')
        p.poly([at(30, 11), at(38, 1), at(36, 13)], 'gold')                    # horns
        p.poly([at(24, 12), at(26, 2), at(29, 12)], 'gold')
        p.poly([at(14, 22), at(24, 24), at(16, 30)], 'iron_dark')              # the jaw open
        p.ellipse(*at(27, 18), 2.0 * k, 1.6 * k, 'glow_light')
    elif i == 1:                                           # lightning
        k = h / 28
        pts = [(cx + 3 * k, y0), (cx - 8 * k, cy + 2 * k), (cx - 1 * k, cy + 2 * k), (cx - 5 * k, y1), (cx + 9 * k, cy - 3 * k), (cx + 2 * k, cy - 3 * k), (cx + 8 * k, y0)]
        p.poly(pts, 'gold')
        p.poly([(x + (cx - x) * 0.25, y + (cy - y) * 0.12) for x, y in pts], 'soul_light')
    elif i == 2:                                           # Apocalypse: a burst
        for col, k in (('glow_dark', 1.0), ('glow', 0.72), ('glow_light', 0.4)):
            pts = []
            for j in range(16):
                t = j * math.pi / 8
                r = (1.0 if j % 2 == 0 else 0.55) * k
                pts.append((cx + r * w / 2 * math.cos(t), cy + r * h / 2 * math.sin(t)))
            p.poly(pts, col)
    else:                                                  # the Gate: a dark ring round soul-light
        r = min(w, h) / 2 - 1
        p.ellipse(cx, cy, r, r, 'gold_dark')
        p.ellipse(cx, cy, r - 2, r - 2, 'gold')
        p.ellipse(cx, cy, r - 4.5, r - 4.5, 'soul_dark')
        p.ellipse(cx + 1, cy + 1, r - 8, r - 8, 'soul')
        p.ellipse(cx + 2, cy + 2, r - 12, r - 12, 'soul_light')
    return finish(p)


def hourglass(im, i):
    """Time in the level: sand running down a gold-framed glass, the frame reddening at the end."""
    p = Icon(im['hx'], im['hy'])
    x0, y0, x1, y1 = im['box']
    cx, w, h = (x0 + x1) / 2, x1 - x0, y1 - y0
    frame = 'gold' if i < 6 else ('glow_dark' if i < 10 else 'red')
    for y in (y0 + 3, y1 - 3):                             # the plates
        p.poly([(x0 + 1, y - 3), (x1 - 1, y - 3), (x1 - 1, y + 3), (x0 + 1, y + 3)], frame)
    for x in (x0 + 5, x1 - 5):                             # the posts
        p.line([(x, y0 + 5), (x, y1 - 5)], 2.6, 'wood')
    neck = (y0 + y1) / 2
    gw = w / 2 - 9
    glass = [(cx - gw, y0 + 7), (cx + gw, y0 + 7), (cx + 2, neck), (cx + gw, y1 - 7), (cx - gw, y1 - 7), (cx - 2, neck)]
    p.poly(glass, 'iron_dark')
    run = (i - 1) / 10 if i else 0                         # how much has run through
    if run < 1:                                            # the sand left on top, a cone down to the neck
        lvl = y0 + 7 + (neck - y0 - 7) * run
        half = gw * (neck - lvl) / (neck - y0 - 7)
        p.poly([(cx - half, lvl), (cx + half, lvl), (cx + 1.2, neck), (cx - 1.2, neck)], 'sand')
        p.line([(cx, neck), (cx, y1 - 8)], 0.9, 'sand')
    if run > 0:                                            # the heap below
        top = y1 - 7 - (neck - y0 - 7) * 0.8 * run
        p.poly([(cx - gw, y1 - 7), (cx + gw, y1 - 7), (cx + gw * 0.5, top + 3), (cx, top), (cx - gw * 0.5, top + 3)], 'sand')
    return finish(p, 'red_dark' if i >= 10 else 'outline')


# --- the enemies ---
#
# The king's foes are a winter army: soldiers in hoods and helms with snow on their shoulders,
# magicians in long robes, and a gold-armoured angel on white wings. Each army keeps the colour
# the original gave it, darkened and cooled, so a level's troops can still be told apart.

SPEAR_LOOK = [('rust', 'cap'), ('moss', 'kettle'), ('plate', 'helm')]
BOW_LOOK = ['crimson', 'slate', 'blue']
MAGE_LOOK = [('robe', 'soul', 1.0), ('ember', 'glow', 1.0), ('night', 'violet', 1.25)]


def _hash(*k):
    return (math.sin(sum(x * (12.9898 + 7.233 * i) for i, x in enumerate(k))) * 43758.5453) % 1.0


def _blood(p, seed, r=10):
    """Wounds: red spatter over the figure, different in each frame."""
    for i in range(14):
        t, d = _hash(seed, i, 1) * 2 * math.pi, r * math.sqrt(_hash(seed, i, 2))
        s = 0.7 + 0.9 * _hash(seed, i, 3)
        p.ellipse(-2 + d * math.cos(t), d * math.sin(t), s, s, 'red' if i % 3 else 'red_dark')


def _soldier(p, cloth, step, swing=0.0):
    """A body seen from above, as the originals are: broad across the shoulders, narrow front to
    back, with boots stepping out ahead and a short cape behind. Returns where the shoulders are."""
    dark = cloth + '_dark'
    if step is not None:
        for side, ahead in ((1, step == 0), (-1, step == 1)):
            p.ellipse(5.5 if ahead else -1, 5 * side, 3.0, 2.2, 'boot')
    p.poly([(1, -12.5), (-5 + swing, -13), (-7.5, -7), (-8.5, 0), (-7.5, 7), (-5 - swing, 13), (1, 12.5)], dark)
    p.ellipse(-0.5, 0, 5.2, 12.2, cloth)
    p.ellipse(-2.5, 0, 2.6, 9.5, dark)
    return (-0.5, -10.5), (-0.5, 10.5)


def _ruff(p, r=7.6):
    """A ring of white fur round the neck, as the king's mantle has."""
    pts = []
    for i in range(22):
        t = i * 2 * math.pi / 22
        rr = r + (1.0 if i % 2 else 0.0) * (0.6 + 0.6 * _hash(i, r))
        pts.append((-0.8 + rr * math.cos(t) * 0.8, rr * math.sin(t)))
    p.poly(pts, 'fur_dark')
    p.poly([(u * 0.92 + 0.2, v * 0.92) for u, v in pts], 'fur')


def _arm(p, shoulder, hand, cloth, glove='leather'):
    p.line([shoulder, hand], 4.0, cloth)
    p.round(hand[0], hand[1], 1.9, glove)


def spearman(a, look, anim, frame, reach, wounded=False):
    """Walking with the spear held point-first at his right side; attacking, a thrust with both
    hands, as far as the original's reaches."""
    cloth, helm = SPEAR_LOOK[look]
    p = Pen(a, own=True)
    walk = anim == '1'
    step = (0, None, 1, None)[frame % 4] if walk else None
    rs, ls = _soldier(p, cloth, step, (1.5, 0, -1.5, 0)[frame % 4] if walk else 0)
    if anim == '12':                                       # the thrust: tip ahead, shaft across the body
        tip, tail = (reach, -2.0), (reach - 30, -10.0)
    else:
        tip, tail = (reach, -9.0), (reach - 25, -9.0)
    def on(f): return (tail[0] + (tip[0] - tail[0]) * f, tail[1] + (tip[1] - tail[1]) * f)
    p.line([tail, on(0.8)], 1.7, 'wood')
    p.poly([on(0.78), (tip[0] - 2.5, tip[1] - 1.9), tip, (tip[0] - 2.5, tip[1] + 1.9)], 'steel')
    if helm == 'helm':
        p.line([on(0.76), on(0.79)], 2.3, 'gold')
    _arm(p, rs, on(0.45), cloth)
    if anim == '12':
        _arm(p, ls, on(0.25), cloth)
    else:
        _arm(p, ls, (2 + (2.5, 0, -2.5, 0)[frame % 4], 11.5), cloth)
    if helm == 'cap':                                      # a fur hat over a white ruff
        p.ellipse(0, 0, 5.4, 5.4, 'fur_dark')
        p.round(0.4, 0, 4.4, 'rust_dark')
    elif helm == 'kettle':                                 # an iron kettle hat, wide brimmed
        p.ellipse(0, 0, 7.4, 7.4, 'iron_dark')
        p.round(0, 0, 4.8, 'iron')
    else:                                                  # a steel great helm with a red crest
        p.round(0, 0, 6.0, 'steel')
        p.line([(4.6, -2.6), (4.6, 2.6)], 0.9, 'outline')  # the eye slit
        p.line([(-7.5, 0), (2.5, 0)], 2.4, 'red')
        p.line([(-6.5, 0), (1.5, 0)], 0.9, 'red_dark')
    if wounded:
        _blood(p, frame + 3 * look, 11)
    return finish(p)


def crossbowman(a, look, anim, frame, reach, wounded=False):
    """A hooded archer holding his crossbow out ahead. Shooting: spanning it, laying the bolt,
    aiming, and the string loosed."""
    cloth = BOW_LOOK[look]
    p = Pen(a, own=True)
    walk = anim == '1'
    _soldier(p, cloth, (0, 1)[frame % 2] if walk else None, (1.2, -1.2)[frame % 2] if walk else 0)
    stage = frame if anim == '12' else 2                   # 0 spanning, 1 laid, 2 aimed, 3 loosed
    front = reach - 1.5
    bow = front - 3                                        # where the prod crosses the stock
    p.line([(1, 0), (front, 0)], 2.6, 'wood')              # the stock
    ends = [(bow - 4.0, -9), (bow - 4.0, 9)]
    nut = bow - 9 if stage in (1, 2) else bow - 4.2
    if stage == 0:
        nut = bow - 6
    p.line([ends[0], (nut, 0), ends[1]], 0.6, 'bone')     # the string
    p.line([ends[0], (bow - 1.6, -5), (bow, 0), (bow - 1.6, 5), ends[1]], 1.6, 'steel_dark' if look != 2 else 'gold')
    if stage in (1, 2):                                    # the bolt, laid on the stock
        p.line([(nut, 0), (front + 1, 0)], 0.9, 'wood')
        p.poly([(front + 0.5, -1.1), (front + 3, 0), (front + 0.5, 1.1)], 'steel')
    _arm(p, (-1, -10.5), (nut - 1 if stage else bow - 5, -2.2), cloth)
    _arm(p, (-1, 10.5), (bow - 2.5, 2.4), cloth)
                                                           # the hood, peaked at the back
    p.poly([(-4, -3.4), (-9, 0), (-4, 3.4)], cloth + '_dark')
    p.round(-0.5, 0, 5.4, cloth)
    p.ellipse(4.0, 0, 1.5, 2.8, 'skin_dark')               # the face under its edge
    if wounded:
        _blood(p, frame + 5 * look + 1, 11)
    return finish(p)


def magician(a, look, anim, frame, reach, wounded=False):
    """A hooded magician in a long robe, a staff with a glowing stone at his right; casting, his
    hands go up ahead of him in a burst of sparks."""
    cloth, magic, k = MAGE_LOOK[look]
    light = {'soul': 'soul_light', 'glow': 'glow_light', 'violet': 'violet_light'}[magic]
    trim = {'robe': 'soul_dark', 'ember': 'gold', 'night': 'violet_dark'}[cloth]
    p = Pen(a, k, own=True)
    reach /= k
    sway = math.sin(frame * 2.1) * 1.4
    p.poly([(2, -14.5), (-6 + sway, -15), (-11, -9), (-12.5, 0), (-11, 9), (-6 - sway, 15), (2, 14.5)], trim)
    p.poly([(1.5, -13.6), (-5.6 + sway, -14), (-10.2, -8.4), (-11.5, 0), (-10.2, 8.4), (-5.6 - sway, 14), (1.5, 13.6)], cloth + '_dark')
    p.ellipse(-1.5, 0, 6.5, 13, cloth)                     # the robe, long and wide in the sleeves
    p.ellipse(-4.5, 0, 3, 10, cloth + '_dark')
    casting = anim == '12'
    staff = (reach - 2, -10.5) if not casting else (reach - 6, -11)
    p.line([(-12, -10.5), staff], 1.5, 'wood')
    p.round(staff[0] + 1, staff[1], 2.1, magic)
    if casting:
        hands = [(reach - 5, -4), (reach - 5, 4)]
        for i, (hu, hv) in enumerate(hands):
            p.line([(-1, 9.5 * (1 if hv > 0 else -1)), (hu, hv)], 4.2, cloth)
        burst = (reach - 1, 0)
        for j in range(9):                                 # sparks, turning frame to frame
            t = j * 2 * math.pi / 9 + frame * 0.6
            r0, r1 = 2.5, 5.5 + 2.5 * _hash(frame, j)
            p.line([(burst[0] + r0 * math.cos(t), r0 * math.sin(t)), (burst[0] + r1 * math.cos(t), r1 * math.sin(t))], 0.9, magic)
        p.ellipse(*burst, 2.6, 2.6, light)
        for hu, hv in hands:
            p.round(hu, hv, 1.8, 'skin')
    else:
        p.line([(-1, -9.5), (staff[0] - 8, -10)], 4.2, cloth)
        p.round(staff[0] - 8, -10, 1.8, 'skin')
        p.line([(-1, 9.5), (3 + sway, 8.5)], 4.2, cloth)
    p.round(0, 0, 6.4, cloth)                              # the hood, a deep cowl peaked behind
    p.poly([(-4, -3.6), (-11, 0), (-4, 3.6)], cloth + '_dark')
    p.ellipse(4.0, 0, 1.9, 3.0, 'outline')                 # the dark of the cowl, two eyes in it
    for side in (-1, 1):
        p.ellipse(4.6, 1.2 * side, 0.6, 0.6, light)
    if wounded:
        _blood(p, frame + 7 * look + 2, 11)
    return finish(p)


def angel(a, frame):
    """Gold armour and a halo on white wings, flying head first: the wings out, swept back, then
    reaching forward."""
    p = Pen(a, own=True)
    wing = [((-6, 24), (-15, 21), (-9, 4)), ((-24, 11), (-26, 5), (-10, 3.5)), ((12, 22), (1, 25), (-8, 4))][frame % 3]
    for side in (-1, 1):
        tip, back, root = [(u, v * side) for u, v in wing]
        lead = (-3, 3.5 * side)
        p.poly([lead, tip, back, root], 'fur_dark')
        p.poly([lead, (tip[0] * 0.95 + 0.4, tip[1] * 0.95), (back[0] * 0.9, back[1] * 0.9), root], 'fur')
        for f in (0.35, 0.6, 0.85):                        # feathers along the trailing edge
            q = (tip[0] + (back[0] - tip[0]) * f, tip[1] + (back[1] - tip[1]) * f)
            r = (root[0] + (lead[0] - root[0]) * 0.3, root[1] + (lead[1] - root[1]) * 0.3)
            p.line([r, q], 0.6, 'fur_dark')
        p.line([lead, tip], 1.3, 'gold')                   # the leading edge, gilded
    p.poly([(-4, -5), (-24, -4), (-28, 0), (-24, 4), (-4, 5)], 'fur_dark')    # the robe trailing behind
    p.poly([(-4, -4), (-22, -3), (-25, 0), (-22, 3), (-4, 4)], 'fur')
    p.ellipse(-5, 0, 5, 6.2, 'gold_dark')                  # the breastplate
    p.ellipse(-4.6, 0, 4.2, 5.4, 'gold')
    p.round(0, 0, 3.6, 'gold_light')                       # the head, and the halo round it
    p.line([(-0.5 + 5.2 * math.cos(t), 5.2 * math.sin(t)) for t in (i * math.pi / 10 for i in range(21))], 0.9, 'glow_light')
    return finish(p, 'gold_dark')


def bolt(a, look, back):
    """A crossbow bolt in flight, as long as the original's; the last army's burn violet."""
    p = Pen(a, own=True)
    if look == 2:
        p.ellipse(back * 0.5, 0, -back * 0.5 + 2, 2.6, 'violet_dark')
        p.ellipse(1, 0, 4.5, 2.2, 'violet')
        p.ellipse(2.5, 0, 2.2, 1.3, 'violet_light')
        return finish(p, 'violet_dark')
    p.line([(back + 2, 0), (6, 0)], 1.0, 'wood')
    p.poly([(5, -1.6), (8.5, 0), (5, 1.6)], 'steel')
    for s in (-1, 1):
        p.poly([(back + 1, 0), (back - 0.5, 2.6 * s), (back + 4.5, 0.6 * s)], 'snow')
    return finish(p)


def splinters(frame):
    """A bolt broken on armour: pieces flying apart."""
    p = Pen(0, own=True)
    for i in range(5):
        t = i * 2 * math.pi / 5 + 0.4
        r = 3 + frame * 3
        u, v = r * math.cos(t), r * math.sin(t)
        p.line([(u, v), (u + 2.5 * math.cos(t + 1.3 * i), v + 2.5 * math.sin(t + 1.3 * i))], 0.9, 'wood' if i % 2 else 'steel')
    return finish(p)


FOES = {'spearman': spearman, 'crossbowman': crossbowman, 'magician': magician}


# --- the spells ---
#
# The king's magic is soul-light, pale blue and white, ringed in gold as the HUD's pentagram is:
# the Dragon breathes pale fire, Lightning is a white bolt, the Gate a gold-rimmed pentagram of
# light. Blasts burn gold, and the frost of a shock wave is snow. The magicians' spells take the
# colour of each army's magic.

RAMP = {'soul': ('soul_dark', 'soul', 'soul_light'), 'glow': ('glow_dark', 'glow', 'glow_light'),
        'violet': ('violet_dark', 'violet', 'violet_light'), 'ember': ('glow_dark', 'glow', 'glow_light'),
        'crimson': ('red_dark', 'red', 'snow'), 'ice': ('soul_dark', 'soul', 'soul_light')}


def flame(a, f, tip, tail, half, seed=0):
    """A tongue of soul-fire flying ahead: a point behind, a broad flickering front."""
    p = Pen(a, own=True)
    dark, mid, light = RAMP['soul']
    r = max(1.5, min(half, (tip - tail) * 0.5))
    cu = tip - r
    def shape(k, du=0.0):
        pts = [(tail + (cu - tail) * (1 - k) + du, 0)]
        for i in range(13):
            t = -math.pi / 2 + i * math.pi / 12
            lick = 1 + 0.18 * math.sin(i * 2.7 + f * 1.9 + seed) * (1 if i % 2 else -0.4)
            pts.append((cu + du + r * k * math.cos(t) * lick, r * k * 1.05 * math.sin(t) * lick))
        return pts
    back = cu - r * 0.4
    for j, side in enumerate((-1, 0, 1)):                  # tongues streaming back from the head
        lag = (tip - tail) * (0.9 if side == 0 else 0.6 + 0.15 * math.sin(f * 2 + j + seed))
        p.poly([(back + 1, side * r * 0.35 - r * 0.3), (cu - lag, side * r * 0.55 + 0.6 * math.sin(f + j)), (back + 1, side * r * 0.35 + r * 0.3)], dark)
    p.poly(shape(1.0), dark)
    p.poly(shape(0.78, 0.4), mid)
    p.poly(shape(0.45, 0.9), light)
    return finish(p, dark)


def lightning(a, f, tip, tail, half):
    """A white bolt, jagged and forking, from behind the hotspot to ahead of it."""
    p = Pen(a, own=True)
    n = 9
    pts = [(tail + (tip - tail) * i / n, 0 if i in (0, n) else (half - 1.5) * 0.6 * (2 * _hash(f, i, 9) - 1)) for i in range(n + 1)]
    fork = pts[4]
    branch = [fork, (fork[0] + 5, fork[1] + (half - 1) * (1 if _hash(f, 4) > 0.5 else -1)), (fork[0] + 8, fork[1] + (half - 2) * (0.5 if _hash(f, 5) > 0.5 else -0.5))]
    p.line(pts, 2.6, 'soul')
    p.line(branch, 1.6, 'soul')
    p.line(pts, 1.0, 'soul_light')
    p.line(branch[:2], 0.7, 'soul_light')
    return finish(p, 'soul_dark')


def burst(im, i, n):
    """A blast of gold fire: a ball swelling, then breaking up into curling wisps."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, w, h = (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0
    dark, mid, light = RAMP['glow']
    if i < n // 2:                                         # the fireball
        blobs = [(cx + (w / 2 - 3) * (2 * _hash(i, j, 1) - 1) * 0.7, cy + (h / 2 - 3) * (2 * _hash(i, j, 2) - 1) * 0.7,
                  min(w, h) / 2 * (0.45 + 0.3 * _hash(i, j, 3))) for j in range(5)]
        for col, k in ((dark, 1.0), (mid, 0.72), (light, 0.38)):
            for x, y, r in blobs:
                p.ellipse(x, y, r * k, r * k, col)
        return finish(p, 'red_dark')
    fade = (i - n // 2) / max(1, n - n // 2)              # wisps, thinning, uneven
    for j, (t0, reach, curl) in enumerate(((0.3, 1.0, 1.7), (2.6, 0.7, -1.2), (4.2, 0.85, 1.1))):
        pts = []
        for k in range(7):
            q = k / 6
            rr = (0.2 + 0.8 * q) * reach * min(w, h) / 2
            t = t0 + q * curl
            pts.append((cx + rr * math.cos(t) * w / max(w, h), cy + rr * math.sin(t) * h / max(w, h)))
        pts = pts[1 + int(fade * 3):]
        if len(pts) > 1:
            p.line(pts, max(0.8, 2.4 * (1 - fade)), mid)
            p.ellipse(*pts[-1], 1.4 * (1 - fade) + 0.7, 1.4 * (1 - fade) + 0.7, light)
    for j in range(3):                                     # embers drifting off
        t = _hash(i, j, 5) * 2 * math.pi
        rr = (0.4 + 0.5 * _hash(i, j, 6)) * min(w, h) / 2
        p.ellipse(cx + rr * math.cos(t), cy + rr * math.sin(t), 0.9, 0.9, light)
    return finish(p, 'red_dark')


def frost_ring(im, i, n):
    """A shock wave of powdered snow, widening and thinning out."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    r = min(x1 - x0, y1 - y0) / 2 - 1.5
    if r < 3:
        p.ellipse(cx, cy, r + 1, r + 1, 'snow')
        return finish(p, 'soul_dark')
    fade = i / max(1, n - 1)
    m = 18
    for j in range(m):
        if _hash(i, j, 4) < fade * 0.7:
            continue                                       # more gone each frame
        t = j * 2 * math.pi / m + _hash(i, j) * 0.3
        s = (2.6 - 1.6 * fade) * (0.7 + 0.5 * _hash(i, j, 2))
        p.ellipse(cx + r * math.cos(t), cy + r * math.sin(t), s, s, 'snow' if j % 3 else 'soul')
    return finish(p, 'soul_dark')


def pentacle(p, cx, cy, r, ring, star, width, rim=None):
    if rim:
        p.ellipse(cx, cy, r + width, r + width, rim)
        p.ellipse(cx, cy, r - width, r - width, 'night')
    else:
        p.line([(cx + r * math.cos(t), cy + r * math.sin(t)) for t in (k * math.pi / 16 for k in range(33))], width, ring)
    p.star(cx, cy + r * 0.06, r * 0.95, width * 0.8, star)


def pentaflash(im, i):
    """The flash round the skull as a spell is cast: a pentagram, dim and then blazing."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) / 2 - 1.5
    if i == 0:
        pentacle(p, cx, cy, r, 'soul_dark', 'soul_dark', 1.3)
    else:
        pentacle(p, cx, cy, r, 'gold', 'soul_light', 1.7)
    return finish(p, 'soul_dark')


def gateway(im, i, n):
    """The Gate: a spark that opens into a gold-rimmed disc of soul-light with a pentagram in it,
    which flares once it is open."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) / 2
    if r < 5:
        p.ellipse(cx, cy, r, r, 'soul')
        p.ellipse(cx - 0.3, cy - 0.3, r * 0.5, r * 0.5, 'soul_light')
        return finish(p, 'soul_dark')
    flare = i == n - 2                                     # the brightest of the opened frames
    p.ellipse(cx, cy, r - 0.5, r - 0.5, 'gold_dark')
    p.ellipse(cx, cy, r - 1.6, r - 1.6, 'gold')
    p.ellipse(cx, cy, r - 3.2, r - 3.2, 'soul_dark')
    p.ellipse(cx - 0.5, cy - 0.5, r - 5.5, r - 5.5, 'soul' if not flare else 'soul_light')
    if r > 9:
        p.ellipse(cx - 1.5, cy - 1.5, (r - 5.5) * 0.55, (r - 5.5) * 0.55, 'soul_light' if not flare else 'snow')
        p.star(cx, cy + 0.4, r - 4.5, max(1.0, r / 14), 'gold_light' if flare else 'gold')
    return finish(p)


def orb(im, i, look):
    """The magicians' bolt: a ball of their magic, its flames turning frame to frame."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) / 2 - 1
    dark, mid, light = RAMP[look]
    if look == 'ember':                                    # a spiked star of fire
        for col, k in ((dark, 1.0), (mid, 0.7), (light, 0.38)):
            pts = []
            for j in range(16):
                t = j * math.pi / 8 + i * math.pi / 16
                pts.append((cx + r * k * (1.0 if j % 2 == 0 else 0.5) * math.cos(t), cy + r * k * (1.0 if j % 2 == 0 else 0.5) * math.sin(t)))
            p.poly(pts, col)
        return finish(p, 'red_dark')
    if look == 'violet':                                   # a white heart in violet petals
        for j in range(5):
            t = j * 2 * math.pi / 5 + i * 0.5
            p.ellipse(cx + r * 0.55 * math.cos(t), cy + r * 0.55 * math.sin(t), r * 0.42, r * 0.42, mid)
        p.ellipse(cx, cy, r * 0.5, r * 0.5, 'snow')
        return finish(p, dark)
    pts = []                                               # a ball of flickering soul-fire
    for j in range(20):
        t = j * math.pi / 10
        pts.append((cx + r * (0.82 + 0.18 * math.sin(j * 2.3 + i * 2.1)) * math.cos(t), cy + r * (0.82 + 0.18 * math.sin(j * 2.3 + i * 2.1)) * math.sin(t)))
    p.poly(pts, dark)
    p.ellipse(cx, cy, r * 0.68, r * 0.68, mid)
    p.ellipse(cx - r * 0.15, cy - r * 0.15, r * 0.38, r * 0.38, light)
    return finish(p, dark)


def orb2(im, i, look):
    """The magicians' second spell: a spinning shard of blood-red crystal, then a ball of ice,
    then of violet glass."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, w, h = (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0
    dark, mid, light = RAMP[look]
    if look == 'crimson':
        a, b = w / 2 - 1, h / 2 - 1                        # long one way, then the other, as it spins
        p.poly([(cx - a, cy), (cx - a * 0.3, cy - b), (cx + a * 0.3, cy - b), (cx + a, cy), (cx + a * 0.3, cy + b), (cx - a * 0.3, cy + b)], mid)
        p.poly([(cx + a * 0.9, cy), (cx + a * 0.3, cy + b * 0.9), (cx - a * 0.2, cy + b * 0.9), (cx + a * 0.1, cy + b * 0.2)], dark)
        p.poly([(cx - a * 0.4, cy - b * 0.1), (cx - a * 0.1, cy - b * 0.5), (cx + a * 0.15, cy - b * 0.35)], light)
        return finish(p, dark)
    r = min(w, h) / 2 - 1
    p.ellipse(cx, cy, r, r, dark)
    p.ellipse(cx + 0.6, cy + 0.6, r * 0.8, r * 0.8, mid)
    t = i * 2.1
    p.ellipse(cx + r * 0.3 * math.cos(t), cy + r * 0.3 * math.sin(t) * 0.5, r * 0.45, r * 0.3, dark)    # a cloud in the glass
    p.ellipse(cx - r * 0.38, cy - r * 0.38, r * 0.26, r * 0.22, 'snow')
    return finish(p)


def teleport(im, i, look):
    """Where a magician blinks away: a disc of his magic swirling."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, w, h = (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0
    dark, mid, light = RAMP[look]
    p.ellipse(cx, cy, w / 2 - 0.5, h / 2 - 0.5, dark)
    p.ellipse(cx, cy, w / 2 - 2, h / 2 - 2, mid)
    for j in range(2):
        t0 = j * math.pi + i * math.pi / 2
        p.line([(cx + (w / 2 - 2) * s * math.cos(t0 + s * 2.6), cy + (h / 2 - 2) * s * math.sin(t0 + s * 2.6)) for s in (k / 6 for k in range(7))], 1.0, light)
    return finish(p, dark)


# --- the pickups ---

def soul_wisp(im, i, rising):
    """A freed soul: a wisp of pale soul-light with a sorrowful face, hovering over its shadow;
    rising, it gathers out of a spark."""
    p = Icon(im['hx'], im['hy'], own=True)
    bx0, by0, bx1, by1 = im['ball']
    cx, w, h = (bx0 + bx1) / 2, bx1 - bx0, by1 - by0
    if im.get('shadow'):
        sx0, sy0, sx1, sy1 = im['shadow']
        p.ellipse((sx0 + sx1) / 2, (sy0 + sy1) / 2, (sx1 - sx0) / 2, max(1.2, (sy1 - sy0) / 2), 'cape_dark', 'under')
    r = min(w, h * 0.8) / 2
    cy = by1 - r                                           # the head low, the flame rising off it
    if r < 4:
        p.ellipse(cx, cy, r, r, 'soul')
        p.ellipse(cx - r * 0.2, cy - r * 0.2, r * 0.5, r * 0.5, 'soul_light')
        return finish(p, 'soul_dark')
    sway = math.sin(i * 1.7) * r * 0.25
    flame = [(cx - r, cy), (cx - r * 0.8, cy - r * 0.9), (cx - r * 0.2 + sway, by0 + 1), (cx + r * 0.2 + sway * 0.4, cy - r * 1.1),
             (cx + r * 0.75, cy - r * 0.95), (cx + r, cy)]
    p.poly(flame, 'soul')
    p.ellipse(cx, cy, r, r, 'soul')
    p.ellipse(cx - r * 0.15, cy - r * 0.2, r * 0.75, r * 0.72, 'soul_light')
    p.line([(cx - r * 0.1 + sway * 0.5, cy - r * 0.6), (cx - r * 0.2 + sway, by0 + 2.5)], max(0.8, r * 0.18), 'soul_light')
    if not rising or i >= 2:                               # the face: hollow eyes and a mouth open in a moan
        for side in (-1, 1):
            p.ellipse(cx + side * r * 0.38, cy - r * 0.05, r * 0.2, r * 0.26, 'soul_dark')
        p.ellipse(cx, cy + r * 0.5, r * 0.15, r * 0.22, 'soul_dark')
    return finish(p, 'soul_dark')


POTION = [('red', 'red_dark', 'glow_light')] * 5 + [('soul', 'soul_dark', 'soul_light')] * 4 + [('glow', 'glow_dark', 'glow_light')] * 3


def potion(im, i):
    """A round flask of smoky glass, edged and ringed in gold: blood-red is might, soul-blue the shield,
    gold the hammer, as the frame it is caught on decides. It bubbles as it changes."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx = (x0 + x1) / 2
    r = (x1 - x0) / 2 - 1.5
    cy = y1 - r - 1.5
    mid, dark, light = POTION[i]
    neck = max(2.0, r * 0.32)
    p.poly([(cx - neck, cy - r * 0.6), (cx - neck, y0 + 3), (cx + neck, y0 + 3), (cx + neck, cy - r * 0.6)], 'slate')
    p.ellipse(cx, cy, r, r, 'slate')                       # the glass, smoky
    p.ellipse(cx + 0.5, cy + 0.5, r - 1.2, r - 1.2, 'slate_dark')
    level = cy - r * (0.4 + 0.12 * math.sin(i * 1.3))
    p.segment(cx, cy, r - 1.3, level, dark)
    p.segment(cx, cy, r - 1.3, level + 1.4, mid)
    for j in range(3):                                     # bubbles rising
        bx = cx + (r - 3.5) * (2 * _hash(i, j) - 1) * 0.7
        by = level + 2 + (cy + r - level - 4) * _hash(i, j, 2)
        p.ellipse(bx, by, 0.9, 0.9, light)
    p.line([(cx - r * 0.55, cy - r * 0.35), (cx - r * 0.35, cy - r * 0.62)], 1.0, 'snow')     # a glint
    p.line([(cx - neck - 0.8, y0 + 5), (cx + neck + 0.8, y0 + 5)], 1.6, 'gold')               # the gold ring
    p.poly([(cx - neck + 0.5, y0 + 4), (cx - neck + 0.2, y0 + 0.5), (cx + neck - 0.2, y0 + 0.5), (cx + neck - 0.5, y0 + 4)], 'wood')   # the cork
    return finish(p, 'gold')                               # edged in gold, to shine on any floor


# --- the doors ---

def door(src, frame, opening):
    """A door is a slot in the wall art, so it keeps the original's exact shape and dark bevel;
    inside, an iron portcullis between gold rails, with soul-light shimmering behind the bars,
    which blazes white as the door opens. Painted pixel by pixel, as small as it is."""
    w, h = src.size
    px = src.load()
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    dst = out.load()
    tall = h > w
    def lit(x, y):
        r, g, b, a = px[x, y]
        return a and r + g + b > 120
    for y in range(h):
        for x in range(w):
            if not px[x, y][3]:
                continue
            if not lit(x, y):
                dst[x, y] = PAL['outline'] + (255,)        # the original's bevel, kept
                continue
            s, t = (y, x) if tall else (x, y)              # along the door, across it
            across = [k for k in range(w if tall else h) if lit(*((k, y) if tall else (x, k)))]
            edge = t in (across[0], across[-1])
            glow = 0.5 + 0.5 * math.sin(s * 0.42 - frame * 1.9 + t * 0.5)
            if opening:
                glow = min(1.0, glow * 0.5 + 0.45 + 0.3 * frame)
            if edge:
                col = 'gold_light' if opening and frame == 2 else ('gold' if (s + frame) % 9 else 'gold_light')
            elif s % 7 in (0, 1) and not (opening and frame == 2):     # the bars
                col = 'iron' if s % 7 == 0 else 'iron_dark'
                if opening and frame == 1:
                    col = 'soul_dark'
            else:
                col = 'snow' if glow > 0.92 else 'soul_light' if glow > 0.7 else 'soul' if glow > 0.38 else 'soul_dark'
            dst[x, y] = PAL[col] + (255,)
    return out


def nascent(im, i, n):
    """What comes out of a door before it is a soldier: a swirl of soul-mist and snow, dimming and
    drawing in on itself as it takes shape."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) / 2 - 1
    ramp = [('soul', 'soul_light', 'snow'), ('soul_dark', 'soul', 'soul_light'), ('soul_dark', 'soul', 'soul_light'),
            ('night', 'soul_dark', 'soul'), ('night_dark', 'night', 'soul_dark')][min(i, 4)]
    p.ellipse(cx, cy, r, r, ramp[0])
    p.ellipse(cx - r * 0.12, cy - r * 0.12, r * 0.72, r * 0.72, ramp[1])
    for j in range(3):                                     # the swirl
        t0 = j * 2 * math.pi / 3 + i * 0.9
        p.line([(cx + r * 0.85 * q * math.cos(t0 + q * 2.2), cy + r * 0.85 * q * math.sin(t0 + q * 2.2)) for q in (k / 5 for k in range(1, 6))],
               max(0.7, r * 0.14), ramp[2])
    return finish(p, 'soul_dark' if i < 3 else 'outline')


# --- sparks, blood, the title's and the game-over screen's sprites ---

SPARK = {1: ('soul_dark', 'soul', 'soul_light'), 2: ('soul_dark', 'robe', 'snow'), 3: ('glow_dark', 'glow', 'glow_light'),
         4: ('violet_dark', 'violet', 'violet_light')}


def sparkle(im, i, n, ramp):
    """A spark: a four-pointed glint that bursts into motes and fades."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, max(1.5, min(x1 - x0, y1 - y0) / 2)
    dark, mid, light = ramp
    f = i / max(1, n - 1)
    if f < 0.35:                                           # the glint
        k = r * (0.6 + f)
        p.poly([(cx, cy - k), (cx + k * 0.22, cy - k * 0.22), (cx + k, cy), (cx + k * 0.22, cy + k * 0.22),
                (cx, cy + k), (cx - k * 0.22, cy + k * 0.22), (cx - k, cy), (cx - k * 0.22, cy - k * 0.22)], mid)
        p.ellipse(cx, cy, k * 0.3, k * 0.3, light)
        return finish(p, dark)
    m = 6                                                  # the motes, flying out and going dim
    for j in range(m):
        t = j * 2 * math.pi / m + _hash(i, j) * 0.6
        rr = r * (0.4 + 0.6 * f)
        s = max(0.6, 1.2 * (1 - f) + 0.4)
        p.ellipse(cx + rr * math.cos(t), cy + rr * math.sin(t), s, s, light if f < 0.6 else (mid if j % 2 else dark))
    return finish(p, dark) if f < 0.7 else _bare(p)


def _bare(p):
    """Finished without an outline: for the faintest motes."""
    im = p.layers['main'].resize((2 * C, 2 * C), Image.BOX)
    px = im.load()
    cols = [PAL[c] for c in p.used]
    for y in range(2 * C):
        for x in range(2 * C):
            r, g, b, a = px[x, y]
            if a < 110:
                px[x, y] = (0, 0, 0, 0)
                continue
            r, g, b = r * 255 // a, g * 255 // a, b * 255 // a
            px[x, y] = min(cols, key=lambda k: (k[0] - r) ** 2 + (k[1] - g) ** 2 + (k[2] - b) ** 2) + (255,)
    box = im.getbbox() or (C, C, C + 1, C + 1)
    return im.crop(box), (C - box[0], C - box[1])


def gore(im, i, n, kind):
    """Blood, dark and thick: a splash that breaks into drops; chunks tumbling; a burst of spatter."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, w, h = (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0
    r = min(w, h) / 2
    f = i / max(1, n - 1)
    if kind == 'chunk':                                    # a lump of gore, turning as it flies
        a = i * math.pi / 4
        pts = [(cx + r * (0.45 + 0.55 * _hash(j, 3)) * math.cos(a + j * math.pi / 3.5), cy + r * (0.45 + 0.55 * _hash(j, 4)) * math.sin(a + j * math.pi / 3.5)) for j in range(7)]
        p.poly(pts, 'red_dark')
        p.poly([(cx + (x - cx) * 0.6 - 0.6, cy + (y - cy) * 0.6 - 0.6) for x, y in pts], 'red')
        p.ellipse(cx - r * 0.25, cy - r * 0.3, r * 0.18, r * 0.14, 'bone')       # a splinter of bone
        return finish(p)
    blob = kind == 'splat' and f < 0.4 or kind == 'burst' and f < 0.3
    if blob:
        for j in range(6):
            t = j * math.pi / 3 + _hash(i, j) * 0.8
            rr = r * (0.3 + 0.5 * _hash(i, j, 2))
            p.ellipse(cx + rr * 0.6 * math.cos(t), cy + rr * 0.6 * math.sin(t), r * 0.4, r * 0.4, 'red')
        p.ellipse(cx, cy, r * 0.45, r * 0.45, 'red')
        return finish(p, 'red_dark')
    for j in range(9):                                     # drops, scattering and shrinking
        t = j * 2 * math.pi / 9 + _hash(i, j) * 0.7
        rr = r * (0.35 + 0.6 * _hash(i, j, 5))
        s = max(0.6, 1.5 * (1 - f) + 0.3)
        p.ellipse(cx + rr * math.cos(t), cy + rr * math.sin(t), s, s, 'red' if j % 3 else 'red_dark')
    return finish(p, 'red_dark') if f < 0.8 else _bare(p)


def cursor(im, i):
    """The title's pointer: a small flame of soul-light, flickering."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2 + 1, min(x1 - x0, y1 - y0) / 2 - 1
    lick = math.sin(i * 2.1) * 1.2
    p.poly([(cx - r, cy + r * 0.3), (cx - r * 0.5, cy - r * 0.5), (cx + lick, cy - r * 1.3), (cx + r * 0.5, cy - r * 0.5), (cx + r, cy + r * 0.3),
            (cx, cy + r)], 'soul')
    p.ellipse(cx, cy + r * 0.15, r * 0.5, r * 0.55, 'soul_light')
    return finish(p, 'soul_dark')


def glint(im, i, n):
    """A gold glint running round the title: a four-pointed star waxing and waning."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    k = max(1.5, min(x1 - x0, y1 - y0) / 2)
    p.poly([(cx, cy - k), (cx + k * 0.18, cy - k * 0.18), (cx + k, cy), (cx + k * 0.18, cy + k * 0.18),
            (cx, cy + k), (cx - k * 0.18, cy + k * 0.18), (cx - k, cy), (cx - k * 0.18, cy - k * 0.18)], 'gold')
    p.ellipse(cx, cy, k * 0.3, k * 0.3, 'gold_light')
    return finish(p, 'gold_dark')


def emblem(im, i):
    """The story's emblem: the king's crowned skull, its eye lit, over a rapier held point down."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, w = (x0 + x1) / 2, x1 - x0
    top, mid = y0 + 9, y0 + 24
    for k, v in enumerate((-10, -5, 0, 5, 10)):            # the hair, streaming out to the right behind the skull
        p.line([(cx + v * 0.8, mid - 8 + abs(v) * 0.3), (cx + 13 + v * 0.3, mid - 3 + v * 0.5), (cx + 19, mid + 4 + v * 0.7 + math.sin(k) * 1.5)],
               1.4, 'hair' if k % 2 else 'hair_dark', 'under')
    p.line([(cx, mid + 14), (cx, y1 - 2)], 3.2, 'steel')   # the rapier
    p.poly([(cx - 1.6, y1 - 6), (cx, y1), (cx + 1.6, y1 - 6)], 'steel')
    p.line([(cx - 9, mid + 18), (cx + 9, mid + 18)], 2.2, 'gold')
    p.ellipse(cx, mid + 18, 3.2, 3.2, 'steel_dark')
    p.ellipse(cx, mid + 18, 1.8, 1.8, 'gold_light')
    p.ellipse(cx, mid, 13, 14, 'bone_dark')                # the skull, face on
    p.ellipse(cx - 1, mid - 1, 12, 13, 'bone')
    p.poly([(cx - 8, mid + 7), (cx + 8, mid + 7), (cx + 6, mid + 15), (cx - 6, mid + 15)], 'bone')
    for x in range(-6, 7, 3):
        p.line([(cx + x, mid + 9), (cx + x, mid + 13)], 0.8, 'socket')
    p.poly([(cx, mid + 2), (cx - 2, mid + 6.5), (cx + 2, mid + 6.5)], 'socket')
    for side in (-1, 1):
        p.ellipse(cx + 5 * side, mid - 1, 4, 3.6, 'socket')
    p.ellipse(cx - 5, mid - 1, 1.8 if i == 0 else 1.3, 1.8 if i == 0 else 1.3, 'eye')
    pts = [(cx - 12, top + 5), (cx - 13, top - 4), (cx - 8, top), (cx - 4, top - 7), (cx, top - 1), (cx + 4, top - 7), (cx + 8, top), (cx + 13, top - 4), (cx + 12, top + 5)]
    p.poly([(x, y + 1) for x, y in pts], 'gold_dark')
    p.poly(pts, 'gold')
    p.ellipse(cx, top - 1, 1.3, 1.3, 'gold_light')
    return finish(p)


def flake(im, i, big):
    """The game-over screen's drifting stars are snowflakes: specks, and a few six-armed crystals."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, max(0.8, min(x1 - x0, y1 - y0) / 2)
    if not big or r < 2.5:
        p.ellipse(cx, cy, r, r, 'snow' if i % 2 == 0 else 'soul_light')
        return _bare(p)
    for j in range(3):                                     # three bars make six arms
        t = j * math.pi / 3 + i * 0.3
        p.line([(cx - r * math.cos(t), cy - r * math.sin(t)), (cx + r * math.cos(t), cy + r * math.sin(t))], 1.0, 'snow')
    p.ellipse(cx, cy, r * 0.25, r * 0.25, 'soul_light')
    return finish(p, 'soul_dark')


def mist(im, i, n):
    """A puff of dark soul-mist, rolling and thinning: the game-over screen's flourish."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) / 2 - 1
    f = i / max(1, n - 1)
    for j in range(5 - int(f * 3)):
        t = j * 2 * math.pi / 5 + i * 0.5
        rr = r * (0.35 + 0.25 * f)
        s = r * (0.45 - 0.15 * f)
        p.ellipse(cx + rr * math.cos(t), cy + rr * math.sin(t), s, s, 'soul_dark' if j % 2 else 'night')
    return finish(p, 'night_dark')


def ring(im, i, n):
    """The rings of the summoning: a gold-edged circle of soul-light, pulsing."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) / 2 - 1.5
    bright = 1 - abs(i - (n - 1) / 2) / ((n - 1) / 2 or 1)
    pts = [(cx + r * math.cos(t), cy + r * math.sin(t)) for t in (k * math.pi / 24 for k in range(49))]
    p.line(pts, 3.2, 'gold_dark')
    p.line(pts, 2.0, 'soul_light' if bright > 0.6 else 'soul')
    return finish(p, 'soul_dark')


# a numeral drawn in strokes on a 6 by 10 grid, y down
NUMERALS = {
    '0': [[(2, 1), (4, 1), (5, 2.2), (5, 7.8), (4, 9), (2, 9), (1, 7.8), (1, 2.2), (2, 1)]], '1': [[(2, 2), (3.5, 1), (3.5, 9)], [(2, 9), (5, 9)]],
    '2': [[(1, 2), (2, 1), (5, 1), (5, 4), (1, 9), (5, 9)]], '3': [[(1, 1), (5, 1), (3, 4.5), (5, 6), (5, 9), (1, 9)]],
    '4': [[(4, 9), (4, 1), (1, 6.5), (5.5, 6.5)]], '5': [[(5, 1), (1, 1), (1, 4.5), (5, 4.5), (5, 9), (1, 9)]],
    '6': [[(5, 1), (1, 1), (1, 9), (5, 9), (5, 5), (1, 5)]], '7': [[(1, 1), (5, 1), (2.5, 9)]],
    '8': [[(3, 5), (1.4, 4), (1.4, 2), (2.3, 1), (3.7, 1), (4.6, 2), (4.6, 4), (3, 5), (5, 6.3), (5, 8), (4, 9), (2, 9), (1, 8), (1, 6.3), (3, 5)]], '9': [[(5, 5), (1, 5), (1, 1), (5, 1), (5, 9), (1, 9)]],
    '-': [[(1.5, 5.5), (4.5, 5.5)]],
}
DIGIT_LOOK = {'level': ('soul', 'soul_dark'), 'body count': ('soul', 'soul_dark'), 'previous score': ('gold', 'gold_dark'),
              'carnage bonus': ('gold', 'gold_dark'), 'total score': ('gold_light', 'gold_dark'), 'high score': ('soul_light', 'soul_dark')}


def numeral(im, ch, look):
    """A digit for the game-over screen's numbers: engraved strokes, gold or soul-light."""
    p = Icon(im['hx'], im['hy'], own=True)
    x0, y0, x1, y1 = im['box']
    sx, sy = (x1 - x0) / 6, (y1 - y0) / 10
    col, dark = look
    width = max(1.6, min(sx, sy) * 1.25)
    if ch == '-':                                          # the minus has a box of its own: across its middle
        y = (y0 + y1) / 2
        p.line([(x0 + 0.6, y + 0.6), (x1 - 0.4, y + 0.6)], max(1.6, (y1 - y0)), dark)
        p.line([(x0, y), (x1 - 1, y)], max(1.6, (y1 - y0)), col)
        return finish(p)
    for stroke in NUMERALS[ch]:
        pts = [(x0 + x * sx, y0 + y * sy) for x, y in stroke]
        p.line([(x + 0.6, y + 0.6) for x, y in pts], width, dark)
        p.line(pts, width, col)
    return finish(p)


# --- the sheet ---

HUD = {'pentagram': pentagram, 'lifemeter': lifemeter, 'muscle counter': None, 'shield': shield,
       'spell on-off': spell_ready, 'spell selected': spell, 'hourglass': hourglass}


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

    # the skulls on the title screen, which look at the pointer, are the player's skull
    title = next(f for f in game['frames'] if any(o and o['name'] == 'skull 2' for o in f['objects']))
    for o in title['objects']:
        if o and o['name'] == 'skull 2':
            for anim, dirs in o['animations'].items():
                for d, e in dirs.items():
                    for i, id in enumerate(e['frames']):
                        if id not in drawn:            # some are the player's own
                            put(id, skull(int(d) * math.pi / 16, i % 4, golden=anim == '12'))

    # the HUD: each counter's images, every level's (the might counter has more on later ones)
    counters = {}
    for f in game['frames']:
        for o in f['objects']:
            if o and 'counter' in o and o['name'] in HUD:
                ids = counters.setdefault(o['name'], [])
                ids += [i for i in o['counter']['frames'] if i not in ids]
    for name, ids in counters.items():
        for i, id in enumerate(ids):
            im = dict(game['images'][id])
            src = sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h']))
            im['box'] = src.getbbox()
            b = im['box']
            if b is None or (b[2] - b[0]) * (b[3] - b[1]) < 30:
                continue                                   # the empty ones stay empty
            made = HUD[name](im, i) if name != 'muscle counter' else might(im, i, len(ids))
            if made is not None:
                put(id, made)

    # the enemies: each army, in the order the levels bring them, its own look
    def size(id, tip=True):
        """How far ahead of its hotspot an original image goes (or behind it, not tip)."""
        im = game['images'][id]
        crop = sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h']))
        xs = [x - im['hx'] for y in range(im['h']) for x in range(im['w']) if crop.getpixel((x, y))[3]]
        return max(xs) if tip else min(xs)
    armies = {}
    for fi, f in enumerate(game['frames'][2:], 2):
        for o in f['objects']:
            if o and o['name'] in list(FOES) + ['angel', 'crossbow bolt'] and 'animations' in o:
                looks = armies.setdefault(o['name'], [])
                if o['animations'] not in looks:
                    looks.append(o['animations'])
    for name, looks in armies.items():
        for look, anims in enumerate(looks):
            for anim, dirs in anims.items():
                for d, e in dirs.items():
                    for i, id in enumerate(e['frames']):
                        if id in drawn:
                            continue
                        a = int(d) * math.pi / 16
                        if name == 'angel':
                            put(id, angel(a, i))
                        elif name == 'crossbow bolt':
                            put(id, splinters(i) if anim == '4' else bolt(a, look, size(dirs['0']['frames'][i], False)))
                        else:
                            reach = size(anims[anim]['0']['frames'][i])
                            draw, kind = FOES[name], look
                            if name == 'crossbowman' and look == 3:     # the last level's dress as magicians
                                draw, kind = magician, 0
                            put(id, draw(a, kind, anim if anim != '13' else '1', i, reach, wounded=anim == '13'))
    title = game['frames'][0]['objects']                   # the title's three, looking down
    for o in title:
        if o and o['name'] in ('spearman', 'crossbow', 'wizard'):
            for e in o['animations']['0'].values():
                for id in e['frames']:
                    if id not in drawn:
                        draw = {'spearman': spearman, 'crossbow': crossbowman, 'wizard': magician}[o['name']]
                        put(id, draw(24 * math.pi / 16, 0, '1', 0, {'spearman': 12, 'crossbow': 18, 'wizard': 12}[o['name']]))

    # the spells, the player's and the magicians'
    def box(id):
        im = dict(game['images'][id])
        im['box'] = sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h'])).getbbox()
        return im
    def extent(id):
        """Ahead, behind and to either side of the hotspot, facing right."""
        im = game['images'][id]
        crop = sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h']))
        px = [(x - im['hx'], y - im['hy']) for y in range(im['h']) for x in range(im['w']) if crop.getpixel((x, y))[3]]
        return max(x for x, _ in px) + 0.5, min(x for x, _ in px) - 0.5, max(abs(y) for _, y in px) + 0.5
    LOOKS = {'enemy spell': ['soul', 'glow', 'ember', 'ember', 'violet'], 'enemy spell 2': ['crimson', 'ice', 'violet'],
             'teleporter': ['soul', 'glow', 'violet']}
    magic = {}
    for f in game['frames']:
        for o in f['objects']:
            if o and 'animations' in o and o['name'] in ('player spell', 'fireball', 'Explode', 'Explosion 3', 'pentaflash',
                                                         'pentaflash 2', 'gateway', 'enemy spell', 'enemy spell 2', 'teleporter'):
                looks = magic.setdefault(o['name'], [])
                if o['animations'] not in looks:
                    looks.append(o['animations'])
    for name, looks in magic.items():
        for look, anims in enumerate(looks):
            for anim, dirs in anims.items():
                for d, e in dirs.items():
                    n = len(e['frames'])
                    for i, id in enumerate(e['frames']):
                        if id in drawn or name in ('Explode', 'Explosion 3', 'gateway') and box(id)['box'] is None:
                            continue
                        a = int(d) * math.pi / 16
                        if name in ('player spell', 'fireball'):
                            tip, tail, half = extent(dirs['0']['frames'][i])
                            if anim == '12':
                                put(id, lightning(a, i, tip, tail, half))
                            else:
                                put(id, flame(a, i, tip, tail, half, int(d)))
                        elif name == 'Explode':
                            put(id, burst(box(id), i, n))
                        elif name == 'Explosion 3':
                            put(id, frost_ring(box(id), i, n))
                        elif name.startswith('pentaflash'):
                            put(id, pentaflash(box(id), i))
                        elif name == 'gateway':
                            put(id, gateway(box(id), i, n))
                        elif name == 'enemy spell':
                            put(id, orb(box(id), i, LOOKS[name][look]))
                        elif name == 'enemy spell 2':
                            put(id, orb2(box(id), i, LOOKS[name][look]))
                        else:
                            put(id, teleport(box(id), i, LOOKS[name][look]))

    # the pickups: souls and potions
    def parts(id):
        """A soul's image, split into the soul (blue) and its shadow (grey) below."""
        im = dict(game['images'][id])
        crop = sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h']))
        blue, grey = Image.new('L', crop.size), Image.new('L', crop.size)
        for y in range(crop.height):
            for x in range(crop.width):
                r, g, b, a = crop.getpixel((x, y))
                if a:
                    (blue if b > r + 40 else grey).putpixel((x, y), 255)
        im['ball'], im['shadow'] = blue.getbbox(), grey.getbbox()
        return im
    for f in game['frames']:
        for o in f['objects']:
            if o and 'animations' in o and o['name'] in ('soul', 'Potion'):
                for anim, dirs in o['animations'].items():
                    for e in dirs.values():
                        for i, id in enumerate(e['frames']):
                            if id in drawn:
                                continue
                            put(id, potion(box(id), i) if o['name'] == 'Potion' else soul_wisp(parts(id), i, anim == '3'))

    # the doors and what comes out of them
    for f in game['frames']:
        for o in f['objects']:
            if o and 'animations' in o and o['name'] in ('door', 'nascent'):
                for anim, dirs in o['animations'].items():
                    for e in dirs.values():
                        for i, id in enumerate(e['frames']):
                            if id in drawn:
                                continue
                            if o['name'] == 'nascent':
                                put(id, nascent(box(id), i, len(e['frames'])))
                                continue
                            im = game['images'][id]
                            src = sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h']))
                            put(id, (door(src, i, anim == '12'), (im['hx'], im['hy'])))

    # sparks, blood and gore; the title's pointer, glints, emblem and Gate; the summoning rings;
    # the game-over screen's snow, mist and numbers
    for fi, f in enumerate(game['frames']):
        for o in f['objects']:
            if not o:
                continue
            name = o['name'].strip()
            if 'counter' in o and name in DIGIT_LOOK or o.get('type') == 'score' and name in DIGIT_LOOK:
                ids = o['counter']['frames'] if 'counter' in o else o['score']['digits']
                for k, id in enumerate(ids):
                    if id not in drawn and box(id)['box']:
                        put(id, numeral(box(id), '0123456789-'[k], DIGIT_LOOK[name]))
                continue
            if 'animations' not in o:
                continue
            for anim, dirs in o['animations'].items():
                for d, e in dirs.items():
                    n = len(e['frames'])
                    for i, id in enumerate(e['frames']):
                        if id in drawn or box(id)['box'] is None:
                            continue
                        im = box(id)
                        b = im['box']
                        if (b[2] - b[0]) * (b[3] - b[1]) < 6 and name not in ('star1', 'star2', 'star3', 'flash'):
                            continue                       # the original's invisible helpers
                        made = None
                        if name == 'flash':
                            made = sparkle(im, i, n, SPARK.get(int(d), SPARK[1]))
                        elif name == 'sword hit':
                            made = sparkle(im, i, n, ('steel_dark', 'steel', 'snow'))
                        elif name == 'shrapnel':
                            made = gore(im, i, n, 'burst' if anim == '4' else 'chunk')
                        elif name == 'blood splat':
                            made = gore(im, i, n, 'splat')
                        elif name == 'Active object 1':
                            made = cursor(im, i) if fi == 0 else (ring(im, i, n) if fi >= 2 else None)
                        elif name == 'Active object 4':
                            made = glint(im, i, n)
                        elif name == 'Active object 5':
                            made = emblem(im, i)
                        elif name == 'gate':
                            made = gateway(im, 6, 9)
                        elif name in ('star1', 'star2', 'star3'):
                            made = flake(im, i, name != 'star2')
                        elif name == 'Active object 3' and fi == 1:
                            made = mist(im, i, n)
                        if made is not None:
                            put(id, made)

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
