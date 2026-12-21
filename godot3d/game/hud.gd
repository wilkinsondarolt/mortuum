# What is drawn flat over the 3D view during play: the status plates in the corners, messages,
# the flashes when you are hurt, and the pause and help screens. stage.gd draws the title and
# game-over screens; ui.gd has the look they share.
#
# The HUD only reads the world. To react to what happens (a wound, a spell coming within reach)
# it compares the world with what it saw the frame before.
class_name Hud
extends Control

const PAUSE_ITEMS := ["RESUME", "HELP", "QUIT TO TITLE"]
const SPELL_ICONS := ["", "dragon", "lightning", "apocalypse", "gate"]
const SPELL_COLORS := [Color.WHITE, Color("#ff8a2a"), Color("#a8ecff"), Color("#ff4a3a"), Color("#e45cff")]
const WEAPON_ICONS := ["", "sword", "mace", "axe", "hammer"]
const POWER_COLORS := { might = Color("#ff4a4a"), shield = Color("#6aa2ff"), hammer = Color("#f2b74a") }
const POWER_ICONS := { might = "life", shield = "shield", hammer = "hammer" }
const M := 18.0                   # margin from the screen's edges

var main                          # Main
var pause_sel := 0                # the pause menu's lit button

# what the world looked like last frame, and the flashes (1 fading to 0) its changes set off
var _w: World
var _t := 0.0
var _life := 1
var _shield := 4
var _muscle := 1
var _weapon := 1
var _spell := 1
var _ready_was := [false, false, false, false, false]
var _dash_was := true
var _hurt := 0.0
var _wounded := false             # hurt on this level: until then the summoning's weakness is not shown as danger
var _block := 0.0
var _ready_flash := [0.0, 0.0, 0.0, 0.0, 0.0]
var _might_flash := 0.0
var _weapon_flash := 0.0
var _spell_flash := 0.0
var _dash_flash := 0.0
var _life_ghost := 1.0            # the lost part of the life bar drains after the blow
var _power_most := 1.0            # the longest the running power-up has had left
var _msg := ""
var _msg_since := 0.0
var _was_paused := false
var _glass: Array[Texture2D] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().msaa_2d = Viewport.MSAA_4X      # the plates' and icons' slanted edges


func _process(dt: float) -> void:
	_t += dt
	_watch(dt)
	queue_redraw()


func text(t: String, pos: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, kind := "body") -> void:
	UI.text(self, t, pos, size, color, align, kind)


# Notice what changed in the world since last frame.
func _watch(dt: float) -> void:
	var w: World = main.world if main and main.scene == "level" else null
	if w == null or w.player == null:
		_w = null; return
	var ready := [false]
	for i in range(1, 5): ready.append(w.soul >= int(World.SPELLS[i].cost))
	var dash: bool = w.player.dash_cool <= 0
	if w != _w:      # a new level: nothing to compare with yet
		_hurt = 0; _block = 0; _might_flash = 0; _weapon_flash = 0; _spell_flash = 0; _dash_flash = 0
		_ready_flash = [0.0, 0.0, 0.0, 0.0, 0.0]
		_life_ghost = (6.0 - w.life) / 5.0
		_msg = ""
		_wounded = false
		pause_sel = 0
	else:
		if w.life > _life:
			_hurt = 1.0; _wounded = true
		if w.shield < _shield and _shield < 5: _block = 1.0
		if w.muscle > _muscle: _might_flash = 1.0
		if w.weapon != _weapon: _weapon_flash = 1.0
		if w.spell != _spell: _spell_flash = 1.0
		if dash and not _dash_was: _dash_flash = 1.0
		for i in range(1, 5):
			if ready[i] and not _ready_was[i]: _ready_flash[i] = 1.0
	_w = w
	_life = w.life; _shield = w.shield; _muscle = w.muscle; _weapon = w.weapon; _spell = w.spell
	_ready_was = ready; _dash_was = dash
	_hurt = maxf(0, _hurt - dt / 0.8)
	_block = maxf(0, _block - dt / 0.5)
	_might_flash = maxf(0, _might_flash - dt / 1.5)
	_weapon_flash = maxf(0, _weapon_flash - dt / 0.4)
	_spell_flash = maxf(0, _spell_flash - dt / 0.4)
	_dash_flash = maxf(0, _dash_flash - dt / 0.4)
	for i in 5: _ready_flash[i] = maxf(0, _ready_flash[i] - dt / 0.9)
	var life := (6.0 - w.life) / 5.0
	_life_ghost = life if _life_ghost < life else move_toward(_life_ghost, life, dt * 0.35)
	var said: String = w.messages[0].text if not w.messages.is_empty() else ""
	if said != _msg:
		_msg = said; _msg_since = _t
	if w.powerup.is_empty(): _power_most = 1.0
	else: _power_most = maxf(_power_most, w.powerup.until - w.time)
	if w.paused and not _was_paused: pause_sel = 0
	_was_paused = w.paused


