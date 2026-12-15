# The exported game (web/data: game.json, atlas sheets, sounds), read once and shared.
#
# Collision masks are packed 32 pixels to an int, leftmost pixel in the lowest bit, so a mask
# test is a few ANDs a row instead of a loop over every pixel.
class_name GameData
extends RefCounted

const OBSTACLE_WORDS := 25          # 800 pixels a row, 32 to a word

class Img:
	var id: String
	var s: int
	var x: int
	var y: int
	var w: int
	var h: int
	var hx: int
	var hy: int
	var ax: int                     # the action point, where shots leave from
	var ay: int
	var words: int                  # ints per mask row
	var rows: PackedInt64Array      # h * words, empty until first needed

var dir: String
var game: Dictionary
var sheets: Array[Image] = []
var images := {}                    # id -> Img
var defs_cache := {}                # frame index -> {name -> def}
var backgrounds := {}               # frame index -> Image
var obstacles := {}                 # frame index -> PackedInt64Array (600 * OBSTACLE_WORDS)
var reach := 0                      # how far any sprite's pixels reach from its hotspot
var obstacle_sums := {}             # frame index -> summed-area table, 801 * 601


# Where the exported data lives: --data DIR, $MORTUUM_DATA, data/ next to the executable, or
# ../web/data next to this project (where `npm run export` writes it).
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
	for id in game.images:
		var g: Dictionary = game.images[id]
		var im := Img.new()
		im.id = id
		im.s = int(g.s); im.x = int(g.x); im.y = int(g.y); im.w = int(g.w); im.h = int(g.h)
		im.hx = int(g.hx); im.hy = int(g.hy)
		im.ax = int(g.ax); im.ay = int(g.ay)
		im.words = (im.w + 31) >> 5
		images[id] = im
	for fr in game.frames:
		for o in fr.objects:
			if o != null and o.has("animations"):
				o["anims"] = _anims(o.animations)
				for a in o.anims.values():
					for e in a.dirs.values():
						for id in e.frames:
							var im: Img = images.get(id)
							if im: reach = max(reach, absi(im.hx), absi(im.w - im.hx), absi(im.hy), absi(im.h - im.hy))


# Animations come keyed by strings; turn them into {anim: {dir: entry}} with int keys, plus the
# sorted keys, which the sprites search for the nearest direction.
static func _anims(src: Dictionary) -> Dictionary:
	var out := {}
	for a in src:
		var dirs := {}
		for d in src[a]:
			var e: Dictionary = src[a][d]
			dirs[int(d)] = {
				frames = PackedStringArray(e.frames), min_speed = int(e.minSpeed), max_speed = int(e.maxSpeed),
				repeat = int(e.repeat), back_to = int(e.backTo),
			}
		var keys := dirs.keys()
		keys.sort()
		out[int(a)] = { dirs = dirs, keys = keys }
	return out


func image(id: String) -> Img:
	return images.get(id)


func frame(index: int) -> Dictionary:
	return game.frames[index]


# The objects of a frame by trimmed name, skipping deleted ones.
func defs(index: int) -> Dictionary:
	if not defs_cache.has(index):
		var d := {}
		for o in frame(index).objects:
			if o != null and o.type != "deleted": d[o.name.strip_edges()] = o
		defs_cache[index] = d
	return defs_cache[index]


static func placed(inst: Dictionary) -> bool:
	return String(inst.extra).substr(28, 4).hex_to_int() == 0xffff


# A little-endian number from an instance's 'extra' hex bytes.
static func extra_le(inst: Dictionary, byte: int, size: int) -> int:
	var ex := String(inst.extra)
	var v := 0
	for i in range(size - 1, -1, -1): v = (v << 8) | ex.substr((byte + i) * 2, 2).hex_to_int()
	return v


static func colorref(c: int) -> Color:
	return Color8(c & 255, (c >> 8) & 255, (c >> 16) & 255)


# --- collision masks ---

func mask(im: Img) -> PackedInt64Array:
	if im.rows.is_empty():
		var rows := PackedInt64Array()
		rows.resize(im.h * im.words)
		var px := sheets[im.s].get_data()
		var W := sheets[im.s].get_width()
		for y in im.h:
			for x in im.w:
				if px[((im.y + y) * W + im.x + x) * 4 + 3] > 0:
					rows[y * im.words + (x >> 5)] |= 1 << (x & 31)
		im.rows = rows
	return im.rows


