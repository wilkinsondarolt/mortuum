"""Readers for Klik & Play (1994-95) standalone game files, as used by Mortuum.

A KNP standalone game is a runtime (KNPS.DLL + a stub EXE) plus four data files:

  NAME.GAM  game: header, icon, preview bitmap + palette, then the frames (levels)
  NAME.IMG  image bank
  NAME.SND  sound bank
  NAME.MTF  font bank

The three banks share one layout: u32 count, then `count` entries of
(u32 offset, u32 size). An offset of 0 is an empty slot. Everything is little-endian.
"""

import struct

U16 = struct.Struct('<H')
I16 = struct.Struct('<h')
U32 = struct.Struct('<I')


def u16(d, o):
    return U16.unpack_from(d, o)[0]


def i16(d, o):
    return I16.unpack_from(d, o)[0]


def u32(d, o):
    return U32.unpack_from(d, o)[0]


def read_bank(path):
    """Return a list indexed by handle: bytes of the entry, or None for empty slots."""
    d = open(path, 'rb').read()
    n = u32(d, 0)
    out = []
    for i in range(n):
        off, size = struct.unpack_from('<II', d, 4 + 8 * i)
        out.append(d[off:off + size] if off else None)
    return out


# --- images ------------------------------------------------------------------

class Image:
    """Image bank entry.

    Header (24 bytes):
      0  u16 checksum
      2  u32 reference count
      6  u32 size of the pixel data that follows the header
     10  u16 width
     12  u16 height
     14  u8  mode (3 = 8-bit RLE)
     15  u8  flags
     16  i16 hotspot x,  18 i16 hotspot y
     20  i16 action point x,  22 i16 action point y
    Pixels: 8-bit palette indices, RLE over the whole image (runs cross rows):
      n < 0x80  -> repeat the next byte n times
      n >= 0x80 -> copy the next (n & 0x7f) bytes
    Index 0 is transparent for sprites.
    """

    def __init__(self, raw):
        self.checksum = u16(raw, 0)
        self.refs = u32(raw, 2)
        self.width = u16(raw, 10)
        self.height = u16(raw, 12)
        self.mode = raw[14]
        self.flags = raw[15]
        self.hotspot = (i16(raw, 16), i16(raw, 18))
        self.action = (i16(raw, 20), i16(raw, 22))
        self.data = raw[24:24 + u32(raw, 6)]

    def pixels(self):
        # rows are padded to an even number of pixels
        stride = self.width + (self.width & 1)
        want = stride * self.height
        out = bytearray()
        d, i = self.data, 0
        while i < len(d) and len(out) < want:
            n = d[i]
            i += 1
            if n & 0x80:
                n &= 0x7f
                out += d[i:i + n]
                i += n
            else:
                out += bytes([d[i]]) * n
                i += 1
        if len(out) < want:
            out += bytes(want - len(out))
        if stride == self.width:
            return bytes(out[:want])
        return b''.join(out[y * stride:y * stride + self.width] for y in range(self.height))


# --- sounds ------------------------------------------------------------------

class Sound:
    """Sound bank entry.

      0  u16 checksum
      2  u32 reference count
      6  u32 size of what follows the name
     10  char[12] name (NUL-terminated, rest is garbage)
     22  ... the remainder is a WAV-like blob; we search for the PCM format block.
    """

    def __init__(self, raw):
        self.raw = raw
        self.checksum = u16(raw, 0)
        self.refs = u32(raw, 2)
        self.name = raw[10:22].split(b'\0')[0].decode('latin-1')

    def wav(self):
        """Return a standard RIFF/WAVE file."""
        raw = self.raw
        # PCMWAVEFORMAT: tag=1, channels, rate, byterate, align, bits
        for fo in range(22, min(len(raw) - 16, 80)):
            tag, ch, rate, brate, align, bits = struct.unpack_from('<HHIIHH', raw, fo)
            if tag == 1 and ch in (1, 2) and 4000 <= rate <= 48000 and bits in (8, 16) \
                    and brate == rate * align:
                break
        else:
            raise ValueError('no PCM format block in sound %r' % self.name)
        fmt = raw[fo:fo + 16]
        dlen = u32(raw, fo + 16)
        data = raw[fo + 20:fo + 20 + dlen]
        return (b'RIFF' + U32.pack(36 + len(data)) + b'WAVE'
                + b'fmt ' + U32.pack(16) + fmt
                + b'data' + U32.pack(len(data)) + data)


# --- fonts -------------------------------------------------------------------

