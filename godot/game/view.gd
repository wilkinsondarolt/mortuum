# Shows the game: runs the rules 50 times a second, turns key presses into the names the rules
# use, plays the sounds they ask for and draws everything the way the browser remake did.
#
# Command line (after `--`):
#   --level N        start at level N
#   --ai [file]      the evolved AI plays (file defaults to ai/best.json)
#   --seed N         with --ai: replay the game the trainer saw with that seed
#   --data DIR       where the exported game is (default ../web/data)
#   --shot FILE      save a screenshot after --ticks N updates (default 150), then quit;
#                    --print-state also prints the clock, score, kills and souls at that moment
#   --train          be a trainer worker: read games to play from stdin (see tools/evolve.mjs)
#   --classic        the 1995 look for this run: the original's player, HUD and title
#   --king           the skeleton king's look for this run (the other; V switches, and it is remembered)
extends Node2D

const KEY_NAMES := {
	KEY_UP: "ArrowUp", KEY_DOWN: "ArrowDown", KEY_LEFT: "ArrowLeft", KEY_RIGHT: "ArrowRight",
	KEY_SPACE: "Space", KEY_Q: "KeyQ", KEY_E: "KeyE", KEY_W: "KeyW", KEY_P: "KeyP", KEY_M: "KeyM", KEY_S: "KeyS",
	KEY_F1: "F1", KEY_ESCAPE: "Escape", KEY_ENTER: "Enter", KEY_KP_ENTER: "Enter", KEY_ALT: "AltLeft",
	KEY_0: "Digit0", KEY_1: "Digit1", KEY_2: "Digit2", KEY_3: "Digit3", KEY_4: "Digit4",
	KEY_5: "Digit5", KEY_6: "Digit6", KEY_7: "Digit7", KEY_8: "Digit8", KEY_9: "Digit9",
}
const STYLE_FILE := "user://style"
const INK := Color("#121218")       # the king's colours, for the panel and the logo
const STONE := Color("#1e1e26")
const GOLD := Color("#e0b040")
const GOLD_DARK := Color("#9a7020")
const GOLD_LIGHT := Color("#ffe8a0")
const SOUL := Color("#9cc8f0")
const SOUL_LIGHT := Color("#e4f4ff")
const DRIVING := ["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Space", "KeyQ", "KeyE", "KeyW",
	"Digit1", "Digit2", "Digit3", "Enter"]

var data: GameData
var game: Mortuum
var sheets: Array[ImageTexture] = []
var skin := {}                      # original image id -> [Rect2 on skin_sheet, hotspot]: the player as we drew it
var skin_sheet: ImageTexture
var king := true                    # the skeleton king's look, or the 1995 one
var backgrounds := {}
var streams := {}                    # sound name -> AudioStream
var players := {}                    # sound name -> AudioStreamPlayer (a sample restarts, it never stacks)
var fonts := {}
var error := ""

var brain: Brain
var brain_keys := {}
var ai_level := 1
var ai_replay := false
var shot := ""
var shot_ticks := 150


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := GameData.find_dir()
	if dir == "":
		error = "Game data not found.\nRun `npm run export` first (see README), or pass --data DIR."
		push_error(error.replace("\n", " "))
		if args.has("--train"): get_tree().quit(1)
		return
	data = GameData.new(dir)
	game = Mortuum.new(data)
	if args.has("--train"):
		_train()
		return
	for im in data.sheets: sheets.append(ImageTexture.create_from_image(im))
	_load_skin("res://art/skull_king")
	king = not skin.is_empty() and (FileAccess.get_file_as_string(STYLE_FILE).strip_edges() != "classic" if FileAccess.file_exists(STYLE_FILE) else true)
	if args.has("--classic"): king = false
	elif args.has("--king"): king = not skin.is_empty()
	_load_sounds()
	var level := _arg_int(args, "--level", 0)
	if args.has("--shot"):
		shot = args[args.find("--shot") + 1]
		DisplayServer.window_move_to_foreground()     # a window in the background may not be drawn
		get_window().always_on_top = true
		shot_ticks = _arg_int(args, "--ticks", 150)
		if args.has("--seed"): game.rng.seed = _arg_int(args, "--seed", 0)
	if args.has("--ai"):
		var path := ProjectSettings.globalize_path("res://ai/best.json")
		var i := args.find("--ai")
		if i + 1 < args.size() and not args[i + 1].begins_with("--"): path = args[i + 1]
		var saved = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if saved == null:
			error = "No AI saved at %s yet: train one with `npm run evolve`." % path
		else:
			brain = Brain.new(saved.weights)
			ai_level = max(1, level)
			DisplayServer.window_set_title("Mortuum: AI from generation %d" % int(saved.generation))
			if args.has("--seed"):
				ai_replay = true
				game.rng.seed = _arg_int(args, "--seed", 0)
				game.muted = true
			game.new_game(ai_level)
	elif level > 0:
		game.new_game(level)


