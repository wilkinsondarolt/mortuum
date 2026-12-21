# The original's flat screens over the 3D view: the title with its menu and animations, the game-over
# screen with its stars, and the gateway banner. Everything is laid out on the 1995 800 x 600
# screen, scaled up and centred, and runs at the original's 50 updates a second. The words, sprites
# and sounds are the original's; the plates, buttons and type are ui.gd's, like the HUD's.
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
	0: "W A S D - Walk;  the mouse turns you\nLeft / right click - Swing weapon; hold to swing harder\nE - Cast selected spell        Q - Cycle through spells\n1  2  3 - Choose weapon, once you have found it\nSPACE - Jump      SHIFT - Dash      F - Swap hands\n\nESC to pause the game\nF1 for more help",
	2: "*Gameplay*\n\nKill GUARDS to release SOULS\n\nCollect SOULS to charge your MAGIC\n\nCast a GATE spell to escape to the next level",
	3: "*Gameplay*\n\nKill WIZARDS to release POTIONS\n\nCollect potions for temporary power-ups:\n   MIGHT increases your strength to maximum\n   SHIELD makes you invulnerable\n   HAMMER gives you the Sun Hammer",
	5: "*Gameplay*\n\nThe SOULS bar at the bottom of the screen displays your MAGIC strength.\n\nIn the lower left corner is your MIGHT. To permanently increase it, you must completely fill your Souls bar. Your might affects the damage and speed of your swings.",
	6: "*Gameplay*\n\nAbove your Might are your SHIELD and LIFE. Both will regenerate over time, but regaining Life will cost you Magic points. If your Life runs out you'll be banished to the Mortuum for another millennium...",
	7: "*Gameplay*\n\nUnder the Souls bar are your four SPELLS. Q cycles through them, and the white mark on the Souls bar shows the required strength. The spell's name glows red when you have enough power to cast it.",
	8: "*Gameplay*\n                            SPELLS\n\nDRAGON: Spews a stream of flame with limited range.\nLIGHTNING: Fires a powerful bolt.\nAPOCALYPSE: Destroys all enemies... but the last three.\nGATE: Creates a gateway to the next level. It will disappear in a short time.",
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


# The button the pointer is over, or nothing.
func hovered() -> String:
	if screen != "title": return ""
	for b in BUTTONS:
		if mouse.x >= b[1] and mouse.y >= b[2] and mouse.x <= b[3] and mouse.y <= b[4]: return b[0]
	return ""


# Example sprites beside some pages: [object, x, y].
func page_sprites() -> Array:
	match page:
		2: return [["Active object 5", 662, 312]]
		3: return [["spearman", 420, 343], ["crossbow", 472, 344], ["soul", 530, 344],
				["pentaflash 2", 470, 392], ["gate", 520, 441]]
		4: return [["wizard", 400, 343], ["Potion", 450, 343]]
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
		"level": if main.world and main.world.leaving >= 0 and main.world.level < 10: _draw_banner()


func _to_stage_transform() -> void:
	draw_set_transform(stage_origin(), 0, Vector2.ONE * stage_scale())


func image(id: String, x: float, y: float) -> void:
	if UI.KING and _skin().has(id):
		var k: Array = _skin_map[id]
		draw_texture_rect_region(_skin_sheet, Rect2(roundf(x - k[4]), roundf(y - k[5]), k[2], k[3]), Rect2(k[0], k[1], k[2], k[3]))
		return
	var g = main.data.game.images.get(id)
	if g == null: return
	if _textures.is_empty():
		for im in main.data.sheets: _textures.append(ImageTexture.create_from_image(im))
	draw_texture_rect_region(_textures[int(g.s)], Rect2(roundf(x - g.hx), roundf(y - g.hy), g.w, g.h), Rect2(g.x, g.y, g.w, g.h))


