# Mortuum, rewritten by hand.
#
# Same art, sounds and level layouts as the 1995 original (read from web/data/game.json, the
# export of MORT10.GAM), but the rules are plain code instead of Klik & Play events. The numbers
# come from the original event lists in docs/events/: speeds are in 1/8 pixel per update, 50
# updates a second, 32 directions with 0 pointing right and counting counter-clockwise.
#
# This is only the rules. It draws nothing and plays nothing: view.gd does that, and the AI
# trainer runs it with no window at all. Sounds to play are queued in `sounds`.
class_name Mortuum
extends RefCounted

const TICK := 20                                   # ms per update
const FIELD := Rect2i(0, 0, 695, 600)              # the arena; the HUD panel is to the right
const SPAWN_ZONE := { x1 = 45, y1 = 49, x2 = 644, y2 = 549 }
const START := Vector2(350, 300)
const W := GameData.OBSTACLE_WORDS

static var COS := PackedFloat64Array()
static var SIN := PackedFloat64Array()
const ACCEL := [0.0078125, 0.01171875, 0.015625, 0.0234375, 0.03125, 0.0390625, 0.046875, 0.0625,
	0.078125, 0.09375, 0.1875, 0.21875, 0.25, 0.28125, 0.3125, 0.34375, 0.375, 0.40625, 0.4375,
	0.46875, 0.5625, 0.625, 0.6875, 0.75, 0.8125, 0.875, 0.9375, 1.0, 1.0625, 1.125, 1.25, 1.3125,
	1.375, 1.4375, 1.5, 1.5625, 1.625, 1.6875, 1.75, 1.875, 2.0, 2.125, 2.1875, 2.3125, 2.4375,
	2.5, 2.625, 2.6875, 2.8125, 2.875, 3.0]
const FOUR_WAYS := 0x01010101
const EIGHT_WAYS := 0x11111111

const WEAPONS := {
	1: { name = "sword", anim = 0, thrust = 40, swing = 10, crush = 3, inertia = 0 },
	2: { name = "mace", anim = 12, thrust = 15, swing = 15, crush = 1, inertia = 2 },
	3: { name = "axe", anim = 13, thrust = 25, swing = 23, crush = 2, inertia = 5 },
	4: { name = "hammer", anim = 14, thrust = 70, swing = 35, crush = 1, inertia = -1 },   # potion
}
const SPELLS := [
	null,
	{ name = "Dragon", cost = 1 },
	{ name = "Lightning", cost = 11 },
	{ name = "Apocalypse", cost = 40 },
	{ name = "Gate", cost = 90 },
]
const RANKS := [[1000000, "ALMIGHTY LORD OF DEATH"], [750000, "AVATAR OF DOOM"], [500000, "DARK LORD"],
	[225000, "SPECTRE OF DREAD"], [100000, "RENOWNED SLAUGHTERER"], [50000, "WALKING NIGHTMARE"],
	[10000, "HORROR FROM THE GRAVE"], [3000, "SMALL-TIME SLAYER"], [499, "UNDEAD WEENIE"], [-1, "NECROMORON"]]

const FOES := ["spearman", "crossbowman", "magician"]
const HIGH_SCORE_FILE := "user://highscore"

var data: GameData
var rng := RandomNumberGenerator.new()
var keys := {}                      # key names held down, like the browser's KeyboardEvent.code
var pressed := {}                   # ...and those that went down this update
var sounds: Array[String] = []      # to be played by whoever shows the game
var persist := true                 # keep the high score on disk
var muted := false
var paused := false
var help := false
var high_score := 0
var quit := false                   # the player chose QUIT (or pressed Q) on the title screen

# the title screen, as the original's frame 1 events run it
const TITLE_HIGHLIGHT := 0x00ffff   # COLORREF: yellow
const TITLE_PLAIN := 0x800000       # COLORREF: navy, the buttons' own colour
const TITLE_START_DELAY := 4000     # START and S: the foghorn, then about 4 s until the game starts
var title_page := 1                 # the original's "text counter": 1 controls, 2 story, 3-14 help pages
var title_colors := {}              # button text -> COLORREF set by a click
var start_in := 0                   # ms until a START click begins the game; 0 when none
var mouse := Vector2(-1000, -1000)  # where the pointer is, set by whoever shows the game
var logo_color := 0                 # COLORREF of the MORTUUM logo's face...
var logo_shadow := 0                # ...and of its shadow
var cursor: Ent                     # the spiky ball that follows the pointer
var _word := 0                      # the original's "word" counter, which drives the logo colours
var _word_down := false
var _logo_flash := 0                # ms until the logo may flash green again
var _fireballs_out := false         # a click's fireballs are still on their way

var scene := "title"
var t := 0
var frame_index := 0
var level := 1
var defs := {}
var ents: Array[Ent] = []
var by_kind := {}                   # kind -> Array[Ent], the dead included until the update ends
var obstacle: PackedInt64Array
var blocked: PackedInt64Array       # obstacle, plus the HUD side of the screen
var reach2 := 0.0                   # no two things further apart than this can touch
var sums: PackedInt32Array          # the obstacle's summed-area table, to skip open floor fast
var rules: Dictionary               # this level's rules, from levels.gd

var score := 0
var kills := 0
var muscle := 1
var soul := 0
var life := 5                       # 1 healthy .. 6 dead (the original counts damage up)
var shield := 4                     # 1 none .. 4 full, 5 potion: untouchable
var shield_timer := 0
var weapon := 1
var powerup := {}                   # { kind, until, saved, grow }
var spell := 1
var intro := -100                   # counts up to 0 while the player materialises
var dying := 0
var gone := 0
var leaving := 0
var hourglass := 1                  # the hourglass counter: 1 shows nothing, 2-12 fill it up
var swing := 0                      # sword angle relative to the body, -9..9
var swing_speed := 0                # how hard the sword is moving
var swing_acc := 0                  # momentum until the next step of the swing
var turn_power := 0                 # body rotation added to a swing, -10..10
var hit_lock := 0
var controls_back := 0              # times on the level clock, which starts again at 0
var glow_until := 0
var whooshed := false
var blood_trail := 0
var shrapnel_speed := 0
var messages: Array = []            # [{ text, until }]
var victory := false
var body: Ent
var sword: Ent
var skull: Ent

# the end of a game
var won := false
var bonus := 0
var total := 0
var new_high := false
var previous_high := 0
var rank := ""
var rank_paragraph := 0             # which paragraph of the game-over rank text: 0 NECROMORON ... 9


static func _static_init() -> void:
	for d in 32:
		COS.append(cos(d * PI / 16))
		SIN.append(-sin(d * PI / 16))


func _init(game_data: GameData) -> void:
	data = game_data
	reach2 = 2 * data.reach + 2
	rng.randomize()
	if FileAccess.file_exists(HIGH_SCORE_FILE):
		high_score = int(FileAccess.get_file_as_string(HIGH_SCORE_FILE))
	title()


# --- little helpers ---

static func accel(v: int) -> float:
	return ACCEL[clampi(v, 0, ACCEL.size() - 1)]

static func js_round(v: float) -> int:
	return floori(v + 0.5)

static func wrap32(d: float) -> int:
	return ((js_round(d) % 32) + 32) % 32

static func dir_to(x0: float, y0: float, x1: float, y1: float) -> int:
	return wrap32(atan2(-(y1 - y0), x1 - x0) / (PI / 16))

static func random_dir_from_mask(g: Mortuum, m: int) -> int:
	var ds := []
	for d in 32:
		if m & (1 << d): ds.append(d)
	return ds[g.rand(ds.size())] if not ds.is_empty() else 0

func rand(n: int) -> int:
	return floori(rng.randf() * n) if n > 0 else 0