func _draw() -> void:
	if main == null: return
	var size := get_viewport_rect().size
	if main.scene == "level" and main.world:
		_level(size)
		if main.world.paused and not main.help: _pause(size)
	if main.error != "":
		text(main.error, Vector2(size.x / 2, size.y / 2), 22, Color("#ff8080"), HORIZONTAL_ALIGNMENT_CENTER)
	if main.help: _help(size)


# --- during play ---

func _level(size: Vector2) -> void:
	var w: World = main.world
	if w.player == null: return
	var c := size / 2
	var whole := Rect2(Vector2.ZERO, size)
	# the screen's edges redden when you bleed, and stay red, breathing slowly, while you are near death
	var red := _hurt * 0.55
	if _low(w): red = maxf(red, 0.3 if w.life >= 6 else (0.2 if w.life == 5 else 0.13) + 0.05 * sin(_t * 2.6))
	if red > 0.01: draw_texture_rect(UI.vignette(), whole, false, Color(0.75, 0.0, 0.04, red))
	if _block > 0.01: draw_texture_rect(UI.vignette(), whole, false, Color(0.45, 0.62, 1.0, _block * 0.4))
	# crosshair
	draw_circle(c, 3.5, Color(0, 0, 0, 0.35))
	draw_circle(c, 2.0, Color(UI.BONE, 0.8))
	_score(w)
	_vitals(w, Vector2(M, size.y - M - 98))
	_magic(w, Vector2(c.x - 156, size.y - M - 104))
	_arms(w, Vector2(size.x - M - 290, size.y - M - 98))
	# top right: the key to the help, and the potion you are on
	var y := M
	if w.level == 1:
		var tw := UI.width("for Help", 15, "bold")
		UI.keycap(self, "F1", Vector2(size.x - M - tw - 7 - UI.keycap_width("F1", 20), y + 11), 20)
		text("for Help", Vector2(size.x - M - tw, y + 16), 15, UI.EMBER, HORIZONTAL_ALIGNMENT_LEFT, "bold")
		y += 32
	if not w.powerup.is_empty(): _power(w, Vector2(size.x - M - 210, y))
	_messages(w, c)


# Near death: two wounds from it or fewer. You also rise from the summoning that weak, which is
# no cause for alarm until something has hit you.
func _low(w: World) -> bool:
	return w.life >= 4 and (_wounded or w.time > 17)


func _score(w: World) -> void:
	var s := _commas(w.score)
	var r := Rect2(M, M, maxf(132, UI.width(s, 24, "bold") + 28), 52)
	UI.plate(self, r, 8)
	text("SCORE", r.position + Vector2(13, 18), 11, UI.ASH, HORIZONTAL_ALIGNMENT_LEFT, "display")
	text(s, r.position + Vector2(13, 42), 24, UI.BONE, HORIZONTAL_ALIGNMENT_LEFT, "bold")
	if w.hourglass > 1: _hourglass(w, Vector2(M + 2, M + 62))