static func _arg_int(args: PackedStringArray, name: String, dflt: int) -> int:
	var i := args.find(name)
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() else dflt


# --- trainer worker: one JSON game per line in, one result per line out ---

func _train() -> void:
	print("READY ", JSON.stringify(Brain.genes()))
	while true:
		var line := OS.read_string_from_stdin(1 << 20).strip_edges()
		if line == "" or line == "quit": break
		var job = JSON.parse_string(line)
		var r := Brain.play_game(game, job.w, int(job.s), float(job.m))
		r["id"] = job.id
		print("RESULT ", JSON.stringify(r))
	game.ents.clear()
	get_tree().quit()


# --- the loop ---

func _physics_process(_delta: float) -> void:
	if game == null: return
	if shot != "" and shot_ticks <= 0: return     # frozen while the screenshot is taken
	if brain:
		if game.scene == "title" or (game.scene == "over" and game.t > 6000 and not ai_replay):
			game.new_game(ai_level)
		elif game.scene == "level" and not game.paused and not game.help:
			brain.drive(game, brain_keys)
			Brain.apply_keys(game, brain_keys)
	game.update()
	# on the title the spiky ball is the pointer
	var mode := Input.MOUSE_MODE_HIDDEN if game.scene == "title" and shot == "" else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode: Input.mouse_mode = mode
	if game.quit:
		get_tree().quit(); return
	for s in game.sounds: _play(s)
	game.sounds.clear()
	queue_redraw()
	if shot != "":
		shot_ticks -= 1
		if shot_ticks == 0:
			if OS.get_cmdline_user_args().has("--print-state"):
				print("STATE t=%d score=%d kills=%d soul=%d" % [game.t, game.score, game.kills, game.soul])


# A few drawn frames after the game froze, the screen shows that moment: save it and quit.
func _process(_delta: float) -> void:
	if shot == "" or shot_ticks > 0: return
	shot_ticks -= 1
	queue_redraw()
	if shot_ticks == -3:
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if game == null: return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V and not skin.is_empty():
		king = not king                              # the look, not a rule: the game never hears it
		var f := FileAccess.open(STYLE_FILE, FileAccess.WRITE)
		if f: f.store_string("king" if king else "classic")
		_load_sounds()
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not event.echo:
		var name: String = KEY_NAMES.get(event.physical_keycode, KEY_NAMES.get(event.keycode, ""))
		if name == "": return
		if brain and name in DRIVING: return          # the AI has the controls
		if event.pressed:
			if not game.keys.has(name): game.pressed[name] = true
			game.keys[name] = true
		else:
			game.keys.erase(name)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if Rect2(0, 0, 800, 600).has_point(event.position): game.mouse = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# the title screen's buttons: START, QUIT, CONTROLS, HELP and More...
		if game.help:
			game.help = false; return
		var p: Vector2 = event.position
		game.mouse = p
		game.title_click(p.x, p.y)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and game:
		game.keys.clear()
		if game.scene == "level" and not brain and shot == "": game.paused = true


# --- sound ---

# The game's sounds by name; in the king's look the ones tools/sound_king.py made from them, where
# it has (each falls back on the original).
func _load_sounds() -> void:
	for h in data.game.sounds:
		var s: Dictionary = data.game.sounds[h]
		var path := data.dir.path_join(s.file)
		var his := data.dir.path_join(String(s.file).replace("sounds/", "sounds_king/"))
		var stream := _wav(his if king and FileAccess.file_exists(his) else path)
		if stream: streams[s.name] = stream


