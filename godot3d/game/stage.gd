# The original's flat screens over the 3D view: the title with its menu and animations, the game-over
# screen with its stars, and the gateway banner. Everything is laid out on the 1995 800 x 600
# screen, scaled up and centred, and runs at the original's 50 updates a second.
class_name Stage
extends Control

const TICK := 20                     # ms
const HIGHLIGHT := 0x00ffff          # COLORREFs (0x00BBGGRR): yellow, navy
const PLAIN := 0x800000
const START_DELAY := 4000
# The menu's buttons: [text, x1, y1, x2, y2], the original's click zones
const BUTTONS := [["START", 65, 543, 222, 592], ["QUIT", 241, 545, 402, 594],
	["CONTROLS", 421, 547, 576, 593], ["HELP", 596, 549, 744, 589], ["More...", 623, 499, 737, 537]]
const LAST_PAGE := 14
# Title pages (by paragraph) where the 3D version differs from what the original says
const PAGES := {
	0: "W A S D - Walk;  the mouse turns you\nLeft / right click - Swing weapon; hold to swing harder\nE - Cast selected spell        Q - Cycle through spells\n1  2  3 - Choose weapon (sword, mace, axe)\nSPACE - Jump      SHIFT - Dash      F - Swap hands\n\nESC to pause the game\nF1 for more help",
	5: "*Gameplay*\n\nThe SOULS bar in the lower left corner displays your MAGIC strength.\n\nBelow it is your MIGHT. To permanently increase it, you must completely fill your Magic bar. Your might affects the damage and speed of your swings.",
	6: "*Gameplay*\n\nAbove the Souls bar are your SHIELD and LIFE. Both will regenerate over time, but regaining Life will cost you Magic points. If your Life runs out you'll be banished to the Mortuum for another millennium...",
	7: "*Gameplay*\n\nIn the lower left corner is your SPELL. Q cycles through the four different spells, and the white mark on the Souls bar shows the required strength. The spell's name glows red when you have enough power to cast it.",
	8: "*Gameplay*\n                            SPELLS\n\nDRAGON: Spews a stream of flame with limited range.\nLIGHTNING: Fires a powerful bolt.\nAPOCALYPSE: Destroys all enemies.\nGATE: Creates a gateway to the next level. It will disappear in a short time.",
	12: "*Gameplay - General Tips*\n\nThe Wizards are your most dangerous foes. They cast a variety of spells, are hard to kill, and tend to teleport away when they see you approaching. Lightning and Dragon spells are often your best bet for dealing with them.",
	13: "*Gameplay -- General Tips*\n\nJump over crossbow bolts, or dash straight through them.\nFor the list of keys at any time, press F1.",
}


# A sprite of the title or game-over screen: the original's active object, without its collisions.
class Sprite:
	var kind: String
	var x: float
	var y: float
	var dir := 0
	var speed := 0.0
	var anims: Dictionary
	var steps: Array
	var loop := false
	var reposition := false
	var frame := 0
	var counter := 0.0
	var repeats := 0
	var done := false
	var dead := false
	var _entry = null
	var _step := 0
	var _along := 0.0
	var _wait := 0
	var _home := Vector2.ZERO

	func _init(def: Dictionary, name: String, px: float, py: float, rng: RandomNumberGenerator) -> void:
		kind = name; x = px; y = py
		_home = Vector2(px, py)
		anims = def.get("animations", {})
		var mv: Dictionary = def.get("movement", {})
		steps = mv.get("steps", [])
		loop = bool(int(mv.get("loop", 0)))
		reposition = bool(int(mv.get("reposition", 0)))
		if mv.has("dirs"): dir = Stage.dir_from_mask(int(mv.dirs), rng)
		if int(mv.get("moveAtStart", 0)): speed = float(mv.get("speed", 0))
		var e = entry()
		if e: repeats = int(e.repeat)

	# The frames for the way it faces, or the nearest way it has any.
	func entry():
		var a = anims.get("1") if speed > 0 and anims.has("1") else anims.get("0")
		if a == null and not anims.is_empty(): a = anims.values()[0]
		if a == null: return null
		var best = null
		var bd := 99
		for k in a:
			var d: int = mini((int(k) - dir + 32) % 32, (dir - int(k) + 32) % 32)
			if d < bd:
				bd = d; best = a[k]
		return best

	func image() -> String:
		var e = entry()
		if e == null or e.frames.is_empty(): return ""
		return e.frames[mini(frame, e.frames.size() - 1)]

	func animate() -> void:
		var e = entry()
		if e == null or done or (e.frames.size() <= 1 and int(e.repeat) == 0): return
		counter += e.minSpeed + (e.maxSpeed - e.minSpeed) * minf(100.0, speed) / 100.0
		while counter >= 100:
			counter -= 100
			frame += 1
			if frame < e.frames.size(): continue
			if int(e.repeat) != 0:
				repeats -= 1
				if repeats <= 0:
					frame = e.frames.size() - 1
					done = true
					return
			frame = mini(int(e.backTo), e.frames.size() - 1)

	func glide() -> void:
		x += cos(dir * PI / 16) * speed / 8
		y -= sin(dir * PI / 16) * speed / 8

	func look(px: float, py: float) -> void:
		dir = posmod(roundi(atan2(-(py - y), px - x) * 16 / PI), 32)

	# Steps are [speed, dir, dx, dy, length, pause in 1/100 s].
	func follow_path() -> void:
		if _step >= steps.size(): return
		if _wait > 0:
			_wait -= TICK; return
		var budget := float(steps[_step][0]) / 8
		while budget > 0 and _step < steps.size():
			var st: Array = steps[_step]
			var length := maxf(1, float(st[4]))
			var go := minf(budget, length - _along)
			dir = int(st[1])
			x += float(st[2]) * go / length
			y += float(st[3]) * go / length
			_along += go
			budget -= go
			if _along < length: continue
			_step += 1; _along = 0
			if int(st[5]) > 0:
				_wait = int(st[5]) * 10; budget = 0
			if _step >= steps.size() and loop:
				_step = 0
				if reposition:
					x = _home.x; y = _home.y