# Bottom left, the body: shield over life, and might under them.
func _vitals(w: World, at: Vector2) -> void:
	var r := Rect2(at, Vector2(306, 98))
	var low := _low(w) and w.life < 6
	UI.plate(self, r, 10, 0.86, UI.BRONZE.lerp(UI.BLOOD_HOT, 0.5 + 0.3 * sin(_t * 2.6)) if low else UI.BRONZE)
	var x := at.x + 44
	var wide := 248.0
	# shield: three plates of steel, gold while the potion lasts
	var charmed := w.shield == 5
	var steel := UI.EMBER if charmed else UI.STEEL
	UI.icon(self, "shield", at + Vector2(24, 21), 9, steel if w.shield > 1 else Color(UI.ASH, 0.5))
	for i in 3:
		var p := Rect2(x + i * (wide + 4) / 3.0, at.y + 16, (wide + 4) / 3.0 - 4, 9)
		UI.gauge(self, p, 1.0 if charmed or w.shield - 1 > i else 0.0, steel.darkened(0.15))
	if _block > 0: draw_rect(Rect2(x - 2, at.y + 14, wide + 4, 13), Color(1, 1, 1, _block * 0.5))
	# life: five wounds' worth
	var life := (6.0 - w.life) / 5.0
	var bar := Rect2(x, at.y + 37, wide, 16)
	var beat := 1.0 + (0.12 * sin(_t * 2.6) if low else 0.0) + _hurt * 0.25
	UI.icon(self, "life", at + Vector2(24, 45), 10 * beat, UI.BLOOD_HOT if w.life < 6 else Color(UI.ASH, 0.5))
	UI.gauge(self, bar, _life_ghost, Color("#f4e6d0"))
	UI.gauge(self, bar, life, Color("#d41a2c"), 5)
	if _hurt > 0: draw_rect(bar.grow(2), Color(1, 0.3, 0.3, _hurt * 0.35))
	# might
	text("MIGHT", Vector2(x - 1, at.y + 80), 12, UI.ASH, HORIZONTAL_ALIGNMENT_LEFT, "display")
	var most: int = maxi(w.rules.muscle_max, w.muscle)          # 5 on level 1, up to 10 deeper down
	var gap := minf(22, 118.0 / most)
	var big := minf(7, gap * 0.48)
	for i in most:
		var p := Vector2(x + 76 + i * gap, at.y + 75)
		var lit := i < w.muscle
		if lit and _might_flash > 0: draw_texture_rect(UI.glow(), Rect2(p - Vector2(16, 16), Vector2(32, 32)), false, Color(UI.EMBER, _might_flash * 0.8))
		UI.diamond(self, p, big, Color(UI.BLOOD_HOT.lerp(UI.EMBER, _might_flash)) if lit else Color(0, 0, 0, 0.6))
		UI.diamond(self, p, big, UI.BRONZE if lit else UI.BRONZE_DIM, false)
	if not w.powerup.is_empty() and w.powerup.kind == "might":
		text("potion", Vector2(at.x + 294, at.y + 80), 13, POWER_COLORS.might, HORIZONTAL_ALIGNMENT_RIGHT, "italic")