# The game's sounds are 8- or 16-bit PCM whose odd-sized data chunks lack the pad byte, which
# Godot's own loader trips over, so read the two chunks that matter by hand.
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
		for i in pcm.size(): pcm[i] ^= 0x80          # WAV 8-bit is unsigned, Godot wants signed
		w.format = AudioStreamWAV.FORMAT_8_BITS
	else:
		w.format = AudioStreamWAV.FORMAT_16_BITS
	w.data = pcm
	return w


# The wizards' chants and last word were recorded some 13 dB quieter than the explosions, which
# buried them: they play louder, and everything else a little softer.
static func loudness(name: String) -> float:
	return 3.0 if name in ["omn", "sanctos", "diehell"] else -5.0


func _play(name: String) -> void:
	if not streams.has(name): return
	if not players.has(name):
		var p := AudioStreamPlayer.new()
		p.stream = streams[name]
		p.volume_db = loudness(name)
		add_child(p)
		players[name] = p
	players[name].stream = streams[name]      # the look may have changed since
	players[name].play()


# --- drawing ---

func _draw() -> void:
	if game == null:
		_label(error, 400, 290, 18, Color("#c8b070"), HORIZONTAL_ALIGNMENT_CENTER)
		return
	draw_texture(_background(game.frame_index), Vector2.ZERO)
	if game.scene == "title": _draw_title()
	elif game.scene == "level": _draw_level()
	else: _draw_over()
	if game.help: _draw_help()
	if game.muted and not ai_replay: _label("sound off (M)", 690, 590, 12, Color("#888"), HORIZONTAL_ALIGNMENT_RIGHT)
	if error != "": _label(error, 400, 590, 14, Color("#ff8080"), HORIZONTAL_ALIGNMENT_CENTER)


# The frame's backdrops, as the original draws them; in the king's look, the winter night that
# tools/arena2d.py made of them, where there is one (the walls stay where the rules have them).
func _background(index: int) -> ImageTexture:
	var key := index + (100 if king else 0)
	if not backgrounds.has(key):
		var path := ProjectSettings.globalize_path("res://art/bg_king_%02d.png" % index)
		var im := Image.load_from_file(path) if king and FileAccess.file_exists(path) else null
		backgrounds[key] = ImageTexture.create_from_image(im if im else data.background(index))
	return backgrounds[key]


# Images drawn in place of some of the original's (tools/skin2d.py makes them). Only the look
# changes: collisions still use the original images.
func _load_skin(path: String) -> void:
	var map = JSON.parse_string(FileAccess.get_file_as_string(path + ".json")) if FileAccess.file_exists(path + ".json") else null
	var im := Image.load_from_file(ProjectSettings.globalize_path(path + ".png")) if map else null
	if im == null: return
	skin_sheet = ImageTexture.create_from_image(im)
	for id in map.sprites:
		var r: Array = map.sprites[id]
		skin[id] = [Rect2(r[0], r[1], r[2], r[3]), Vector2(r[4], r[5])]


# Draw image `id` so that its hotspot lands on (x, y).
func _image(id: String, x: float, y: float, alpha := 1.0) -> void:
	if king and skin.has(id):
		var r: Rect2 = skin[id][0]
		var hot: Vector2 = skin[id][1]
		draw_texture_rect_region(skin_sheet, Rect2(Mortuum.js_round(x - hot.x), Mortuum.js_round(y - hot.y), r.size.x, r.size.y), r, Color(1, 1, 1, alpha))
		return
	var im := data.image(id)
	if im == null: return
	draw_texture_rect_region(sheets[im.s], Rect2(Mortuum.js_round(x - im.hx), Mortuum.js_round(y - im.hy), im.w, im.h),
		Rect2(im.x, im.y, im.w, im.h), Color(1, 1, 1, alpha))