var main                             # Main
var rng := RandomNumberGenerator.new()
var screen := ""                     # "title", "over" or nothing
var t := 0                           # ms since the screen came up
var sprites: Array[Sprite] = []
var mouse := Vector2(400, 300)       # in stage coordinates
var page := 1                        # 1 controls, 2 story or first help page, ... 14
var colors := {}                     # button text -> COLORREF
var start_in := 0
var logo := 0                        # COLORREFs, 0 is the resting colour
var logo_shadow := 0
var cursor: Sprite

var _acc := 0.0
var _word := 0
var _word_down := false
var _logo_flash := 0
var _textures: Array[ImageTexture] = []
var _fonts := {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	queue_redraw()


func _physics_process(dt: float) -> void:
	if screen == "" or main == null or main.help: return
	_acc += dt * 1000
	while _acc >= TICK and screen != "":
		_acc -= TICK
		tick()


static func dir_from_mask(mask: int, r: RandomNumberGenerator) -> int:
	var ways := []
	for i in 32:
		if mask & (1 << i): ways.append(i)
	return ways[r.randi_range(0, ways.size() - 1)] if not ways.is_empty() else 0


func every(ms: int) -> bool:
	return t / ms != (t - TICK) / ms


func count(kind: String) -> int:
	return all(kind).size()


func all(kind: String) -> Array:
	return sprites.filter(func(s): return s.kind == kind and not s.dead)


func add(kind: String, x: float, y: float) -> Sprite:
	for def in main.data.game.frames[0 if screen == "title" else 1].objects:
		if def != null and def.type == "active" and String(def.name).strip_edges() == kind:
			var s := Sprite.new(def, kind, x, y, rng)
			sprites.append(s)
			return s
	return null


func close() -> void:
	screen = ""
	sprites.clear()
	cursor = null


func _open(name: String, index: int) -> void:
	close()
	screen = name
	t = 0; _acc = 0
	var fr: Dictionary = main.data.game.frames[index]
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "active" or not GameData.placed(inst): continue
		if inst.x < -20 or inst.y < -20 or inst.x > 820 or inst.y > 620: continue
		var kind := String(def.name).strip_edges()
		if name == "title" and kind == "Active object 5": continue     # only shown with the story
		add(kind, inst.x, inst.y)


func open_title() -> void:
	_open("title", 0)
	page = 1
	colors = {}
	start_in = 0
	logo = 0; logo_shadow = 0
	_word = 0; _word_down = false; _logo_flash = 0
	cursor = add("Active object 1", 199, -50)


func open_over() -> void:
	_open("over", 1)
	if main.won: main.play("crowdchr")


func tick() -> void:
	t += TICK
	if screen == "title": _tick_title()
	else: _tick_over()
	for s in sprites:
		s.animate()
		if s.done and s.kind in ["flash", "Explode", "Active object 3"]: s.dead = true
	sprites = sprites.filter(func(s): return not s.dead)


# --- the title ---

func _tick_title() -> void:
	if start_in > 0:
		start_in -= TICK
		if start_in <= 0:
			main.new_game(1); return
	_tick_logo()
	_tick_cursor()
	for s in all("Active object 4"): s.follow_path()
	if t == 1000: main.play("mort1")
	if (t < 30000 and every(2600)) or (t > 30000 and every(9000)): main.play("ominous")
	if every(4500): main.play("hit4")


# The logo runs through grey and light grey to red and back; the pointer flashes it green, and
# now and then it flashes magenta.
func _tick_logo() -> void:
	var was := _word
	if not _word_down and every(160): _word += 1
	if _word_down and every(150): _word -= 1
	if _word != was:
		match _word:
			4: logo = 0
			5: logo = 0x808080; logo_shadow = 0
			6: logo = 0x000080 if _word_down else 0xc0c0c0; logo_shadow = 0
			7: logo = 0x0000ff; logo_shadow = 0
			9: _word_down = true
			0: _word_down = false
	_logo_flash = maxi(0, _logo_flash - TICK)
	if cursor and _logo_flash == 0 and Rect2(147, 56, 529, 114).has_point(Vector2(cursor.x, cursor.y)):
		logo = 0x00ff00; logo_shadow = 0x008000; _logo_flash = 100
	if every(500) and rng.randi_range(0, 99) < 5:
		logo = 0xff00ff; logo_shadow = 0x800080


# The pointer is a spiky ball trailing sparks; a click calls four fireballs down on it, and the
# corner skulls watch it.
func _tick_cursor() -> void:
	if cursor == null: return
	var balls := all("fireball")
	if t > 1000:
		if balls.is_empty() and count("Explode") == 0:
			cursor.x = mouse.x; cursor.y = mouse.y
		if every(60): add("flash", cursor.x, cursor.y)
	var at := Vector2(cursor.x, cursor.y)
	for f in balls:
		var before := Vector2(f.x, f.y).distance_to(at)
		if every(60): f.look(cursor.x, cursor.y)
		f.glide()
		var now := Vector2(f.x, f.y).distance_to(at)
		if now < 20 or now > before + 1:      # arrived, or went past
			f.dead = true
			add("Explode", f.x, f.y)
	for s in all("skull 2"): s.look(cursor.x, cursor.y)


# A left click at a point of the stage.
func click(p: Vector2) -> void:
	if screen != "title": return
	if cursor and count("fireball") == 0:
		for o in [[0, -51], [51, 0], [0, 55], [-46, 0]]:
			var f := add("fireball", cursor.x + o[0], cursor.y + o[1])
			if f: f.look(cursor.x, cursor.y)
		main.play("ball8")
	for b in BUTTONS:
		if p.x < b[1] or p.y < b[2] or p.x > b[3] or p.y > b[4]: continue
		match b[0]:
			"START": start_soon()
			"QUIT": main.quit()
			"CONTROLS":
				page = 1
				colors.CONTROLS = HIGHLIGHT; colors.HELP = PLAIN; colors["More..."] = PLAIN
			"HELP":
				page = 2
				colors.CONTROLS = PLAIN; colors.HELP = HIGHLIGHT
			"More...":
				if page != 1: page = 2 if page >= LAST_PAGE else page + 1
		break
	if page > 1: colors["More..."] = HIGHLIGHT


func start_soon() -> void:
	if start_in > 0: return
	colors.START = HIGHLIGHT
	main.play("foghorn")
	start_in = START_DELAY


# Example sprites beside some pages: [object, x, y].
func page_sprites() -> Array:
	match page:
		2: return [["Active object 5", 662, 312]]
		3: return [["spearman", 254, 383], ["crossbow", 315, 384], ["soul", 574, 392],
				["pentaflash 2", 495, 440], ["gate", 303, 495]]
		4: return [["wizard", 252, 358], ["Potion", 494, 358]]
	return []


# --- game over ---

# Stars drift and come back round the other edge at a new speed; sounds pile up the longer you stay.
func _tick_over() -> void:
	for s in sprites:
		if not s.kind.begins_with("star"): continue
		s.glide()
		var mask := 0
		var right := false
		if s.x < 0: s.x += 800; mask = 0x00fffe00
		elif s.x > 800: s.x -= 800; mask = 0xfe0000ff; right = true
		if s.y < 0: s.y += 600; mask = 0x0000fffe
		elif s.y > 600: s.y -= 600; mask = 0x0000fffe
		if mask == 0: continue
		match s.kind:
			"star1": s.speed = rng.randi_range(5, 34)
			"star2": if not right: s.speed = rng.randi_range(3, 12)
			"star3":
				s.speed = rng.randi_range(50, 79)
				s.dir = dir_from_mask(mask, rng)
	if t == 1000 or (t > 1000 and every(2600)): main.play("ominous")
	if t > 5000 and every(6000): main.play("foghorn")
	if t > 12000 and every(7200): main.play("spell2")
	if t > 20000 and every(3500): main.play("ball8")
	if t > 26000 and every(4770): main.play("fluxboil")
	if t > 40000 and every(2000): main.play("hit4")


# --- drawing ---

func stage_scale() -> float:
	var size := get_viewport_rect().size
	return minf(size.x / 800, size.y / 600)

func stage_origin() -> Vector2:
	return (get_viewport_rect().size - Vector2(800, 600) * stage_scale()) / 2

func to_stage(p: Vector2) -> Vector2:
	return (p - stage_origin()) / stage_scale()


func _draw() -> void:
	if main == null or main.data == null: return
	match main.scene:
		"title": if screen == "title": _draw_title()
		"over": if screen == "over": _draw_over()
		"level": if main.world and main.world.leaving >= 0: _draw_banner()


func _to_stage_transform() -> void:
	draw_set_transform(stage_origin(), 0, Vector2.ONE * stage_scale())


func image(id: String, x: float, y: float) -> void:
	var g = main.data.game.images.get(id)
	if g == null: return
	if _textures.is_empty():
		for im in main.data.sheets: _textures.append(ImageTexture.create_from_image(im))
	draw_texture_rect_region(_textures[int(g.s)], Rect2(roundf(x - g.hx), roundf(y - g.hy), g.w, g.h), Rect2(g.x, g.y, g.w, g.h))


func _first_image(fr: Dictionary, name: String) -> String:
	for def in fr.objects:
		if def == null or def.name != name or not def.has("animations"): continue
		for a in ["0", "1"]:
			if def.animations.has(a) and def.animations[a].has("0"): return def.animations[a]["0"].frames[0]
	return ""


func _draw_title() -> void:
	_to_stage_transform()
	# the crypt turns behind it all, so the text gets a dark slab and the buttons stone ones
	draw_rect(Rect2(62, 288, 676, 250), Color(0, 0, 0, 0.6))
	for b in BUTTONS:
		var r := Rect2(b[1], b[2], b[3] - b[1], b[4] - b[2])
		draw_rect(r, Color("#8c8694"))
		draw_rect(r, Color("#3a3442"), false, 3)
	var fr: Dictionary = main.data.game.frames[0]
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "text" or not GameData.placed(inst): continue
		if inst.x < -20 or inst.x > 800 or inst.y < -20 or inst.y > 600: continue
		var first := String(def.text.paragraphs[0].text)
		if first.begins_with("High Score"): continue
		if first == "MORTUUM":      # object 3 is its face, object 2 its shadow
			var face: bool = int(def.index) == 3
			# the original rests on black, which would vanish against the dark crypt
			knp_text(def, inst, 0, (logo if logo else 0x1010b0) if face else logo_shadow)
		elif first.begins_with("Arrow keys move"):
			knp_text(def, inst, page - 1, null, PAGES.get(page - 1, ""))
		elif first.begins_with("by Jason"):
			knp_text(def, inst, 0, 0xffb090)
		else:
			knp_text(def, inst, 0, colors.get(first))
	for s in page_sprites():
		image(_first_image(fr, s[0]), s[1], s[2])
	for s in sprites: image(s.image(), s.x, s.y)
	var hud: Hud = main.hud
	hud.label(self, "in three dimensions", Vector2(400, 196), 20, Color("#c8b070"), HORIZONTAL_ALIGNMENT_CENTER)
	var a := 0.65 + 0.35 * sin(t / 300.0)
	hud.label(self, "Press SPACE to enter the Mortuum", Vector2(400, 254), 24, Color("#ffd040", a), HORIZONTAL_ALIGNMENT_CENTER, true)
	hud.label(self, "High score: %s      ·      keys 3 and 5 start at levels 3 and 5" % Hud._commas(main.high_score),
		Vector2(400, 279), 17, Color("#ffd0ff"), HORIZONTAL_ALIGNMENT_CENTER, true)


# The game-over screen's own texts and digit counters, on a sky of stars as wide as the window.
func _draw_over() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color.BLACK)
	_to_stage_transform()
	var left := -stage_origin().x / stage_scale()
	var wide := 800 - 2 * left
	for s in sprites:
		image(s.image(), left + s.x / 800 * wide if s.kind.begins_with("star") else s.x, s.y)
	var fr: Dictionary = main.data.game.frames[1]
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or not GameData.placed(inst): continue
		if def.type == "text":
			var first := String(def.text.paragraphs[0].text)
			var at: Dictionary = inst
			if int(def.type_raw) & 0x800:      # hidden: only the winner's texts, moved into view
				if not main.won: continue
				at = inst.duplicate()
				if first.begins_with("Freed"): at.x = 82; at.y = 428
				elif first.begins_with("If you"): at.x = 22; at.y = 518
			var para := 0
			if first == "GAME OVER" and main.won: para = 1
			elif first.begins_with("You didn't beat") and main.new_high: para = 1
			elif first.begins_with("NECROMORON"): para = main.rank_paragraph
			knp_text(def, at, para)
		elif def.type == "counter" or def.type == "score":
			var value := -1
			match String(def.name).strip_edges():
				"level": value = main.last_level
				"body count": value = main.kills
				"previous score": value = main.score
				"carnage bonus": value = main.bonus
				"total score": value = main.total
				"high score": value = main.total if main.new_high else main.previous_high
			if value >= 0: _digits(def.score.digits if def.type == "score" else def.counter.frames, value, inst.x, inst.y)


