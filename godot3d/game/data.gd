# The exported 1995 game (web/data: game.json, atlas, sounds), read for the 3D remake: each level's
# picture becomes the arena's floor and wall texture, its obstacle pixels become stone blocks,
# and its doors and magicians are where enemies come from.
class_name GameData
extends RefCounted

const ARENA_W := 695               # the 2D arena in pixels; the HUD panel was to the right
const ARENA_H := 600
const PX := 1.0 / 16.0             # world units per original pixel
const CELL := 8                    # obstacle grid cell, in pixels

var dir: String
var game: Dictionary
var sheets: Array[Image] = []
var _backgrounds := {}
var _grids := {}


static func find_dir() -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--data")
	var tries: Array[String] = []
	if i >= 0 and i + 1 < args.size(): tries.append(args[i + 1])
	if OS.get_environment("MORTUUM_DATA") != "": tries.append(OS.get_environment("MORTUUM_DATA"))
	tries.append(OS.get_executable_path().get_base_dir().path_join("data"))
	tries.append(ProjectSettings.globalize_path("res://").path_join("../web/data").simplify_path())
	for t in tries:
		if FileAccess.file_exists(t.path_join("game.json")): return t
	return ""


func _init(data_dir: String) -> void:
	dir = data_dir
	game = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("game.json")))
	for i in int(game.sheets):
		var im := Image.load_from_file(dir.path_join("atlas_%d.png" % i))
		im.convert(Image.FORMAT_RGBA8)
		sheets.append(im)


func frame(level: int) -> Dictionary:
	return game.frames[level + 1]


func level_name(level: int) -> String:
	return String(frame(level).name)


# What the level announces when it begins, like "Level 1:  Cruentus' Tomb".
# A text of the level whose first words are `prefix`, on one line, or "".
func level_text(level: int, prefix: String) -> String:
	for def in frame(level).objects:
		if def != null and def.type == "text" and String(def.name).begins_with(prefix):
			return String(def.text.paragraphs[0].text).replace("\r", "").replace("\n", " ").strip_edges()
	return ""


func level_title(level: int) -> String:
	for def in frame(level).objects:
		if def != null and def.type == "text" and String(def.name).begins_with("Level"):
			return String(def.text.paragraphs[0].text).replace("\r", "").replace("\n", " ").replace("  ", " ").strip_edges()
	return "Level %d: %s" % [level, level_name(level)]


# A little-endian number from an instance's 'extra' hex bytes.
static func extra_le(inst: Dictionary, byte: int, size: int) -> int:
	var ex := String(inst.extra)
	var v := 0
	for i in range(size - 1, -1, -1): v = (v << 8) | ex.substr((byte + i) * 2, 2).hex_to_int()
	return v


static func placed(inst: Dictionary) -> bool:
	return String(inst.extra).substr(28, 4).hex_to_int() == 0xffff


static func to_world(px: float, py: float) -> Vector3:
	return Vector3(px * PX, 0, py * PX)


# The active objects a level places at the start: [[name, Vector3], ...]
func actives(level: int) -> Array:
	var fr := frame(level)
	var out := []
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "active" or not placed(inst): continue
		out.append([String(def.name).strip_edges(), to_world(inst.x, inst.y)])
	return out


# --- the level's picture ---

static func colorref(c: int) -> Color:
	return Color8(c & 255, (c >> 8) & 255, (c >> 16) & 255)


func _blend(dst: Image, id: String, x: int, y: int, clip := Rect2i()) -> void:
	var g = game.images.get(id)
	if g == null: return
	var src := Rect2i(int(g.x), int(g.y), int(g.w), int(g.h))
	var at := Vector2i(x, y)
	if clip.size != Vector2i.ZERO:
		var r := Rect2i(at, src.size).intersection(clip)
		if r.size.x <= 0 or r.size.y <= 0: return
		src = Rect2i(src.position + (r.position - at), r.size)
		at = r.position
	dst.blend_rect(sheets[int(g.s)], src, at)