func _draw_title() -> void:
	var fr := data.frame(game.frame_index)
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "text" or not GameData.placed(inst): continue
		if inst.x < -20 or inst.x > 800 or inst.y < -20 or inst.y > 600: continue
		var first := String(def.text.paragraphs[0].text)
		if "High Score" in first: continue
		if first == "MORTUUM":   # the logo: object 3 is its face, object 2 its shadow
			if king: continue
			_knp_text(def, inst, 0, game.logo_color if int(def.index) == 3 else game.logo_shadow)
		elif first.begins_with("Arrow keys move"):
			_knp_text(def, inst, maxi(0, game.title_page - 1))   # the controls, story or a help page
		else:
			_knp_text(def, inst, 0, game.title_colors.get(first))
	if king: _draw_logo()
	for s in game.title_sprites():
		var def = _def_named(fr, s[0])
		var id := _first_frame(def) if def != null else ""
		if id != "": _image(id, s[1], s[2])
	for e in game.ents:
		if e.dead: continue
		var id: String = e.image()
		if id != "": _image(id, e.x, e.y)
	var hint := "keys 3 and 5 start at levels 3 and 5"
	if not skin.is_empty(): hint += "      ·      V: the " + ("1995 look" if king else "king's look")
	_label("High score: " + _commas(game.high_score) + "      ·      " + hint,
		400, 281, 17, Color("#ffd0ff"), HORIZONTAL_ALIGNMENT_CENTER, true)
	var a := 0.65 + 0.35 * sin(game.t / 300.0)
	_label("Press SPACE to enter the Mortuum", 400, 254, 24, Color("#ffd040", a), HORIZONTAL_ALIGNMENT_CENTER, true)


static func _def_named(fr: Dictionary, name: String):
	for def in fr.objects:
		if def != null and def.name == name: return def
	return null


static func _first_frame(def: Dictionary) -> String:
	for a in [0, 1]:
		if def.anims.has(a) and def.anims[a].dirs.has(0) and not def.anims[a].dirs[0].frames.is_empty():
			return def.anims[a].dirs[0].frames[0]
	return ""


func _draw_level() -> void:
	# in the order things were made, as the original draws them: later ones on top
	var list := game.ents.filter(func(e): return not e.dead and not e.hidden)
	for s in list:
		var id: String = s.image()
		if id == "": continue
		var alpha := 1.0
		if s.kind == "body" and game.powerup.get("kind") == "shield": alpha = 0.6 + 0.4 * sin(game.t / 80.0)
		_image(id, s.x, s.y, alpha)
	if king: _draw_panel()
	_draw_hud()
	var fr := data.frame(game.frame_index)
	if game.t < 10000:
		for inst in fr.instances:
			var def = fr.objects[int(inst.def)]
			if def == null or def.type != "text": continue
			# its name and, on levels 3 and 5, the weapon you find there
			if String(def.name).begins_with("Level") or String(def.name).begins_with("You've"): _knp_text(def, inst, 0)
	for m in game.messages:
		var text: String = m.text
		var big := 40 if text.length() > 12 else 30
		var x := 746 if text in ["MIGHT", "SHIELD", "HAMMER"] else 347
		_label(text, x, 230 if text.length() > 7 else 256, big if text.length() > 7 else 22, Color("#ffe000"), HORIZONTAL_ALIGNMENT_CENTER, true)
	if game.leaving and game.level < 10: _draw_banner(["ENTERING", "FINAL"])    # level 9: FINAL CHALLENGE!
	elif game.victory: _draw_banner(["VICTORY"])
	if game.intro < 0 and game.t > 1000: _label("Enter: skip", 347, 580, 12, Color("#777"), HORIZONTAL_ALIGNMENT_CENTER)
	if game.paused:
		draw_rect(Rect2(0, 0, 800, 600), Color(0, 0, 0, 0.55))
		_label("PAUSED", 400, 270, 40, Color("#ffe000"), HORIZONTAL_ALIGNMENT_CENTER, true)
		_label("P / Esc to resume", 400, 320, 16, Color("#ccc"), HORIZONTAL_ALIGNMENT_CENTER)


# "ENTERING GATEWAY...", "FINAL CHALLENGE!" or "VICTORY!": the level's two text objects, a shadow
# and the face on it, moved where the original's event 568 puts them.
func _draw_banner(words: Array) -> void:
	var fr := data.frame(game.frame_index)
	var spots := [Vector2(77, 198), Vector2(83, 190)]
	var n := 0
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "text" or not words.any(func(w): return String(def.name).begins_with(w)): continue
		if n >= spots.size(): break
		var at: Dictionary = inst.duplicate()
		at.x = spots[n].x; at.y = spots[n].y
		_knp_text(def, at, 0)
		n += 1