# A number in digit images, its right edge at x and its bottom at y.
func _digits(digits: Array, value: int, x: float, y: float) -> void:
	var s := str(value)
	for i in range(s.length() - 1, -1, -1):
		var g = main.data.game.images.get(digits[int(s[i])])
		if g == null: continue
		x -= g.w
		image(digits[int(s[i])], x + g.hx, y - g.h + g.hy)


# "ENTERING GATEWAY...": a navy shadow and the red face on it, where the original puts them,
# but centred on the whole screen instead of on the old arena.
func _draw_banner() -> void:
	_to_stage_transform()
	var fr: Dictionary = main.data.game.frames[2]
	var spots := [Vector2(129, 198), Vector2(135, 190)]
	var n := 0
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if n >= spots.size() or def == null or def.type != "text" or not String(def.name).begins_with("ENTERING"): continue
		var at: Dictionary = inst.duplicate()
		at.x = spots[n].x; at.y = spots[n].y
		knp_text(def, at, 0)
		n += 1


func _font(face: String, bold: bool, italic: bool) -> Font:
	var key := "%s|%s|%s" % [face, bold, italic]
	if not _fonts.has(key):
		var f := SystemFont.new()
		f.font_names = PackedStringArray([face, "Liberation Serif" if face == "Times New Roman" else "Arial", "serif"])
		f.font_weight = 700 if bold else 400
		f.font_italic = italic
		_fonts[key] = f
	return _fonts[key]


