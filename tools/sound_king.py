"""Remake the game's sounds in the skeleton king's style: a winter night in a frozen crypt.

Each sound stays what it was, the same cry or blow or spell at the same moment, but the night gets
into it. The king's own voice is deeper and hollow, as it would be from a skull. His foes shout
in a cold stone yard with their breath frosting. Magic rings with bells and soul-light. Blows
crack like ice, swings are gusts of wind, and the horn that starts a game is a deep bell tolling
under snow.

The sounds are the original's recordings, run through the effects below, with new parts layered
on (wind, ice, bells) made here from nothing. So, like the export, the output stays out of the
repository; it is made from the exported sounds, and the remakes fall back on those when it is
missing.

usage: python3 tools/sound_king.py [web/data]    (reads sounds/, writes sounds_king/)

Plain Python, no numpy: some seconds for all of them. Every random part is seeded by the
sound's name, so a run makes the same files each time.
"""
import math
import os
import random
import struct
import sys
import wave
import zlib
from array import array

SR = 22050


# --- reading and writing ---

def load(path):
    """The samples of a WAV as floats in -1..1 at SR. The game's 8-bit files may have an odd-sized
    data chunk without the pad byte, so the chunks are read by hand, as the remakes do."""
    b = open(path, 'rb').read()
    pos, ch, rate, bits, pcm = 12, 1, 11025, 8, b''
    while pos + 8 <= len(b):
        cid, size = b[pos:pos + 4], struct.unpack('<I', b[pos + 4:pos + 8])[0]
        if cid == b'fmt ':
            ch, rate = struct.unpack('<HI', b[pos + 10:pos + 16])
            bits = struct.unpack('<H', b[pos + 22:pos + 24])[0]
        elif cid == b'data':
            pcm = b[pos + 8:pos + 8 + size]
        pos += 8 + size + (size & 1)
    if bits == 8:
        x = [(v - 128) / 128.0 for v in pcm]
    else:
        x = [v / 32768.0 for v in array('h', pcm[:len(pcm) // 2 * 2])]
    if ch == 2:
        x = [(x[i] + x[i + 1]) / 2 for i in range(0, len(x) - 1, 2)]
    return dc_block(speed(x, rate / SR))


def dc_block(x, r=0.995):
    """Takes away any offset from zero: the 8-bit recordings sit a little off it, and the effects
    with feedback would only build on that."""
    out = [0.0] * len(x)
    px = py = 0.0
    for i, v in enumerate(x):
        py = v - px + r * py
        px = v
        out[i] = py
    return out


def save(path, x):
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(array('h', (int(max(-1.0, min(1.0, v)) * 32767) for v in x)).tobytes())


# --- building blocks ---

def speed(x, k):
    """Played k times as fast: k < 1 is deeper and longer, as a tape slowed."""
    if k == 1 or not x:
        return list(x)
    n = int(len(x) / k)
    out = [0.0] * n
    last = len(x) - 1
    for i in range(n):
        p = i * k
        j = int(p)
        if j >= last:
            out[i] = x[last]
        else:
            f = p - j
            out[i] = x[j] * (1 - f) + x[j + 1] * f
    return out


def biquad(x, kind, f, q=0.707, db=0.0):
    """The RBJ cookbook's filters: low, high, band, peak, highshelf."""
    w = 2 * math.pi * min(f, SR * 0.45) / SR
    cw, sw = math.cos(w), math.sin(w)
    al = sw / (2 * q)
    A = 10 ** (db / 40)
    if kind == 'low':
        b0, b1, b2, a0, a1, a2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2, 1 + al, -2 * cw, 1 - al
    elif kind == 'high':
        b0, b1, b2, a0, a1, a2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2, 1 + al, -2 * cw, 1 - al
    elif kind == 'band':
        b0, b1, b2, a0, a1, a2 = al, 0, -al, 1 + al, -2 * cw, 1 - al
    elif kind == 'peak':
        b0, b1, b2, a0, a1, a2 = 1 + al * A, -2 * cw, 1 - al * A, 1 + al / A, -2 * cw, 1 - al / A
    else:   # highshelf
        s = 2 * math.sqrt(A) * al
        b0 = A * ((A + 1) + (A - 1) * cw + s)
        b1 = -2 * A * ((A - 1) + (A + 1) * cw)
        b2 = A * ((A + 1) + (A - 1) * cw - s)
        a0 = (A + 1) - (A - 1) * cw + s
        a1 = 2 * ((A - 1) - (A + 1) * cw)
        a2 = (A + 1) - (A - 1) * cw - s
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    out = [0.0] * len(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, y
        out[i] = y
    return out


def sweep(x, f0, f1, q=2.0):
    """A band-pass whose centre glides from f0 to f1 over the sound (a state-variable filter)."""
    out = [0.0] * len(x)
    low = band = 0.0
    n = max(1, len(x) - 1)
    damp = 1 / q
    for i, v in enumerate(x):
        f = f0 * (f1 / f0) ** (i / n)
        g = 2 * math.sin(math.pi * min(f, SR * 0.2) / SR)
        high = v - low - damp * band
        band += g * high
        low += g * band
        out[i] = band
    return out


def follow(x, attack=0.005, release=0.08):
    """The loudness of x over time, smoothed."""
    a, r = math.exp(-1 / (attack * SR)), math.exp(-1 / (release * SR))
    out = [0.0] * len(x)
    e = 0.0
    for i, v in enumerate(x):
        v = abs(v)
        e = (a if v > e else r) * (e - v) + v
        out[i] = e
    return out


def noise(n, rng):
    return [rng.uniform(-1, 1) for _ in range(n)]


def times(x, y):
    return [a * b for a, b in zip(x, y)]


def pad(x, n):
    return x + [0.0] * max(0, n - len(x))


def mix(n, *layers):
    """Layers as (samples, gain, start in seconds), summed into n samples."""
    out = [0.0] * n
    for x, g, at in layers:
        o = int(at * SR)
        for i in range(max(0, -o), min(len(x), n - o)):
            out[i + o] += x[i] * g
    return out


def reverb(x, room=0.8, damp=0.5, wet=0.3, tail=0.8, pre=0.015):
    """Freeverb's eight combs and four all-passes, tuned for SR: `room` is how long it rings,
    `damp` how much of the top it soaks up (snow soaks up a lot)."""
    n = len(x) + int(tail * SR)
    src = [0.0] * int(pre * SR) + x + [0.0] * int(tail * SR)
    src = src[:n]
    k = SR / 44100
    fb = room * 0.28 + 0.7
    wet_sum = [0.0] * n
    for length in (1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617):
        L = int(length * k)
        buf = [0.0] * L
        j = 0
        store = 0.0
        for i in range(n):
            o = buf[j]
            store = o * (1 - damp) + store * damp
            buf[j] = src[i] * 0.015 + store * fb
            j = j + 1 if j + 1 < L else 0
            wet_sum[i] += o
    for length in (556, 441, 341, 225):
        L = int(length * k)
        buf = [0.0] * L
        j = 0
        for i in range(n):
            o = buf[j]
            v = wet_sum[i]
            buf[j] = v + o * 0.5
            wet_sum[i] = o - v
            j = j + 1 if j + 1 < L else 0
    dry = pad(x, n)
    return [d * (1 - wet * 0.5) + w * wet * 3 for d, w in zip(dry, wet_sum)]


def hollow(x, ms=3.5, fb=0.55):
    """A short feedback comb: the ring of a voice sounding through a skull."""
    d = max(1, int(ms / 1000 * SR))
    out = list(x)
    for i in range(d, len(out)):
        out[i] += out[i - d] * fb
    return out


def choir(x, cents=(-9, 7, 14), delays=(0.017, 0.026, 0.035)):
    """The sound with copies of itself, a little off pitch and a little late: a few voices."""
    layers = [(x, 1.0, 0)]
    for c, d in zip(cents, delays):
        layers.append((speed(x, 2 ** (c / 1200)), 0.55, d))
    return mix(len(x) + int(0.05 * SR), *layers)


def bell(freq, dur, decay=1.2, ratios=(1, 2.01, 2.76, 4.07, 5.43), amps=(1, 0.5, 0.35, 0.22, 0.12), attack=0.002):
    """A struck bell or chime: inharmonic partials, the higher dying first."""
    n = int(dur * SR)
    out = [0.0] * n
    for r, a in zip(ratios, amps):
        f = freq * r
        if f >= SR * 0.45:
            continue
        w = 2 * math.pi * f / SR
        d = decay / (1 + 0.6 * (r - 1))
        for i in range(n):
            t = i / SR
            out[i] += a * math.sin(w * i) * math.exp(-t / d) * min(1.0, t / attack)
    return out


def chord(freqs, dur, decay=1.0, gap=0.0, **kw):
    """Bells struck together, or one after another `gap` seconds apart."""
    n = int((dur + gap * len(freqs)) * SR)
    return mix(n, *[(bell(f, dur, decay, **kw), 1 / len(freqs) ** 0.5, i * gap) for i, f in enumerate(freqs)])


def swell(freqs, dur, rise=0.4):
    """A held chord of soft partials that swells and fades: soul-light."""
    n = int(dur * SR)
    out = [0.0] * n
    for f in freqs:
        w = 2 * math.pi * f / SR
        for i in range(n):
            t = i / SR
            env = min(1.0, t / rise) * max(0.0, 1 - max(0.0, t - rise) / max(0.01, dur - rise))
            out[i] += env * (math.sin(w * i) + 0.3 * math.sin(2 * w * i + 0.4 * math.sin(5.1 * t))) / len(freqs)
    return out


def ice(dur, rng, density=400, bright=1.0, fade=None):
    """Ice cracking: sparse ticks, each a tiny ring high up, thinning out as it goes."""
    n = int(dur * SR)
    out = [0.0] * n
    fade = fade or dur
    for _ in range(int(density * dur)):
        at = int(rng.random() ** 1.6 * n)
        f = rng.uniform(2200, 7000) * bright
        w = 2 * math.pi * min(f, SR * 0.45) / SR
        a = rng.uniform(0.3, 1.0) * math.exp(-at / SR / fade)
        L = int(rng.uniform(0.004, 0.018) * SR)
        for i in range(min(L, n - at)):
            out[at + i] += a * math.sin(w * i) * math.exp(-i / (L * 0.3))
    return out


def wind(dur, rng, lo=300, hi=1400, q=1.5, gusts=2.0):
    """Wind: noise through a band that wanders between lo and hi, swelling in slow gusts."""
    n = int(dur * SR)
    x = noise(n, rng)
    out = [0.0] * n
    low = band = 0.0
    p1, p2 = rng.uniform(0, 6.3), rng.uniform(0, 6.3)
    for i, v in enumerate(x):
        t = i / SR
        m = 0.5 + 0.5 * math.sin(2 * math.pi * gusts * t / dur + p1) * math.sin(1.3 * t + p2)
        f = lo * (hi / lo) ** m
        g = 2 * math.sin(math.pi * f / SR)
        high = v - low - band / q
        band += g * high
        low += g * band
        out[i] = band * (0.35 + 0.65 * m)
    return out


def knock(freq=160, dur=0.09, drop=0.5):
    """A dull knock of bone: a low sine that falls in pitch and dies at once."""
    n = int(dur * SR)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        ph += 2 * math.pi * freq * (1 - drop * t / dur) / SR
        out[i] = math.sin(ph) * math.exp(-t / (dur * 0.25))
    return out


def frost(x, rng, level=0.08, lo=2500):
    """Breath frosting in the air: bright noise that follows the sound's loudness."""
    hiss = biquad(biquad(noise(len(x), rng), 'high', lo), 'low', 6500)
    return times(hiss, [e * level * 4 for e in follow(x, 0.01, 0.12)])


def rms(x):
    return math.sqrt(sum(v * v for v in x) / max(1, len(x)))


def finish(x, ref, gain=1.0, longest=None):
    """As loud as the original (by RMS over its own length), softly limited where it would clip,
    the limiting not let to make it louder; trimmed of silence and faded out."""
    x = dc_block(x)
    cut = longest is not None and len(x) > longest
    x = x[:longest] if cut else x
    target = gain * rms(ref)
    g = target / max(1e-6, rms(x[:len(ref)] or x))
    for _ in range(6):
        y = [math.tanh(v * g) for v in x] if max(abs(v) for v in x) * g > 0.9 else [v * g for v in x]
        over = rms(y[:len(ref)] or y) / max(1e-6, target)
        if over < 1.04:
            break
        g /= over
    x = y
    while len(x) > len(ref) and abs(x[-1]) < 0.002:
        x.pop()
    f = min(len(x), int((0.25 if cut else 0.06) * SR))
    for i in range(f):
        x[len(x) - f + i] *= (1 - i / f) ** 2
    return x


# --- the recipes, by sound ---

def seconds(x):
    return len(x) / SR


def king_voice(x, rng):
    """The king himself: deeper, through a skull, in the cold."""
    v = hollow(speed(x, 0.84), 3.2, 0.5)
    v = biquad(v, 'peak', 900, 1.0, 3)
    v = mix(len(v), (v, 1.0, 0), (frost(v, rng, 0.03), 1.0, 0))
    return reverb(v, 0.7, 0.55, 0.28, 0.6)


def foe_voice(x, rng, wet=0.22):
    """A soldier of the winter army: his own voice, breath frosting, in a stone yard under snow."""
    v = biquad(x, 'highshelf', 4000, db=-4)
    v = mix(len(v), (v, 1.0, 0), (frost(v, rng, 0.04), 1.0, 0))
    return reverb(v, 0.72, 0.6, wet, 0.5)


def chant(x, rng):
    """The magicians' chant, as many voices in a long cold hall, with soul-light over it."""
    v = choir(speed(x, 0.9))
    glow = times(swell([523.3, 659.3, 784.0, 1046.5], seconds(v), 0.3), [min(1.0, e * 6) for e in follow(v, 0.05, 0.4)])
    v = mix(len(v), (v, 1.0, 0), (glow, 0.16, 0))
    return reverb(v, 0.88, 0.45, 0.38, 1.2)


def blow(x, rng, crack=1.0, low=160):
    """A blow that lands: the original, the knock of bone and a crack of ice."""
    n = len(x) + int(0.25 * SR)
    v = mix(n, (x, 1.0, 0), (knock(low, 0.09), 0.5, 0), (ice(0.22, rng, 260, 1.0, 0.05), 0.6 * crack, 0))
    return reverb(v, 0.55, 0.6, 0.12, 0.3)


def swing(x, rng, lo=1200, hi=3800):
    """A swing through the cold: the original thinned, and a gust shaped by it."""
    e = follow(x, 0.01, 0.06)
    gust = times(sweep(noise(len(x), rng), lo, hi, 1.4), [v * 3 for v in e])
    v = mix(len(x), (biquad(x, 'high', 250), 0.75, 0), (gust, 0.55, 0))
    return reverb(v, 0.5, 0.6, 0.1, 0.25)


def spell(x, rng, notes, sparkle=1.0, wet=0.3):
    """Magic: the original under a struck chord of bells and a sparkle of frost."""
    n = len(x) + int(0.6 * SR)
    v = mix(n, (biquad(x, 'low', 5000), 0.75, 0), (chord(notes, seconds(x) + 0.5, 0.9, 0.04), 0.3, 0),
            (ice(seconds(x), rng, 220, 1.2), 0.18 * sparkle, 0.02))
    return reverb(v, 0.8, 0.45, wet, 0.6)


def recipe(name, x, rng):
    D = seconds(x)
    if name in ('hurt1', 'exert1', 'aahh'):
        return king_voice(x, rng)
    if name == 'breathe':                     # his breath when weak: wind through the bones
        v = biquad(speed(x, 0.8), 'low', 2600)
        breath = times(wind(seconds(v), rng, 900, 3200, 2.0, 1.0), [min(1.0, e * 5) for e in follow(v, 0.05, 0.25)])
        return reverb(mix(len(v), (v, 0.8, 0), (breath, 0.5, 0)), 0.75, 0.6, 0.3, 0.7)
    if name in ('warcry', 'warcry2', 'gethim', 'dontlet', 'watchout', 'surround', 'hesmine', 'hold',
                'die', 'damn', 'aiiee', 'uff', 'koff', 'diehell'):
        return foe_voice(x, rng)
    if name == 'yes1':                        # a foe's glee at a pickup, and a chime for it
        v = foe_voice(x, rng)
        return mix(len(v), (v, 1.0, 0), (chord([1318.5, 1975.5], 0.5, 0.35), 0.12, 0.05))
    if name in ('omn', 'sanctos'):
        return chant(x, rng)
    if name == 'mort1':                       # the title's name, called through the skull in a hall
        v = hollow(speed(x, 0.88), 3.6, 0.45)
        v = mix(len(v) + int(0.5 * SR), (v, 1.0, 0), (wind(seconds(v) + 0.5, rng, 250, 900), 0.12, 0))
        return reverb(v, 0.88, 0.5, 0.4, 1.2)
    if name in ('hit1', 'hit4', 'glack'):
        return blow(x, rng)
    if name == 'axehit':                      # the blade biting: more ring, more ice
        v = blow(x, rng, 1.4, 220)
        return mix(len(v), (v, 1.0, 0), (bell(2100, 0.35, 0.18, (1, 2.32, 3.73, 5.1), (1, 0.6, 0.4, 0.2)), 0.12, 0))
    if name in ('whoosh04', 'swipe1'):
        return swing(x, rng)
    if name == 'arrow1':                      # the bolt whistling through the cold
        e = follow(x, 0.005, 0.05)
        whistle = times(biquad(noise(len(x), rng), 'band', 3100, 8), [v * 5 for v in e])
        return reverb(mix(len(x), (x, 0.85, 0), (whistle, 0.5, 0)), 0.5, 0.6, 0.1, 0.25)
    if name == 'whoosh':                      # a magician's cast: a gust, and a glint of soul-light
        v = swing(x, rng, 500, 2200)
        return mix(len(v), (v, 1.0, 0), (chord([1568.0, 2349.3], D, 0.4), 0.08, 0.08))
    if name == 'fireball':                    # the Dragon: soul-fire roaring up and crackling with frost
        n = len(x) + int(0.6 * SR)
        e = [min(1.0, v * 4) for v in follow(x, 0.02, 0.2)]
        roar = times(sweep(noise(len(x), rng), 350, 2600, 1.2), e)
        v = mix(n, (biquad(x, 'low', 4500), 0.7, 0), (roar, 0.35, 0), (ice(D, rng, 300, 0.9), 0.14, 0.05),
                (chord([659.3, 987.8, 1318.5], D, 0.7, 0.05), 0.18, 0))
        return reverb(v, 0.75, 0.5, 0.28, 0.6)
    if name == 'spell1':
        return spell(x, rng, [880.0, 1108.7, 1318.5])
    if name == 'spell2':
        return spell(x, rng, [740.0, 932.3, 1108.7], 1.3)
    if name == 'spell3':
        return spell(x, rng, [587.3, 880.0, 1174.7, 1480.0])
    if name == 'cannon2':                     # a blast: deeper, and the ice shattering after it
        n = int((D / 0.9 + 0.8) * SR)
        v = mix(n, (x, 0.8, 0), (biquad(speed(x, 0.7), 'low', 900), 0.6, 0), (ice(D + 0.4, rng, 900, 1.0, 0.35), 0.4, 0.03),
                (chord([2093.0, 2637.0, 3136.0, 3951.1], 0.8, 0.3, 0.09), 0.1, 0.12))
        return reverb(v, 0.82, 0.5, 0.3, 0.8)
    if name == 'whizz2':                      # out of a door: soul-mist rising, a chime as it takes shape
        e = [min(1.0, v * 5) for v in follow(x, 0.02, 0.15)]
        rise = times(sweep(noise(len(x), rng), 300, 2000, 2.0), e)
        v = mix(len(x) + int(0.5 * SR), (x, 0.6, 0), (rise, 0.45, 0), (chord([1046.5, 1568.0], 0.6, 0.35), 0.15, D * 0.6))
        return reverb(v, 0.8, 0.45, 0.3, 0.5)
    if name == 'phantom3':                    # power taking hold: voices, and a swell of gold
        v = choir(x)
        v = mix(len(v) + int(0.5 * SR), (v, 0.7, 0), (swell([392.0, 587.3, 784.0, 1174.7], D + 0.3, D * 0.4), 0.3, 0),
                (chord([1568.0, 2349.3], D, 0.5, 0.15), 0.08, 0.1))
        return reverb(v, 0.85, 0.4, 0.4, 0.9)
    if name == 'sharpen':                     # a blade drawn: a long ring of cold steel
        steel = bell(1900, 0.9, 0.45, (1, 1.67, 2.38, 3.17, 4.08), (1, 0.7, 0.5, 0.35, 0.2), 0.004)
        v = mix(len(x) + int(0.8 * SR), (x, 0.8, 0), (steel, 0.25, 0.02))
        return reverb(v, 0.7, 0.4, 0.2, 0.5)
    if name == 'click3':                      # a choice made: a tick of ice
        return mix(len(x) + int(0.18 * SR), (x, 0.6, 0), (chord([2637.0, 3951.1], 0.18, 0.08), 0.25, 0))
    if name == 'ball8':
        return mix(len(x) + int(0.1 * SR), (x, 0.8, 0), (bell(3520, 0.1, 0.04), 0.25, 0))
    if name == 'screech':                     # the angel's cry: higher, in a vault, with light over it
        v = mix(len(x), (x, 1.0, 0), (swell([1318.5, 1760.0, 2637.0], D, 0.2), 0.1, 0))
        return reverb(v, 0.88, 0.4, 0.35, 0.9)
    if name == 'wingflap':                    # wings beating snow from the air
        puff = times(biquad(noise(len(x), rng), 'band', 1800, 0.8), [min(1.0, v * 4) for v in follow(x, 0.01, 0.1)])
        return reverb(mix(len(x), (x, 1.0, 0), (puff, 0.25, 0)), 0.7, 0.55, 0.22, 0.5)
    if name == 'foghorn':                     # into the Mortuum: the horn, deeper, and a great bell tolling
        v = speed(x, 0.85)
        toll = bell(98.0, seconds(v) + 1.0, 2.2, (1, 2.0, 2.4, 3.0, 4.2, 5.4), (1, 0.7, 0.45, 0.4, 0.25, 0.15), 0.004)
        v = mix(len(v) + int(1.0 * SR), (v, 0.8, 0), (toll, 0.45, 0), (wind(seconds(v) + 1.0, rng, 200, 800, 1.2), 0.1, 0))
        return reverb(v, 0.9, 0.5, 0.35, 1.4)
    if name == 'ominous':
        v = speed(x, 0.88)
        v = mix(len(v) + int(0.6 * SR), (v, 1.0, 0), (wind(seconds(v) + 0.6, rng, 200, 700, 1.2), 0.14, 0))
        return reverb(v, 0.9, 0.5, 0.4, 1.2)
    if name == 'fluxboil':                    # the game over's churn, freezing over
        v = speed(x, 0.9)
        return reverb(mix(len(v), (v, 1.0, 0), (ice(seconds(v), rng, 320, 0.8), 0.25, 0)), 0.8, 0.5, 0.3, 0.6)
    if name == 'crowdchr':                    # the winner's cheer, and bells pealing for him
        peal = chord([1318.5, 1174.7, 987.8, 880.0, 1318.5, 987.8], 0.9, 0.6, 0.16)
        v = mix(len(x) + int(1.0 * SR), (x, 1.0, 0), (peal, 0.2, 0.1))
        return reverb(v, 0.82, 0.45, 0.3, 0.8)
    return reverb(x, 0.7, 0.55, 0.2, 0.4)      # anything new: the cold yard at least


def main():
    data = sys.argv[1] if len(sys.argv) > 1 else 'web/data'
    src, dst = os.path.join(data, 'sounds'), os.path.join(data, 'sounds_king')
    if not os.path.isdir(src):
        sys.exit(f'{src} not found: run `npm run export` first')
    os.makedirs(dst, exist_ok=True)
    for f in sorted(os.listdir(src)):
        if not f.lower().endswith('.wav'):
            continue
        name = os.path.splitext(f)[0].split('_', 1)[-1]
        x = load(os.path.join(src, f))
        rng = random.Random(zlib.crc32(name.encode()))
        y = finish(recipe(name, x, rng), x, longest=len(x) + int(1.6 * SR))
        save(os.path.join(dst, f), y)
        print(f'{f:20s} {len(x) / SR:5.2f}s -> {len(y) / SR:5.2f}s')


if __name__ == '__main__':
    main()