func down(code: String) -> bool: return keys.has(code)
func hit(code: String) -> bool: return pressed.has(code)

func sound(name: String) -> void:
	if not muted: sounds.append(name)

func every(ms: int) -> bool:
	return t / ms != (t - TICK) / ms


# --- scenes ---

func title() -> void:
	scene = "title"
	t = 0
	frame_index = 0
	title_page = 1
	title_colors = {}
	start_in = 0
	logo_color = 0; logo_shadow = 0
	_word = 0; _word_down = false; _logo_flash = 0; _fireballs_out = false
	defs = data.defs(0)
	ents = []
	by_kind = {}
	var fr := data.frame(0)
	for inst in fr.instances:
		if not GameData.placed(inst): continue
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "active": continue
		if inst.x < -20 or inst.y < -20 or inst.x > 820 or inst.y > 620: continue
		if def.name.strip_edges() == "Active object 5": continue    # only shown with the story
		add(def.name.strip_edges(), inst.x, inst.y)
	cursor = add("Active object 1", 199, -50)


func new_game(lvl := 1) -> void:
	score = 0
	kills = 0
	muscle = 1
	soul = 0
	start_level(lvl)


func start_level(lvl: int) -> void:
	scene = "level"
	level = lvl
	frame_index = lvl + 1
	var fr := data.frame(frame_index)
	obstacle = data.obstacle(frame_index)
	sums = data.obstacle_sums[frame_index]
	blocked = obstacle.duplicate()
	for y in 600:
		for x in range(FIELD.end.x, 800): blocked[y * W + (x >> 5)] |= 1 << (x & 31)
	defs = data.defs(frame_index)
	t = 0
	ents = []
	by_kind = {}
	paused = false
	rules = Levels.rules_for(level)
	muscle = mini(muscle, rules.muscle_start)

	life = 5
	shield = 4
	shield_timer = 0
	weapon = 1
	powerup = {}
	spell = 1
	intro = -100
	dying = 0
	gone = 0
	leaving = 0
	hourglass = 1
	swing = 0
	swing_speed = 0
	swing_acc = 0
	turn_power = 0
	hit_lock = 0
	controls_back = 0
	glow_until = 0
	messages = []
	victory = false

	# what the level places at the start
	for inst in fr.instances:
		if not GameData.placed(inst): continue
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "active": continue
		if inst.x < -20 or inst.y < -20 or inst.x > 820 or inst.y > 620: continue
		var s := add(def.name.strip_edges(), inst.x, inst.y)
		if s.kind == "door": s.look_at_point(363, 299)
		if s.kind == "magician": init_enemy(s)
	body = null
	sword = null
	skull = null


func game_over(did_win: bool) -> void:
	scene = "over"
	t = 0
	won = did_win
	frame_index = 1
	bonus = kills * kills * level / 3
	total = score + bonus
	new_high = total > high_score
	previous_high = high_score
	if new_high:
		high_score = total
		if persist:
			var f := FileAccess.open(HIGH_SCORE_FILE, FileAccess.WRITE)
			if f: f.store_string(str(total))
	for i in RANKS.size():
		if total > RANKS[i][0]:
			rank = RANKS[i][1]; rank_paragraph = RANKS.size() - 1 - i; break
	# the stars and the one-shot flourish the original's game-over frame places
	defs = data.defs(1)
	ents = []
	by_kind = {}
	var fr := data.frame(1)
	for inst in fr.instances:
		if not GameData.placed(inst): continue
		var def = fr.objects[int(inst.def)]
		if def == null or def.type != "active": continue
		if inst.x < -20 or inst.y < -20 or inst.x > 820 or inst.y > 620: continue
		add(def.name.strip_edges(), inst.x, inst.y)
	if won: sound("crowdchr")


# --- entities ---

func add(name: String, x: float, y: float) -> Ent:
	var def = defs.get(name)
	if def == null: return null
	var s := Ent.new(self, def, x, y, name)
	ents.append(s)
	if not by_kind.has(name): by_kind[name] = []
	by_kind[name].append(s)
	return s


func all(kind: String) -> Array[Ent]:
	var out: Array[Ent] = []
	for e in by_kind.get(kind, []):
		if not e.dead: out.append(e)
	return out


func count(kind: String) -> int:
	var n := 0
	for e in by_kind.get(kind, []):
		if not e.dead: n += 1
	return n


# In the order they arrived, like the browser remake, so fights play out the same way.
func enemies() -> Array[Ent]:
	var out: Array[Ent] = []
	for e in ents:
		if not e.dead and e.kind in FOES: out.append(e)
	return out


func any_door_touches(s: Ent) -> bool:
	for d in by_kind.get("door", []):
		if touch(s, d): return true
	return false


func fx(name: String, x: float, y: float) -> Ent: return add(name, x, y)
func explode(x: float, y: float) -> Ent: return fx("Explode", x, y)
func blast(x: float, y: float) -> Ent: return fx("Explosion 3", x, y)


func shoot(from: Ent, name: String, spd: float, d = null) -> Ent:
	var at := Vector2(from.x, from.y)     # from the crossbow's tip, the staff... not the middle
	if from.box(): at += Vector2(from.bi.ax - from.bi.hx, from.bi.ay - from.bi.hy)
	var p := add(name, at.x, at.y)
	if p == null: return null
	p.dir = wrap32(from.dir if d == null else d)
	p.speed = spd
	p.choose_anim()
	return p


func init_enemy(e: Ent) -> void:
	e.stun = 0; e.wounds = 0; e.aggro = 0; e.cooldown = 0; e.charge = 0; e.cast = 0; e.hit_cool = 0


# --- collision ---

# Is any pixel of the thing's mask on an obstacle? (Off the screen counts as clear.)
func _on_obstacle(s: Ent) -> bool:
	var im := s.bi
	if not GameData.any_in(sums, s.bx, s.by, s.bx + im.w, s.by + im.h): return false
	var m := data.mask(im)
	var words := im.words
	for r in im.h:
		var y := s.by + r
		if y < 0 or y >= 600: continue
		for c in words:
			var bits := m[r * words + c]
			if bits and bits & GameData.window(obstacle, y * W, W, s.bx + 32 * c): return true
	return false


func hits_wall(s: Ent) -> bool:
	if not s.box(): return false
	if s.bx < FIELD.position.x or s.by < FIELD.position.y or s.bx + s.bi.w > FIELD.end.x or s.by + s.bi.h > FIELD.end.y: return true
	return _on_obstacle(s)


func hits_wall_blade(s: Ent) -> bool:
	return s.box() and _on_obstacle(s)


# How many of the thing's pixels are in a wall or off the arena.
func wall_overlap(s: Ent) -> int:
	if not s.box(): return 0
	var im := s.bi
	if s.bx >= 0 and s.by >= 0 and s.bx + im.w <= FIELD.end.x and s.by + im.h <= 600 \
			and not GameData.any_in(sums, s.bx, s.by, s.bx + im.w, s.by + im.h):
		return 0
	var m := data.mask(im)
	var n := 0
	for r in im.h:
		var y := s.by + r
		for c in im.words:
			var bits := m[r * im.words + c]
			if not bits: continue
			if y >= 0 and y < 600:
				var off := s.bx + 32 * c
				var out := GameData.window(blocked, y * W, W, off)
				if off < 0: out |= (1 << min(32, -off)) - 1
				if off + 32 > 800:
					var k := 800 - off
					out |= 0xFFFFFFFF if k <= 0 else 0xFFFFFFFF & ~((1 << k) - 1)
				bits &= out
			while bits:
				bits &= bits - 1
				n += 1
	return n


