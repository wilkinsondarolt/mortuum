# Klik & Play standalone game format

This is the format as found in Mortuum (`MORT10.GAM` and friends, Klik & Play runtime, 1995).
All values are little-endian. A "frame" is a Klik & Play level or screen. Offsets marked "?"
are guesses or unknown.

A standalone game consists of:
- `MORT10.EXE`: a 16-bit NE executable that holds the event interpreter.
- `KNPS.DLL`: graphics and sound only.
- `.GAM`: frames, objects and events.
- `.IMG`, `.SND`, `.MTF`: banks of images, sounds and fonts.

The readers are in `tools/knp.py` and `tools/export.py`. Readable event listings for every frame
are in `docs/events/`.

## Banks (`.IMG`, `.SND`, `.MTF`)

A bank starts with a `u32` count, then `count` × (`u32` offset, `u32` size). An offset of 0 marks
an empty slot. A handle is an index into this table.

- **Image.** The entry starts with a 24-byte header:
  - `u16` checksum, `u32` reference count, `u32` data size
  - `u16` width, `u16` height
  - `u8` mode (3), `u8` flags
  - `i16` hotspot x and y, `i16` action point x and y

  Pixels are 8-bit palette indices, run-length encoded over the whole image: a byte `n < 0x80`
  repeats the next byte `n` times, and `n >= 0x80` copies `n & 0x7f` literal bytes. Runs cross
  rows. **Rows are padded to an even number of pixels.** Index 0 is transparent.
- **Sound.** `u16` checksum, `u32` reference count, `u32` size, `char[12]` name, then a PCM
  format block (mono, 11025 Hz, 8-bit), `u32` data length, then the samples.
- **Font.** A 14-byte header, then a 16-bit `LOGFONT`.

## `.GAM` header

| offset | what |
|---|---|
| 0x000 | `"GAME"`, `u16` version 0x0126, game name; author at 0x56 |
| 0x0f8 | `u16` window width (800), `u16` height (600) |
| 0x10a | control keys (VK codes) |
| 0x158 | `u32` offset of the preview DIB; its palette is the game palette |
| 0x15c | `u16` frame count (12) |
| 0x162 | `u32` offset of the program icon |
| 0x166 | `u32` × frame count: frame offsets |
| 0x566 | `u16` × frame count: frame handles. `JumpToFrame(n)` goes to `handles[n]` |

## Frame

| offset | what |
|---|---|
| +0x08 | `char[32]` name |
| +0x34 | frame number |
| +0x70 | instance count |
| +0x76 | object definition count |
| +0x7c | object definitions, one after another |

The object definitions are followed by:
1. A table: `u16 n`, then `n` × `i32`.
2. Instance records.
3. The events.
4. A tail of about 4.5 KB (not decoded).

### Object definition

| off | what |
|---|---|
| +0 | `char[24]` name |
| +24 | `u32` colour 1, +28 `u32` colour 2 (quick backdrop colours, as COLORREF) |
| +32 | `u16` fill (0 solid, 1 tiled motif, 2 vertical gradient), +34 `u16` w, +36 `u16` h |
| +40 | `u16` flags |
| +42 | `u16` type. Low byte: 0 quick backdrop, 1 backdrop, 2 active, 3 text, 5 score, 7 counter. 0x0fff marks a deleted record: 62 bytes with no payload. Flag 0x100 means obstacle; 0x800 means hidden |
| +46 | `u16` class id |
| +50 | `u16` object index |
| +54 | `u16` backdrop picture: an image bank handle, 0xffff for none (a plain or gradient fill). Placed by its top-left corner; the bank image's hotspot does not apply |
| +58 | `u32` file offset of this record (an editor pointer) |
| +62 | `u16` block size (the count includes this field), then the block |

After the block every record carries an image (24 bytes of header plus the data). It is only the editor icon, scaled to fit 30×30; a backdrop's real picture is the bank image at +54.

Offsets in the blocks below are relative to the start of the block.

