"""Draw the 2D remake's backgrounds in the skeleton king's look: every arena, the title and the
game-over screen, turned to a winter night.

usage: python3 tools/arena2d.py [web/data] [godot/art]

Each background is put together as the remake does it (godot/game/data.gd): the frame's backdrops
and quick backdrops, in order. Then every pixel's material is told by its hue, grey stone, green
moss, brown wood, pale bone, teal metal, red, gold or magenta, and its brightness mapped onto a cold
ramp for that material, so each level keeps its own floor and walls but all of them share the
king's palette. Snow frosts the lit faces of the walls (the obstacles, as the rules see them) and lies
in clumps against their feet; a few flakes lie about the floors, which stay
dark so that everything crossing them is easy to see. The walls stay exactly where they were: the rules still
collide with the original's.

It writes bg_king_NN.png for each frame NN; the remake shows them in the king's look.
"""
import json, math, os, random, sys
from PIL import Image, ImageChops, ImageFilter, ImageOps

data_dir = sys.argv[1] if len(sys.argv) > 1 else 'web/data'
out_dir = sys.argv[2] if len(sys.argv) > 2 else 'godot/art'
W, H = 800, 600


def hexes(*cs):
    return [tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) for c in cs]


# dark to light, each material's ramp
RAMPS = {
    'stone': hexes('#0c0e13', '#171a22', '#232833', '#333a47', '#4b5363', '#6c7586', '#97a0b0'),
    'pine': hexes('#0a110e', '#121e18', '#1b2c23', '#284032', '#3b5848', '#5a7868', '#8aa298'),
    'wood': hexes('#110d0b', '#1e1713', '#2c221b', '#3d3026', '#544336', '#6e5c4d', '#93836f'),
    'bone': hexes('#2a2620', '#4a4438', '#6e6656', '#958c78', '#b8af9a', '#d8d2c0', '#eeeadf'),
    'ice': hexes('#09121a', '#102030', '#18303f', '#244456', '#365e72', '#55808f', '#86a8b6'),
    'blood': hexes('#120a10', '#200f19', '#311524', '#451c31', '#5c2541', '#7a3552', '#9a5068'),
    'gold': hexes('#2a1c08', '#4e3612', '#7a581c', '#9a7020', '#c89434', '#e0b040', '#ffe8a0'),
    'soul': hexes('#0e1424', '#18243e', '#25385c', '#34507e', '#4a6a9c', '#7a9cc8', '#b4d4f0'),
}
SNOW = hexes('#8c96a8', '#b4bdcc', '#d4dbe6', '#eaf0f8', '#f4f8ff')


def colorref(c):
    return (c & 255, (c >> 8) & 255, (c >> 16) & 255)


def placed(inst):
    return int(inst['extra'][28:32], 16) == 0xffff


class Game:
    def __init__(self):
        self.g = json.load(open(os.path.join(data_dir, 'game.json')))
        self.sheets = [Image.open(os.path.join(data_dir, f'atlas_{i}.png')).convert('RGBA') for i in range(int(self.g['sheets']))]

    def image(self, id):
        im = self.g['images'].get(id)
        if im is None:
            return None, None
        return self.sheets[im['s']].crop((im['x'], im['y'], im['x'] + im['w'], im['y'] + im['h'])), im

    def backdrops(self, index):
        fr = self.g['frames'][index]
        for inst in fr['instances']:
            if not placed(inst):
                continue
            d = fr['objects'][int(inst['def'])]
            if d is not None and d['type'] in ('backdrop', 'quick_backdrop'):
                yield inst, d

    def draw(self, dst, d, x, y):
        if d['type'] == 'backdrop':
            src, im = self.image(d['image'])
            if src:
                dst.alpha_composite(src, (x - im['hx'], y - im['hy']))
            return
        w, h = int(d['w']), int(d['h'])
        if w <= 0 or h <= 0:
            return
        layer = Image.new('RGBA', (w, h))
        if int(d['fill']) == 1:
            src, im = self.image(d['image'])
            if src is None:
                return
            for ty in range(0, h, im['h']):
                for tx in range(0, w, im['w']):
                    layer.alpha_composite(src, (tx, ty))
        elif int(d['fill']) == 2:
            c1, c2 = colorref(int(d['color1'])), colorref(int(d['color2']))
            for r in range(h):
                f = r / max(1, h - 1)
                layer.paste(tuple(round(a + (b - a) * f) for a, b in zip(c1, c2)) + (255,), (0, r, w, r + 1))
        else:
            layer.paste(colorref(int(d['color1'])) + (255,), (0, 0, w, h))
        # pasted where it lands, clipped to the screen
        dst.alpha_composite(layer, (max(0, x), max(0, y)), (max(0, -x), max(0, -y)))

    def background(self, index, obstacles_only=False):
        img = Image.new('RGBA', (W, H), (0, 0, 0, 0 if obstacles_only else 255))
        for inst, d in self.backdrops(index):
            if obstacles_only and not d.get('obstacle'):
                continue
            self.draw(img, d, int(inst['x']), int(inst['y']))
        return img