# If the thing is in a wall (a turn or a new animation frame can swap in a bigger mask, a push
# can shove it in), move it to the nearest clear spot within `reach` pixels, or failing that
# to the spot that overlaps least, so it works its way out instead of bouncing in place forever.
func unstick(s: Ent, reach := 16) -> void:
	var worst := wall_overlap(s)
	if worst == 0: return
	var ox := s.x
	var oy := s.y
	var best := Vector2(ox, oy)
	for r in range(1, reach + 1):
		for d in range(0, 32, 2):
			s.x = ox + COS[d] * r; s.y = oy + SIN[d] * r
			var n := wall_overlap(s)
			if n == 0: return
			if n < worst:
				worst = n; best = Vector2(s.x, s.y)
	s.x = best.x; s.y = best.y


func touch(a: Ent, b: Ent) -> bool:
	if a == null or b == null or a == b or a.dead or b.dead: return false
	if absf(a.x - b.x) > reach2 or absf(a.y - b.y) > reach2: return false
	if not a.box() or not b.box(): return false
	var ia := a.bi
	var ib := b.bi
	var x0: int = max(a.bx, b.bx)
	var x1: int = min(a.bx + ia.w, b.bx + ib.w)
	if x0 >= x1: return false
	var y0: int = max(a.by, b.by)
	var y1: int = min(a.by + ia.h, b.by + ib.h)
	if y0 >= y1: return false
	var ma := data.mask(ia)
	var mb := data.mask(ib)
	for y in range(y0, y1):
		var ra := (y - a.by) * ia.words
		var rb := (y - b.by) * ib.words
		for c in ia.words:
			var off := a.bx + 32 * c
			if off >= x1 or off + 32 <= x0: continue
			var bits := ma[ra + c]
			if bits and bits & GameData.window(mb, rb, ib.words, off - b.bx): return true
	return false


func outside(s: Ent) -> bool:
	if not s.box(): return true
	return s.bx + s.bi.w <= 0 or s.by + s.bi.h <= 0 or s.bx >= FIELD.end.x or s.by >= 600