**Active**
- +6: offset of the animation section.
- +18: movement record. `u16` size, +2 player (1 = keyboard), +4 type, +6 move at start, and
  parameters from +10. The types are:
  - 0, static.
  - 2, race car: directions, speed, acceleration, deceleration, rotation, ?, ?, reverse allowed.
  - 3, eight directions: initial directions, speed, acceleration, deceleration, speed 2,
    directions.
  - 4, ball: directions, speed, randomizer, angles, security, deceleration.
  - 5, path: header (step count at +4, min/max speed, loop/reposition/reverse), then 14-byte
    steps (speed, direction, dx, dy, cos, sin, length, pause).
- Animation section (at offset B): `u16` size, `u16` offset, then `i16` × 16 animation offsets
  relative to B. Each animation has `i16` × 32 direction offsets relative to the animation.
  Each direction has:
  - `u8` min speed, `u8` max speed
  - `u16` repeat (0 = loop forever), `u16` loop-back frame, `u16` frame count
  - the frame image handles

Animations 0 and 1 are "Stopped" and "Walking"; the runtime picks between them from the speed.
Directions are 32 steps of 11.25°: 0 points right, and they count counter-clockwise.

**Counter.** The movement record at +18 is followed, at `ms`, by:
- `i32` initial value at `ms`+2, `i32` minimum at +6, `i32` maximum at +10.
- `u16` display at +16: 0 hidden, 1 digits, 2 bar, 4 one image per value.
- For displays 1 and 4: `u16` count at +20, then the image handles (digits are 0–9, then minus).

**Score.** +10 and +12 point at two image records, each: `u16` size, `u16` player, `u16` display,
`u16 n`, then the handles. The second record holds the digits that are drawn.

**Text.** At +18: `u16` size, `u16` alignment(?), `u16` paragraph count, then the paragraph
offsets. Each paragraph is:
- `u16` record size, `u16` font handle (`.MTF`), `u32` COLORREF, `u16` flags
- the text

### Instance record (32 bytes)

| off | what |
|---|---|
| +0 | `u16` definition index |
| +2 | `i16` x, `i16` y |
| +6 | `u16` type |
| +12 | `u16` object index |
| +16 | 16 bytes of type-specific data. Text and bar counters hold colour 1, colour 2, w, h |

The instance is created when the frame starts only if the last `u16` is 0xffff. Otherwise it is
a template for "create object" actions.

## Events

The block starts with `"Fra\0"`, `u16` 0x113 and `u16` byte length, then a list of groups.

**Group.** `i16` −size, `u8` condition count, `u8` action count, 6 bytes, then the conditions and
the actions.

**Condition.** `u16` size, `s8` object type, `s8` number, `u16` object (definition index or
player), `u16` oil, `u8` flags, `u8` flags 2, `u8` parameter count, `u8` def type,
`u16` id (0x8000 | n), then the parameters. An action has the same layout without the id; its
number is unsigned.

**Parameter.** `u16` size, `u16` code, data. Expressions (codes 22 and 23) start with a `u16`
comparison (0 =, 1 <>, 2 <=, 3 <, 4 >=, 5 >), followed by tokens:
- An operand is 10 bytes: `s8` type, `u8` number, `u16` object, `u16` oil, `i32` value
  (used by constants).
- An operator is 2 bytes: 0, then the operator (2 +, 4 −, 6 ×, 8 ÷, 10 mod).
- The pair (0, 0) ends the expression.

For player conditions, actions and expressions (type −7), the object field is the player
(0–3). Each of the four players has a score and lives. Mortuum uses the spare players to carry
the level number, strength and souls between frames.

Timers are in milliseconds. The runtime updates 50 times a second, and speeds are in 1/8 pixel
per update.

The meanings decoded so far are in `tools/knp_names.py`. Things worth knowing:
- Active expression 7 is value A, 10 the direction, 11 value B and 12 value C.
- Expression 6 is the object count, and 3 the speed.