# The 2D remake's sprites in the king's look (tools/skin2d.py), for the title's skulls, the
# game-over screen's snow and the help pages' pictures: image id -> [x, y, w, h, hot x, hot y].
var _skin_map := {}
var _skin_sheet: ImageTexture
var _skin_tried := false

func _skin() -> Dictionary:
	if not _skin_tried:
		_skin_tried = true
		var base := ProjectSettings.globalize_path("res://").path_join("../godot/art/skull_king")
		var map = JSON.parse_string(FileAccess.get_file_as_string(base + ".json")) if FileAccess.file_exists(base + ".json") else null
		var im := Image.load_from_file(base + ".png") if map and FileAccess.file_exists(base + ".png") else null
		if im:
			_skin_sheet = ImageTexture.create_from_image(im)
			_skin_map = map.sprites
	return _skin_map


func _first_image(fr: Dictionary, name: String) -> String:
	for def in fr.objects:
		if def == null or def.name != name or not def.has("animations"): continue
		for a in ["0", "1"]:
			if def.animations.has(a) and def.animations[a].has("0"): return def.animations[a]["0"].frames[0]
	return ""


# Words drawn one after another from x, each in its own colour: [[text, color, font kind], ...].
# With `centre`, x is the middle of the whole run.
func _run(parts: Array, x: float, y: float, size: int, centre := true) -> void:
	var wide := 0.0
	for p in parts: wide += UI.width(p[0], size, p[2])
	if centre: x -= wide / 2
	for p in parts:
		UI.text(self, p[0], Vector2(x, y), size, p[1], HORIZONTAL_ALIGNMENT_LEFT, p[2])
		x += UI.width(p[0], size, p[2])


func _draw_title() -> void:
	# the crypt turns behind it all, so its edges are darkened and the words get plates
	draw_texture_rect(UI.vignette(), Rect2(Vector2.ZERO, get_viewport_rect().size), false, UI.shade(0.85))
	_to_stage_transform()
	UI.band(self, Rect2(40, 48, 720, 130), 0.5)
	UI.plate(self, Rect2(62, 288, 676, 250), 12, 0.86)
	var over := hovered()
	for b in BUTTONS:
		var name: String = b[0]
		var more := name == "More..."
		# START stays lit through its fanfare, CONTROLS and HELP while their pages show
		UI.button(self, Rect2(b[1], b[2], b[3] - b[1], b[4] - b[2]).grow(-3), "MORE ..." if more else name,
			over == name, not more and colors.get(name, PLAIN) == HIGHLIGHT, more and page == 1, 14 if more else 18)
	if page > 1: UI.text(self, "%d / %d" % [page - 1, LAST_PAGE - 1], Vector2(612, 523), 14, UI.ASH, HORIZONTAL_ALIGNMENT_RIGHT, "italic")
	var fr: Dictionary = main.data.game.frames[0]
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "text" or not GameData.placed(inst): continue
		var first := String(def.text.paragraphs[0].text)
		if first == "MORTUUM":      # object 3 is its face, object 2 its shadow
			var face: bool = int(def.index) == 3
			# the original rests on black, which would vanish against the dark crypt
			knp_text(def, inst, 0, (logo if logo else 0x40b0e0 if UI.KING else 0x1c12b4) if face else (logo_shadow if logo_shadow or not UI.KING else 0x201812))
		elif first.begins_with("Arrow keys move"):
			knp_text(def, inst, page - 1, 0xcce2ec, PAGES.get(page - 1, ""), "body")
	for s in page_sprites():
		image(_first_image(fr, s[0]), s[1], s[2])
	for s in sprites: image(s.image(), s.x, s.y)
	UI.text(self, "IN THREE DIMENSIONS", Vector2(402, 192), 14, UI.tint(Color("#d2b878")), HORIZONTAL_ALIGNMENT_CENTER, "display")
	UI.rule(self, Vector2(400, 203), 150, Color(UI.BRONZE, 0.9))
	UI.text(self, "by Jason Kapalka", Vector2(400, 222), 15, UI.ASH, HORIZONTAL_ALIGNMENT_CENTER, "italic")
	var a := 0.8 + 0.2 * sin(t / 300.0)
	_run([["Press ", Color(UI.EMBER, a), "bold"], ["SPACE", Color(UI.BONE, a), "bold"], [" to enter the Mortuum", Color(UI.EMBER, a), "bold"]], 400, 254, 21)
	_run([["HIGH SCORE  ", UI.ASH, "display"], [Hud._commas(main.high_score), UI.BONE, "bold"],
		["      ·      ", UI.BRONZE, "body"], ["3", UI.BONE, "bold"], [" or ", UI.ASH, "body"], ["5", UI.BONE, "bold"],
		[" to begin at that level", UI.ASH, "body"]], 400, 277, 14)