func _placed(name: String) -> Variant:
	var def = game.defs.get(name)
	if def == null: return null
	var fr := data.frame(game.frame_index)
	for inst in fr.instances:
		if is_same(fr.objects[int(inst.def)], def) and GameData.placed(inst): return inst
	return null


func _counter_image(name: String, value: int) -> String:
	var def = game.defs.get(name)
	if def == null or not def.has("counter"): return ""
	var c: Dictionary = def.counter
	var f: Array = c.frames
	var v := clampi(value, int(c.min), int(c.max))
	return f[Mortuum.js_round((v - c.min) * (f.size() - 1) / max(1.0, c.max - c.min))]


func _text_named(prefix: String) -> Variant:
	var fr := data.frame(game.frame_index)
	for o in fr.objects:
		if o != null and o.type == "text" and String(o.name).strip_edges().begins_with(prefix):
			for inst in fr.instances:
				if is_same(fr.objects[int(inst.def)], o): return [o, inst]
	return null


func _draw_hud() -> void:
	var counter := func(name: String, value: int) -> void:
		var inst = _placed(name)
		var id := _counter_image(name, value)
		if inst != null and id != "": _image(id, inst.x, inst.y)
	counter.call("hourglass", game.hourglass)
	counter.call("pentagram", 1 + game.soul / 10)
	counter.call("muscle counter", game.muscle)
	counter.call("shield", game.shield)
	counter.call("lifemeter", game.life)
	var cost: int = Mortuum.SPELLS[game.spell].cost
	var ready := game.soul >= cost
	counter.call("spell on-off", 2 if ready else 1)
	counter.call("spell selected", game.spell)
	var bar := func(name: String, value: int) -> void:
		var inst = _placed(name)
		if inst == null: return
		var w := GameData.extra_le(inst, 10, 2)
		var h := GameData.extra_le(inst, 12, 2)
		var f := clampf(value / 120.0, 0, 1)
		var col := GameData.colorref(GameData.extra_le(inst, 0, 4))
		if king: col = SOUL if name == "soul power" else Color(GOLD, 0.75)
		draw_rect(Rect2(inst.x, inst.y + h * (1 - f), w, h * f), col)
	bar.call("soul power", game.soul)
	bar.call("power needed", cost)
	var spell_name = _text_named("Dragon")
	if spell_name and king:
		var ps: Array = spell_name[0].text.paragraphs
		var said := String(ps[clampi(game.spell - 1, 0, ps.size() - 1)].text).strip_edges()
		_label(said, 749, 543, 17, SOUL_LIGHT if ready else Color("#8a8478"), HORIZONTAL_ALIGNMENT_CENTER, true)
	elif spell_name: _knp_text(spell_name[0], spell_name[1], game.spell - 1, 0x0000ff if ready else 0x008000)   # COLORREF: red / green
	var score_label = _text_named("S C O R E")
	var score = game.defs.get("Score 1")
	var si = _placed("Score 1")
	if king and si:
		_label("S C O R E", 749, 572, 12, GOLD, HORIZONTAL_ALIGNMENT_CENTER, true)
		_label(str(game.score), 749, 592, 20, GOLD_LIGHT, HORIZONTAL_ALIGNMENT_CENTER, true)
		score = null
	elif score_label: _knp_text(score_label[0], score_label[1], 0)
	if score and si:
		_digits(score.score.digits, game.score, si.x, si.y)
	var f1 = _text_named("F1 for Help")     # only level 1 has it
	if f1: _knp_text(f1[0], f1[1], 0)


