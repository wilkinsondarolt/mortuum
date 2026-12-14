# Quick checks of the rules, without a window:
#   godot --headless --path godot --script res://tests/smoke.gd
# Exits with 1 if any check fails.
extends SceneTree

var data: GameData
var failed := 0


func _init() -> void:
	data = GameData.new(GameData.find_dir())
	_corners()
	_timers_reset()
	_crossbowmen_bleed()
	_replays()
	print("all passed" if failed == 0 else "%d failed" % failed)
	quit(1 if failed else 0)


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok: failed += 1


func level(n: int, seed := 1) -> Mortuum:
	var g := Mortuum.new(data)
	g.persist = false
	g.muted = true
	g.rng.seed = seed
	g.new_game(n)
	while g.body == null: step(g, ["Enter"], 1)
	return g


func step(g: Mortuum, keys: Array, n: int) -> void:
	for i in n:
		var k := {}
		for key in keys: k[key] = true
		Brain.apply_keys(g, k)
		g.update()


func clear_enemies(g: Mortuum) -> void:
	g.tuning = [1e12, 1, 1e12, 1]
	for e in g.enemies(): e.dead = true


# Drive into each corner, grind against it while turning, then it must still be able to get away.
func _corners() -> void:
	var stuck := 0
	for trial in 40:
		var g := level(1 + trial % 10, trial)
		clear_enemies(g)
		var b := g.body
		b.dir = [4, 12, 20, 28][trial % 4]
		step(g, ["ArrowUp"], 600)
		step(g, ["ArrowUp", "ArrowLeft" if trial % 8 < 4 else "ArrowRight"], 30 + (trial * 7) % 60)
		var sx := b.x
		var sy := b.y
		var away := 0.0
		for t in 32:
			step(g, ["ArrowLeft"], 12); step(g, ["ArrowUp"], 50)
			step(g, [], 3); step(g, ["ArrowDown"], 50); step(g, [], 3)
			away = max(away, Vector2(b.x - sx, b.y - sy).length())
			if away > 15 or g.leaving: break
		if away <= 15 and not g.leaving: stuck += 1
	check(stuck == 0, "the body never gets stuck in a corner (%d of 40 did)" % stuck)


# Times kept on the level clock must not survive into the next level, whose clock starts at 0.
func _timers_reset() -> void:
	var g := level(1)
	g.knock_back(0, 400)
	g.t = 150000
	g.knock_back(0, 400)
	g.start_level(2)
	check(g.controls_back == 0 and g.glow_until == 0, "a new level clears the knock-back and glow timers")


# A blade swung through a crossbowman wounds it and, soon enough, kills it.
func _crossbowmen_bleed() -> void:
	var g := level(2)
	clear_enemies(g)
	var en := g.add("crossbowman", g.body.x + 28, g.body.y)
	g.init_enemy(en)
	var hurt := 0
	for i in 1500:
		if en.dead: break
		en.x = g.body.x + 28; en.y = g.body.y; en.speed = 0
		var before := en.wounds
		step(g, ["KeyQ" if i % 30 < 15 else "KeyE", "ArrowLeft"], 1)
		if en.wounds > before: hurt += 1
	check(hurt > 0 and en.dead, "the sword wounds and kills a crossbowman (%d wounding blows)" % hurt)


# The same seed plays the same game, which training and --seed replays depend on.
func _replays() -> void:
	var w = JSON.parse_string(FileAccess.get_file_as_string("res://ai/best.json")).weights if FileAccess.file_exists("res://ai/best.json") else []
	var a := Brain.play_game(Mortuum.new(data), w, 7, 1)
	var b := Brain.play_game(Mortuum.new(data), w, 7, 1)
	check(a == b and a.seconds > 0, "a seeded AI game replays exactly (%d kills, total %d)" % [a.kills, a.total])
