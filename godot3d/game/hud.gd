# What is drawn flat over the 3D view during play: the status panel, messages, and the help and
# pause screens. stage.gd draws the title and game-over screens.
class_name Hud
extends Control

var main                          # Main
var _fonts := {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	queue_redraw()


func font(bold := false) -> Font:
	if not _fonts.has(bold):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Times New Roman", "Liberation Serif", "serif"])
		f.font_weight = 700 if bold else 400
		_fonts[bold] = f
	return _fonts[bold]


func text(t: String, pos: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, bold := false) -> void:
	label(self, t, pos, size, color, align, bold)


# Text with a shadow, drawn on `on` (which must be drawing itself). pos.y is the baseline.
func label(on: CanvasItem, t: String, pos: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, bold := false) -> void:
	var f := font(bold)
	var x := pos.x
	var w := -1.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= 1000; w = 2000
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= 2000; w = 2000
	on.draw_string(f, Vector2(x + 2, pos.y + 2), t, align, w, size, Color(0, 0, 0, color.a * 0.8))
	on.draw_string(f, Vector2(x, pos.y), t, align, w, size, color)


func bar(r: Rect2, frac: float, color: Color, back := Color(0, 0, 0, 0.55)) -> void:
	draw_rect(r.grow(2), back)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0, 1), r.size.y)), color)


func _draw() -> void:
	if main == null: return
	var size := get_viewport_rect().size
	if main.scene == "level": _level(size)
	if main.error != "":
		text(main.error, Vector2(size.x / 2, size.y / 2), 22, Color("#ff8080"), HORIZONTAL_ALIGNMENT_CENTER)
	if main.help: _help(size)


func _level(size: Vector2) -> void:
	var w: World = main.world
	if w == null: return
	# crosshair
	var c := size / 2
	draw_circle(c, 2.5, Color(1, 0.9, 0.8, 0.7))
	# top left: the score, and now and then the hourglass
	text("Score %s" % _commas(w.score), Vector2(20, 34), 20, Color("#e0e0e0"), HORIZONTAL_ALIGNMENT_LEFT, true)
	if w.hourglass > 1: _hourglass(w, Vector2(20, 50))
	if w.level == 1: text("F1 for Help", Vector2(size.x - 20, 28), 18, Color("#ffff00"), HORIZONTAL_ALIGNMENT_RIGHT, true)
	# bottom left: life, shield, souls
	var x := 20.0
	var y := size.y - 120
	text("LIFE", Vector2(x, y), 14, Color("#ff8080"), HORIZONTAL_ALIGNMENT_LEFT, true)
	bar(Rect2(x + 70, y - 12, 220, 14), (6.0 - w.life) / 5.0, Color("#d01020"))
	y += 26
	text("SHIELD", Vector2(x, y), 14, Color("#80b0ff"), HORIZONTAL_ALIGNMENT_LEFT, true)
	for i in 3:
		var on := w.shield - 1 > i or w.shield == 5
		draw_rect(Rect2(x + 70 + i * 74, y - 12, 68, 14), (Color("#ffd040") if w.shield == 5 else Color("#3070ff")) if on else Color(0, 0, 0, 0.55))
	y += 26
	var cost: int = World.SPELLS[w.spell].cost
	var ready := w.soul >= cost
	text("SOULS", Vector2(x, y), 14, Color("#90c0ff"), HORIZONTAL_ALIGNMENT_LEFT, true)
	bar(Rect2(x + 70, y - 12, 220, 14), w.soul / 120.0, Color("#5090ff"))
	draw_rect(Rect2(x + 70 + 220 * cost / 120.0 - 1, y - 16, 2, 22), Color("#ffffff"))
	y += 30
	text("Spell: %s (%d)" % [World.SPELLS[w.spell].name, cost], Vector2(x, y), 18, Color("#ff3030") if ready else Color("#30a030"), HORIZONTAL_ALIGNMENT_LEFT, true)
	text("Might " + "●".repeat(w.muscle) + "○".repeat(5 - w.muscle), Vector2(x + 200, y), 16, Color("#d0d0d0"))
	# bottom right: weapon, hand, dash
	var wname: String = World.WEAPONS[w.weapon].name
	text("%s · %s hand" % [wname, "right" if w.player.hand > 0 else "left"], Vector2(size.x - 20, size.y - 50), 22, Color("#f0d070"), HORIZONTAL_ALIGNMENT_RIGHT, true)
	var dash_ready := w.player.dash_cool <= 0
	text("Dash ready" if dash_ready else "Dash…", Vector2(size.x - 20, size.y - 22), 16, Color("#c0c0c0") if dash_ready else Color("#606060"), HORIZONTAL_ALIGNMENT_RIGHT)
	if not w.powerup.is_empty():
		text("%s  %ds" % [String(w.powerup.kind).to_upper(), ceili(w.powerup.until - w.time)], Vector2(size.x - 20, 58), 22, Color("#ffe000"), HORIZONTAL_ALIGNMENT_RIGHT, true)
	# messages, the summoning, the end
	for m in w.messages:
		text(m.text, Vector2(c.x, c.y - 140), 40 if m.text.length() > 10 else 32, Color("#ffe000"), HORIZONTAL_ALIGNMENT_CENTER, true)
	if w.intro > 0: text("The summoning...", Vector2(c.x, c.y + 120), 24, Color("#ff60ff"), HORIZONTAL_ALIGNMENT_CENTER)
	if w.paused and not main.help:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		text("PAUSED", Vector2(c.x, c.y - 10), 56, Color("#ffe000"), HORIZONTAL_ALIGNMENT_CENTER, true)
		text("click or Esc to resume      ·      F1 controls", Vector2(c.x, c.y + 36), 18, Color("#cccccc"), HORIZONTAL_ALIGNMENT_CENTER)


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