# 32 bits of a packed row starting at pixel `off` (which may be negative); zero outside it.
static func window(rows: PackedInt64Array, base: int, words: int, off: int) -> int:
	var i := off >> 5
	var s := off & 31
	var lo := rows[base + i] if i >= 0 and i < words else 0
	if s == 0: return lo
	var hi := rows[base + i + 1] if i + 1 >= 0 and i + 1 < words else 0
	return ((lo >> s) | (hi << (32 - s))) & 0xFFFFFFFF


# --- level images ---

func placed_backdrops(index: int) -> Array:
	var fr := frame(index)
	var out := []
	for inst in fr.instances:
		if not placed(inst): continue
		var def = fr.objects[int(inst.def)]
		if def != null and (def.type == "backdrop" or def.type == "quick_backdrop"):
			out.append([inst, def])
	return out


func _blend(dst: Image, id: String, x: int, y: int, clip := Rect2i()) -> void:
	var im := image(id)
	if im == null: return
	var src := Rect2i(im.x, im.y, im.w, im.h)
	var at := Vector2i(x, y)
	if clip.size != Vector2i.ZERO:
		var r := Rect2i(at, src.size).intersection(clip)
		if r.size.x <= 0 or r.size.y <= 0: return
		src = Rect2i(src.position + (r.position - at), r.size)
		at = r.position
	dst.blend_rect(sheets[im.s], src, at)


func _draw_backdrop(dst: Image, def: Dictionary, x: int, y: int) -> void:
	if def.type == "backdrop":
		var im := image(def.image)
		if im: _blend(dst, def.image, x - im.hx, y - im.hy)
		return
	var w := int(def.w)
	var h := int(def.h)
	if int(def.fill) == 1:
		var im := image(def.image)
		if im == null: return
		var clip := Rect2i(x, y, w, h)
		for ty in range(y, y + h, im.h):
			for tx in range(x, x + w, im.w):
				_blend(dst, def.image, tx, ty, clip)
	elif int(def.fill) == 2:
		var c1 := colorref(int(def.color1))
		var c2 := colorref(int(def.color2))
		for r in h:
			dst.fill_rect(Rect2i(x, y + r, w, 1), c1.lerp(c2, float(r) / max(1, h - 1)))
	else:
		dst.fill_rect(Rect2i(x, y, w, h), colorref(int(def.color1)))


func background(index: int) -> Image:
	if not backgrounds.has(index):
		var img := Image.create_empty(800, 600, false, Image.FORMAT_RGBA8)
		img.fill(Color.BLACK)
		for pair in placed_backdrops(index):
			_draw_backdrop(img, pair[1], int(pair[0].x), int(pair[0].y))
		backgrounds[index] = img
	return backgrounds[index]


func obstacle(index: int) -> PackedInt64Array:
	if not obstacles.has(index):
		var img := Image.create_empty(800, 600, false, Image.FORMAT_RGBA8)
		for pair in placed_backdrops(index):
			if pair[1].obstacle: _draw_backdrop(img, pair[1], int(pair[0].x), int(pair[0].y))
		var px := img.get_data()
		var rows := PackedInt64Array()
		rows.resize(600 * OBSTACLE_WORDS)
		# sums[(y)*801 + x] = obstacle pixels above and left of (x, y): any rectangle in O(1)
		var sums := PackedInt32Array()
		sums.resize(801 * 601)
		for y in 600:
			var run := 0
			for x in 800:
				if px[(y * 800 + x) * 4 + 3] > 0:
					rows[y * OBSTACLE_WORDS + (x >> 5)] |= 1 << (x & 31)
					run += 1
				sums[(y + 1) * 801 + x + 1] = sums[y * 801 + x + 1] + run
		obstacles[index] = rows
		obstacle_sums[index] = sums
	return obstacles[index]


# Is there any obstacle pixel in the rectangle [x1, x2) x [y1, y2)? (Clipped to the screen.)
static func any_in(sums: PackedInt32Array, x1: int, y1: int, x2: int, y2: int) -> bool:
	x1 = clampi(x1, 0, 800); x2 = clampi(x2, 0, 800); y1 = clampi(y1, 0, 600); y2 = clampi(y2, 0, 600)
	if x1 >= x2 or y1 >= y2: return false
	return sums[y2 * 801 + x2] - sums[y1 * 801 + x2] - sums[y2 * 801 + x1] + sums[y1 * 801 + x1] > 0
