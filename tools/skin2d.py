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


# --- the HUD and the title ---

class Icon(Pen):
    """Draws unturned, in the original image's own pixels (x right, y down), so the hotspot stays
    where the original's was."""

    def __init__(self, hx, hy):
        super().__init__(0)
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