# The game-over frame as the original lays it out: its own texts, digit counters and stars.
func _draw_over() -> void:
	for e in game.ents:
		if e.dead: continue
		var id: String = e.image()
		if id != "": _image(id, e.x, e.y)
	var fr := data.frame(1)
	for inst in fr.instances:
		var def = fr.objects[int(inst.def)]
		if def == null or not GameData.placed(inst): continue
		if def.type == "text":
			var first := String(def.text.paragraphs[0].text)
			var at: Dictionary = inst
			if int(def.type_raw) & 0x800:      # hidden: only the winner's texts, moved into view
				if not game.won: continue
				at = inst.duplicate()
				if first.begins_with("Freed"): at.x = 82; at.y = 428
				elif first.begins_with("If you"): at.x = 22; at.y = 518
			var para := 0
			if first == "GAME OVER" and game.won: para = 1
			elif first.begins_with("You didn't beat") and game.new_high: para = 1
			elif first.begins_with("NECROMORON"): para = game.rank_paragraph
			_knp_text(def, at, para)
		elif def.type == "counter" or def.type == "score":
			var value := -1
			match String(def.name).strip_edges():
				"level": value = game.level
				"body count": value = game.kills
				"previous score": value = game.score
				"carnage bonus": value = game.bonus
				"total score": value = game.total
				"high score": value = game.total if game.new_high else game.previous_high
			if value < 0: continue
			var digits: Array = def.score.digits if def.type == "score" else def.counter.frames
			_digits(digits, value, inst.x, inst.y)


# A number in digit images, its right edge at x and its bottom at y (as the HUD score).
func _digits(digits: Array, value: int, x: float, y: float) -> void:
	var s := str(value)
	for i in range(s.length() - 1, -1, -1):
		var k := 10 if s[i] == "-" else int(s[i])     # digits are 0-9, then minus
		if k >= digits.size(): continue
		var id: String = digits[k]
		var im := data.image(id)
		if im == null: continue
		x -= im.w
		_image(id, x + im.hx, y - im.h + im.hy)


func _draw_help() -> void:
	draw_rect(Rect2(60, 40, 680, 520), Color(0, 0, 0, 0.85))
	draw_rect(Rect2(60, 40, 680, 520), Color("#a00000"), false, 3)
	_label("MORTUUM", 400, 85, 36, Color("#ff2020"), HORIZONTAL_ALIGNMENT_CENTER, true)
	var lines := [
		["Arrows", "walk; left and right turn you, down backs off"],
		["Q / E", "swing your weapon left / right; hold to swing harder"],
		["1 2 3", "sword, mace (found on level 3), axe (found on level 5)"],
		["Space", "choose a spell"],
		["W", "cast it, if your pentagram holds enough souls"],
		["P / Esc", "pause      M  sound      F1  this help      V  the look"],
		["", ""],
		["Souls", "drift up from the slain; touch them to fill the pentagram"],
		["Spells", "Dragon 1 · Lightning 11 · Apocalypse 40 · Gate 90 souls"],
		["Gate", "the only way out: open one and step in while it glows"],
		["Shield", "soaks blows and grows back; the skull shows your wounds"],
		["Potions", "magicians drop them: might, shield or hammer"],
		["", "A full pentagram makes you stronger."],
	]
	for i in lines.size():
		_label(lines[i][0], 200, 140 + i * 30, 17, Color("#ffd040"), HORIZONTAL_ALIGNMENT_RIGHT, true)
		_label(lines[i][1], 220, 140 + i * 30, 17, Color("#e0e0e0"))
	_label("F1 to close", 400, 540, 14, Color("#888"), HORIZONTAL_ALIGNMENT_CENTER)


# --- the skeleton king's panel and logo ---

# The HUD's panel, drawn over the level's own: black and gold, a plinth under the shield and the
# skull, a framed track for the soul bars with marks at what each spell costs, a plinth under the
# spell, its name, and the score. Everything on it stays where the original put it.
func _draw_panel() -> void:
	draw_rect(Rect2(690, 0, 110, 600), INK)              # from where the original's score box starts
	draw_rect(Rect2(690, 0, 2, 600), GOLD_DARK)
	draw_rect(Rect2(692, 0, 1, 600), GOLD)
	_plinth(Vector2(748, 213), Vector2(40, 11))
	_framed(Rect2(704, 290, 91, 230))
	draw_rect(Rect2(731, 308, 37, 111), GOLD_DARK)
	draw_rect(Rect2(733, 310, 33, 107), Color("#08080c"))
	for spell in Mortuum.SPELLS:
		if spell == null or spell.cost < 2: continue
		var y: float = 311 + 105 * (1 - spell.cost / 120.0)
		draw_line(Vector2(729, y), Vector2(770, y), GOLD_DARK, 1)
	_plinth(Vector2(750, 499), Vector2(38, 13))
	draw_rect(Rect2(693, 524, 107, 26), STONE)
	for y in [524, 549]: draw_rect(Rect2(693, y, 107, 1), GOLD_DARK)
	_framed(Rect2(704, 554, 91, 43))