# A paragraph of one of the game-over screen's texts, found by how its first one begins.
func _said(begins: String, paragraph := 0) -> String:
	for def in main.data.game.frames[1].objects:
		if def == null or def.type != "text": continue
		var ps: Array = def.text.paragraphs
		if String(ps[0].text).begins_with(begins):
			return String(ps[mini(paragraph, ps.size() - 1)].text).replace("\r", "").replace("\n", " ").strip_edges()
	return ""


# The game-over screen: the original's words and numbers on a sky of stars as wide as the window.
func _draw_over() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	_to_stage_transform()
	var left := -stage_origin().x / stage_scale()
	var wide := 800 - 2 * left
	for s in sprites:
		image(s.image(), left + s.x / 800 * wide if s.kind.begins_with("star") else s.x, s.y)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(UI.vignette(), Rect2(Vector2.ZERO, size), false, Color(0.05, 0.1, 0.2, 0.55) if UI.KING else Color(0.3, 0.0, 0.04, 0.55))
	_to_stage_transform()
	var won: bool = main.won
	var dy := 0.0 if won else 46.0      # the loser's screen has less on it, so it sits lower
	draw_set_transform(stage_origin() + Vector2(0, dy) * stage_scale(), 0, Vector2.ONE * stage_scale())
	var lit := UI.EMBER if won else UI.BLOOD_HOT
	var head := _said("GAME OVER", 1 if won else 0)
	UI.text(self, head, Vector2(408, 86), 62, UI.shade(1.0) if UI.KING else Color("#3c060e") if not won else Color("#4a2c08"), HORIZONTAL_ALIGNMENT_CENTER, "display", 0)
	UI.text(self, head, Vector2(404, 82), 62, lit, HORIZONTAL_ALIGNMENT_CENTER, "display", 0)
	UI.rule(self, Vector2(400, 106), 230, UI.BRONZE)
	UI.text(self, "RANK", Vector2(401, 134), 12, UI.ASH, HORIZONTAL_ALIGNMENT_CENTER, "display")
	UI.text(self, main.rank, Vector2(402, 162), 24, UI.BONE, HORIZONTAL_ALIGNMENT_CENTER, "display")
	_run([["You made it to level ", UI.ASH, "body"], [str(main.last_level), UI.EMBER, "bold"], [" and killed ", UI.ASH, "body"],
		[Hud._commas(main.kills), UI.EMBER, "bold"], [" of your puny foes...", UI.ASH, "body"]], 400, 200, 18)
	# the reckoning
	var r := Rect2(200, 222, 400, 138)
	UI.plate(self, r, 12, 0.9, UI.BRONZE, true)
	UI.text(self, "SCORE", Vector2(226, 258), 15, UI.ASH, HORIZONTAL_ALIGNMENT_LEFT, "display")
	UI.text(self, Hud._commas(main.score), Vector2(574, 258), 20, UI.BONE, HORIZONTAL_ALIGNMENT_RIGHT, "bold")
	UI.text(self, "CARNAGE BONUS", Vector2(226, 288), 15, UI.ASH, HORIZONTAL_ALIGNMENT_LEFT, "display")
	UI.text(self, "+ " + Hud._commas(main.bonus), Vector2(574, 288), 20, UI.BONE, HORIZONTAL_ALIGNMENT_RIGHT, "bold")
	draw_line(Vector2(222, 302), Vector2(578, 302), Color(UI.BRONZE, 0.6), 1.0)
	UI.text(self, "TOTAL SCORE", Vector2(226, 340), 19, lit, HORIZONTAL_ALIGNMENT_LEFT, "display")
	UI.text(self, Hud._commas(main.total), Vector2(574, 342), 32, UI.EMBER, HORIZONTAL_ALIGNMENT_RIGHT, "bold")
	var best: int = main.total if main.new_high else main.previous_high
	var words := UI.EMBER if main.new_high else UI.ASH
	_run([[_said("You didn't beat", 1 if main.new_high else 0) + " ", words, "body"], [Hud._commas(best), UI.BONE, "bold"],
		[" " + _said("points!"), words, "body"]], 400, 394, 18)
	if won:      # only the winner is told the rest
		UI.paragraph(self, _said("Freed"), Vector2(100, 428), 600, 15, UI.BONE, HORIZONTAL_ALIGNMENT_CENTER)
		UI.paragraph(self, _said("If you"), Vector2(80, 520), 640, 12, UI.ASH, HORIZONTAL_ALIGNMENT_CENTER, "italic")
	_to_stage_transform()
	var a := 0.8 + 0.2 * sin(t / 300.0)
	_run([["Press ", Color(UI.EMBER, a), "bold"], ["SPACE", Color(UI.BONE, a), "bold"], [" to continue", Color(UI.EMBER, a), "bold"]], 400, 582, 20)