class Font:
    """Font bank entry: 14-byte header then a 16-bit Windows LOGFONT."""

    def __init__(self, raw):
        self.raw = raw
        lf = 14  # 16-bit LOGFONT
        (self.height, self.width, self.escapement, self.orientation, self.weight) = \
            struct.unpack_from('<hhhhh', raw, lf)
        self.italic, self.underline, self.strikeout = raw[lf + 10], raw[lf + 11], raw[lf + 12]
        self.face = raw[lf + 18:lf + 50].split(b'\0')[0].decode('latin-1')


# --- game file ----------------------------------------------------------------

def read_palette(gam):
    """The preview DIB's colour table (BITMAPINFOHEADER at the offset in the header)."""
    dib = u32(gam, 0x158)
    assert u32(gam, dib) == 40, 'expected BITMAPINFOHEADER'
    pal = []
    for i in range(256):
        b, g, r, _ = gam[dib + 40 + 4 * i: dib + 44 + 4 * i]
        pal.append((r, g, b))
    return pal


def icon_offset(gam):
    return u32(gam, 0x162)


def frame_offsets(gam):
    n = u16(gam, 0x15c)
    return [u32(gam, 0x166 + 4 * i) for i in range(n)]


# --- frames -------------------------------------------------------------------

OBJ_TYPES = {0: 'quick_backdrop', 1: 'backdrop', 2: 'active', 3: 'text', 4: 'question',
             5: 'score', 6: 'lives', 7: 'counter', 0xff: 'deleted'}


def _name(b):
    return b.split(b'\0')[0].decode('latin-1')


def parse_frame(f, base=0):
    """Split one frame into header fields, object definitions, instances and raw events.

    `f` is the frame's bytes. Offsets in the result are relative to the frame start.
    """
    fr = {
        'width': u16(f, 4), 'height': u16(f, 6),
        'name': _name(f[8:40]), 'password': _name(f[0x28:0x34]),
        'number': u16(f, 0x34),
        'n_instances': u16(f, 0x70), 'n_defs': u16(f, 0x76),
    }
    p = 0x7c
    defs = []
    for d in range(fr['n_defs']):
        rec = {'index': d, 'offset': p, 'name': _name(f[p:p + 24]),
               'color1': u32(f, p + 24), 'color2': u32(f, p + 28),
               'fill': u16(f, p + 32), 'w': u16(f, p + 34), 'h': u16(f, p + 36),
               'flags40': u16(f, p + 40), 'type_raw': u16(f, p + 42),
               'f44': u16(f, p + 44), 'class_id': u16(f, p + 46), 'f48': u16(f, p + 48),
               'obj_index': u16(f, p + 50), 'f52': u16(f, p + 52),
               'f54': u16(f, p + 54), 'f56': u16(f, p + 56)}
        t = rec['type_raw'] & 0xff
        rec['type'] = OBJ_TYPES.get(t, t)
        if rec['type_raw'] == 0xfff:
            rec['type'] = 'deleted'
            defs.append(rec)
            p += 62
            continue
        bs = u16(f, p + 62)
        rec['block'] = f[p + 62:p + 62 + bs]
        ip = p + 62 + bs
        isz = u32(f, ip + 6)
        rec['image'] = f[ip:ip + 24 + isz]   # editor icon (<= 30x30); a backdrop's picture is bank image f54
        p = ip + 24 + isz
        defs.append(rec)
    fr['defs'] = defs
    n = u16(f, p)
    fr['table'] = [struct.unpack_from('<i', f, p + 2 + 4 * i)[0] for i in range(n)]
    p += 2 + 4 * n
    insts = []
    for k in range(fr['n_instances']):
        q = p + 32 * k
        insts.append({'def': u16(f, q), 'x': i16(f, q + 2), 'y': i16(f, q + 4),
                      'type': u16(f, q + 6), 'f8': u16(f, q + 8), 'f10': u16(f, q + 10),
                      'obj_index': u16(f, q + 12), 'f14': u16(f, q + 14),
                      'extra': f[q + 16:q + 32]})
    fr['instances'] = insts
    p += 32 * fr['n_instances']
    fr['events_offset'] = p
    fr['events_raw'] = f[p:]
    return fr


def frames(gam):
    offs = frame_offsets(gam) + [len(gam)]
    return [parse_frame(gam[offs[i]:offs[i + 1]]) for i in range(len(offs) - 1)]


# --- events -------------------------------------------------------------------
#
# The event list starts with b'Fra\0', u16 version (0x113), u16 byte length of the groups.
# Group: i16 -size, u8 n_conditions, u8 n_actions, 6 bytes (u16 flags, ...), then the items.
# Condition: u16 size, s8 object type, s8 num, u16 object (def index), u16 object list,
#            u8 flags, u8 flags2, u8 n_params, u8 def type, u16 identifier (0x8000|n), params.
# Action:    same without the identifier; num is unsigned.
# Parameter: u16 size, u16 code, data.