def lut(ramp):
    """A 256-entry table per channel taking brightness onto the ramp, with a little contrast."""
    out = [[], [], []]
    n = len(ramp) - 1
    for v in range(256):
        f = min(1.0, max(0.0, (v / 255) ** 0.8 * 1.1 - 0.02)) * n
        i = min(n - 1, int(f))
        t = f - i
        t = 0 if t < 0.5 else 1                            # stay on the ramp's steps: pixel art, not a blend
        for c in range(3):
            out[c].append(ramp[i + t][c])
    return out


def mapped(lum, ramp):
    r, g, b = lut(ramp)
    return Image.merge('RGB', (lum.point(r), lum.point(g), lum.point(b)))


def classes(src):
    """A mask for each material, by hue, saturation and brightness."""
    hsv = src.convert('RGB').convert('HSV')
    h, s, v = hsv.split()
    hp, sp, vp = h.load(), s.load(), v.load()
    masks = {k: Image.new('L', (W, H)) for k in RAMPS}
    mp = {k: m.load() for k, m in masks.items()}
    for y in range(H):
        for x in range(W):
            hh, ss, vv = hp[x, y], sp[x, y], vp[x, y]
            if ss < 50 or vv < 24:
                k = 'stone'
            elif hh < 11 or hh >= 236:
                k = 'blood'
            elif hh < 30:
                k = 'bone' if vv > 150 and ss < 170 else 'wood'
            elif hh < 48:
                k = 'gold'
            elif hh < 112:
                k = 'pine'
            elif hh < 160:
                k = 'ice'
            elif hh < 196:
                k = 'soul'
            else:
                k = 'blood' if vv < 120 else 'soul'      # magenta: the original's glow, now soul-light
            mp[k][x, y] = 255
    return masks


def noise(size, seed, blur):
    """Seeded noise, blurred to clumps and stretched back to the full range."""
    rnd = random.Random(seed)
    im = Image.frombytes('L', size, bytes(rnd.getrandbits(8) for _ in range(size[0] * size[1])))
    return ImageOps.autocontrast(im.filter(ImageFilter.GaussianBlur(blur)), cutoff=1)


def snowfall(img, walls, seed):
    """Frost and snow on the walls' lit faces, clumps of snow drifted against their feet and a few flakes lying about the floor: enough to make it winter, little enough that the
    floor stays dark and whatever crosses it stays easy to see."""
    rnd = random.Random(seed)
    lum = img.convert('L')
    out = img.copy()
    floor = ImageChops.invert(walls)
    grain = noise((W, H), seed * 7 + 1, 1.0)
    # frost on the walls' lit faces, here and there
    frost = ImageChops.multiply(ImageChops.multiply(walls, lum.point(lambda v: 255 if v > 95 else 0)),
                                grain.point(lambda v: 255 if v > 165 else 0))
    out.paste(mapped(lum.point(lambda v: min(255, 90 + v)), SNOW), (0, 0), frost)
    # thin drifts against the walls' feet
    clumps = noise((W, H), seed * 7 + 2, 2.0)
    for reach, cut, col in ((9, 200, SNOW[0]), (5, 215, SNOW[1])):
        near = walls.filter(ImageFilter.MaxFilter(reach))
        drift = ImageChops.multiply(ImageChops.multiply(near, floor), clumps.point(lambda v, c=cut: 255 if v > c else 0))
        out.paste(Image.new('RGB', (W, H), col), (0, 0), drift)
    # a few flakes lying about
    px = out.load()
    fl = floor.load()
    for _ in range(W * H // 500):
        x, y = rnd.randrange(W), rnd.randrange(H)
        if fl[x, y]:
            px[x, y] = SNOW[rnd.randrange(0, 3)]
    return out


def main():
    random.seed(1)
    game = Game()
    os.makedirs(out_dir, exist_ok=True)
    for index in range(len(game.g['frames'])):
        src = game.background(index)
        lum = src.convert('L')
        out = Image.new('RGB', (W, H))
        walls = game.background(index, True).split()[3].point(lambda v: 255 if v else 0)
        raised = lum.point(lambda v: min(255, int(v * 1.2) + 28))       # the walls a step lighter than the floor
        for k, m in classes(src).items():
            if m.getbbox():
                out.paste(mapped(lum, RAMPS[k]), (0, 0), m)
                if index >= 2:
                    out.paste(mapped(raised, RAMPS[k]), (0, 0), ImageChops.multiply(m, walls))
        if index >= 2:                                     # the arenas: snow, and the walls the rules see
            out = snowfall(out, walls, index)
        else:
            out = snowfall(out, Image.new('L', (W, H)), index) if index == 0 else out
        out.save(os.path.join(out_dir, f'bg_king_{index:02d}.png'), optimize=True)
        print(f'bg_king_{index:02d}.png')


if __name__ == '__main__':
    main()