func _draw_backdrop(dst: Image, def: Dictionary, x: int, y: int) -> void:
	if def.type == "backdrop":
		var g = game.images.get(def.image)
		if g: _blend(dst, def.image, x - int(g.hx), y - int(g.hy))
		return
	var w := int(def.w)
	var h := int(def.h)
	if int(def.fill) == 1:
		var g = game.images.get(def.image)
		if g == null: return
		for ty in range(y, y + h, int(g.h)):
			for tx in range(x, x + w, int(g.w)):
				_blend(dst, def.image, tx, ty, Rect2i(x, y, w, h))
	elif int(def.fill) == 2:
		var c1 := colorref(int(def.color1))
		var c2 := colorref(int(def.color2))
		for r in h: dst.fill_rect(Rect2i(x, y + r, w, 1), c1.lerp(c2, float(r) / max(1, h - 1)))
	else:
		dst.fill_rect(Rect2i(x, y, w, h), colorref(int(def.color1)))


func _backdrops(level: int, only_obstacles: bool) -> Image:
	var img := Image.create_empty(800, 600, false, Image.FORMAT_RGBA8)
	if not only_obstacles: img.fill(Color.BLACK)
	var fr := frame(level)
	for inst in fr.instances:
		if not placed(inst): continue
		var def = fr.objects[int(inst.def)]
		if def == null or not (def.type == "backdrop" or def.type == "quick_backdrop"): continue
		if only_obstacles and not def.obstacle: continue
		_draw_backdrop(img, def, int(inst.x), int(inst.y))
	return img


# The arena part of the level's picture, to lay on the floor and the walls.
func background(level: int) -> Image:
	if not _backgrounds.has(level):
		_backgrounds[level] = _backdrops(level, false).get_region(Rect2i(0, 0, ARENA_W, ARENA_H))
	return _backgrounds[level]


# Which CELL x CELL squares of the arena are wall: mostly-solid squares of the obstacle pixels.
# Returns { w, h, solid: PackedByteArray }.
func grid(level: int) -> Dictionary:
	if not _grids.has(level):
		var px := _backdrops(level, true).get_data()
		var gw := ceili(float(ARENA_W) / CELL)
		var gh := ceili(float(ARENA_H) / CELL)
		var solid := PackedByteArray()
		solid.resize(gw * gh)
		for cy in gh:
			for cx in gw:
				var n := 0
				var total := 0
				for y in range(cy * CELL, min((cy + 1) * CELL, ARENA_H)):
					for x in range(cx * CELL, min((cx + 1) * CELL, ARENA_W)):
						total += 1
						if px[(y * 800 + x) * 4 + 3] > 0: n += 1
				solid[cy * gw + cx] = 1 if n * 2 >= total else 0
		_grids[level] = { w = gw, h = gh, solid = solid }
	return _grids[level]


# --- sounds: 8-bit PCM with odd-sized chunks that Godot's own loader trips over ---

# The game's sounds by name; in the king's look the ones tools/sound_king.py made from them, where
# it has (each falls back on the original).
func sound_streams(king := false) -> Dictionary:
	var out := {}
	for h in game.sounds:
		var s: Dictionary = game.sounds[h]
		var path := dir.path_join(s.file)
		var his := dir.path_join(String(s.file).replace("sounds/", "sounds_king/"))
		var w := _wav(his if king and FileAccess.file_exists(his) else path)
		if w: out[s.name] = w
	return out


static func _wav(path: String) -> AudioStreamWAV:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 12 or b.slice(0, 4).get_string_from_ascii() != "RIFF": return null
	var pos := 12
	var channels := 1
	var rate := 11025
	var bits := 8
	var pcm := PackedByteArray()
	while pos + 8 <= b.size():
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var size := b.decode_u32(pos + 4)
		if id == "fmt ":
			channels = b.decode_u16(pos + 10); rate = b.decode_u32(pos + 12); bits = b.decode_u16(pos + 22)
		elif id == "data":
			pcm = b.slice(pos + 8, min(b.size(), pos + 8 + size))
		pos += 8 + size + (size & 1)
	if pcm.is_empty(): return null
	var w := AudioStreamWAV.new()
	w.mix_rate = rate
	w.stereo = channels == 2
	if bits == 8:
		for i in pcm.size(): pcm[i] ^= 0x80
		w.format = AudioStreamWAV.FORMAT_8_BITS
	else:
		w.format = AudioStreamWAV.FORMAT_16_BITS
	w.data = pcm
	return w