# Text in the original's own fonts and colours. `color` (a COLORREF) and `instead` replace the
# object's colour and words.
func knp_text(def: Dictionary, inst: Dictionary, paragraph := 0, color = null, instead := "") -> void:
	var ps: Array = def.text.paragraphs
	var p: Dictionary = ps[mini(paragraph, ps.size() - 1)]
	var fh := int(ps[0].font) if int(p.font) == 0xffff else int(p.font)
	var fd: Dictionary = main.data.game.fonts.get(str(fh), { face = "Arial", height = -14, weight = 400 })
	var size := absi(int(fd.height)) if int(fd.height) else 14
	var face := "Courier New" if "Courier" in String(fd.face) else "Times New Roman" if "Times" in String(fd.face) else "Arial"
	var font := _font(face, int(fd.weight) >= 700, bool(fd.get("italic", 0)))
	# later paragraphs store a navy that is never shown: the text keeps its first paragraph's colour
	var c := int(p.color) if paragraph == 0 or int(p.color) != 0x800000 else int(ps[0].color)
	var col := GameData.colorref(c if color == null else color)
	var w := GameData.extra_le(inst, 10, 2)
	if w == 0: w = 200
	var y: float = inst.y + font.get_ascent(size)
	var words := instead if instead != "" else String(p.text).replace("\r", "")
	for raw in words.split("\n"):
		for l in _wrap(font, raw, w, size):
			# a line too wide for its box is squeezed into it
			var tw := font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var sx := minf(1.0, w / tw) if tw > 0 else 1.0
			var k := stage_scale()
			draw_set_transform(stage_origin() + Vector2(inst.x, y) * k, 0, Vector2(sx * k, k))
			draw_string(font, Vector2.ZERO, l, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			y += roundi(size * 1.15)
	_to_stage_transform()


static func _wrap(font: Font, text: String, width: float, size: int) -> Array:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width * 1.35: return [text]
	var out := []
	var line := ""
	for word in text.split(" "):
		var next := word if line == "" else line + " " + word
		if line != "" and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			out.append(line); line = word
		else: line = next
	out.append(line)
	return out