# "ENTERING GATEWAY..." (level 9: "FINAL CHALLENGE!"): the red face on its navy shadow, as the original has them, across the
# upper part of the screen.
func _draw_banner() -> void:
	var size := get_viewport_rect().size
	var c := Vector2(size.x / 2, size.y * 0.3)
	var words := "ENTERING GATEWAY..."
	for start in ["ENTERING", "FINAL"]:
		var own: String = main.data.level_text(main.world.level, start)
		if own != "": words = own
	UI.band(self, Rect2(c.x - 560, c.y - 62, 1120, 104), 0.7)
	UI.text(self, words, c + Vector2(5, 5), 58, Color("#1a2434") if UI.KING else Color("#2a1c8c"), HORIZONTAL_ALIGNMENT_CENTER, "display", 0)
	UI.text(self, words, c, 58, UI.BLOOD_HOT, HORIZONTAL_ALIGNMENT_CENTER, "display", 0)
	UI.rule(self, c + Vector2(0, 24), 300, UI.BRONZE)


# Text placed and sized as the original's object is, in ui.gd's faces. `color` (a COLORREF) and
# `instead` replace the object's colour and words, `kind` its face.
func knp_text(def: Dictionary, inst: Dictionary, paragraph := 0, color = null, instead := "", kind := "") -> void:
	var ps: Array = def.text.paragraphs
	var p: Dictionary = ps[mini(paragraph, ps.size() - 1)]
	var fh := int(ps[0].font) if int(p.font) == 0xffff else int(p.font)
	var fd: Dictionary = main.data.game.fonts.get(str(fh), { face = "Arial", height = -14, weight = 400 })
	var size := absi(int(fd.height)) if int(fd.height) else 14
	var font := UI.font(kind if kind != "" else "logo" if size > 60 else "bold" if int(fd.weight) >= 700 else "body")
	# later paragraphs store a navy that is never shown: the text keeps its first paragraph's colour
	var c := int(p.color) if paragraph == 0 or int(p.color) != 0x800000 else int(ps[0].color)
	var col := UI.tint(GameData.colorref(c if color == null else color))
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