func _framed(r: Rect2) -> void:
	draw_rect(r, STONE)
	draw_rect(r, GOLD_DARK, false, 2)
	draw_rect(r.grow(-3), Color(GOLD, 0.6), false, 1)
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), GOLD)


func _plinth(at: Vector2, r: Vector2) -> void:
	var rim := PackedVector2Array()
	var top := PackedVector2Array()
	for i in 32:
		var t := i * TAU / 32
		rim.append(at + Vector2(cos(t) * r.x, sin(t) * r.y))
		top.append(at + Vector2(cos(t) * (r.x - 2), sin(t) * (r.y - 2) - 1))
	draw_colored_polygon(rim, GOLD_DARK)
	draw_colored_polygon(top, STONE)


# MORTUUM in gold on a dark plaque under a crown. The original's logo changes colour; here the
# same moments show: the pointer over it or the odd flash make it glow pale, and its slow cycle
# through grey and red brightens and dims the gold.
func _draw_logo() -> void:
	var plaque := Rect2(150, 44, 500, 128)
	draw_rect(plaque, Color(INK, 0.92))
	draw_rect(plaque, GOLD_DARK, false, 3)
	draw_rect(plaque.grow(-6), Color(GOLD, 0.5), false, 1)
	for c in [plaque.position, Vector2(plaque.end.x, plaque.position.y), plaque.end, Vector2(plaque.position.x, plaque.end.y)]:
		draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 8)), GOLD)
	var glow: bool = game.logo_color in [0x00ff00, 0xff00ff]
	var bright: float = {0x808080: 0.82, 0x000080: 0.82, 0xc0c0c0: 1.12, 0x0000ff: 1.22}.get(game.logo_color, 1.0)
	var face := Color(GOLD.r * bright, GOLD.g * bright, GOLD.b * bright)
	# the crown over the middle
	var cx := 400.0
	var crown := PackedVector2Array([Vector2(cx - 30, 82), Vector2(cx - 34, 56), Vector2(cx - 17, 70), Vector2(cx, 48),
		Vector2(cx + 17, 70), Vector2(cx + 34, 56), Vector2(cx + 30, 82)])
	var shade := PackedVector2Array()
	for p in crown: shade.append(p + Vector2(2, 2))
	draw_colored_polygon(shade, Color.BLACK)
	draw_colored_polygon(crown, face)
	draw_circle(Vector2(cx, 74), 3.5, SOUL_LIGHT if glow else GOLD_LIGHT)
	var font := _font("Times New Roman", true)
	var size := 74
	var at := Vector2(cx - 1000, 156)
	draw_string_outline(font, at + Vector2(3, 3), "MORTUUM", HORIZONTAL_ALIGNMENT_CENTER, 2000, size, 8, Color.BLACK)
	draw_string_outline(font, at, "MORTUUM", HORIZONTAL_ALIGNMENT_CENTER, 2000, size, 6, SOUL if glow else GOLD_DARK)
	draw_string(font, at, "MORTUUM", HORIZONTAL_ALIGNMENT_CENTER, 2000, size, SOUL_LIGHT if glow else face)


# --- text ---

func _font(face: String, bold := false, italic := false) -> Font:
	var key := "%s|%s|%s" % [face, bold, italic]
	if not fonts.has(key):
		var f := SystemFont.new()
		f.font_names = PackedStringArray([face, "Liberation Serif" if face == "Times New Roman" else "Arial", "serif"])
		f.font_weight = 700 if bold else 400
		f.font_italic = italic
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		fonts[key] = f
	return fonts[key]