def s8(b):
    return b - 256 if b > 127 else b


def parse_expression(d, o, end):
    """Expression tokens until the (0, 0) terminator.

    Operand tokens are 10 bytes: s8 type, u8 num, then u16 oi, u16 oil (objects) or 4 unused
    bytes, then i32 value (constants). Operators are 2 bytes: 0, op.
    """
    toks = []
    while o + 2 <= end:
        t, n = s8(d[o]), d[o + 1]
        if t == 0:
            if n == 0:
                break
            toks.append({'op': n})          # 2 +, 4 -, 6 *, 8 /, 10 mod, ...
            o += 2
        elif t == -1:
            toks.append({'sys': n, 'value': struct.unpack_from('<i', d, o + 6)[0]})
            o += 10
        else:
            toks.append({'obj_type': t, 'num': n, 'oi': u16(d, o + 2), 'oil': u16(d, o + 4)})
            o += 10   # every operand token is 10 bytes; operators are 2
    return toks


def parse_position(d, o):
    return {'parent': i16(d, o), 'flags': u16(d, o + 2), 'x': i16(d, o + 4),
            'y': i16(d, o + 6), 'slope': i16(d, o + 8), 'angle': i16(d, o + 10),
            'dir': u32(d, o + 12), 'type_parent': i16(d, o + 16), 'oil': u16(d, o + 18)}


def parse_param(d, o):
    size, code = u16(d, o), u16(d, o + 2)
    b = o + 4
    p = {'code': code}
    if code == 1:                 # OBJECT
        p.update(oil=u16(d, b), oi=u16(d, b + 2))
    elif code in (2, 13):         # TIME / EVERY, hundredths of a second
        p.update(value=u32(d, b), value2=u32(d, b + 4))
    elif code in (3, 26, 14):     # SHORT / FRAME / KEY
        p.update(value=u16(d, b))
    elif code == 6:               # SAMPLE
        p.update(handle=u16(d, b), flags=u16(d, b + 2), name=_name(d[b + 6:b + 18]))
    elif code in (9, 18):         # CREATE / SHOOT
        p.update(position=parse_position(d, b), instance=u16(d, b + 22), oi=u16(d, b + 24))
        if code == 18:
            p['speed'] = u16(d, b + 30)
    elif code == 10:              # animation
        p.update(value=u16(d, b), name=_name(d[b + 2:b + 34]))
    elif code in (16, 30):        # POSITION
        p.update(position=parse_position(d, b))
    elif code == 19:              # ZONE
        p.update(x1=i16(d, b), y1=i16(d, b + 2), x2=i16(d, b + 4), y2=i16(d, b + 6))
    elif code in (22, 23):        # EXPRESSION / COMPARISON
        p.update(comparison=u16(d, b), expr=parse_expression(d, b + 2, o + size))
    elif code == 24:              # COLOUR
        p.update(value=u32(d, b))
    elif code in (29, 31, 32):    # NEWDIRECTION mask / TEXTNUMBER / CLICK
        p.update(value=u32(d, b))
    else:
        p['raw'] = d[b:o + size].hex()
    return p, o + size


def parse_events(raw):
    assert raw[:4] == b'Fra\0', raw[:8]
    p = 8
    groups = []
    while p + 2 <= len(raw) and i16(raw, p) < 0:
        size = -i16(raw, p)
        nc, na = raw[p + 2], raw[p + 3]
        grp = {'flags': u16(raw, p + 4), 'hdr': raw[p + 4:p + 10].hex(), 'conditions': [], 'actions': []}
        q = p + 10
        for k in range(nc + na):
            cond = k < nc
            s = u16(raw, q)
            it = {'type': s8(raw[q + 2]), 'num': s8(raw[q + 3]) if cond else raw[q + 3],
                  'oi': u16(raw, q + 4), 'oil': u16(raw, q + 6),
                  'flags': raw[q + 8], 'flags2': raw[q + 9], 'def_type': raw[q + 11]}
            np_ = raw[q + 10]
            pq = q + 14 if cond else q + 12
            if cond:
                it['id'] = u16(raw, q + 12)
            it['params'] = []
            for _ in range(np_):
                prm, pq = parse_param(raw, pq)
                it['params'].append(prm)
            (grp['conditions'] if cond else grp['actions']).append(it)
            q += s
        assert q == p + size
        groups.append(grp)
        p += size
    return groups, raw[p:]
