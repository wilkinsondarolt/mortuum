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
        want = self.width * self.height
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
        return bytes(out[:want])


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