# Text in the plain style the remake uses: Times, with a black drop shadow. y is the baseline.
# In the king's look a text's colour moves into his palette by its hue: yellows to gold, greens
# to pale soul-light, blues to soul, reds to a darker crimson, magentas to violet; greys go cold.
func _tint(c: Color) -> Color:
	if not king: return c
	var out: Color
	if c.s < 0.25: out = c.lerp(SOUL_LIGHT, 0.25)
	elif c.h < 0.05 or c.h >= 0.93: out = Color("#d0404e")
	elif c.h < 0.19: out = GOLD_LIGHT if c.v > 0.9 and c.s < 0.6 else GOLD
	elif c.h < 0.45: out = SOUL_LIGHT
	elif c.h < 0.72: out = SOUL
	else: out = Color("#c8a0f0")
	out.a = c.a
	return out


func _label(text: String, x: float, y: float, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, bold := false) -> void:
	var font := _font("Times New Roman", bold)
	color = _tint(color)
	for pass_ in 2:
		var c := Color(0, 0, 0, color.a) if pass_ == 0 else color
		var d := 1.0 if pass_ == 0 else 0.0
		match align:
			HORIZONTAL_ALIGNMENT_CENTER: draw_string(font, Vector2(x - 1000 + d, y + d), text, align, 2000, size, c)
			HORIZONTAL_ALIGNMENT_RIGHT: draw_string(font, Vector2(x - 2000 + d, y + d), text, align, 2000, size, c)
			_: draw_string(font, Vector2(x + d, y + d), text, align, -1, size, c)


func _paragraph(text: String, x: float, y: float, width: float, size: int, color: Color) -> void:
	var font := _font("Times New Roman")
	var lines := []
	var line := ""
	for word in text.split(" "):
		var t := word if line == "" else line + " " + word
		if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and line != "":
			lines.append(line); line = word
		else: line = t
	lines.append(line)
	for i in lines.size(): _label(lines[i], x, y + i * (size + 4), size, color, HORIZONTAL_ALIGNMENT_CENTER)


# Text in the style of the original: a font from the game's font bank. y is the top.
func _knp_text(def: Dictionary, inst: Dictionary, paragraph := 0, color = null) -> void:
	var ps: Array = def.text.paragraphs
	var p: Dictionary = ps[min(paragraph, ps.size() - 1)]
	var fh := int(ps[0].font) if int(p.font) == 0xffff else int(p.font)
	var fd: Dictionary = data.game.fonts.get(str(fh), { face = "Arial", height = -14, weight = 400 })
	var size := absi(int(fd.height)) if int(fd.height) else 14
	var face := "Courier New" if "Courier" in String(fd.face) else "Times New Roman" if "Times" in String(fd.face) else "Arial"
	var font := _font(face, int(fd.weight) >= 700, bool(fd.get("italic", 0)))
	# Later paragraphs all store the same navy, a default that is never shown: the text keeps
	# its object's colour (paragraph 0's) unless an event set another.
	var c := int(p.color) if paragraph == 0 or int(p.color) != 0x800000 else int(ps[0].color)
	var col := _tint(GameData.colorref(c if color == null else color))
	var w := GameData.extra_le(inst, 10, 2)
	if w == 0: w = 200
	# Bit 0 of def.text.unk is set on every text, yet the original draws them all left-aligned
	# (the level title starts at its x; the help pages are padded with spaces to line up).
	var center := false
	var y: float = inst.y + font.get_ascent(size)
	for raw in String(p.text).replace("\r", "").split("\n"):
		for l in _wrap(font, raw, w, size):
			# like canvas fillText with a maxWidth: a line too wide for the box is squeezed into it
			var tw := font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var sx := minf(1.0, w / tw) if tw > 0 else 1.0
			var x: float = inst.x + (w - tw * sx) / 2 if center else inst.x
			draw_set_transform(Vector2(x, y), 0, Vector2(sx, 1))
			if king: draw_string_outline(font, Vector2.ZERO, l, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 8), INK)
			draw_string(font, Vector2.ZERO, l, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			draw_set_transform(Vector2.ZERO)
			y += Mortuum.js_round(size * 1.15)


static func _wrap(font: Font, text: String, width: float, size: int) -> Array:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width * 1.35: return [text]
	var out := []
	var line := ""
	for word in text.split(" "):
		var t := word if line == "" else line + " " + word
		if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and line != "":
			out.append(line); line = word
		else: line = t
	out.append(line)
	return out


static func _commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