var _glass: Array[Texture2D] = []


func _help(size: Vector2) -> void:
	var r := Rect2(size / 2 - Vector2(380, 305), Vector2(760, 610))
	draw_rect(r, Color(0, 0, 0, 0.88))
	draw_rect(r, Color("#a00000"), false, 3)
	text("MORTUUM", Vector2(size.x / 2, r.position.y + 50), 40, Color("#ff2020"), HORIZONTAL_ALIGNMENT_CENTER, true)
	var lines := [
		["W A S D", "walk; the mouse turns you and the camera"],
		["Left / right click", "sweep your weapon left / right; hold to swing harder"],
		["", "turning the body as you swing adds to the blow"],
		["F", "swap the weapon to your other hand"],
		["1 2 3 / wheel", "sword (thrusts), mace (heavy swings), axe (slow, brutal)"],
		["Space / Shift", "jump (over bolts) / dash (through them)"],
		["Q / E", "choose a spell / cast it (hold for Dragon fire)"],
		["Esc · M · F1", "pause · sound · this help"],
		["", ""],
		["Souls", "drift up from the slain; touch them to fill the pentagram"],
		["Spells", "Dragon 1 · Lightning 11 · Apocalypse 40 · Gate 90 souls"],
		["Gate", "the only way out: open one and step in while it glows"],
		["Hourglass", "when it runs out, the angels come for you"],
		["Potions", "show red (might), blue (shield), gold (hammer) in turn"],
	]
	for i in lines.size():
		var y := r.position.y + 110 + i * 34
		text(lines[i][0], Vector2(r.position.x + 230, y), 18, Color("#ffd040"), HORIZONTAL_ALIGNMENT_RIGHT, true)
		text(lines[i][1], Vector2(r.position.x + 250, y), 18, Color("#e0e0e0"))
	text("F1 to close", Vector2(size.x / 2, r.end.y - 18), 15, Color("#888888"), HORIZONTAL_ALIGNMENT_CENTER)


static func _commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