# Bottom middle, the magic: the souls you hold against what each spell costs.
func _magic(w: World, at: Vector2) -> void:
	var r := Rect2(at, Vector2(312, 104))
	UI.plate(self, r, 10)
	var cost: int = World.SPELLS[w.spell].cost
	var ready := w.soul >= cost
	# the spell's name: red when you can cast it, green when you cannot
	var name_col := UI.tint(Color("#ff3030") if ready else Color("#30a030"))
	if ready and _ready_flash[w.spell] > 0: name_col = name_col.lerp(Color.WHITE, _ready_flash[w.spell] * 0.7)
	var label := String(World.SPELLS[w.spell].name).to_upper()
	text(label, at + Vector2(13, 23), 15, name_col, HORIZONTAL_ALIGNMENT_LEFT, "display")
	text("%d" % cost, at + Vector2(22 + UI.width(label, 15, "display"), 23), 14, UI.ASH, HORIZONTAL_ALIGNMENT_LEFT, "bold")
	var kx := at.x + 299
	kx -= UI.width("cast", 12) ; text("cast", Vector2(kx, at.y + 22), 12, UI.ASH)
	kx -= 23; UI.keycap(self, "E", Vector2(kx, at.y + 17), 18)
	kx -= UI.width("next", 12) + 10; text("next", Vector2(kx, at.y + 22), 12, UI.ASH)
	kx -= 23; UI.keycap(self, "Q", Vector2(kx, at.y + 17), 18)
	# the souls, with a notch at each spell's price and a mark at the chosen one's
	var bar := Rect2(at.x + 34, at.y + 34, 266, 11)
	UI.icon(self, "soul", at + Vector2(19, 39), 8, UI.SOUL)
	UI.gauge(self, bar, w.soul / 120.0, UI.SOUL.darkened(0.1))
	for i in range(1, 5):
		var x: float = bar.position.x + bar.size.x * int(World.SPELLS[i].cost) / 120.0
		if i == w.spell:
			draw_line(Vector2(x, bar.position.y - 4), Vector2(x, bar.end.y + 4), Color.WHITE, 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 4, bar.position.y - 7), Vector2(x + 4, bar.position.y - 7), Vector2(x, bar.position.y - 2)]), Color.WHITE)
		else: draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(1, 1, 1, 0.35), 1.0)
	text(str(w.soul), Vector2(bar.end.x - 4, bar.end.y - 1), 11, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, "bold")
	# the four spells: each fills as the souls come in, and lights when it can be cast
	for i in range(1, 5):
		var s := Rect2(at.x + 12 + (i - 1) * 73, at.y + 53, 69, 42)
		var price: int = World.SPELLS[i].cost
		var can := w.soul >= price
		var chosen := i == w.spell
		var col: Color = Models.tint(SPELL_COLORS[i])
		var pts := UI.cut_rect(s, 6)
		draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
		if can: draw_texture_rect(UI.glow(), s.grow(-2), false, Color(col, 0.3))
		else:      # how far the souls have got towards it
			var h := (s.size.y - 4) * clampf(w.soul / float(price), 0, 1)
			draw_rect(Rect2(s.position.x + 2, s.end.y - 2 - h, s.size.x - 4, h), Color(UI.SOUL, 0.22))
		UI.icon(self, SPELL_ICONS[i], s.position + Vector2(24, 21), 13, col if can else Color(UI.ASH, 0.45))
		text(str(price), Vector2(s.end.x - 7, s.end.y - 8), 13, UI.BONE if can else Color(UI.ASH, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, "bold")
		UI._outline(self, pts, UI.EMBER if chosen else UI.BRONZE_DIM, 2.0 if chosen else 1.0)
		if chosen:
			UI.diamond(self, Vector2(s.get_center().x, s.position.y), 4, UI.EMBER)
			if _spell_flash > 0: draw_colored_polygon(pts, Color(1, 1, 1, _spell_flash * 0.25))
		# a ring opens out from a spell the moment it comes within reach
		var f: float = _ready_flash[i]
		if f > 0: UI._outline(self, UI.cut_rect(s.grow((1 - f) * 12), 6 + (1 - f) * 6), Color(col.lightened(0.3), f), 2.0)


# Bottom right, the arms: the three weapons, the hand that holds one, and the dash.
func _arms(w: World, at: Vector2) -> void:
	var r := Rect2(at, Vector2(290, 98))
	UI.plate(self, r, 10)
	var hammer: bool = w.weapon == 4
	var held: int = int(w.powerup.get("saved", 1)) if hammer else w.weapon
	for i in range(1, 4):
		var s := Rect2(at.x + 12 + (i - 1) * 62, at.y + 11, 58, 52)
		var chosen := i == held
		var pts := UI.cut_rect(s, 6)
		draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
		if i > w.rules.weapons:          # not found yet: an empty slot
			UI._outline(self, pts, Color(UI.BRONZE_DIM, 0.5), 1.0)
			continue
		if chosen: draw_texture_rect(UI.glow(), s.grow(-2), false, Color(UI.EMBER, 0.22))
		var name: String = "hammer" if chosen and hammer else WEAPON_ICONS[i]
		var col := (UI.EMBER if hammer else UI.BONE) if chosen else Color(UI.ASH, 0.3 if hammer else 0.6)
		UI.icon(self, name, s.get_center() + Vector2(4, -1), 17, col)
		UI._outline(self, pts, UI.EMBER if chosen else UI.BRONZE_DIM, 2.0 if chosen else 1.0)
		if chosen and _weapon_flash > 0: draw_colored_polygon(pts, Color(1, 1, 1, _weapon_flash * 0.3))
		UI.keycap(self, str(i), s.position + Vector2(4, s.size.y - 11), 15, not hammer)
	# the weapon's name, and the hand it is in
	var right_hand: bool = w.player.hand > 0
	text(String(World.WEAPONS[w.weapon].name).to_upper(), at + Vector2(13, 86), 14, UI.EMBER if hammer else UI.BONE, HORIZONTAL_ALIGNMENT_LEFT, "display")
	var hx := at.x + 196
	var hw := UI.width("right hand" if right_hand else "left hand", 13)
	text("right hand" if right_hand else "left hand", Vector2(hx - hw, at.y + 85), 13, UI.ASH)
	UI.keycap(self, "F", Vector2(hx - hw - 24, at.y + 80), 17)
	# the dash: its ring fills as it comes back
	var dc := at + Vector2(246, 37)
	var left: float = clampf(w.player.dash_cool / Player.DASH_COOLDOWN, 0, 1)
	var can := left <= 0
	draw_circle(dc, 24, Color(0, 0, 0, 0.55))
	if _dash_flash > 0: draw_texture_rect(UI.glow(), Rect2(dc - Vector2(40, 40), Vector2(80, 80)), false, Color(UI.BONE, _dash_flash * 0.5))
	draw_arc(dc, 24, 0, TAU, 40, UI.BRONZE_DIM, 2.0, true)
	draw_arc(dc, 24, -PI / 2, -PI / 2 + TAU * (1 - left), 40, UI.BONE if can else UI.EMBER, 3.0, true)
	UI.icon(self, "dash", dc, 11, UI.BONE if can else Color(UI.ASH, 0.5))
	UI.keycap(self, "Shift", Vector2(dc.x - UI.keycap_width("Shift", 17) / 2, at.y + 80), 17, can)


# Top right: the potion at work and how long it has left.
func _power(w: World, at: Vector2) -> void:
	var kind: String = w.powerup.kind
	var left: float = maxf(0, w.powerup.until - w.time)
	var col: Color = Models.tint(POWER_COLORS.get(kind, UI.EMBER))
	var r := Rect2(at, Vector2(210, 50))
	UI.plate(self, r, 8, 0.86, col.darkened(0.25))
	UI.icon(self, POWER_ICONS.get(kind, "life"), at + Vector2(24, 22), 11, col)
	text(kind.to_upper(), at + Vector2(46, 27), 16, col, HORIZONTAL_ALIGNMENT_LEFT, "display")
	# the last seconds: the number swells and sinks slowly
	var a := 1.0 if left > 5 else 0.7 + 0.3 * sin(_t * 5.0)
	text("%d s" % ceili(left), at + Vector2(197, 28), 20, Color(UI.BONE, a), HORIZONTAL_ALIGNMENT_RIGHT, "bold")
	UI.gauge(self, Rect2(at.x + 13, at.y + 38, 184, 4), left / maxf(1, _power_most), col)


func _messages(w: World, c: Vector2) -> void:
	if w.paused: return              # the pause menu and the help sit there
	for m in w.messages:
		var age := _t - _msg_since
		var a := clampf(age / 0.25, 0, 1)
		# a potion's name would stay up for as long as the potion; its plate does that instead
		if String(m.text) in ["MIGHT", "SHIELD", "HAMMER"]: a *= clampf((2.5 - age) / 0.4, 0, 1)
		if a <= 0: continue
		var size := 38 if String(m.text).length() <= 10 else 34
		var y := c.y - 170
		UI.band(self, Rect2(c.x - 420, y - 46, 840, 66), 0.6 * a)
		UI.rule(self, Vector2(c.x, y + 16), 170, Color(UI.BRONZE, a))
		UI.text(self, m.text, Vector2(c.x, y), size, Color(UI.EMBER, a), HORIZONTAL_ALIGNMENT_CENTER, "display", 6)
	# the weapon found on this level, in its own colour as in the original
	if w.found != "" and w.time < 10:
		var f := clampf(w.time / 0.5, 0, 1) * clampf((10 - w.time) / 0.5, 0, 1)
		UI.band(self, Rect2(c.x - 420, c.y + 138, 840, 36), 0.6 * f)
		UI.text(self, w.found, Vector2(c.x, c.y + 162), 18, UI.tint(Color("#50e060" if w.rules.weapons == 2 else "#ff5040", f)), HORIZONTAL_ALIGNMENT_CENTER, "bold", 4)
	if w.intro > 0:
		UI.band(self, Rect2(c.x - 220, c.y + 96, 440, 36), 0.5)
		text("The summoning...  Enter: skip", Vector2(c.x, c.y + 121), 22, UI.tint(Color("#f08cff")), HORIZONTAL_ALIGNMENT_CENTER, "italic")


# The original's hourglass, 2 (full) to 12 (run out), at twice its size.
func _hourglass(w: World, at: Vector2) -> void:
	if _glass.is_empty():
		for def in w.data.frame(1).objects:
			if def == null or def.name != "hourglass": continue
			for id in def.counter.frames:
				var g: Dictionary = w.data.game.images[id]
				_glass.append(ImageTexture.create_from_image(w.data.sheets[int(g.s)].get_region(Rect2i(int(g.x), int(g.y), int(g.w), int(g.h)))))
	var tex: Texture2D = _glass[clampi(w.hourglass - 1, 0, _glass.size() - 1)]
	draw_texture_rect(tex, Rect2(at, tex.get_size() * 2), false)


# --- the pause menu ---

func pause_rects(size: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i in PAUSE_ITEMS.size(): out.append(Rect2(size.x / 2 - 140, size.y / 2 - 52 + i * 60, 280, 48))
	return out


# Which of the pause menu's buttons is at p, or -1.
func pause_hit(p: Vector2) -> int:
	var rects := pause_rects(get_viewport_rect().size)
	for i in rects.size():
		if rects[i].has_point(p): return i
	return -1


func _pause(size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.shade(0.62))
	draw_texture_rect(UI.vignette(), Rect2(Vector2.ZERO, size), false, Color(0, 0, 0, 0.7))
	var c := size / 2
	var r := Rect2(c - Vector2(190, 170), Vector2(380, 340))
	UI.plate(self, r, 16, 0.94, UI.BRONZE, true)
	text("PAUSED", Vector2(c.x + 3, r.position.y + 66), 40, UI.BONE, HORIZONTAL_ALIGNMENT_CENTER, "display")
	UI.rule(self, Vector2(c.x, r.position.y + 88), 130, UI.BRONZE)
	var rects := pause_rects(size)
	for i in rects.size(): UI.button(self, rects[i], PAUSE_ITEMS[i], i == pause_sel)
	var y := r.end.y - 24
	var x := c.x - 108
	x += UI.keycap(self, "Esc", Vector2(x, y - 5), 18) + 6
	text("resume", Vector2(x, y), 13, UI.ASH); x += UI.width("resume", 13) + 18
	x += UI.keycap(self, "↑", Vector2(x, y - 5), 18) + 3
	x += UI.keycap(self, "↓", Vector2(x, y - 5), 18) + 3
	x += UI.keycap(self, "Enter", Vector2(x, y - 5), 18) + 6
	text("choose", Vector2(x, y), 13, UI.ASH)


# --- the help ---

# [keys, what they do]; a string instead is a heading, and a name in <> draws that icon.
const HELP := [
	"CONTROLS",
	[["W", "A", "S", "D"], "walk; the mouse turns you and the camera"],
	[["Left click", "Right click"], "sweep your weapon left / right; hold to swing harder"],
	[[], "turning the body as you swing adds to the blow"],
	[["F"], "swap the weapon to your other hand"],
	[["1", "2", "3", "Wheel"], "sword, mace (found on level 3), axe (found on level 5)"],
	[["Space", "Shift"], "jump (over bolts) / dash (through them)"],
	[["Q", "E"], "choose a spell / cast it (hold for Dragon fire)"],
	[["Esc", "M", "F1", "V"], "pause · sound · this help · the look (king / 1995)"],
	"THE MORTUUM",
	["<soul> Souls", "drift up from the slain; touch them to charge your magic"],
	["<dragon> Spells", "Dragon 1 · Lightning 11 · Apocalypse 40 · Gate 90 souls"],
	["<gate> Gate", "the only way out: open one and step in while it glows"],
	["<life> Might", "fill the soul bar to the brim and you grow stronger"],
	["Hourglass", "when it runs out, the angels come for you"],
	["Potions", "show red (might), blue (shield), gold (hammer) in turn"],
]

func _help(size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.shade(0.62))
	var r := Rect2(size / 2 - Vector2(390, 322), Vector2(780, 644))
	UI.plate(self, r, 16, 0.95, UI.BRONZE, true)
	text("MORTUUM", Vector2(size.x / 2 + 3, r.position.y + 54), 36, UI.EMBER if UI.KING else UI.BLOOD_HOT, HORIZONTAL_ALIGNMENT_CENTER, "display")
	var y := r.position.y + 66
	var split := r.position.x + 262
	for line in HELP:
		if line is String:
			y += 30
			text(line, Vector2(size.x / 2, y), 13, UI.ASH, HORIZONTAL_ALIGNMENT_CENTER, "display")
			UI.rule(self, Vector2(size.x / 2, y + 11), 300, Color(UI.BRONZE, 0.8))
			y += 14
			continue
		y += 31
		if line[0] is Array:      # keys, laid out leftwards from the split
			var x := split
			for i in range(line[0].size() - 1, -1, -1):
				var k: String = line[0][i]
				x -= UI.keycap_width(k, 22)
				UI.keycap(self, k, Vector2(x, y - 6), 22)
				x -= 5
		else:
			var name: String = line[0]
			if name.begins_with("<"):
				var close := name.find(">")
				var kind := name.substr(1, close - 1)
				var col: Color = UI.SOUL if kind == "soul" else Models.tint(SPELL_COLORS[SPELL_ICONS.find(kind)]) if kind in SPELL_ICONS else UI.BLOOD_HOT
				name = name.substr(close + 2)
				UI.icon(self, kind, Vector2(split - UI.width(name, 17, "bold") - 18, y - 6), 9, col)
			text(name, Vector2(split, y), 17, UI.EMBER, HORIZONTAL_ALIGNMENT_RIGHT, "bold")
		text(line[1], Vector2(split + 20, y), 17, UI.BONE)
	var fx := size.x / 2 - 70
	fx += UI.keycap(self, "F1", Vector2(fx, r.end.y - 23), 18) + 5
	text("or", Vector2(fx, r.end.y - 18), 13, UI.ASH); fx += UI.width("or", 13) + 5
	fx += UI.keycap(self, "Esc", Vector2(fx, r.end.y - 23), 18) + 6
	text("to close", Vector2(fx, r.end.y - 18), 13, UI.ASH)


static func _commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