func is_obstacle(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= 800 or y >= 600: return false
	return obstacle[y * W + (x >> 5)] & (1 << (x & 31)) != 0


# Turn a moving thing away from whatever it ran into, probing the four diagonals.
func bounce(s: Ent, ox = null, oy = null) -> void:
	var bx: float = s.x if ox == null else ox
	var by: float = s.y if oy == null else oy
	s.x = bx; s.y = by
	var base := (s.dir + 16) % 32
	var best := base
	for tr in [0, 16, -16, 8, -8, 12, -12, 4, -4, 20, -20, 24, -24, 28, -28]:
		var d := wrap32(base + tr)
		s.x = bx + COS[d] * 8; s.y = by + SIN[d] * 8
		var free := not hits_wall(s)
		s.x = bx; s.y = by
		if free:
			best = d; break
	s.dir = wrap32(best + rand(3) - 1)


func push(a: Ent, b: Ent) -> void:   # two bodies that touch get shoved apart
	var d := dir_to(b.x, b.y, a.x, a.y)
	a.dir = d; b.dir = (d + 16) % 32


# --- the update loop: one call is one fiftieth of a second ---

func update() -> void:
	if hit("KeyM"): muted = not muted
	if hit("F1"): help = not help
	if scene == "level" and (hit("KeyP") or hit("Escape") or hit("AltLeft") or hit("AltRight")): paused = not paused
	if paused or help:
		pressed.clear(); return
	t += TICK
	if scene == "title": _update_title()
	elif scene == "level": _update_level()
	else: _update_over()
	pressed.clear()


func _update_title() -> void:
	if hit("Space") or hit("Enter"):
		sound("foghorn"); new_game(1); return
	if hit("KeyS"): _title_start()
	if hit("KeyQ"):
		quit = true; return
	if start_in > 0:
		start_in -= TICK
		if start_in <= 0:
			new_game(1); return
	# only 3 and 5 jump ahead, to those levels (the original's events 113 and 114)
	for n in [3, 5]:
		if hit("Digit%d" % n):
			sound("foghorn"); new_game(n); return
	_title_logo()
	_title_cursor()
	for e in ents:
		if e.dead: continue
		if e.kind == "Active object 4": e.follow_path()
		e.animate()
		if (e.kind == "flash" or e.kind == "Explode") and e.finished >= 0: e.dead = true
	ents = ents.filter(func(e): return not e.dead)
	for k in by_kind: by_kind[k] = by_kind[k].filter(func(e): return not e.dead)
	if t == 1000: sound("mort1")
	if (t < 30000 and every(2600)) or (t > 30000 and every(9000)): sound("ominous")
	if every(4500): sound("hit4")


# The logo's colours: a counter runs up to 9 and back down to 0, and on the way passes
# through grey, light grey and red; the pointer over the logo flashes it green, and now and
# then it flashes magenta.
func _title_logo() -> void:
	var was := _word
	if not _word_down and every(160): _word += 1
	if _word_down and every(150): _word -= 1
	if _word != was:
		match _word:
			4: logo_color = 0
			5: logo_color = 0x808080; logo_shadow = 0
			6: logo_color = 0x000080 if _word_down else 0xc0c0c0; logo_shadow = 0
			7: logo_color = 0x0000ff; logo_shadow = 0
			9: _word_down = true
			0: _word_down = false
	_logo_flash = max(0, _logo_flash - TICK)
	if cursor and _logo_flash == 0 and cursor.x >= 147 and cursor.x <= 676 and cursor.y >= 56 and cursor.y <= 170:
		logo_color = 0x00ff00; logo_shadow = 0x008000; _logo_flash = 100
	if every(500) and rand(100) < 5:
		logo_color = 0xff00ff; logo_shadow = 0x800080


# The pointer is a spiky ball trailing sparks. A click sends four fireballs at it from around
# it, and they burst where they meet; the four corner skulls watch it.
func _title_cursor() -> void:
	if cursor == null: return
	var balls := all("fireball")
	if t > 1000 and balls.is_empty() and count("Explode") == 0:
		cursor.x = mouse.x; cursor.y = mouse.y
	if t > 1000 and every(50): add("flash", cursor.x, cursor.y)
	for f in balls:
		var ox := f.x
		var oy := f.y
		if every(60): f.look_at_point(cursor.x, cursor.y)
		f.glide()
		if f.x < -50 or f.x > 850 or f.y < -50 or f.y > 650:
			f.dead = true; continue
		if touch(f, cursor):
			f.dead = true; add("Explode", f.x, f.y); continue
		for g in balls:
			if g != f and not g.dead and touch(f, g):
				f.dead = true; add("Explode", f.x, f.y); break
		if f.dead: continue
		# a ball that has passed the pointer without touching it still bursts on arrival
		if Vector2(f.x - cursor.x, f.y - cursor.y).length() > Vector2(ox - cursor.x, oy - cursor.y).length() + 1:
			f.dead = true; add("Explode", f.x, f.y)
	if _fireballs_out and count("fireball") == 0: _fireballs_out = false
	if every(20):
		for sk in all("skull 2"): sk.look_at_point(cursor.x, cursor.y)


func _title_fireballs() -> void:
	if count("fireball") > 0: return
	for o in [[0, -51], [51, 0], [0, 55], [-46, 0]]:
		var f := add("fireball", cursor.x + o[0], cursor.y + o[1])
		if f: f.look_at_point(cursor.x - 1, cursor.y)
	sound("ball8")
	_fireballs_out = true


# A left click on the title screen at (x, y): the original's button zones.
func title_click(x: float, y: float) -> void:
	if scene != "title": return
	if cursor: _title_fireballs()
	var inside := func(x1: int, y1: int, x2: int, y2: int) -> bool:
		return x >= x1 and x <= x2 and y >= y1 and y <= y2
	if inside.call(65, 543, 222, 592):
		title_colors["START"] = TITLE_HIGHLIGHT
		_title_start()
	elif inside.call(241, 545, 402, 594):
		quit = true
	elif inside.call(421, 547, 576, 593):
		title_page = 1
		title_colors["CONTROLS"] = TITLE_HIGHLIGHT
		title_colors["HELP"] = TITLE_PLAIN
		title_colors["More..."] = TITLE_PLAIN
	elif inside.call(596, 549, 744, 589):
		title_page = 2
		title_colors["CONTROLS"] = TITLE_PLAIN
		title_colors["HELP"] = TITLE_HIGHLIGHT
	elif inside.call(623, 499, 737, 537) and title_page != 1:
		title_page = 2 if title_page >= 14 else title_page + 1
	if title_page > 1: title_colors["More..."] = TITLE_HIGHLIGHT


func _title_start() -> void:
	if start_in > 0: return
	sound("foghorn")
	start_in = TITLE_START_DELAY


# Example sprites the original places beside some pages of the title text: [object name, x, y].
func title_sprites() -> Array:
	match title_page:
		2: return [["Active object 5", 662, 312]]
		3: return [["spearman", 254, 383], ["crossbow", 315, 384], ["soul", 574, 392],
				["pentaflash 2", 495, 440], ["gate", 303, 495]]
		4: return [["wizard", 252, 358], ["Potion", 494, 358]]
	return []


func _update_over() -> void:
	if t > 1000 and (hit("Space") or hit("Enter")):
		title(); return
	# Stars drift, and wrap round at the edges with a new speed; the fast ones (star3) come
	# back heading inward (the original's events 15-34).
	for e in ents:
		if e.dead: continue
		e.glide()
		var side := 0
		if e.x < 0: e.x += 800; side = 1
		elif e.x > 800: e.x -= 800; side = 2
		if e.y < 0: e.y += 600; side = 4
		elif e.y > 600: e.y -= 600; side = 8
		if side:
			match e.kind:
				"star1": e.speed = rand(30) + 5
				"star2": if side != 2: e.speed = rand(10) + 3
				"star3":
					e.speed = rand(30) + 50
					e.dir = random_dir_from_mask(self, {1: 0x00fffe00, 2: 0xfe0000ff, 4: 0x0000fffe, 8: 0x0000fffe}[side])
		e.animate()
		if e.kind == "Active object 3" and e.finished >= 0: e.dead = true
	ents = ents.filter(func(e): return not e.dead)
	# the original's sound build-up
	if t == 1000 or (t > 1000 and every(2600)): sound("ominous")
	if t > 5000 and every(6000): sound("foghorn")
	if t > 12000 and every(7200): sound("spell2")
	if t > 20000 and every(3500): sound("ball8")
	if t > 26000 and every(4770): sound("fluxboil")
	if t > 40000 and every(2000): sound("hit4")


func _update_level() -> void:
	# the hourglass shows every 10 s how far the level has run, briefly until it runs out (at 300 s
	# on level 1, 170-180 s later on), then stays (the original's events 661 and 662)
	if every(10000): hourglass = mini(12, 2 + t / int(rules.glass_step))
	if hourglass > 1 and every(3000) and t < rules.glass_until: hourglass = 1
	if t == 181000: sound("gethim")       # the angels are near (the event calls it "ominous")
	_update_intro()
	# the summoning leaves you weak; you recover during the first seconds, even before you appear
	if t > 3000 and t < 17000 and every(1500) and life > 1 and not dying:
		life -= 1; blast(771, 212)
	if body:
		_update_player()
		_update_sword()
		_update_spells()
		_update_health()
	_update_spawning()
	_update_enemies()
	_update_projectiles()
	_update_things()
	if scene != "level": return
	for e in ents:
		if not e.dead: e.animate()
	ents = ents.filter(func(e): return not e.dead)
	for k in by_kind: by_kind[k] = by_kind[k].filter(func(e): return not e.dead)
	messages = messages.filter(func(m): return m.until > t)
	_update_ending()


# The player is summoned in the middle of the arena: eight heartbeats whose flashes pile up, rings
# of sparks, then a blast and the body; its sword and skull come with the last sparks.
func _update_intro() -> void:
	if intro >= 0:
		if sword and sword.hidden and not leaving and every(200):
			sword.hidden = false; skull.hidden = false
			_spark_ring()
		return
	if hit("Enter") and intro < -1: intro = -1
	if intro < -20 and every(1000):
		intro += 10
		fx("pentaflash", START.x, START.y)
		sound("breathe")
	if intro >= -20 and intro < -1 and every(200):
		intro += 1
		_spark_ring()
		if intro == -5:
			for p in [[350, 263], [388, 290], [373, 326], [328, 329], [317, 292]]: fx("pentaflash", p[0], p[1])
	if intro == -1:
		intro = 0
		for p in all("pentaflash"): p.dead = true
		body = add("body", START.x, START.y)
		sword = add("sword", START.x, START.y)
		skull = add("skull", START.x, START.y)
		sword.hidden = true; skull.hidden = true
		# the level places these three before anything else, so all the rest is drawn over them
		ents.resize(ents.size() - 3)
		ents = [sword, body, skull] as Array[Ent] + ents
		body.dir = 8; body.speed = 0
		sword.speed = 0; skull.speed = 0
		body.rot = 0; body.reverse = false
		for p in [[349, 262], [389, 293], [375, 329], [330, 331], [316, 295], [351, 300]]: explode(p[0], p[1])
		blast(350, 300)
		sound("cannon2")


func _spark_ring() -> void:
	for p in [[350, 279], [370, 295], [368, 317], [332, 317], [330, 295], [344, 295], [356, 295], [359, 302], [350, 307], [341, 303]]:
		fx("flash", p[0], p[1])
	sound("phantom3")


# Race-car steering: up pushes, down brakes then reverses, left/right turn.
func _update_player() -> void:
	var b := body
	var mv := b.mv
	if leaving: return      # dying, you still run around until the body bursts, as in the original
	var stunned := t < controls_back
	var up := not stunned and down("ArrowUp")
	var dn := not stunned and down("ArrowDown")
	var left := not stunned and down("ArrowLeft")
	var right := not stunned and down("ArrowRight")
	if up and dn:
		up = false; dn = false
	var forward := dn if b.reverse else up
	var back := up if b.reverse else dn
	if b.bouncing: b.speed = max(0.0, b.speed - accel(int(mv.decel)))
	elif back:
		if b.speed == 0 and not b.held:
			b.reverse = not b.reverse; b.speed = accel(int(mv.accel))
		else: b.speed = max(0.0, b.speed - accel(int(mv.decel)))
	elif forward: b.speed = min(float(mv.speed), b.speed + accel(int(mv.accel)))
	b.held = up or dn
	if left != right:
		b.rot += int(mv.rotation)
		while b.rot > 100:
			b.rot -= 100
			b.dir = wrap32(b.dir + (1 if left else -1))
	if every(100) and b.speed > 0: b.speed = maxf(0, b.speed - 1)
	if every(300) and b.bouncing: b.speed = 0
	if b.speed > 0:
		var ox := b.x
		var oy := b.y
		var s := -1.0 if b.reverse != b.bouncing else 1.0
		b.x += s * COS[b.dir] * b.speed / 8
		b.y += s * SIN[b.dir] * b.speed / 8
		# Turning swaps in a rotated image whose mask can reach into a wall, so the body may already
		# overlap one before it moves. Refuse only moves that dig deeper, or it is stuck for good.
		var nx := b.x
		var ny := b.y
		var now := wall_overlap(b)
		b.x = ox; b.y = oy
		var was_door := any_door_touches(b)
		var before := wall_overlap(b) if now else 0
		b.x = nx; b.y = ny
		var at_door := not was_door and any_door_touches(b)
		if now > before or at_door:
			b.x = ox; b.y = oy
			if at_door and not b.bouncing: b.bouncing = true      # walls stop you, doors throw you back
			else: b.speed = 0
	if b.speed <= 0: b.bouncing = false
	unstick(b, 6)
	# turning while swinging adds force to the blow
	if left and every(80) and turn_power < 10: turn_power += 1
	if right and every(80) and turn_power > -10: turn_power -= 1
	if every(200): turn_power -= signi(turn_power)


# A hit sends you back the way you came, as fast as you were going, until you have braked to a
# stop. Standing still, you stay where you are. It takes your controls only when `dazed`, until the
# clock's next 0.4 s.
func recoil(dazed := false) -> void:
	if body.speed > 0: body.bouncing = true
	if dazed: controls_back = maxi(controls_back, (t / 400 + 1) * 400)


# Is the body on its way towards this thing?
func _heading_for(o: Ent) -> bool:
	var s := -1.0 if body.reverse != body.bouncing else 1.0
	return body.speed > 0 and s * (COS[body.dir] * (o.x - body.x) + SIN[body.dir] * (o.y - body.y)) > 0


func weapon_stats() -> Dictionary:
	var w: Dictionary = WEAPONS[weapon].duplicate()
	w.swing += muscle
	if weapon == 4: w.thrust += muscle
	return w


func _update_sword() -> void:
	var w := weapon_stats()
	if powerup.is_empty() or powerup.kind != "hammer":
		for n in range(1, rules.weapons + 1):     # the mace is found on level 3, the axe on 5
			if hit("Digit%d" % n) and weapon != n:
				weapon = n; sound("sharpen")
	# Q swings counter-clockwise, E clockwise; holding the key builds momentum.
	var q := down("KeyQ")
	var e := down("KeyE")
	if hit("KeyQ") and swing < 9:
		swing_speed = 1; swing += 1
	if hit("KeyE") and swing > -9:
		swing_speed = 1; swing -= 1
	var push_by: int = 15 + muscle * 2 - w.inertia * 2 + swing_speed
	if q and swing < 9: swing_acc += push_by
	if e and swing > -9: swing_acc -= push_by
	while swing_acc > 50:
		swing = min(9, swing + 1); swing_speed += 1; swing_acc -= 50
	while swing_acc < -50:
		swing = max(-9, swing - 1); swing_speed += 1; swing_acc += 50
	if every(200) and swing_speed > 0: swing_speed -= 1
	if swing_speed > 4 and not whooshed:
		sound("whoosh04" if weapon >= 3 else "swipe1")
		whooshed = true
	if swing_speed <= 4: whooshed = false

	var b := body
	var s := sword
	var k := skull
	s.x = b.x; k.x = b.x
	s.y = b.y; k.y = b.y
	s.dir = wrap32(b.dir + swing)
	k.dir = b.dir
	var anim: int = WEAPONS[weapon].anim
	if s.forced != anim: s.force(anim)
	if k.anim == 12 and t > glow_until: k.force(0)

	if (q or e) and swing_speed + muscle - w.inertia > 10 and count("flash") < 15:
		var f := fx("flash", s.x, s.y)
		if f: f.dir = weapon
	if hits_wall_blade(s):
		if swing_speed > 1:
			var f := fx("flash", s.x, s.y)
			if f: f.dir = weapon
		swing_speed = 1; swing_acc = 0

	# a blow lands
	if hit_lock > 0: hit_lock -= 1
	for en in enemies():
		if hit_lock > 0 or en.hit_cool > t or not touch(s, en): continue
		_strike(en, q, e, w)
		break
	for bolt in all("crossbow bolt"):
		if swing_speed > 6 and touch(s, bolt):
			bolt.dead = true; sound("click3")   # sample 11; the event's stale name says "ball8"
	for a in all("angel"):
		if swing_speed > 3 and not a.slain and touch(s, a):
			a.slain = t; sound("axehit"); bounce(a)


# Damage = the thrust of the weapon plus the body's speed, plus the swing and the turn.
func _strike(en: Ent, q: bool, e: bool, w: Dictionary) -> void:
	var s := sword
	var damage: int = w.thrust + muscle * 6 + js_round(body.speed)
	var push_dir := s.dir
	if q:
		damage += swing_speed * w.swing; push_dir = s.dir + 8; swing_speed = 1
	if e:
		damage += swing_speed * w.swing; push_dir = s.dir - 8; swing_speed = 1
	if turn_power:
		damage += absi(turn_power) * w.swing
		push_dir = s.dir + (8 if turn_power > 0 else -8)
		turn_power = 0
	fx("sword hit", en.x, en.y)
	hit_lock = 2
	en.hit_cool = t + 120
	sound("axehit" if weapon >= 3 else "hit4")
	_wound(en, damage, push_dir, w.crush)


func _wound(en: Ent, damage: int, d: int, crush: int) -> void:
	var k: Dictionary = rules[en.kind]
	if damage <= k.tough:
		# glances off: both recoil (but crossbowmen don't push you back until level 3)
		en.stun = max(en.stun, 3 * k.stun_tick)
		bounce(en)
		if en.kind != "crossbowman" or level > 2: recoil(en.kind == "magician" or level < 3)
		return
	en.wounds += damage - k.soak
	en.stun = damage / k.stun_per * k.stun_tick
	en.dir = wrap32(d)
	en.speed = min(100, damage / k.push / crush)
	en.aggro = 3
	if en.kind != "magician": en.force(13)
	else:
		en.force(1); en.cast = 0
	fx("blood splat", en.x, en.y)
	blood_trail = damage / 30
	shrapnel_speed = 30 + damage / 10
	if en.kind == "spearman": score += 10


func kill(en: Ent, how := "blade") -> void:
	if en.dead: return
	en.dead = true
	var k: Dictionary = rules[en.kind]
	score += k.score
	kills += 1
	# a wizard's last word is sample 21 ("diehell"; the event calls it "no", a name the sound
	# bank no longer has); the others scream
	sound("diehell" if en.kind == "magician" else ["aiiee", "damn", "glack", "uff", "koff", "screech"][rand(6)])
	for i in 6:
		var sh := fx("shrapnel", en.x + rand(5) - 2, en.y + rand(5) - 2)
		if sh:
			sh.dir = rand(32)
			sh.speed = max(5, (shrapnel_speed if shrapnel_speed else 40) + rand(30) - 15)
	for i in 2:
		var b := fx("blood splat", en.x, en.y)
		if b: b.dir = rand(32)
	if how != "apocalypse": add("soul", en.x, en.y - 7)
	if en.kind == "magician":
		explode(en.x, en.y - 5); blast(en.x + 2, en.y - 2)
		var p := add("Potion", en.x, en.y)
		if p: p.frame = rand(12)


# --- spells ---

func _update_spells() -> void:
	if dying or leaving: return
	if hit("Space"):
		spell = spell % 4 + 1; sound("click3")
	var sp: Dictionary = SPELLS[spell]
	if hit("KeyW") and soul > 0:
		fx("pentaflash", skull.x, skull.y)
		glow()
		sound(["spell1", "spell2", "spell3"][rand(3)])
	if soul < sp.cost: return
	if spell == 1 and down("KeyW") and count("player spell") < 12:
		soul = max(0, soul - rand(2))
		var f := shoot(skull, "player spell", 43)
		if f:
			f.force(1); f.spell = "fire"
		sound("fireball")
	if not hit("KeyW"): return
	if spell == 2:
		soul -= 3
		var l := shoot(body, "player spell", 86)
		if l:
			l.force(12); l.spell = "lightning"
		sound("whoosh04")
	elif spell == 3:
		soul -= 40
		sound("cannon2")
		for en in enemies():
			explode(en.x, en.y); blast(en.x, en.y)
			if level == 10:            # the last three wizards shrug it off, and their servants score nothing
				if en.kind == "magician": continue
				en.dead = true
				for i in 2: fx("shrapnel", en.x, en.y)
				continue
			score += rules[en.kind].carnage - rules[en.kind].score
			kill(en, "apocalypse")
	elif spell == 4 and rules.gate:
		soul -= 90
		sound("cannon2")
		var g := add("gateway", skull.x, skull.y)
		if g:
			g.dir = body.dir; g.speed = 60


func glow() -> void:
	skull.force(12); glow_until = t + 600


# --- health: damage counts up to 6; the shield soaks blows and grows back ---

func hurt(amount: int) -> void:
	if body == null or dying or intro < 0 or leaving: return
	recoil()
	if shield == 5:
		sound("aahh"); fx("pentaflash", skull.x, skull.y); return
	if shield > 1:
		shield = max(1, shield - amount)
		sound("exert1")
		explode(body.x, body.y); blast(body.x, body.y)
	else:
		life = min(6, life + amount)
		sound("hurt1")
		fx("blood splat", body.x, body.y)
		fx("blood splat", skull.x, skull.y)
		explode(772, 206)
	shield_timer = t + 10000


func _update_health() -> void:
	if dying:
		_update_death(); return
	# souls heal you, ten at a time
	if t > 31000 and every(8000) and life > 1 and soul > 9:
		soul -= 10; life -= 1; sound("breathe")
		blast(772, 211); blast(746, 45)
	if shield < 4 and t >= shield_timer:
		shield += 1; shield_timer = t + 10000
	# a full pentagram makes you stronger
	if soul >= 120 and every(12000) and muscle < rules.muscle_max:
		muscle += 1; soul = 0
		if powerup.get("kind") == "might": powerup.saved += 1
		sound("whoosh04")
		for p in [[746, 135], [761, 144], [733, 132]]: explode(p[0], p[1])
		fx("pentaflash", skull.x, skull.y)
		for a in all("angel"): a.dead = true
	soul = min(120, soul)
	_update_powerup()
	if life >= 6:
		dying = 30; sound("hit1")


func _update_death() -> void:
	var b := body
	if every(250) and dying > 10:
		dying -= 1
		sound("hurt1")
		explode(b.x, b.y)
		var s := shoot(b, "player spell", 25, rand(32))
		if s:
			s.force(1); s.spell = "fire"
	if every(600): blast(b.x, b.y)
	if dying == 10:
		dying = 9
		sound("cannon2")
		for s in [b, sword, skull]: s.dead = true
		for p in [[9, 5], [-11, -10], [0, 9]]: explode(b.x + p[0], b.y + p[1])
		blast(b.x, b.y)
		for i in 6:
			var s := fx("shrapnel", b.x, b.y)
			if s:
				s.dir = rand(32); s.speed = 40 + rand(30)
		body = null
		gone = t


# Potions: what you get depends on the frame the bottle shows when you grab it.
func _update_powerup() -> void:
	var b := body
	for p in all("Potion"):
		if not touch(b, p): continue
		p.dead = true
		explode(p.x, p.y)
		sound("phantom3")
		glow()
		if not powerup.is_empty():
			score += 1000; powerup.until += 5000; continue
		var f := p.frame
		if f < 5:
			powerup = { kind = "might", until = t + rules.might_ms, saved = muscle, grow = t + 10000 }
			message("MIGHT", rules.might_ms)
		elif f < 9:
			powerup = { kind = "shield", until = t + rules.shield_ms, saved = shield }
			shield = 5
			message("SHIELD", rules.shield_ms)
		else:
			powerup = { kind = "hammer", until = t + rules.hammer_ms, saved = weapon }
			weapon = 4
			explode(sword.x, sword.y)
			message("HAMMER", rules.hammer_ms)
	var pu := powerup
	if pu.is_empty(): return
	if pu.kind == "might" and t < pu.grow and every(1000) and muscle < rules.muscle_max:
		muscle += 1; sound("aahh"); blast(746, 131)
	if t >= pu.until:
		if pu.kind == "might": muscle = pu.saved
		if pu.kind == "shield": shield = 4
		if pu.kind == "hammer": weapon = pu.saved
		powerup = {}
		sound("phantom3")


func message(text: String, ms: int) -> void:
	messages = [{ text = text, until = t + ms }]


# --- enemies ---

# Every few seconds a door may open and spit out a 'nascent', which becomes a spearman,
# a crossbowman or (rarely, later on) a magician once it is inside the arena.
func _update_spawning() -> void:
	var doors := all("door")
	if not doors.is_empty() and not victory: _update_doors(doors)
	_update_angels()


func _update_doors(doors: Array[Ent]) -> void:
	var army := count("spearman") + count("crossbowman") + count("magician")
	if every(rules.troops_every) and not count("nascent") and rand(11) + army < 8 + float(t) / rules.troops_div:
		_spawn(doors, "spearman" if rand(rules.troops_range) < 14 else "crossbowman")
	if every(rules.wizards_every) and t > rules.wizards_from and count("magician") < 3 and not count("nascent") \
			and 10 + army < rand(rules.wizards_rand) + float(t) / rules.wizards_div:
		_spawn(doors, "magician")


# Angels come for those who linger.
func _update_angels() -> void:
	if t > rules.angels_from and every(4000) and not count("angel") and rand(100) + float(t) / 6000 > rules.angels_over and body:
		var a := add("angel", rand(695), -50 if rand(2) else 650)
		if a:
			a.speed = min(100.0, 10 + float(t) / 6000)
			a.look_at_point(body.x, body.y)
			sound("wingflap")


func _spawn(doors: Array[Ent], kind: String) -> void:
	var d := doors[rand(doors.size())]
	var n := shoot(d, "nascent", 9)
	d.force(12)
	if n:
		n.becomes = kind; n.decel = 0
	sound("whizz2")


func _update_enemies() -> void:
	var b := body
	for n in all("nascent"):
		n.glide()
		var inside: bool = n.x >= SPAWN_ZONE.x1 and n.x <= SPAWN_ZONE.x2 and n.y >= SPAWN_ZONE.y1 and n.y <= SPAWN_ZONE.y2
		if inside:
			n.dead = true
			var e := add(n.becomes, n.x, n.y)
			if e:
				init_enemy(e); e.dir = n.dir; e.speed = 8
	var foes := enemies()
	for en in foes:
		if en.dead: continue
		var ox := en.x
		var oy := en.y
		if en.stun > 0: en.stun = max(0, en.stun - TICK)
		if en.kind == "spearman": _spearman(en, b)
		elif en.kind == "crossbowman": _crossbowman(en, b)
		else: _magician(en, b)
		if en.dead: continue
		en.glide()
		if hits_wall(en) or any_door_touches(en):
			if en.speed > 20: en.speed = 1
			bounce(en, ox, oy)
			if en.kind != "spearman" and en.stun == 0: en.dir = random_dir_from_mask(self, FOUR_WAYS)
		# a crushing blow kills once the body comes to rest
		if en.wounds > rules[en.kind].lethal and en.speed < 40:
			kill(en)
			sound("axehit")
			continue
		for other in foes:
			if other != en and touch(en, other):
				push(en, other); break
		if b and touch(en, b) and not (en.kind == "spearman" and en.playing(12)):
			_bump(en, b, ox, oy)
		unstick(en)
	_voices()
	for tp in all("teleporter"):
		var ox := tp.x
		var oy := tp.y
		tp.glide()
		if hits_wall(tp): bounce(tp, ox, oy)
		unstick(tp)
		if every(2000): tp.charge -= rand(4)
		if tp.charge < 1:
			tp.dead = true
			var m := add("magician", tp.x, tp.y + 2)
			if m:
				init_enemy(m); m.wounds = tp.wounds; m.speed = 8; m.dir = random_dir_from_mask(self, FOUR_WAYS)
			sound("whoosh04")
	for a in all("angel"):
		a.glide()
		if a.slain and t - a.slain > 600:
			a.dead = true
			for p in [[-3, -4], [-4, -17], [-18, -8], [14, -7]]: explode(a.x + p[0], a.y + p[1])
			blast(a.x - 2, a.y - 8)
			sound("screech")
			score += 75
			continue
		if not a.slain and not a.struck and b and every(750):
			a.look_at_point(b.x, b.y); sound("wingflap")
		if not a.slain and not a.struck and b and touch(a, b):
			a.struck = true
			hurt(2)
		if t - a.born > 3000 and outside(a): a.dead = true


# You and an enemy walk into each other: it turns back. A spearman stops you, a wizard throws you
# back, and a crossbowman doesn't slow you at all (the original's events 252, 349 and 462).
func _bump(en: Ent, b: Ent, ox: float, oy: float) -> void:
	if COS[en.dir] * (b.x - en.x) + SIN[en.dir] * (b.y - en.y) > 0:
		en.x = ox; en.y = oy
		bounce(en)
	if not _heading_for(en): return          # you can always back away
	if en.kind == "spearman": b.speed = 0
	elif en.kind == "magician": recoil()


# Now and then one of them stops to shout (the original's events 650, 651 and 658): spearmen
# every second, crossbowmen every 1.33 s once 15 s have passed, wizards every 3 s, each the
# likelier the more of them there are. A wizard's mutterings come with its casting gesture.
# One voice at a time: when a wizard chants, whoever would have shouted that tick keeps quiet.
func _voices() -> void:
	var chant := every(3000) and count("magician") > rand(6)
	if chant:
		# a wizard in the middle of something chants too, he just doesn't start the gesture again
		var idle := all("magician").filter(func(e): return e.stun == 0 and e.cast == 0 and not e.playing(12))
		if not idle.is_empty(): idle[rand(idle.size())].force(12)
		sound("omn" if rand(2) else "sanctos")
	if body == null or dying: return
	var pick := func(kind: String, chance_of: int) -> Ent:
		var l := all(kind).filter(func(e): return e.stun == 0 and e.cast == 0 and not e.playing(12) and not e.playing(13))
		if l.is_empty() or count(kind) <= rand(chance_of): return null
		return l[rand(l.size())]
	if every(1000):
		var sp: Ent = pick.call("spearman", 16)
		if sp:
			sp.force(13); sp.stun = 6 * 80; sp.dir = random_dir_from_mask(self, FOUR_WAYS)
			if not chant: sound(["diehell", "gethim", "dontlet", "watchout", "surround"][rand(5)])
	if every(1330) and t > 15000:
		var cb: Ent = pick.call("crossbowman", 16)
		if cb:
			cb.force(13); cb.stun = 3 * 80
			if not chant: sound(["die", "hesmine", "hold"][rand(3)])


# Spearmen wander, grow bolder as you come near, then charge.
func _spearman(en: Ent, b: Ent) -> void:
	if en.stun > 0:
		if en.stun <= TICK and en.playing(13): en.force(1)
		return
	if every(1000) and en.speed < 10: en.speed += 1
	if every(1000) and rand(3) == 0 and en.aggro < rand(10): en.dir = random_dir_from_mask(self, EIGHT_WAYS)
	if b == null or dying: return
	if every(200) and en.near(b, 130) and en.aggro < 10: en.aggro += 1
	if every(300) and rand(10) < en.aggro and rand(4) == 0: en.look_at_point(b.x, b.y)
	if every(200) and en.near(b, 80) and rand(10) < en.aggro and not en.playing(12):
		en.look_at_point(b.x, b.y)
		en.force(12)
		en.speed = 10
		en.aggro += 1
		sound("warcry" if rand(2) else "warcry2")
	if en.playing(12) and every(250): en.look_at_point(b.x, b.y)
	if en.playing(12) and touch(en, b):
		sound("hit1")
		hurt(1)
		b.speed = 0                          # a spearman stops you dead
		en.dir = (en.dir + 16) % 32
		en.stun = 20 * 80
		en.force(1)
		en.aggro = 3


# Crossbowmen walk in straight lines and shoot when you line up with them.
func _crossbowman(en: Ent, b: Ent) -> void:
	if en.stun > 0:
		if en.stun <= TICK and en.playing(13): en.force(1)
		return
	if every(1000) and en.cooldown > 0: en.cooldown -= 1
	if every(3000) and rand(3) == 0 and not en.playing(12):
		en.dir = random_dir_from_mask(self, FOUR_WAYS); en.speed = 8
	if en.finished == 12:
		en.speed = rand(8) + 1
		sound("arrow1")
		shoot(en, "crossbow bolt", rules.bolt_speed)
	if b == null or dying: return
	var lined: bool = absf(en.x - b.x) < rules.bow_sight or absf(en.y - b.y) < rules.bow_sight
	if every(rules.bow_every) and lined and en.cooldown == 0 and (level > 2 or not count("crossbow bolt")):
		en.look_at_point(b.x, b.y)
		en.dir = js_round(en.dir / 8.0) * 8 % 32
		en.cooldown = rules.bow_rest
		en.speed = 1
		en.force(12)
		if rules.bow_cry: sound("warcry" if rand(2) else "warcry2")


# Magicians cast two kinds of bolt, and blink away when you get close. Those of level 10 also
# summon crossbowmen and angels.
func _magician(en: Ent, b: Ent) -> void:
	if en.stun > 0: return
	if en.finished == 12:
		if en.cast == 1:
			en.dead = true
			var tp := add("teleporter", en.x, en.y)
			if tp:
				tp.charge = 2; tp.wounds = en.wounds; tp.dir = rand(32); tp.speed = 100
			return
		if en.cast == 2: shoot(en, "enemy spell", rules.spell_speed, dir_to(en.x, en.y, b.x, b.y) if rules.spell_aimed and b else null)
		if en.cast == 3: shoot(en, "enemy spell 2", 33)
		if en.cast == 4:               # the last wizards summon help
			var cb := add("crossbowman", en.x + 29, en.y)
			if cb:
				init_enemy(cb); explode(en.x + 33, en.y + 1)
		if en.cast == 5:
			var a := add("angel", en.x + 35, en.y - 1)
			if a:
				explode(en.x + 34, en.y + 1); sound("wingflap")
				if b: a.look_at_point(b.x, b.y)
		en.cast = 0; en.speed = 8; en.dir = random_dir_from_mask(self, FOUR_WAYS)
	if en.cast: return
	if every(1000): en.charge += rand(rules.wizard_charge)
	if b == null or dying: return
	if every(500) and en.near(b, 120) and not count("teleporter") and t > en.blink_at:
		en.blink_at = t + 1000
		en.cast = 1; en.look_at_point(b.x, b.y); en.force(12); en.speed = 0
		sound("whoosh")
	elif en.charge > 20 and every(1000):
		en.charge = 0
		en.cast = 2 + rand(rules.wizard_spells); en.look_at_point(b.x, b.y); en.force(12); en.speed = 0
		sound("whoosh")


# --- projectiles ---

func _update_projectiles() -> void:
	var b := body
	for p in all("player spell"):
		p.glide()
		if p.spell == "fire" and p.finished == 1:
			p.dead = true; explode(p.x, p.y); continue
		if outside(p):
			p.dead = true; continue
		if hits_wall(p):
			if p.spell == "fire":
				p.dead = true; explode(p.x, p.y); continue
			if every(100): blast(p.x, p.y)
		for en in enemies():
			if not touch(p, en): continue
			p.dead = true
			explode(p.x, p.y)
			var big := p.spell == "lightning"
			if big:
				blast(p.x, p.y); sound("hit1")
			en.wounds += 20 + rand(200) if big else rand(30)
			en.stun = (rand(60) if big else rand(20)) * rules[en.kind].stun_tick
			en.dir = p.dir; en.speed = max(en.speed, 10.0)
			if en.kind == "magician":
				en.cast = 0; en.force(1)
			else: en.force(13)
			if en.wounds > rules[en.kind].lethal: kill(en)
			break
		if p.dead: continue
		for a in all("angel"):
			if touch(p, a):
				p.dead = true; a.slain = t; explode(p.x, p.y)
		for name in ["crossbow bolt", "enemy spell", "enemy spell 2"]:
			for q in all(name):
				if touch(p, q):
					p.dead = true; q.dead = true; explode(p.x, p.y)
	for bolt in all("crossbow bolt"):
		if bolt.dead: continue
		bolt.glide()
		if hits_wall(bolt) or outside(bolt) or any_door_touches(bolt):
			bolt.dead = true; continue
		# explosions stop them, and so does another bolt
		if all("Explode").any(func(e): return e.born < t and touch(bolt, e)):
			bolt.dead = true; continue
		for other in all("crossbow bolt"):
			if other != bolt and touch(bolt, other):
				bolt.dead = true; other.dead = true
		if bolt.dead: continue
		if b and touch(bolt, b):
			bolt.dead = true; sound("hit1"); hurt(1); continue
		for en in all("spearman"):
			if not touch(bolt, en): continue
			bolt.dead = true
			en.stun = rand(25) * 80; en.wounds += rand(50) + 30; en.force(13); bounce(en)
			if en.wounds > rules.spearman.lethal: kill(en)
			break
	for name in ["enemy spell", "enemy spell 2"]:
		for s in all(name):
			s.glide()
			if outside(s):
				s.dead = true; continue
			# walls do not stop a wizard's bolts, they only flare; a door may
			if name == "enemy spell" and rules.spell_doors and any_door_touches(s):
				s.dead = true; explode(s.x, s.y); continue
			if every(100) and _on_wall(s): blast(s.x, s.y)
			if b and touch(s, b):
				s.dead = true; explode(s.x, s.y)
				_spell_hits(name)
				continue
			if name == "enemy spell 2":
				for en in enemies():
					if en.kind != "magician" and touch(s, en):
						s.dead = true; explode(s.x, s.y); break


	# the two kinds cancel each other, and the green one catches wizards in mid-blink
	for s in all("enemy spell"):
		for q in all("enemy spell 2"):
			if touch(s, q):
				s.dead = true; q.dead = true; explode(s.x, s.y); break
		for tp in all("teleporter"):
			if not s.dead and tp.born < t and touch(s, tp): tp.dead = true


func _on_wall(s: Ent) -> bool:
	return s.box() and _on_obstacle(s)


# What a wizard's bolt does: it hurts, or, deeper down, drains souls or strength past any shield.
func _spell_hits(name: String) -> void:
	if dying or leaving or intro < 0: return
	if name == "enemy spell":
		sound("hit1")
		if rules.spell_drain:
			recoil()
			soul = maxi(0, soul - 10 - rand(40))
			explode(745, 45)
		else: hurt(rules.spell_hurt)
		return
	if rules.spell2_weakens:
		recoil()
		muscle = maxi(1, muscle - 1)
		sound("hurt1")
		return
	sound("cannon2")
	hurt(rules.spell2_hurt)
	if rules.spell2_flings:           # thrown across the room, and out of control for a while
		body.dir = rand(32); body.speed = 20 + rand(40); body.bouncing = true
		controls_back = t + 3000 + rand(1000)


# --- souls, potions, debris, the gateway ---

func _update_things() -> void:
	var b := body
	for name in ["soul", "shrapnel", "blood splat", "Potion", "gateway"]:
		for s in all(name):
			var ox := s.x
			var oy := s.y
			s.glide()
			if hits_wall(s):
				if name == "blood splat":
					s.speed = 0; s.x = ox; s.y = oy
				else:
					bounce(s, ox, oy); unstick(s)
	for s in all("soul"):
		if s.finished == 1:
			s.dead = true; explode(s.x, s.y); continue
		if b and not dying and touch(b, s):
			s.dead = true
			explode(s.x, s.y)
			score += 50
			soul = min(120, soul + 10)
			glow()
			sound(["aahh", "yes1", "spell%d" % (1 + rand(3))][rand(3)])
		for m in all("magician"):
			if touch(m, s):
				s.dead = true; m.wounds = max(0, m.wounds - 100); explode(s.x, s.y)
	for s in all("shrapnel"):
		if s.speed == 0: s.dead = true
	for s in all("blood splat"):
		if s.speed == 0 and t - s.born > 300: s.dead = true
	for p in all("Potion"):
		if p.speed == 0 and not p.rest: p.rest = t
		if p.rest and t - p.rest > 3000:
			p.dead = true; explode(p.x, p.y); blast(p.x, p.y)
	if blood_trail > 0 and count("blood splat") < 12 and sword:
		blood_trail -= 1
		var bs := fx("blood splat", sword.x, sword.y)
		if bs: bs.dir = rand(32)
	for name in ["Explode", "Explosion 3", "flash", "sword hit", "pentaflash"]:
		for f in all(name):
			if name == "pentaflash" and intro < 0: continue      # they pile up until you appear
			if f.finished >= 0 or (f.done and f.anim >= 0): f.dead = true
			elif name == "flash" and b and f.born < t and touch(f, b): f.dead = true     # event 173
	for d in all("door"):
		if d.finished == 12: d.force(0)
	_trim("Explode", 6); _trim("blood splat", 12); _trim("shrapnel", 12)
	for p in all("pentaflash"):
		if skull and intro >= 0:
			p.x = skull.x; p.y = skull.y

	# gateway: opens where it comes to rest; step in while it is open to leave the level
	for g in all("gateway"):
		if g.speed == 0 and g.forced != 13 and not g.opened:
			g.opened = true; g.force(13); sound("cannon2")
		# the gate is a ring, so standing in its middle counts as touching it
		if g.playing(13) and b and not leaving and (touch(b, g) or g.near(b, 24)):
			leaving = t
			sound("cannon2")
			for p in [[-1, -11], [14, -1], [0, 9], [-11, 0]]: explode(g.x + p[0], g.y + p[1])
			blast(g.x, g.y)
			for s in [b, sword, skull]: s.hidden = true
		if g.finished == 13:
			# the level ends when the gate that took you in has finished opening
			if leaving:
				_next_level(); return
			g.dead = true; explode(g.x, g.y)
	if leaving and t - leaving > 10000: _next_level()     # in case the gate is gone


func _trim(name: String, most: int) -> void:
	var l := all(name)
	for i in l.size() - most: l[i].dead = true


func _update_ending() -> void:
	# the original checks every 13 s of the level whether the body is gone (event 659), so the
	# game ends at the next 13 s mark after the body bursts
	if gone and every(13000): game_over(false)
	# the last level has no doors: kill the three wizards and a gateway opens home
	if level == 10 and not victory and body and t > 5000 and not count("magician") and not count("teleporter"):
		victory = true
		score += 50000
		var g := add("gateway", 352, 301)
		if g: g.speed = 0
		sound("cannon2")


func _next_level() -> void:
	if not powerup.is_empty():
		if powerup.kind == "might": muscle = powerup.saved
		powerup = {}
	if level >= 10:
		level = 10; game_over(true); return
	start_level(level + 1)
