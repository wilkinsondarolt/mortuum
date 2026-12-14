# Everything drawn flat over the 3D view: the status panel, messages, and the title, help, pause
# and game-over screens.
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
	var f := font(bold)
	var x := pos.x
	var w := -1.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= 1000; w = 2000
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= 2000; w = 2000
	draw_string(f, Vector2(x + 2, pos.y + 2), t, align, w, size, Color(0, 0, 0, color.a * 0.8))
	draw_string(f, Vector2(x, pos.y), t, align, w, size, color)


func bar(r: Rect2, frac: float, color: Color, back := Color(0, 0, 0, 0.55)) -> void:
	draw_rect(r.grow(2), back)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0, 1), r.size.y)), color)


func _draw() -> void:
	if main == null: return
	var size := get_viewport_rect().size
	match main.scene:
		"title": _title(size)
		"level": _level(size)
		"over": _over(size)
	if main.error != "":
		text(main.error, Vector2(size.x / 2, size.y / 2), 22, Color("#ff8080"), HORIZONTAL_ALIGNMENT_CENTER)
	if main.help: _help(size)


func _title(size: Vector2) -> void:
	var c := size / 2
	text("MORTUUM", Vector2(c.x, c.y - 120), 96, Color("#b01010"), HORIZONTAL_ALIGNMENT_CENTER, true)
	text("in three dimensions", Vector2(c.x, c.y - 72), 24, Color("#c8b070"), HORIZONTAL_ALIGNMENT_CENTER)
	var a := 0.65 + 0.35 * sin(Time.get_ticks_msec() / 300.0)
	text("Press ENTER or click to enter the Mortuum", Vector2(c.x, c.y + 10), 28, Color("#ffd040", a), HORIZONTAL_ALIGNMENT_CENTER, true)
	text("keys 1 – 0 start at levels 1 to 10      ·      F1 controls", Vector2(c.x, c.y + 50), 18, Color("#ffd0ff"), HORIZONTAL_ALIGNMENT_CENTER)
	text("High score: %s" % _commas(main.high_score), Vector2(c.x, c.y + 85), 18, Color("#c0c0c0"), HORIZONTAL_ALIGNMENT_CENTER)
	text("by Jason Kapalka, 1995 · reimagined", Vector2(c.x, size.y - 24), 14, Color("#8a7a5a"), HORIZONTAL_ALIGNMENT_CENTER)


func _level(size: Vector2) -> void:
	var w: World = main.world
	if w == null: return
	# crosshair
	var c := size / 2
	draw_circle(c, 2.5, Color(1, 0.9, 0.8, 0.7))
	# top left: where and how well
	text("Level %d: %s" % [w.level, w.data.level_name(w.level)], Vector2(20, 34), 22, Color("#ffe000"), HORIZONTAL_ALIGNMENT_LEFT, true)
	text("Score %s      %d slain" % [_commas(w.score), w.kills], Vector2(20, 62), 18, Color("#e0e0e0"))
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
		text("%s  %ds" % [String(w.powerup.kind).to_upper(), ceili(w.powerup.until - w.time)], Vector2(size.x - 20, 34), 22, Color("#ffe000"), HORIZONTAL_ALIGNMENT_RIGHT, true)
	# messages, the summoning, the end
	for m in w.messages:
		text(m.text, Vector2(c.x, c.y - 140), 40 if m.text.length() > 10 else 32, Color("#ffe000"), HORIZONTAL_ALIGNMENT_CENTER, true)
	if w.intro > 0: text("The summoning...", Vector2(c.x, c.y + 120), 24, Color("#ff60ff"), HORIZONTAL_ALIGNMENT_CENTER)
	if w.paused and not main.help:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		text("PAUSED", Vector2(c.x, c.y - 10), 56, Color("#ffe000"), HORIZONTAL_ALIGNMENT_CENTER, true)
		text("click or Esc to resume      ·      F1 controls", Vector2(c.x, c.y + 36), 18, Color("#cccccc"), HORIZONTAL_ALIGNMENT_CENTER)


func _over(size: Vector2) -> void:
	var c := size / 2
	var y := c.y - 200
	text("YOU WIN!" if main.won else "GAME OVER", Vector2(c.x, y), 72, Color("#ff2020"), HORIZONTAL_ALIGNMENT_CENTER, true)
	text("Rank: " + main.rank, Vector2(c.x, y + 60), 24, Color("#00ff40"), HORIZONTAL_ALIGNMENT_CENTER, true)
	text("You made it to level %d and killed %d of your puny foes..." % [main.last_level, main.kills], Vector2(c.x, y + 105), 20, Color("#00ffff"), HORIZONTAL_ALIGNMENT_CENTER)
	for row in [["SCORE:", main.score, 160], ["+ CARNAGE BONUS:", main.bonus, 195], ["TOTAL SCORE:", main.total, 240]]:
		text(row[0], Vector2(c.x - 200, y + row[2]), 22, Color("#00c000"), HORIZONTAL_ALIGNMENT_LEFT, true)
		text(_commas(row[1]), Vector2(c.x + 200, y + row[2]), 22, Color("#ffff00"), HORIZONTAL_ALIGNMENT_RIGHT, true)
	text("You got the new high score!" if main.new_high else "You didn't beat the high score of %s points!" % _commas(main.previous_high),
		Vector2(c.x, y + 290), 20, Color("#00ffff"), HORIZONTAL_ALIGNMENT_CENTER)
	if main.won:
		text("Freed from the Mortuum at last, you swiftly devastate the living world.", Vector2(c.x, y + 340), 18, Color("#ff8080"), HORIZONTAL_ALIGNMENT_CENTER)
	text("Press ENTER to continue", Vector2(c.x, size.y - 40), 22, Color("#ffff00"), HORIZONTAL_ALIGNMENT_CENTER, true)


func _help(size: Vector2) -> void:
	var r := Rect2(size / 2 - Vector2(380, 290), Vector2(760, 580))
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
