# Klik & Play standalone game format (as found in Mortuum, KNP runtime 1995)

Work in progress. Offsets are little-endian. "Frame" = a KNP level/screen.

## Banks (`.IMG`, `.SND`, `.MTF`): done

`u32 count`, then `count` x (`u32 offset`, `u32 size`); offset 0 = empty slot. Handles are indices.

- **Image** (24-byte header): u16 checksum, u32 refcount, u32 data size, u16 w, u16 h,
  u8 mode (3), u8 flags, i16 hotspot x/y, i16 action point x/y. Pixels are 8-bit palette
  indices, RLE over the whole image: `n<0x80` repeat next byte n times; `n>=0x80` copy n&0x7f
  literal bytes. Index 0 is transparent.
- **Sound**: u16 checksum, u32 refcount, u32 size, char[12] name, then a PCM format block
  (mono 11025 Hz 8-bit), u32 data length, samples.
- **Font**: 14-byte header, then a 16-bit LOGFONT.

## `.GAM`

| offset | what |
|---|---|
| 0x000 | `"GAME"`, u16 version 0x0126, name (char[]), author at 0x56 |
| 0x0f8 | u16 window width (800), u16 height (600) |
| 0x10a | control keys (VK codes: up/down/left/right/fire1/fire2 ...) |
| 0x158 | u32 offset of preview DIB (BITMAPINFOHEADER 128x96x8 + **the game palette**) |
| 0x15c | u16 frame count (12) |
| 0x162 | u32 offset of program icon |
| 0x166 | u32 x frame count: frame offsets |

### Frame

Header: u16 ?(39), u16 ?(66, instance count?), u16 width, u16 height, u32 background colour, ...
Then object definition records, then a table (u16 n, n x i32), then instance records, then
events (not decoded yet).

**Object definition record** (64-byte header, then payload), offsets from record start:

| off | what |
|---|---|
| +0 | char[24] name |
| +24 | u32 colour 1, +28 u32 colour 2 (quick backdrop fill) |
| +32 | u16 fill type, +34 u16 w (or x), +36 u16 h (or y) |
| +40 | u16 flags? (0x7fff for score) |
| +42 | u16 type: 0 quick backdrop, 1 backdrop, 2 active, 3 text, 5 score, 7 counter |
| +44 | u16 ?, +46 u16 class id?, +48 u16 ? |
| +50 | u16 object index (among non-backdrop objects) |
| +52 | u16 ? |
| +58 | u32 absolute file offset of this record (editor pointer) |
| +62 | u16 payload-specific |
| +64 | payload: backdrop = image (bank image format); active = movement params, animation table
| | (frames are handles into `.IMG`), editor icon; text = font, string, editor icon |

**Instance record** (32 bytes): u16 def id, i16 x, i16 y, u16 type, u16 ?, u16 ?, u16 object
index, u16 ?, 16 bytes type-specific (backdrop colours/fill/size), u16 0xffff.
